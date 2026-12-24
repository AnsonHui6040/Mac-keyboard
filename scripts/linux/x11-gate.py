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
os.makedirs(W + "/prof"); before = focus(); burn = []
p = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True); res = "ok"; info = ""
try:
    end = time.time() + 15
    while focus() in (before, 0, 1) and time.time() < end: time.sleep(.2)
    time.sleep(6 if app in ("chromium", "firefox") else 2); w = focus()
    if w in (before, 0, 1): res = "test window did not get focus, nothing typed"
    else:
        if load: burn = [subprocess.Popen(["sh", "-c", "while :; do :; done"]) for _ in range(os.cpu_count())]
        t = time.time()
        s = subprocess.Popen([prog, src, "--x11", "--no-enter", "--delay-secs", "0", "--wait-secs", "5", "--hold-secs", "2"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        while s.poll() is None:
            if focus() != w: res = "focus changed, stopped"; s.kill(); break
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
    for b in burn: b.kill()
    os.killpg(p.pid, signal.SIGTERM); time.sleep(1); shutil.rmtree(W, ignore_errors=True)
print(f"app={app} load={load} result={res} | {info}")
