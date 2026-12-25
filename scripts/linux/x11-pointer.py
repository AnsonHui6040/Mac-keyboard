#!/usr/bin/env python3
"""Checks on a real X11 desktop that the injector moves the pointer exactly, across all screens and back.

    x11-pointer.py <linux_selftest>

The pointer is put near the left edge, moved right to near the right edge and back, and put where it was before. Nothing is
clicked or typed. Prints the positions only."""
import ctypes as C, subprocess, sys, time

X = C.CDLL("libX11.so.6"); P, I, UL = C.c_void_p, C.c_int, C.c_ulong
X.XOpenDisplay.restype = P; X.XDefaultRootWindow.argtypes = [P]; X.XDefaultRootWindow.restype = UL
X.XQueryPointer.argtypes = [P, UL] + [P] * 7; X.XWarpPointer.argtypes = [P, UL, UL, I, I, C.c_uint, C.c_uint, I, I]
X.XSync.argtypes = [P, I]; X.XDisplayWidth.argtypes = X.XDisplayHeight.argtypes = [P, I]
d = X.XOpenDisplay(None)
if not d: sys.exit("cannot open the X display")
root = X.XDefaultRootWindow(d); width, height = X.XDisplayWidth(d, 0), X.XDisplayHeight(d, 0)
def where():
    a, b, x, y, wx, wy, m = UL(), UL(), I(), I(), I(), I(), C.c_uint()
    X.XQueryPointer(d, root, *map(C.byref, (a, b, x, y, wx, wy, m))); return x.value, y.value
def put(x, y): X.XWarpPointer(d, 0, root, 0, 0, 0, 0, x, y); X.XSync(d, 0)
before, start = where(), (100, height // 2); px = (width - 200) // 8 * 8
try:
    put(*start); time.sleep(.3); seen = []
    p = subprocess.Popen([sys.argv[1], "/dev/null", "--x11", "--delay-secs", "0", "--wait-secs", "5", "--move", str(px)], stdout=subprocess.PIPE, text=True)
    end_by = time.monotonic() + 60
    while p.poll() is None and time.monotonic() < end_by: seen.append(where()); time.sleep(.01)
    if p.poll() is None: p.kill()
    print(p.communicate()[0].strip()); far, end = max(seen), where()
    ok = p.returncode == 0 and far == (start[0] + px, start[1]) and end == start
    print(f"width={width} px={px} start={start} far={far} end={end} result={'ok' if ok else 'wrong'}")
finally: put(*before)
