//! The X11 injector against a real X server. Run with
//! `xvfb-run -a cargo test -p rk-inject --test x11 -- --ignored --test-threads=1`: the tests share one display, its keymap
//! and its keyboard focus.
//!
//! The receiving side is a second connection with a window that has the focus. For each key press it reads what the keycode
//! is bound to at that moment, which is what a toolkit does, and applies Shift and Caps Lock.
#![cfg(target_os = "linux")]

use std::sync::{Arc, Mutex};
use std::thread::JoinHandle;
use std::time::{Duration, Instant};

use rk_inject::linux::{
    Authorization, Closed, ConnectError, Connected, LinuxInjector, LinuxOptions, PortalConnector, PortalSession, X11Connector,
};
use rk_inject::{Button, InjectError, Injector};
use x11rb::connection::Connection;
use x11rb::protocol::xkb::{ConnectionExt as _, Group, ID};
use x11rb::protocol::xproto::{
    ClientMessageEvent, ConnectionExt as _, CreateWindowAux, EventMask, InputFocus, KeyButMask, ModMask, Window, WindowClass,
};
use x11rb::protocol::Event;
use x11rb::rust_connection::RustConnection;

const UNICODE: u32 = 0x0100_0000;
/// A symbol no test types, for keycodes that "someone else" took.
const FOREIGN: u32 = UNICODE + 0x2603;
/// F13. Where there has to be no spare keycode at all, a Unicode symbol will not do: a keycode that holds nothing but one
/// is taken for the leftover of a killed receiver and used again.
const FOREIGN_KEY: u32 = 0xffca;

#[derive(Debug, Clone, Copy, PartialEq)]
enum Seen {
    Key { code: u8, sym: u32, ch: char },
    Button { number: u8, down: bool },
}

struct Desk {
    conn: Arc<RustConnection>,
    root: Window,
    window: Window,
    seen: Arc<Mutex<Vec<Seen>>>,
    reader: Option<JoinHandle<()>>,
}

/// A connection that has answered once. Xvfb resets itself when its last client leaves, as between two tests, and on a
/// busy machine the next connection can arrive in the middle of that and be cut.
fn connect() -> (RustConnection, usize) {
    let deadline = Instant::now() + Duration::from_secs(5);
    loop {
        let attempt = x11rb::connect(None)
            .ok()
            .filter(|(conn, _)| conn.xkb_use_extension(1, 0).is_ok_and(|cookie| cookie.reply().is_ok()));
        if let Some(connected) = attempt {
            return connected;
        }
        assert!(Instant::now() < deadline, "no X server");
        std::thread::sleep(Duration::from_millis(20));
    }
}

impl Desk {
    fn open() -> Self {
        let (conn, screen) = connect();
        let screen = conn.setup().roots[screen].clone();
        let window = conn.generate_id().unwrap();
        let events = EventMask::KEY_PRESS | EventMask::BUTTON_PRESS | EventMask::BUTTON_RELEASE | EventMask::EXPOSURE;
        conn.create_window(
            x11rb::COPY_DEPTH_FROM_PARENT,
            window,
            screen.root,
            0,
            0,
            screen.width_in_pixels,
            screen.height_in_pixels,
            0,
            WindowClass::INPUT_OUTPUT,
            0,
            &CreateWindowAux::new().override_redirect(1).event_mask(events),
        )
        .unwrap();
        conn.map_window(window).unwrap().check().unwrap();
        while !matches!(conn.wait_for_event().unwrap(), Event::Expose(_)) {}
        conn.set_input_focus(InputFocus::PARENT, window, x11rb::CURRENT_TIME).unwrap().check().unwrap();
        let conn = Arc::new(conn);
        let seen: Arc<Mutex<Vec<Seen>>> = Arc::default();
        let reader = {
            let (conn, seen) = (conn.clone(), seen.clone());
            std::thread::spawn(move || read_events(&conn, &seen))
        };
        Self { conn, root: screen.root, window, seen, reader: Some(reader) }
    }

    fn seen(&self) -> Vec<Seen> {
        self.seen.lock().unwrap().clone()
    }

    fn text(&self) -> String {
        self.seen().iter().filter_map(|s| if let Seen::Key { ch, .. } = s { Some(*ch) } else { None }).collect()
    }

    /// Waits for `count` characters (or five seconds) and returns what arrived.
    fn typed(&self, count: usize) -> String {
        wait_for(|| self.text().chars().count() >= count);
        std::thread::sleep(Duration::from_millis(30));
        self.text()
    }

    fn presses_of(&self, button: u8) -> usize {
        self.seen().iter().filter(|s| **s == Seen::Button { number: button, down: true }).count()
    }

    /// Every keycode's symbols, without trailing empty levels.
    fn mapping(&self) -> Vec<(u8, Vec<u32>)> {
        let (min, max) = (self.conn.setup().min_keycode, self.conn.setup().max_keycode);
        let reply = self.conn.get_keyboard_mapping(min, max - min + 1).unwrap().reply().unwrap();
        (min..=max)
            .zip(reply.keysyms.chunks(usize::from(reply.keysyms_per_keycode)))
            .map(|(code, syms)| {
                let used = syms.iter().rposition(|s| *s != 0).map_or(0, |last| last + 1);
                (code, syms[..used].to_vec())
            })
            .collect()
    }

    /// The keycodes of the modifier map, a row of equal length for each of the eight modifiers.
    fn modifier_keycodes(&self) -> Vec<u8> {
        self.conn.get_modifier_mapping().unwrap().reply().unwrap().keycodes
    }

    fn pressed_keycodes(&self) -> Vec<u8> {
        self.seen().iter().filter_map(|s| if let Seen::Key { code, .. } = s { Some(*code) } else { None }).collect()
    }

    fn empty_keycodes(&self) -> Vec<u8> {
        self.mapping().into_iter().filter(|(_, syms)| syms.is_empty()).map(|(code, _)| code).collect()
    }

    fn bind(&self, code: u8, sym: u32) {
        self.conn.change_keyboard_mapping(1, code, 2, &[sym, sym]).unwrap().check().unwrap();
    }

    fn caps_locked(&self) -> bool {
        let state = self.conn.xkb_get_state(u16::from(ID::USE_CORE_KBD)).unwrap().reply().unwrap();
        u16::from(state.locked_mods) & u16::from(ModMask::LOCK) != 0
    }

    fn set_caps(&self, on: bool) {
        let locks = if on { ModMask::LOCK } else { ModMask::from(0u8) };
        self.conn
            .xkb_latch_lock_state(u16::from(ID::USE_CORE_KBD), ModMask::LOCK, locks, false, Group::M1, ModMask::from(0u8), false, 0)
            .unwrap()
            .check()
            .unwrap();
    }

    fn pointer(&self) -> (i16, i16, KeyButMask) {
        let reply = self.conn.query_pointer(self.root).unwrap().reply().unwrap();
        (reply.root_x, reply.root_y, reply.mask)
    }
}

impl Drop for Desk {
    fn drop(&mut self) {
        let stop = ClientMessageEvent::new(32, self.window, 1u32, [0u32; 5]);
        let _ = self.conn.send_event(false, self.window, EventMask::NO_EVENT, stop);
        let _ = self.conn.flush();
        if let Some(reader) = self.reader.take() {
            let _ = reader.join();
        }
        let _ = self.conn.destroy_window(self.window).map(|c| c.check());
    }
}

fn read_events(conn: &RustConnection, seen: &Mutex<Vec<Seen>>) {
    while let Ok(event) = conn.wait_for_event() {
        let seen_now = match event {
            Event::ClientMessage(_) => return,
            Event::ButtonPress(e) => Seen::Button { number: e.detail, down: true },
            Event::ButtonRelease(e) => Seen::Button { number: e.detail, down: false },
            Event::KeyPress(e) => {
                let reply = conn.get_keyboard_mapping(e.detail, 1).unwrap().reply().unwrap();
                let shift = e.state.contains(KeyButMask::SHIFT);
                let base = reply.keysyms.first().copied().unwrap_or(0);
                let sym = reply.keysyms.get(usize::from(shift)).copied().filter(|s| *s != 0).unwrap_or(base);
                // Modifier keys type nothing.
                if (0xffe1..=0xffee).contains(&sym) {
                    continue;
                }
                let mut ch = match sym {
                    0xff0d => '\n',
                    0xff09 => '\t',
                    0xff08 => '\u{8}',
                    0 => '\u{fffd}',
                    s if s >= UNICODE => char::from_u32(s - UNICODE).unwrap_or('\u{fffd}'),
                    s => char::from_u32(s).unwrap_or('\u{fffd}'),
                };
                if e.state.contains(KeyButMask::LOCK) && !shift {
                    ch = ch.to_uppercase().next().unwrap_or(ch);
                }
                // With Control, Alt or Super held this is a shortcut to the program, not a character.
                if e.state.intersects(KeyButMask::CONTROL | KeyButMask::MOD1 | KeyButMask::MOD4) {
                    Seen::Key { code: e.detail, sym: 0, ch: '\u{fffd}' }
                } else {
                    Seen::Key { code: e.detail, sym, ch }
                }
            }
            _ => continue,
        };
        seen.lock().unwrap().push(seen_now);
    }
}

fn wait_for(done: impl Fn() -> bool) {
    let deadline = Instant::now() + Duration::from_secs(5);
    while !done() && Instant::now() < deadline {
        std::thread::sleep(Duration::from_millis(5));
    }
}

fn injector() -> LinuxInjector {
    let injector = LinuxInjector::start_x11(LinuxOptions::default());
    assert_eq!(injector.wait_until_settled(Duration::from_secs(5)), Authorization::Granted);
    injector
}

/// Puts the `us` layout back however the test ends.
struct Layout;

impl Layout {
    fn set(name: &str) {
        let status = std::process::Command::new("setxkbmap").arg(name).status().expect("setxkbmap");
        assert!(status.success());
    }
}

impl Drop for Layout {
    fn drop(&mut self) {
        Self::set("us");
    }
}

#[test]
#[ignore = "needs an X server"]
fn types_mixed_text_exactly() {
    let text = "Hello, World! 1234567890 中文輸入測試，注音ㄅㄆㄇㄈㄉㄊㄋㄌ café naïve abc DEF 👍🏽🎉 \
                ~!@#$%^&*()_+{}|:\"<>?`-=[]\\;',./\t第二欄\n第二行結束。再來一次中文：電腦鍵盤";
    assert!(text.chars().count() >= 97);
    let desk = Desk::open();
    let mut injector = injector();
    injector.text(text).unwrap();
    injector.enter().unwrap();
    injector.backspace().unwrap();
    let wanted = format!("{text}\n\u{8}");
    assert_eq!(desk.typed(wanted.chars().count()), wanted);
}

#[test]
#[ignore = "needs an X server"]
fn types_ascii_as_unicode_symbols() {
    let desk = Desk::open();
    let mut injector = injector();
    injector.text("abc").unwrap();
    desk.typed(3);
    let syms: Vec<u32> = desk.seen().iter().filter_map(|s| if let Seen::Key { sym, .. } = s { Some(*sym) } else { None }).collect();
    assert_eq!(syms, "abc".chars().map(|c| UNICODE + c as u32).collect::<Vec<_>>());
}

#[test]
#[ignore = "needs an X server"]
fn a_new_layout_while_running_is_honoured() {
    let desk = Desk::open();
    let _restore = Layout;
    let mut injector = injector();
    let text = "zy abc öß 中文";
    injector.text(text).unwrap();
    assert_eq!(desk.typed(text.chars().count()), text);
    let mut wanted = text.to_string();
    // Each new keymap is loaded while the keycodes of the text before are still held.
    for name in ["de", "us,ru"] {
        Layout::set(name);
        let layout = desk.mapping();
        injector.text(text).unwrap();
        wanted.push_str(text);
        assert_eq!(desk.typed(wanted.chars().count()), wanted, "{name}");
        wait_for(|| desk.mapping() == layout);
        assert_eq!(desk.mapping(), layout, "{name}");
        injector.text(text).unwrap();
        wanted.push_str(text);
        assert_eq!(desk.typed(wanted.chars().count()), wanted, "{name}");
    }
}

/// As many different characters as there are spare keycodes and ten more, so that every spare one gets its turn.
fn more_characters_than(keycodes: usize) -> String {
    (0x4e00..).take(keycodes + 10).filter_map(char::from_u32).collect()
}

#[test]
#[ignore = "needs an X server"]
fn keycodes_that_act_as_modifiers_are_never_used() {
    let desk = Desk::open();
    let _restore = Layout;
    // As some layouts ship them: Alt and Super keycodes without a keysym, still in the modifier map.
    let acting = [204, 205, 206];
    for code in acting {
        desk.bind(code, 0);
    }
    let (empty, modifiers) = (desk.empty_keycodes(), desk.modifier_keycodes());
    for code in acting {
        assert!(empty.contains(&code) && modifiers.contains(&code), "the precondition does not hold for {code}");
    }
    let text = more_characters_than(empty.len());
    let mut injector = injector();
    injector.text(&text).unwrap();
    let typed = desk.typed(text.chars().count());
    assert!(!desk.pressed_keycodes().iter().any(|code| acting.contains(code)), "a modifier keycode was pressed");
    assert_eq!(typed, text);
}

#[test]
#[ignore = "needs an X server"]
fn a_spare_keycode_that_becomes_a_modifier_while_running_is_not_bound() {
    let desk = Desk::open();
    let _restore = Layout;
    let spare = desk.empty_keycodes();
    let mut injector = injector();
    // Put the first spare keycode on Super (Mod4, the seventh row) after the session has counted it as spare.
    let before = desk.modifier_keycodes();
    let wider: Vec<u8> = before
        .chunks(before.len() / 8)
        .enumerate()
        .flat_map(|(row, keys)| keys.iter().copied().chain([if row == 6 { spare[0] } else { 0 }]))
        .collect();
    desk.conn.set_modifier_mapping(&wider).unwrap().reply().unwrap();
    assert!(desk.modifier_keycodes().contains(&spare[0]) && desk.empty_keycodes().contains(&spare[0]));
    let text = more_characters_than(spare.len());
    injector.text(&text).unwrap();
    let typed = desk.typed(text.chars().count());
    desk.conn.set_modifier_mapping(&before).unwrap().reply().unwrap();
    assert!(!desk.pressed_keycodes().contains(&spare[0]), "a modifier keycode was pressed");
    assert_eq!(typed, text);
}

#[test]
#[ignore = "needs an X server"]
fn a_keycode_taken_by_someone_else_is_left_alone() {
    let desk = Desk::open();
    let spare = desk.empty_keycodes();
    let mut injector = injector();
    injector.text("一").unwrap();
    desk.typed(1);
    // All but the last spare keycode now belong to "someone else", the one just used among them.
    let (taken, free) = spare.split_at(spare.len() - 1);
    for code in taken {
        desk.bind(*code, FOREIGN);
    }
    injector.text("一二三").unwrap();
    assert_eq!(desk.typed(4), "一一二三");
    wait_for(|| desk.empty_keycodes().contains(&free[0]));
    let mapping = desk.mapping();
    for code in taken {
        let syms = &mapping.iter().find(|(c, _)| c == code).unwrap().1;
        assert!(!syms.is_empty() && syms.iter().all(|s| *s == FOREIGN), "a keycode that was not ours was changed");
    }
    assert!(desk.empty_keycodes().contains(&free[0]));
    for code in taken {
        desk.bind(*code, 0);
    }
}

#[test]
#[ignore = "needs an X server"]
fn no_spare_keycode_is_reported_as_unavailable() {
    let desk = Desk::open();
    let spare = desk.empty_keycodes();
    for code in &spare {
        desk.bind(*code, FOREIGN_KEY);
    }
    let result = X11Connector.connect(None, Arc::new(|| {}));
    for code in &spare {
        desk.bind(*code, 0);
    }
    assert!(matches!(result, Err(ConnectError::Unavailable(reason)) if reason == "no_spare_keycode"));
}

#[test]
#[ignore = "needs an X server"]
fn caps_lock_is_off_while_typing_and_back_afterwards() {
    let desk = Desk::open();
    let mut injector = injector();
    desk.set_caps(true);
    injector.text("aB中").unwrap();
    let typed = desk.typed(3);
    wait_for(|| desk.caps_locked());
    let locked = desk.caps_locked();
    desk.set_caps(false);
    assert_eq!(typed, "aB中");
    assert!(locked, "Caps Lock was not turned on again");
}

#[test]
#[ignore = "needs an X server"]
fn used_keycodes_are_empty_again_after_a_second() {
    let desk = Desk::open();
    let before = desk.mapping();
    let mut injector = injector();
    injector.text("abc中文字").unwrap();
    assert_ne!(desk.mapping(), before);
    wait_for(|| desk.mapping() == before);
    assert_eq!(desk.mapping(), before);
}

#[test]
#[ignore = "needs an X server"]
fn moves_add_up_with_fractions() {
    let desk = Desk::open();
    let mut injector = injector();
    desk.conn.warp_pointer(x11rb::NONE, desk.root, 0, 0, 0, 0, 100, 300).unwrap().check().unwrap();
    for _ in 0..40 {
        injector.pointer_move(0.25, -0.5).unwrap();
    }
    let at = || (desk.pointer().0, desk.pointer().1);
    wait_for(|| at() == (110, 280));
    let (x, y) = at();
    assert_eq!((x, y), (110, 280));
}

#[test]
#[ignore = "needs an X server"]
fn scroll_is_one_wheel_click_per_40_points() {
    let desk = Desk::open();
    let mut injector = injector();
    let presses = || [4, 5, 6, 7].map(|button| desk.presses_of(button));
    // The finger moves up and the view scrolls down, as with the portal (`scroll_axis`); then the other three ways.
    let mut wanted = [0; 4];
    for (dx, dy, index) in [(0.0, -10.0, 1), (0.0, 10.0, 0), (-10.0, 0.0, 3), (10.0, 0.0, 2)] {
        for _ in 0..8 {
            injector.scroll(dx, dy).unwrap();
        }
        wanted[index] += 2;
        wait_for(|| presses()[index] >= wanted[index]);
        std::thread::sleep(Duration::from_millis(100));
        assert_eq!(presses(), wanted);
    }
}

#[test]
#[ignore = "needs an X server"]
fn a_held_button_is_released_when_the_injector_is_dropped() {
    let desk = Desk::open();
    let mut injector = injector();
    injector.button(Button::Left, true).unwrap();
    injector.button(Button::Right, true).unwrap();
    assert!(desk.pointer().2.contains(KeyButMask::BUTTON1 | KeyButMask::BUTTON3));
    drop(injector);
    wait_for(|| desk.seen().len() >= 4);
    assert!(!desk.pointer().2.intersects(KeyButMask::BUTTON1 | KeyButMask::BUTTON3));
    for number in [1, 3] {
        assert!(desk.seen().contains(&Seen::Button { number, down: false }));
    }
}

/// Runs `work` with `DISPLAY` naming a server that is not there.
fn without_a_server<T>(work: impl FnOnce() -> T) -> T {
    let display = std::env::var_os("DISPLAY");
    std::env::set_var("DISPLAY", ":9999");
    let result = work();
    match display {
        Some(display) => std::env::set_var("DISPLAY", display),
        None => std::env::remove_var("DISPLAY"),
    }
    result
}

#[test]
#[ignore = "needs an X server"]
fn the_log_names_why_x11_is_unavailable() {
    let lines: Arc<Mutex<Vec<String>>> = Arc::default();
    let sink = lines.clone();
    let log = Arc::new(move |line: &str| sink.lock().unwrap().push(line.to_string()));
    without_a_server(|| {
        let injector = LinuxInjector::start_x11(LinuxOptions { log: Some(log), ..LinuxOptions::default() });
        assert_eq!(injector.wait_until_settled(Duration::from_secs(5)), Authorization::Denied);
    });
    let lines = lines.lock().unwrap();
    assert!(lines.iter().any(|line| line.starts_with("ev=portal_failed reason=no_display ")), "{lines:?}");
}

#[test]
#[ignore = "needs an X server"]
fn a_long_text_without_ascii_is_typed_in_one_call() {
    let text: String = (0x4e00..0x4e00 + 200).filter_map(char::from_u32).collect();
    let desk = Desk::open();
    let mut injector = injector();
    injector.text(&text).unwrap();
    assert_eq!(desk.typed(200), text);
}

#[test]
#[ignore = "needs an X server"]
fn keycodes_left_by_a_killed_receiver_are_used_again_when_none_is_free() {
    let desk = Desk::open();
    let spare = desk.empty_keycodes();
    // The layout's media keys also hold one symbol above 0x0100_0000 each, and are not to be touched.
    let layout: Vec<_> = desk.mapping().into_iter().filter(|(code, _)| !spare.contains(code)).collect();
    for (code, n) in spare.iter().zip(0..) {
        desk.bind(*code, UNICODE + 0x3400 + n);
    }
    let mut injector = injector();
    injector.text("abc中").unwrap();
    let typed = desk.typed(4);
    drop(injector);
    let after: Vec<_> = desk.mapping().into_iter().filter(|(code, _)| !spare.contains(code)).collect();
    for code in &spare {
        desk.bind(*code, 0);
    }
    assert_eq!(typed, "abc中");
    assert!(after == layout, "a key of the layout was taken over");
}

#[test]
#[ignore = "needs an X server"]
fn the_last_character_stays_readable_for_200_ms_when_the_injector_is_dropped() {
    let _desk = Desk::open();
    let mut injector = injector();
    let began = Instant::now();
    injector.text("中").unwrap();
    drop(injector);
    assert!(began.elapsed() >= Duration::from_millis(200), "{:?}", began.elapsed());
}

/// The X11 session with a long pause between characters, so that a caller stops waiting while the typing still goes on.
struct Slow<S>(S);

impl PortalConnector for Slow<X11Connector> {
    type Session = Slow<<X11Connector as PortalConnector>::Session>;

    fn connect(&mut self, token: Option<&str>, on_closed: Closed) -> Result<Connected<Self::Session>, ConnectError> {
        let connected = self.0.connect(token, on_closed)?;
        Ok(Connected { session: Slow(connected.session), restore_token: connected.restore_token })
    }
}

impl<S: PortalSession> PortalSession for Slow<S> {
    fn keysym(&mut self, sym: i32, pressed: bool) -> Result<(), InjectError> {
        self.0.keysym(sym, pressed)
    }
    fn pointer_motion(&mut self, dx: f64, dy: f64) -> Result<(), InjectError> {
        self.0.pointer_motion(dx, dy)
    }
    fn pointer_button(&mut self, code: i32, pressed: bool) -> Result<(), InjectError> {
        self.0.pointer_button(code, pressed)
    }
    fn pointer_axis(&mut self, dx: f64, dy: f64, finish: bool) -> Result<(), InjectError> {
        self.0.pointer_axis(dx, dy, finish)
    }
    fn has_clipboard(&self) -> bool {
        self.0.has_clipboard()
    }
    fn clipboard_read(&mut self) -> Result<Option<String>, InjectError> {
        self.0.clipboard_read()
    }
    fn clipboard_set(&mut self, text: &str) -> Result<(), InjectError> {
        self.0.clipboard_set(text)
    }
    fn clipboard_clear(&mut self) -> Result<(), InjectError> {
        self.0.clipboard_clear()
    }
    fn clipboard_taken_over(&self) -> bool {
        self.0.clipboard_taken_over()
    }
    fn sleep(&mut self, duration: Duration) {
        std::thread::sleep(Duration::from_millis(100));
        self.0.sleep(duration);
    }
    fn upkeep_in(&self) -> Option<Duration> {
        self.0.upkeep_in()
    }
    fn upkeep(&mut self) {
        self.0.upkeep();
    }
}

#[test]
#[ignore = "needs an X server"]
fn dropping_the_injector_ends_a_long_text_and_tidies_up() {
    let desk = Desk::open();
    let before = desk.mapping();
    let options = LinuxOptions { call_timeout: Duration::ZERO, ..LinuxOptions::default() };
    // The token path is never used: X11 hands out no token.
    let mut injector = LinuxInjector::with_connector(Slow(X11Connector), Default::default(), options);
    assert_eq!(injector.wait_until_settled(Duration::from_secs(5)), Authorization::Granted);
    desk.set_caps(true);
    // About 12 s of typing against a budget of 3 s.
    let result = injector.text(&"a".repeat(100));
    let began = Instant::now();
    drop(injector);
    let took = began.elapsed();
    let typed = desk.text().len();
    std::thread::sleep(Duration::from_millis(400));
    let (later, locked) = (desk.text().len(), desk.caps_locked());
    desk.set_caps(false);
    assert!(result.is_err());
    assert!(took < Duration::from_secs(1), "{took:?}");
    assert!(typed < 100 && later == typed, "{typed} then {later}");
    assert!(locked, "Caps Lock was not left as it was");
    wait_for(|| desk.mapping() == before);
    assert_eq!(desk.mapping(), before);
}

#[test]
#[ignore = "needs an X server"]
fn no_server_is_reported_as_unavailable() {
    let result = without_a_server(|| X11Connector.connect(None, Arc::new(|| {})));
    assert!(matches!(result, Err(ConnectError::Unavailable(reason)) if reason == "no_display"));
}
