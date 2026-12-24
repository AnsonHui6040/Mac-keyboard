//! Which spare keycode holds which keysym. Pure bookkeeping: the X calls are made by the session.

/// Where a keysym is, or where it has to be put.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Slot {
    /// The keycode was given this keysym earlier.
    Held(u8),
    /// The keycode has to be bound to the keysym now.
    Bind(u8),
}

/// The spare keycodes, used in turn. A keycode is only taken again after all the others were, which gives a client that is
/// behind the most time to read the old binding before it changes.
/// No `Debug`: the keysyms are the typed text.
pub struct KeySlots {
    spare: Vec<u8>,
    held: Vec<Option<u32>>,
    next: usize,
}

impl KeySlots {
    /// `spare` must not be empty.
    pub fn new(spare: Vec<u8>) -> Self {
        let held = vec![None; spare.len()];
        Self { spare, held, next: 0 }
    }

    pub fn slot_for(&mut self, sym: u32) -> Slot {
        if let Some(index) = self.held.iter().position(|held| *held == Some(sym)) {
            return Slot::Held(self.spare[index]);
        }
        let index = self.next;
        self.next = (index + 1) % self.spare.len();
        self.held[index] = Some(sym);
        Slot::Bind(self.spare[index])
    }

    /// The keycodes that hold a keysym, which they no longer do afterwards as far as this is concerned.
    pub fn drain(&mut self) -> Vec<u8> {
        self.spare.iter().zip(&mut self.held).filter_map(|(code, held)| held.take().map(|_| *code)).collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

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
        for sym in [1, 2, 3] {
            s.slot_for(sym); // 3 took keycode 8 from 1
        }
        assert_eq!(s.slot_for(2), Slot::Held(93));
        assert_eq!(s.slot_for(1), Slot::Bind(93));
    }

    #[test]
    fn drain_names_every_used_keycode_once_and_forgets_it() {
        let mut s = KeySlots::new(vec![8, 93, 97]);
        s.slot_for(1);
        s.slot_for(2);
        assert_eq!(s.drain(), vec![8, 93]);
        assert_eq!(s.slot_for(1), Slot::Bind(97));
    }
}
