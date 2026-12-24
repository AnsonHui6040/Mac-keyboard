# Linux X11 (Xfce) Input Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A phone paired with a Debian 13 / Xfce / X11 computer can type any text and control the pointer there, without authorization and without touching the clipboard.

**Architecture:** A new `X11Connector` / `X11Session` implements the existing `PortalConnector` / `PortalSession` traits, so `Engine` (coalescing, timeouts, recovery, content-free reports) is reused. The session types every character by binding a spare keycode to its Unicode keysym and pressing it with XTEST. The receiver picks the backend once at start and, on X11, feeds text one character at a time through the queue Windows already uses.

**Tech Stack:** Rust (workspace `receiver/`), `x11rb` with features `xtest`, `xkb`; Xvfb for tests.

**Spec:** `docs/superpowers/specs/2026-12-25-linux-x11-input-design.md` (D32), which extends `2026-11-10-windows-linux-receiver-design.md` (D28).

## Global Constraints

- Ubuntu 26.04 GNOME Wayland behaviour does not change; every existing test stays and passes unedited, except where a step below names a signature change.
- No `unsafe`; `x11rb` only, no new system library in the package's `depends`.
- No typed text, keysym or keycode in any log line, report or panic message: kinds, lengths, times and results only.
- The X11 path never reads or writes the clipboard.
- Product strings: Taiwan Traditional Chinese and English, exactly as written in Task 2.
- Protocol v4, iPhone, Mac and Windows code: no change.
- Settle times: 10 ms after a keycode is bound, 10 ms after a character. A change needs a MiniPC measurement in the acceptance record.
- One task = one branch from `main` = one PR. Implementers do not commit or push; the main agent reviews, reruns the tests, commits, and stops for Anson after each task.
- Device rows stay TBD until Anson has tested by hand. Automated runs on the MiniPC are recorded separately.
- On the MiniPC: no `sudo`, install, setting change, or stop of the installed receiver without Anson's yes.

## Review Focus

1. The user changes the keyboard layout (or plugs in a keyboard) while the receiver runs: the next character is still right and no key of the new layout is overwritten. → Task 1, Step 5.
2. The phone disconnects or the receiver quits while a mouse button is held in a drag: the button is released. → Task 1, Step 5.
3. A 500-character text is being typed: the phone's 2-second link probe is still answered. → Task 2, Step 3.
4. A Wayland session that also has `DISPLAY` (every GNOME Wayland desktop) must keep using the portal. → Task 2, Step 1.
5. Caps Lock is on when text arrives: letters keep their case, and Caps Lock is on again afterwards. → Task 1, Step 5.

## File Structure

| File | Responsibility |
|---|---|
| `receiver/rk-inject/src/linux/x11.rs` (new) | `X11Connector`, `X11Session`: the X connection, XTEST calls, Caps Lock, clean-up on drop |
| `receiver/rk-inject/src/linux/x11/keys.rs` (new) | `KeySlots`: pure bookkeeping of which spare keycode holds which keysym |
| `receiver/rk-inject/src/linux.rs` | two defaulted trait methods, idle wake-up, `start_x11`, why the backend cannot type |
| `receiver/rk-inject/tests/x11.rs` (new) | tests against a real X server (Xvfb) |
| `receiver/rk-receiver/src/platform/linux_logic.rs` | choice of backend, menu and status rules |
| `receiver/rk-receiver/src/{app,ui,i18n,diag}.rs`, `platform/linux.rs` | queueing per character, tray state, texts, wiring |

---

### Task 1: X11 typing and pointer in `rk-inject`

**Files:**
- Create: `receiver/rk-inject/src/linux/x11.rs`, `receiver/rk-inject/src/linux/x11/keys.rs`, `receiver/rk-inject/tests/x11.rs`
- Modify: `receiver/rk-inject/src/linux.rs`, `receiver/rk-inject/src/keysym.rs` (`text_budget`), `receiver/rk-inject/Cargo.toml`, `receiver/rk-inject/examples/linux_selftest.rs`, `.github/workflows/receiver.yml`

**Interfaces:**
- Consumes: `PortalSession`, `PortalConnector`, `Connected`, `ConnectError`, `Closed`, `win_units::WheelAccumulator`, `win_units::MoveAccumulator`.
- Produces:
  - `pub struct X11Connector;` implementing `PortalConnector` (ignores the token, returns `restore_token: None`; no server or no XTEST → `ConnectError::Unavailable("no_display" | "no_xtest")`; no spare keycode → `Unavailable("no_spare_keycode")`).
  - `LinuxInjector::start_x11(options: LinuxOptions) -> LinuxInjector` (no token file is read or written).
  - `PortalSession::upkeep_in(&self) -> Option<Duration> { None }` and `PortalSession::upkeep(&mut self) {}`.
  - `KeySlots::new(spare: Vec<u8>)`, `slot_for(&mut self, sym: u32) -> Slot` with `enum Slot { Held(u8), Bind(u8) }`, `drain(&mut self) -> Vec<u8>`.

- [ ] **Step 1: Write the failing `KeySlots` tests** in `keys.rs`

```rust
#[test]
fn a_symbol_still_held_needs_no_new_binding() {
    let mut s = KeySlots::new(vec![8, 93]);
    assert_eq!(s.slot_for(0x0100_4e2d), Slot::Bind(8));
    assert_eq!(s.slot_for(0x0100_6587), Slot::Bind(93));
    assert_eq!(s.slot_for(0x0100_4e2d), Slot::Held(8));
}
#[test]
fn the_oldest_binding_goes_first() {
    let mut s = KeySlots::new(vec![8, 93]);
    for sym in [1, 2, 3] { s.slot_for(sym); }          // 3 took keycode 8 from 1
    assert_eq!(s.slot_for(2), Slot::Held(93));
    assert_eq!(s.slot_for(1), Slot::Bind(93));
}
#[test]
fn drain_names_every_used_keycode_once_and_forgets_it() {
    let mut s = KeySlots::new(vec![8, 93, 97]);
    s.slot_for(1); s.slot_for(2);
    assert_eq!(s.drain(), vec![8, 93]);
    assert_eq!(s.slot_for(1), Slot::Bind(97));
}
```

- [ ] **Step 2: Run** `cargo test -p rk-inject keys` in `receiver/`. Expected: compile error, `KeySlots` not found. Then implement it (round robin over `spare`) and run again. Expected: 3 pass.

- [ ] **Step 3: Write the failing engine tests** in the `tests` module of `linux.rs`, with the existing fake session extended by `upkeep_in` / `upkeep`:

```rust
fn upkeep_runs_when_it_is_due_and_not_before()      // upkeep_in = Some(1 s): 0 calls after 900 ms of fake clock, 1 after 1 s
fn a_session_without_upkeep_never_wakes_the_worker() // next_wakeup() == None after a text
fn the_budget_covers_a_character_every_25_ms()      // text_budget(&"a".repeat(100), 2 s) >= 2 s + 2.5 s
```

- [ ] **Step 4: Implement** the two trait methods with their defaults, include `now + upkeep_in()` in `Engine::next_wakeup`, call `upkeep` from `on_timer` when it is due, and raise `PER_KEY` in `text_budget` to 30 ms. Run `cargo test -p rk-inject`. Expected: all pass, old tests unedited.

- [ ] **Step 5: Write the failing X server tests** in `tests/x11.rs`, each `#[ignore = "needs an X server"]`. The receiving side is a second `x11rb` connection: a mapped window that takes the input focus and, for each `KeyPress`, reads the keysym bound to that keycode at that moment and applies Shift and Lock.

```rust
fn types_mixed_text_exactly()                 // 97+ scalars: 中文, 注音, café, "abc DEF", emoji with skin tone; Return and Tab
fn types_ascii_as_unicode_symbols()           // every KeyPress of "abc" carries 0x0100_0000 + c, never the layout's own key
fn a_new_layout_while_running_is_honoured()   // type, run `setxkbmap de`, type again: exact text; mapping of all non-spare keycodes unchanged
fn caps_lock_is_off_while_typing_and_back_afterwards() // lock on; "aB中" arrives as "aB中"; 1.5 s later the lock is on
fn used_keycodes_are_empty_again_after_a_second()      // full keyboard mapping equals the one before typing
fn moves_add_up_with_fractions()              // 40 moves of (0.25, -0.5) → exactly (+10, -20)
fn scroll_is_one_wheel_click_per_40_points()  // 8 × 10 points down → 2 presses of button 5; sideways → 6 / 7
fn a_held_button_is_released_when_the_injector_is_dropped()
fn no_server_is_reported_as_unavailable()     // DISPLAY=:9999
```

Scroll direction must match the portal path (`scroll_axis`): the same finger movement turns the page the same way.

- [ ] **Step 6: Run** `xvfb-run -a cargo test -p rk-inject --test x11 -- --ignored --test-threads=1`. Expected: compile error, `X11Connector` not found.

- [ ] **Step 7: Implement `X11Connector` and `X11Session`**
  - `keysym(sym, true)`: Return, Backspace and Tab use the layout's keycode (or a slot when the layout has none). Printable Latin-1 becomes `0x0100_0000 + sym`. `Slot::Bind` → `ChangeKeyboardMapping` with `[sym, sym]`, round trip, 10 ms. Then XTEST press. `keysym(sym, false)`: XTEST release, round trip, then 7 ms (the engine adds `KEY_GAP`, 3 ms).
  - Spare keycodes are those with no keysym at any level when the session starts. A mapping change this session did not make marks them stale; they are read again before the next press. Keycodes that hold a symbol of this session still count as spare.
  - Caps Lock: at the first character after an idle time, if Lock is locked, `XkbLatchLockState` turns it off. `upkeep` (1 s after the last character) turns it on again if this session turned it off, and empties the keycodes from `drain()`. Drop does the same work.
  - `pointer_button`: evdev 272 → 1, 273 → 3. `pointer_axis`: notches from `WheelAccumulator` (120 units = 1), buttons 4 to 7. `has_clipboard` is `false`; the clipboard methods return `Unsupported`, `clipboard_taken_over` is `false`.
  - Drop releases every key and button that is still down, then flushes.

- [ ] **Step 8: Run** Step 6 again. Expected: 9 pass. Run it 5 times in a row; every run passes. Then `cargo test --workspace` and `cargo clippy --workspace --all-targets -- -D warnings`. Expected: all pass, no warning.

- [ ] **Step 9: CI and self-test.** Add `xvfb x11-xkb-utils` and a Linux step with the command of Step 6 to `receiver.yml`. `examples/linux_selftest.rs` gets `--x11`, which uses `start_x11`.

- [ ] **Step 10: MiniPC gate.** Run the built `linux_selftest --x11` from a temporary folder into mousepad and xfce4-terminal windows opened by the test: 443 characters, 3 runs each, 0 wrong. **If any run is wrong, stop and return to the design.** Record in `docs/superpowers/verification/2026-12-25-linux-x11-input.md`. PR, stop, report.

---

### Task 2: Choose the backend, queue per character, tell the user the truth

**Files:**
- Modify: `receiver/rk-inject/src/{lib.rs,linux.rs}`, `receiver/rk-receiver/src/{app.rs,ui.rs,i18n.rs,diag.rs,inject_log.rs}`, `receiver/rk-receiver/src/platform/{linux.rs,linux_logic.rs}`, `platform/linux_logic/tests.rs` and the app tests

**Interfaces:**
- Consumes: `LinuxInjector::start_x11`.
- Produces:
  - `rk_inject::InputProblem { NeedsAuthorization, NoBackend }`, `Injector::problem(&self) -> Option<InputProblem>` (default: `None` when `trusted()`, else `NeedsAuthorization`). `NoBackend` when the last connect failed with `ConnectError::Unavailable`.
  - `Injector::one_character_at_a_time(&self) -> bool { false }`; `true` for `start_x11`. `LoggingInjector` forwards both.
  - `linux_logic::InputBackend { Portal, X11 }` and `input_backend(session_type: Option<&str>, wayland_display: Option<&str>, display: Option<&str>) -> InputBackend`.
  - `TrayState.needs_authorization: bool` becomes `input_problem: Option<InputProblem>`.
  - `struct Desktop { backend: InputBackend, gnome: bool }`, passed to `menu_entries`, `status_label` and `tooltip_text`. `gnome` is true when `XDG_CURRENT_DESKTOP` contains `GNOME`.

- [ ] **Step 1: Write the failing backend test**

```rust
#[test]
fn the_session_type_decides_and_wayland_wins() {
    use InputBackend::{Portal, X11};
    for (session, wayland, display, want) in [
        (Some("wayland"), Some("wayland-0"), Some(":0"), Portal),
        (Some("wayland"), None, Some(":0"), Portal),
        (Some("x11"), None, Some(":0"), X11),
        (Some("tty"), Some("wayland-0"), Some(":0"), Portal),
        (Some("x11"), Some("wayland-0"), Some(":0"), Portal),
        (None, None, Some(":0"), X11),
        (None, None, None, Portal),
    ] { assert_eq!(input_backend(session, wayland, display), want, "{session:?} {wayland:?} {display:?}"); }
}
```

- [ ] **Step 2: Implement `input_backend`**, use it in `make_injector` (so `--inject-selftest` takes the same path) and log `input_backend` with `portal` or `x11` once at start. Run `cargo test -p rk-receiver linux_logic`. Expected: pass.

- [ ] **Step 3: Write the failing app tests** with `RecordingInjector` extended by a `one_character_at_a_time` switch, platform Linux:

```rust
fn linux_x11_types_one_character_per_turn()        // "中a" → Text("中"), then after the wake Text("a"); one ack, after the second
fn a_probe_is_answered_while_a_long_text_is_typed() // 500 characters queued, 20 ms per piece: pong before the text is done
fn linux_x11_drops_the_rest_when_the_phone_leaves() // no Text call after the disconnect; no ack
fn linux_portal_still_gets_whole_texts()           // Text("中a") in one call
```

- [ ] **Step 4: Implement**: `char_gap_ms` returns 1 on Linux when the injector wants single characters, else 0 as now. Run `cargo test -p rk-receiver`. Expected: pass.

- [ ] **Step 5: Write the failing tray tests**, then implement

| Desktop | `input_problem` | Status line (zh / en) | Menu |
|---|---|---|---|
| X11 | `None` | as now | without `reauthorize` and `paste` |
| X11 | any | 「無法輸入，請重新啟動接收端」 / "Cannot type: restart the receiver" | same |
| Portal, not GNOME | `NoBackend` | 「這個桌面環境不支援打字」 / "Typing is not supported on this desktop" | without `reauthorize` |
| Portal, GNOME | any | as now | as now |
| Portal | `NeedsAuthorization` | as now | as now |

New texts: `Text::StatusUnsupportedDesktop`, `Text::StatusCannotType`. Order in `status_label` stays: connected, stopped, problem, pairing, idle. The icon rule stays: any problem is `Attention`.

- [ ] **Step 6: Diagnostics.** `diag.txt` gets the line `input: portal` or `input: x11` (Windows: `input: sendinput`). Test: `diag_names_the_input_backend`.

- [ ] **Step 7: Run** `cargo test --workspace`, the X server tests of Task 1 and clippy. Expected: all pass. Start the receiver under Xvfb and look at the log line `input_backend`. PR, stop, report.

---

### Task 3: Package, documents, full run on the MiniPC

**Files:**
- Modify: `receiver/rk-receiver/Cargo.toml:68`, `packaging/linux/changelog`, `.github/workflows/package-receiver.yml`, `README.md`, `docs/manual/04c-install-linux-receiver.md` and its English version, `docs/superpowers/specs/2026-11-10-windows-linux-receiver-design.md` §2 and §8.2, `docs/superpowers/specs/2026-10-29-remote-keyboard-design.md` (D32 row), the acceptance record

**Interfaces:**
- Consumes: Tasks 1 and 2 merged.
- Produces: a `.deb` that installs on Debian 13 without the GNOME portal.

- [ ] **Step 1: Failing check in `package-receiver.yml`**: after the build, `dpkg-deb -f dist/*.deb Depends` must not contain `xdg-desktop-portal`, and `Recommends` must contain `xdg-desktop-portal-gnome`. Run the same two commands on a package built from `main`. Expected: the check fails.
- [ ] **Step 2: Set** `depends = "$auto, zenity, gnome-keyring, bluez"` and `recommends = "xdg-desktop-portal, xdg-desktop-portal-gnome"`. Build. Expected: the check and lintian pass; `apt-get install` in CI still brings in the portal.
- [ ] **Step 3: Ask Anson** before installing the test package on the MiniPC (`sudo`, replaces 0.2.0-alpha.1; keep the old `.deb` to go back). Pairings are kept.
- [ ] **Step 4: Automated run on the MiniPC** with the installed package: mousepad, xfce4-terminal and the installed browser, 443 characters, 3 runs each, 0 wrong; time per character; pointer across both screens; receiver log shows `input_backend` `x11` and no text. Record it.
- [ ] **Step 5: Documents.** Add "Debian 13, Xfce, X11" to the supported systems only after Step 4 passes. The manual says: no authorization on X11 and why; about 2 seconds per 100 characters (use the measured value); scrolling moves in steps; do not type on the computer's own keyboard while text arrives; no password-field guard.
- [ ] **Step 6: List for Anson** (all TBD): Chinese and English from the phone, a long draft, dictation, trackpad, drag, scroll, typing in the terminal, reconnect after the computer restarts. PR, stop, report.
