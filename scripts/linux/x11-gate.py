#!/usr/bin/env python3
"""Checks the X11 injector on a real desktop: runs the self-test program into a window this script opens itself and
compares what arrived, character by character. Stops when another window gets the focus. Prints counts, never text.

    x11-gate.py <linux_selftest> mousepad|xfce4-terminal|chromium|firefox [load]

`linux_selftest` is an artifact of the Receiver workflow. `load` keeps every CPU core busy meanwhile. Needs only Python,
libX11 and libXtst. The browsers get a temporary profile and a page served on this computer only.
"""
import ctypes as C, http.server, json, os, random, shutil, signal, subprocess, sys, tempfile, threading, time
prog, app, load = sys.argv[1], sys.argv[2], "load" in sys.argv[3:]
X = C.CDLL("libX11.so.6"); UL, I, P = C.c_ulong, C.c_int, C.c_void_p
X.XOpenDisplay.restype = P; X.XGetInputFocus.argtypes = [P, C.POINTER(UL), C.POINTER(I)]
X.XSync.argtypes = [P, I]
X.XSetErrorHandler.argtypes = [P]; H = C.CFUNCTYPE(I, P, P)(lambda a, b: 0); X.XSetErrorHandler(C.cast(H, P))
d = X.XOpenDisplay(None)
def focus():
    w, r = UL(), I(); X.XGetInputFocus(d, C.byref(w), C.byref(r)); return w.value
X.XDisplayKeycodes.argtypes = [P, C.POINTER(I), C.POINTER(I)]; X.XGetKeyboardMapping.restype = C.POINTER(UL)
X.XGetKeyboardMapping.argtypes = [P, C.c_ubyte, I, C.POINTER(I)]; X.XChangeKeyboardMapping.argtypes = [P, I, I, C.POINTER(UL), I]
def empty_keycodes():
    lo, hi, per = I(), I(), I(); X.XDisplayKeycodes(d, C.byref(lo), C.byref(hi)); n = hi.value - lo.value + 1
    m = X.XGetKeyboardMapping(d, lo.value, n, C.byref(per)); per = per.value
    return {lo.value + k for k in range(n) if not any(m[k * per + j] for j in range(per))}
last = [""]
class Page(http.server.BaseHTTPRequestHandler):   # serves the test page on this computer only and gets the counts back
    def do_GET(self):
        if self.path.startswith("/r?"): last[0] = self.path[3:].replace("&", " ")
        body = open(page, "rb").read() if self.path == "/" else b""
        self.send_response(200); self.send_header("Content-Type", "text/html; charset=utf-8"); self.end_headers(); self.wfile.write(body)
    def log_message(self, *a): pass
web = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Page); threading.Thread(target=web.serve_forever, daemon=True).start()
url = f"http://127.0.0.1:{web.server_port}/"
r = random.Random(11)
text = "".join("".join(chr(r.randint(0x4e00, 0x9f00)) for _ in range(60)) + "，abc DEF 123。\n" for _ in range(6)).rstrip("\n")
W = tempfile.mkdtemp(prefix="rk-gate-"); src, out = W + "/in.txt", W + "/out.txt"; open(src, "w").write(text); open(out, "w").close()
page = W + "/p.html"
open(page, "w").write("""<meta charset=utf-8><title>RK n=0</title><textarea id=t autofocus style="width:900px;height:500px"></textarea><script>
const want=[...""" + json.dumps(text) + """];t.focus();t.oninput=()=>{const g=[...t.value];let w=0;for(let i=0;i<Math.max(g.length,want.length);i++)if(g[i]!==want[i])w++;clearTimeout(window.q);window.q=setTimeout(()=>fetch(`/r?n=${g.length}&wrong=${w}`),300)}</script>""")
cmd = {"mousepad": ["mousepad", "--disable-server", out],
       "xfce4-terminal": ["xfce4-terminal", "--disable-server", "-x", "sh", "-c", f"stty -icanon -echo; exec cat > {out}"],
       "chromium": [os.environ.get("CHROME", "chromium"), "--user-data-dir=" + W + "/prof", "--no-first-run", "--no-default-browser-check", "--password-store=basic", "--app=" + url] + os.environ.get("CHROME_ARGS", "").split(),
       "firefox": [shutil.which("firefox") or "firefox-esr", "--no-remote", "--profile", W + "/prof", url]}[app]
os.makedirs(W + "/prof")
# A new Firefox profile opens its welcome and privacy pages a few seconds after the start, over the test page.
prefs = {"browser.aboutwelcome.enabled": False, "datareporting.policy.dataSubmissionEnabled": False, "browser.shell.checkDefaultBrowser": False,
         "startup.homepage_welcome_url": "", "startup.homepage_welcome_url.additional": "", "browser.startup.homepage_override.mstone": "ignore",
         "termsofuse.bypassNotification": True, "browser.startup.page": 0}
open(W + "/prof/user.js", "w").writelines(f"user_pref({json.dumps(k)}, {json.dumps(v)});\n" for k, v in prefs.items())
spare = empty_keycodes(); before = focus(); burn = []
p = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True); res = "ok"; info = ""
try:
    end = time.time() + 15
    while focus() in (before, 0, 1) and time.time() < end: time.sleep(.2)
    # Typing starts once the same window has had the focus for a while.
    w, since, quiet = focus(), time.time(), {"chromium": 6, "firefox": 12}.get(app, 2); end = time.time() + 40
    while time.time() - since < quiet and time.time() < end:
        time.sleep(.2)
        if focus() != w: w, since = focus(), time.time()
    if w in (before, 0, 1): res = "test window did not get focus, nothing typed"
    else:
        if load: burn = [subprocess.Popen(["sh", "-c", "while :; do :; done"]) for _ in range(os.cpu_count())]
        t = time.time()
        s = subprocess.Popen([prog, src, "--x11", "--no-enter", "--delay-secs", "0", "--wait-secs", "5", "--hold-secs", "2"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        while s.poll() is None:
            if focus() != w: res = f"focus changed after {time.time() - t:.1f} s, stopped"; s.kill(); break
            time.sleep(.02)
        o = s.communicate()[0]; info = " ".join(l for l in o.splitlines() if l.startswith("text:"))
        el = time.time() - t - 2; time.sleep(1); wrong = "?"
        if res == "ok":
            if app in ("chromium", "firefox"): wrong = last[0]
            else:
                if app == "mousepad":
                    T = C.CDLL("libXtst.so.6"); T.XTestFakeKeyEvent.argtypes = [P, C.c_uint, I, UL]
                    X.XKeysymToKeycode.argtypes = [P, UL]; X.XKeysymToKeycode.restype = C.c_ubyte
                    ctl, k = X.XKeysymToKeycode(d, 0xffe3), X.XKeysymToKeycode(d, 0x73)
                    for c_, dn in ((ctl, 1), (k, 1), (k, 0), (ctl, 0)): T.XTestFakeKeyEvent(d, c_, dn, 0)
                    X.XSync(d, 0); time.sleep(1)
                got = open(out, errors="replace").read().rstrip("\n")
                wrong = f"n={len(got)} wrong={sum(a != b for a, b in zip(text, got)) + abs(len(text) - len(got))}"
        print(f"ms_per_char={el / len(text) * 1000:.1f} {wrong}", end=" ")
finally:
    # A self-test that was killed could not empty its keycodes itself.
    for k in spare - empty_keycodes(): X.XChangeKeyboardMapping(d, k, 1, (UL * 1)(0), 1)
    X.XSync(d, 0)
    for b in burn: b.kill()
    os.killpg(p.pid, signal.SIGTERM); time.sleep(1); shutil.rmtree(W, ignore_errors=True)
print(f"app={app} load={load} result={res} | {info}")
