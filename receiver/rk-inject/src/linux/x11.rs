//! Input on an X11 desktop through XTEST. It stands behind the same traits as the portal, so the worker's coalescing,
//! timeouts, recovery and content-free reports apply to it unchanged.
//!
//! Every character, ASCII included, is typed as its Unicode keysym on a keycode the layout leaves empty: a letter typed on
//! the layout's own key would be read as pinyin by an input method that happens to be on.
//!
//! The keymap is read before every press and never assumed. It changes under the session (the user picks another layout,
//! plugs a keyboard in), and a client of the XKB extension, which Caps Lock needs, cannot count on the core `MappingNotify`
//! to hear of it.
//!
//! Errors are fixed words: the text of an X error names the keycode or keysym it was about.

use std::collections::HashMap;
use std::ops::RangeInclusive;
use std::thread::sleep;
use std::time::{Duration, Instant};

use x11rb::connection::Connection;
use x11rb::protocol::xkb::{ConnectionExt as _, Group, ID};
use x11rb::protocol::xproto::{
    ConnectionExt as _, ModMask, BUTTON_PRESS_EVENT, BUTTON_RELEASE_EVENT, KEY_PRESS_EVENT, KEY_RELEASE_EVENT, MOTION_NOTIFY_EVENT,
};
use x11rb::protocol::xtest::ConnectionExt as _;
use x11rb::rust_connection::RustConnection;

use super::{Closed, ConnectError, Connected, PortalConnector, PortalSession};
use crate::keysym::{is_latin1_typable, BTN_LEFT, BTN_RIGHT, UNICODE_KEYSYM_BASE, XK_BACKSPACE, XK_RETURN, XK_TAB};
use crate::win_units::{MoveAccumulator, WheelAccumulator};
use crate::InjectError;
use keys::{KeySlots, Slot};

mod keys;

/// After a keycode was bound, before it is pressed: the focused program has to read the new keymap. With 3 ms the design's
/// trial lost characters.
const BIND_SETTLE: Duration = Duration::from_millis(10);
/// After a key was released. The worker adds its 3 ms between characters, which makes 10.
const RELEASE_SETTLE: Duration = Duration::from_millis(7);
/// This long after the last character the keycodes are emptied and Caps Lock comes back.
const IDLE: Duration = Duration::from_secs(1);
/// A session that ends sooner than this after its last character waits before it empties the keycodes: a slow program may
/// not have read that character's binding yet.
const LAST_KEY_GRACE: Duration = Duration::from_millis(200);
const UNITS_PER_NOTCH: i32 = 120;
/// No single scroll call turns the wheel further than this, whatever distance it asks for.
const MAX_NOTCHES: i32 = 50;
/// The keysyms that stand for a Unicode scalar, which are the ones this session binds.
const UNICODE_KEYSYMS: RangeInclusive<u32> = UNICODE_KEYSYM_BASE as u32..=UNICODE_KEYSYM_BASE as u32 + char::MAX as u32;
const NO_DISPLAY: &str = "no_display";
const NO_XTEST: &str = "no_xtest";
const NO_SPARE_KEYCODE: &str = "no_spare_keycode";

pub struct X11Connector;

impl PortalConnector for X11Connector {
    type Session = X11Session;

    /// X11 asks nobody: the token is ignored, none is handed out, and the session cannot be closed from the outside.
    fn connect(&mut self, _: Option<&str>, _: Closed) -> Result<Connected<X11Session>, ConnectError> {
        let unavailable = |why: &str| ConnectError::Unavailable(why.to_string());
        let (conn, _) = x11rb::connect(None).map_err(|_| unavailable(NO_DISPLAY))?;
        conn.xtest_get_version(2, 2).ok().and_then(|c| c.reply().ok()).ok_or_else(|| unavailable(NO_XTEST))?;
        // Without XKB only the Caps Lock handling is lost.
        let xkb = conn.xkb_use_extension(1, 0).ok().and_then(|c| c.reply().ok()).is_some_and(|r| r.supported);
        let mut session = X11Session {
            conn,
            xkb,
            slots: KeySlots::new(Vec::new()),
            ours: HashMap::new(),
            keys_down: Vec::new(),
            buttons_down: Vec::new(),
            moves: MoveAccumulator::new(),
            wheel_x: Notches::default(),
            wheel_y: Notches::default(),
            typed_at: None,
            caps_turned_off: false,
        };
        session.rescan().map_err(|_| unavailable(NO_SPARE_KEYCODE))?;
        Ok(Connected { session, restore_token: None })
    }

    fn log_word(&self, message: &str) -> Option<&'static str> {
        [NO_DISPLAY, NO_XTEST, NO_SPARE_KEYCODE].into_iter().find(|word| *word == message)
    }
}

/// Scroll distance to wheel clicks for one axis.
#[derive(Default)]
struct Notches {
    wheel: WheelAccumulator,
    units: i32,
}

impl Notches {
    fn push(&mut self, points: f64) -> i32 {
        let units = self.wheel.push(points);
        if units != 0 && units.signum() != self.units.signum() {
            self.units = 0;
        }
        self.units = self.units.saturating_add(units);
        let notches = self.units / UNITS_PER_NOTCH;
        self.units %= UNITS_PER_NOTCH;
        notches.clamp(-MAX_NOTCHES, MAX_NOTCHES)
    }
}

pub struct X11Session {
    conn: RustConnection,
    xkb: bool,
    /// Always over at least one keycode once `connect` has returned.
    slots: KeySlots,
    /// The keycodes this session bound and has not emptied, with the keysym it put there. A keycode is only its own while it
    /// still holds that keysym.
    ours: HashMap<u8, u32>,
    keys_down: Vec<(i32, u8)>,
    buttons_down: Vec<u8>,
    moves: MoveAccumulator,
    wheel_x: Notches,
    wheel_y: Notches,
    /// The last key event of a burst of typing; `None` once the upkeep has run.
    typed_at: Option<Instant>,
    caps_turned_off: bool,
}

fn failed() -> InjectError {
    InjectError::Failed("x11".to_string())
}

/// Whether a keycode with these symbols types `sym` and nothing else.
fn holds(syms: &[u32], sym: u32) -> bool {
    syms.contains(&sym) && syms.iter().all(|s| *s == sym || *s == 0)
}

impl X11Session {
    fn keycodes(&self) -> (u8, u8) {
        (self.conn.setup().min_keycode, self.conn.setup().max_keycode)
    }

    /// The symbols of `count` keycodes from `first`, and how many each keycode has.
    fn mapping(&self, first: u8, count: u8) -> Result<(Vec<u32>, usize), InjectError> {
        let reply = self.conn.get_keyboard_mapping(first, count).map_err(|_| failed())?.reply().map_err(|_| failed())?;
        Ok((reply.keysyms, usize::from(reply.keysyms_per_keycode).max(1)))
    }

    fn syms_of(&self, code: u8) -> Result<Vec<u32>, InjectError> {
        Ok(self.mapping(code, 1)?.0)
    }

    fn rebind(&self, code: u8, sym: u32) -> Result<(), InjectError> {
        self.conn.change_keyboard_mapping(1, code, 2, &[sym, sym]).map_err(|_| failed())?.check().map_err(|_| failed())
    }

    /// The keycodes the server treats as Shift, Control, Alt, Super and so on, whether or not they have a symbol.
    fn modifiers(&self) -> Result<Vec<u8>, InjectError> {
        let reply = self.conn.get_modifier_mapping().map_err(|_| failed())?.reply().map_err(|_| failed())?;
        Ok(reply.keycodes)
    }

    /// Looks for the spare keycodes again. A spare keycode is one that is not in the modifier map and has no symbol at any
    /// level, or still holds what this session put there. Having no symbol is not enough: some layouts leave Alt and Super
    /// keycodes empty but in the modifier map, and a character typed on one reaches the program as a shortcut.
    ///
    /// Only when there is none at all, those that hold one Unicode symbol and nothing else are taken over too: they are what
    /// a receiver that was killed left behind, and it would otherwise never connect again. Not while another keycode is to be
    /// had, because such a binding may be another program's, in use at this moment. Only the Unicode range counts: the
    /// layout's media keys (`XF86…`, 0x1008FFxx) lie above it and are alone on their keycodes too.
    fn rescan(&mut self) -> Result<(), InjectError> {
        let (min, max) = self.keycodes();
        let (syms, per) = self.mapping(min, max - min + 1)?;
        let modifiers = self.modifiers()?;
        let mut spare = Vec::new();
        for (code, syms) in (min..=max).zip(syms.chunks(per)) {
            if self.ours.get(&code).is_some_and(|sym| holds(syms, *sym)) {
                spare.push(code);
                continue;
            }
            self.ours.remove(&code);
            if syms.iter().all(|s| *s == 0) {
                spare.push(code);
            }
        }
        spare.retain(|code| !modifiers.contains(code));
        if spare.is_empty() {
            for (code, syms) in (min..=max).zip(syms.chunks(per)).filter(|(code, _)| !modifiers.contains(code)) {
                let first = syms.iter().copied().find(|s| *s != 0);
                if let Some(sym) = first.filter(|sym| UNICODE_KEYSYMS.contains(sym) && holds(syms, *sym)) {
                    self.ours.insert(code, sym);
                    spare.push(code);
                }
            }
        }
        if spare.is_empty() {
            return Err(InjectError::Failed(NO_SPARE_KEYCODE.to_string()));
        }
        self.slots = KeySlots::new(spare);
        Ok(())
    }

    /// The keycode that types `sym`, bound now if need be. A keycode someone else has filled since the last look is never
    /// written over; the spares are looked for again instead.
    fn spare_for(&mut self, sym: u32) -> Result<u8, InjectError> {
        for _ in 0..2 {
            match self.slots.slot_for(sym) {
                Slot::Held(code) if holds(&self.syms_of(code)?, sym) => return Ok(code),
                Slot::Bind(code) => {
                    let syms = self.syms_of(code)?;
                    let free = syms.iter().all(|s| *s == 0) || self.ours.get(&code).is_some_and(|old| holds(&syms, *old));
                    // The modifier map is looked at only before binding. A new keymap takes the symbol away as well, so a held
                    // keycode is then not used. Accepted: a program that adds a held keycode to the modifier map and leaves
                    // its symbol (`xmodmap -e 'add mod4 = …'`) is noticed only once the keycode has been given back.
                    if free && !self.modifiers()?.contains(&code) {
                        self.rebind(code, sym)?;
                        self.ours.insert(code, sym);
                        sleep(BIND_SETTLE);
                        return Ok(code);
                    }
                }
                Slot::Held(_) => {}
            }
            self.rescan()?;
        }
        Err(failed())
    }

    /// The keycode on which the layout has `sym` without a modifier.
    fn layout_key(&self, sym: u32) -> Result<Option<u8>, InjectError> {
        let (min, max) = self.keycodes();
        let (syms, per) = self.mapping(min, max - min + 1)?;
        Ok((min..=max).zip(syms.chunks(per)).find(|(_, syms)| syms[0] == sym).map(|(code, _)| code))
    }

    fn keycode_for(&mut self, sym: i32) -> Result<u8, InjectError> {
        if matches!(sym, XK_RETURN | XK_BACKSPACE | XK_TAB) {
            if let Some(code) = self.layout_key(sym as u32)? {
                return Ok(code);
            }
        }
        let latin1 = u32::try_from(sym).ok().and_then(char::from_u32).is_some_and(is_latin1_typable);
        self.spare_for(if latin1 { (UNICODE_KEYSYM_BASE + sym) as u32 } else { sym as u32 })
    }

    fn fake(&self, kind: u8, detail: u8, x: i16, y: i16) -> Result<(), InjectError> {
        self.conn
            .xtest_fake_input(kind, detail, x11rb::CURRENT_TIME, x11rb::NONE, x, y, 0)
            .map_err(|_| failed())?
            .check()
            .map_err(|_| failed())
    }

    fn set_caps_lock(&self, on: bool) -> Result<(), InjectError> {
        let locks = if on { ModMask::LOCK } else { ModMask::from(0u8) };
        self.conn
            .xkb_latch_lock_state(u16::from(ID::USE_CORE_KBD), ModMask::LOCK, locks, false, Group::M1, ModMask::from(0u8), false, 0)
            .map_err(|_| failed())?
            .check()
            .map_err(|_| failed())
    }

    /// Caps Lock would change the case of what is typed, so it is off for the length of a burst. Looked at once per burst:
    /// if the user turns it on in the middle, that is what they want. A user who presses it twice during one burst finds it
    /// on afterwards, as it was before the burst; that is accepted.
    fn turn_caps_lock_off(&mut self) -> Result<(), InjectError> {
        if !self.xkb {
            return Ok(());
        }
        let state = self.conn.xkb_get_state(u16::from(ID::USE_CORE_KBD)).map_err(|_| failed())?.reply().map_err(|_| failed())?;
        if u16::from(state.locked_mods) & u16::from(ModMask::LOCK) != 0 {
            self.set_caps_lock(false)?;
            self.caps_turned_off = true;
        }
        Ok(())
    }
}

impl PortalSession for X11Session {
    fn keysym(&mut self, sym: i32, pressed: bool) -> Result<(), InjectError> {
        // Events nobody asked for (keymap changes) would pile up in the connection.
        while let Ok(Some(_)) = self.conn.poll_for_event() {}
        if pressed {
            if self.typed_at.is_none() {
                self.turn_caps_lock_off()?;
            }
            self.typed_at = Some(Instant::now());
            let code = self.keycode_for(sym)?;
            self.fake(KEY_PRESS_EVENT, code, 0, 0)?;
            self.keys_down.push((sym, code));
        } else if let Some(index) = self.keys_down.iter().position(|(down, _)| *down == sym) {
            self.fake(KEY_RELEASE_EVENT, self.keys_down[index].1, 0, 0)?;
            self.keys_down.remove(index);
            self.typed_at = Some(Instant::now());
            sleep(RELEASE_SETTLE);
        }
        Ok(())
    }

    fn pointer_motion(&mut self, dx: f64, dy: f64) -> Result<(), InjectError> {
        let (x, y) = self.moves.push(dx, dy);
        if (x, y) == (0, 0) {
            return Ok(());
        }
        let short = |v: i32| v.clamp(i32::from(i16::MIN), i32::from(i16::MAX)) as i16;
        // Detail 1 makes the motion relative.
        self.fake(MOTION_NOTIFY_EVENT, 1, short(x), short(y))
    }

    fn pointer_button(&mut self, code: i32, pressed: bool) -> Result<(), InjectError> {
        let button = match code {
            BTN_LEFT => 1,
            BTN_RIGHT => 3,
            _ => return Err(InjectError::Unsupported),
        };
        self.fake(if pressed { BUTTON_PRESS_EVENT } else { BUTTON_RELEASE_EVENT }, button, 0, 0)?;
        self.buttons_down.retain(|down| *down != button);
        if pressed {
            self.buttons_down.push(button);
        }
        Ok(())
    }

    /// X11 has no smooth scrolling through XTEST: whole wheel clicks, buttons 4 (up), 5 (down), 6 (left) and 7 (right).
    fn pointer_axis(&mut self, dx: f64, dy: f64, _finish: bool) -> Result<(), InjectError> {
        let turns = [(self.wheel_y.push(dy), 4, 5), (self.wheel_x.push(dx), 6, 7)];
        for (notches, back, forward) in turns {
            let button = if notches < 0 { back } else { forward };
            for _ in 0..notches.unsigned_abs() {
                self.fake(BUTTON_PRESS_EVENT, button, 0, 0)?;
                self.fake(BUTTON_RELEASE_EVENT, button, 0, 0)?;
            }
        }
        Ok(())
    }

    fn has_clipboard(&self) -> bool {
        false
    }

    fn clipboard_read(&mut self) -> Result<Option<String>, InjectError> {
        Err(InjectError::Unsupported)
    }

    fn clipboard_set(&mut self, _: &str) -> Result<(), InjectError> {
        Err(InjectError::Unsupported)
    }

    fn clipboard_clear(&mut self) -> Result<(), InjectError> {
        Err(InjectError::Unsupported)
    }

    fn clipboard_taken_over(&self) -> bool {
        false
    }

    fn sleep(&mut self, duration: Duration) {
        sleep(duration);
    }

    fn upkeep_in(&self) -> Option<Duration> {
        self.typed_at.map(|at| (at + IDLE).saturating_duration_since(Instant::now()))
    }

    /// The end of a burst of typing: Caps Lock comes back and the keycodes this session still holds are emptied.
    fn upkeep(&mut self) {
        self.typed_at = None;
        if std::mem::take(&mut self.caps_turned_off) {
            let _ = self.set_caps_lock(true);
        }
        self.slots.drain();
        for (code, sym) in std::mem::take(&mut self.ours) {
            if self.syms_of(code).is_ok_and(|syms| holds(&syms, sym)) {
                let _ = self.rebind(code, 0);
            }
        }
    }
}

impl Drop for X11Session {
    fn drop(&mut self) {
        for (_, code) in std::mem::take(&mut self.keys_down) {
            let _ = self.fake(KEY_RELEASE_EVENT, code, 0, 0);
        }
        for button in std::mem::take(&mut self.buttons_down) {
            let _ = self.fake(BUTTON_RELEASE_EVENT, button, 0, 0);
        }
        if let Some(at) = self.typed_at {
            sleep((at + LAST_KEY_GRACE).saturating_duration_since(Instant::now()));
        }
        self.upkeep();
        let _ = self.conn.flush();
    }
}
