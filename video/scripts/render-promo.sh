#!/usr/bin/env bash
# Renders PromoFilm (the v0.2 promo), then masters its sound: the video stream is copied, the audio gets a gain and a limiter until the
# final file measures within 0.4 LU of -14 LUFS and at most -1.0 dBTP with ebur128. Run from anywhere: it works in video/.
set -euo pipefail
cd "$(dirname "$0")/.."

# every music file listed in src/promo/music.ts must exist (the music is beat-aligned to the first host switch: frame 498 is the cut point, frame 523 is the tap)
MISSING=$(node --input-type=module -e "
import('./src/promo/music.ts').then(async (m) => {
  const { existsSync } = await import('node:fs');
  const files = [...new Set(m.PROMO_MUSIC.map((s) => 'public/' + s.file))];
  console.log(files.filter((f) => !existsSync(f)).join(' '));
})")
if [ -n "$MISSING" ]; then echo "missing music file(s): $MISSING" >&2; exit 1; fi
for f in public/voice/promo/{01,02,03,04,05,06,07,08,09,10}.mp3; do
  [ -f "$f" ] || { echo "missing narration file: $f" >&2; exit 1; }
done

RAW=out/renders/promo-v0.2-raw.mp4
OUT=out/renders/promo-v0.2.mp4
TMP=out/renders/promo-v0.2-pass.mp4
TARGET=${TARGET_LUFS:--14}
TOL=0.4
CEIL=-1.0
# the promo's length comes from src/promo/timeline.ts, the one place it is set
FRAMES=$(node --input-type=module -e "import('./src/promo/timeline.ts').then((m) => console.log(m.FRAMES))")
case "$FRAMES" in ''|*[!0-9]*) echo "could not read FRAMES from src/promo/timeline.ts" >&2; exit 1 ;; esac
mkdir -p out/renders
trap 'rm -f "$TMP"' EXIT
rm -f "$RAW" "$OUT" "$TMP"

npx kinetograph render src/index.tsx --comp PromoFilm -o "$RAW" --concurrency 4

# prints: integrated LUFS, true peak dBTP
measure() {
  ffmpeg -hide_banner -nostats -i "$1" -vn -af ebur128=peak=true -f null - 2>&1 |
    awk '/^ +I:/ { i = $2 } /^ +Peak:/ { p = $2 } END { print i, p }'
}
db_to_lin() { awk -v d="$1" 'BEGIN { printf "%.5f", 10 ^ (d / 20) }'; }

read -r raw_i raw_tp <<<"$(measure "$RAW")" || true
if [ -z "${raw_i:-}" ] || [ -z "${raw_tp:-}" ]; then
  echo "could not measure the loudness of $RAW" >&2
  exit 1
fi
echo "raw:   $raw_i LUFS, true peak $raw_tp dBTP"

# the mastered file must be the whole film with its sound
verify() {
  local v a
  v=$(ffprobe -v error -select_streams v:0 -count_frames -show_entries stream=nb_read_frames -of csv=p=0 "$1" || true)
  a=$(ffprobe -v error -select_streams a -show_entries stream=codec_type -of csv=p=0 "$1" || true)
  if [ "$v" != "$FRAMES" ] || [ -z "$a" ]; then
    echo "$1 has ${v:-no} video frames and ${a:-no} audio stream; expected $FRAMES frames and audio" >&2
    return 1
  fi
}

gain=$(awk -v t="$TARGET" -v i="$raw_i" 'BEGIN { print t - i }')
limit_db=-1.6
for pass in 1 2 3 4 5 6 7 8; do
  ffmpeg -hide_banner -loglevel error -y -i "$RAW" -c:v copy \
    -af "volume=${gain}dB,alimiter=limit=$(db_to_lin "$limit_db"):attack=3:release=60:level=0" \
    -c:a aac -b:a 320k -movflags +faststart "$TMP"
  read -r i tp <<<"$(measure "$TMP")"
  echo "pass $pass: gain ${gain} dB, limit ${limit_db} dB -> $i LUFS, true peak $tp dBTP"
  ok_i=$(awk -v i="$i" -v t="$TARGET" -v tol="$TOL" 'BEGIN { d = i - t; print (d < tol && d > -tol) ? 1 : 0 }')
  ok_tp=$(awk -v p="$tp" -v c="$CEIL" 'BEGIN { print (p <= c) ? 1 : 0 }')
  if [ "$ok_i" = 1 ] && [ "$ok_tp" = 1 ]; then
    mv "$TMP" "$OUT"
    verify "$OUT" || { rm -f "$OUT"; exit 1; }
    echo "mastered: $OUT ($i LUFS, true peak $tp dBTP, $FRAMES frames, with audio)"
    exit 0
  fi
  if [ "$ok_tp" = 0 ]; then limit_db=$(awk -v l="$limit_db" -v p="$tp" -v c="$CEIL" 'BEGIN { print l - (p - c) - 0.1 }'); fi
  gain=$(awk -v g="$gain" -v i="$i" -v t="$TARGET" 'BEGIN { print g + (t - i) }')
done
echo "could not reach $TARGET LUFS with a true peak of $CEIL dBTP or less" >&2
exit 1
