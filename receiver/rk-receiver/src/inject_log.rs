//! An [`Injector`] wrapper that writes one diagnostic line per injection: what kind, which path, how many units, how long,
//! and whether it worked. The text itself never reaches the log.

use crate::clock::Clock;
use crate::log::Logger;
use rk_ble::Value;
use rk_inject::{Button, InjectError, InputProblem, Injector};
use std::sync::Arc;

pub struct LoggingInjector {
    inner: Box<dyn Injector>,
    log: Logger,
    clock: Arc<dyn Clock>,
}

pub(crate) fn result_word(result: &Result<(), InjectError>) -> &'static str {
    match result {
        Ok(()) => "ok",
        Err(InjectError::NotReady) => "err:not_ready",
        Err(InjectError::Failed(_)) => "err:failed",
        Err(InjectError::Unsupported) => "err:unsupported",
    }
}

impl LoggingInjector {
    pub fn new(inner: Box<dyn Injector>, log: Logger, clock: Arc<dyn Clock>) -> Self {
        Self { inner, log, clock }
    }

    /// One character of a text that the application paces. Only for debugging: a line per character would bury the log, and
    /// its length would say something about the character. `text_done` writes the line of the whole text.
    pub fn text_piece(&mut self, piece: &str) -> Result<(), InjectError> {
        let started = self.clock.mono_ms();
        let result = self.inner.text(piece);
        self.log.debug(
            "inject_piece",
            None,
            &[
                ("op", Value::S("text")),
                ("path", Value::S(self.inner.path())),
                ("ms", Value::U(self.clock.mono_ms().saturating_sub(started))),
                ("result", Value::S(result_word(&result))),
            ],
        );
        result
    }

    /// The one line of a paced text that is over (typed, failed or dropped): the scalars typed and the time since the first.
    pub fn text_done(&mut self, units: usize, started_ms: u64, result: &'static str) {
        self.log.info(
            "inject",
            None,
            &[
                ("op", Value::S("text")),
                ("path", Value::S(self.inner.path())),
                ("units", Value::U(units as u64)),
                ("ms", Value::U(self.clock.mono_ms().saturating_sub(started_ms))),
                ("result", Value::S(result)),
            ],
        );
    }

    fn timed(
        &mut self,
        op: &'static str,
        pointer: bool,
        units: usize,
        call: impl FnOnce(&mut dyn Injector) -> Result<(), InjectError>,
    ) -> Result<(), InjectError> {
        let started = self.clock.mono_ms();
        let result = call(self.inner.as_mut());
        let fields = [
            ("op", Value::S(op)),
            ("path", Value::S(if pointer { "pointer" } else { self.inner.path() })),
            ("units", Value::U(units as u64)),
            ("ms", Value::U(self.clock.mono_ms().saturating_sub(started))),
            ("result", Value::S(result_word(&result))),
        ];
        // A pointer moves dozens of times a second: those lines are for debugging only.
        if pointer {
            self.log.debug("inject", None, &fields);
        } else {
            self.log.info("inject", None, &fields);
        }
        result
    }
}

impl Injector for LoggingInjector {
    fn text(&mut self, s: &str) -> Result<(), InjectError> {
        let units = s.chars().count();
        self.timed("text", false, units, |i| i.text(s))
    }
    fn backspace(&mut self) -> Result<(), InjectError> {
        self.timed("backspace", false, 1, |i| i.backspace())
    }
    fn enter(&mut self) -> Result<(), InjectError> {
        self.timed("enter", false, 1, |i| i.enter())
    }
    fn pointer_move(&mut self, dx: f64, dy: f64) -> Result<(), InjectError> {
        self.timed("pointer", true, 1, |i| i.pointer_move(dx, dy))
    }
    fn button(&mut self, b: Button, down: bool) -> Result<(), InjectError> {
        self.timed("pointer", true, 1, |i| i.button(b, down))
    }
    fn click(&mut self, b: Button, count: u8) -> Result<(), InjectError> {
        self.timed("pointer", true, usize::from(count), |i| i.click(b, count))
    }
    fn scroll(&mut self, dx: f64, dy: f64) -> Result<(), InjectError> {
        self.timed("pointer", true, 1, |i| i.scroll(dx, dy))
    }
    fn ready(&self) -> bool {
        self.inner.ready()
    }
    fn trusted(&self) -> bool {
        self.inner.trusted()
    }
    fn problem(&self) -> Option<InputProblem> {
        self.inner.problem()
    }
    fn one_character_at_a_time(&self) -> bool {
        self.inner.one_character_at_a_time()
    }
    fn path(&self) -> &'static str {
        self.inner.path()
    }
    fn reauthorize(&mut self) {
        self.log.info("reauthorize", None, &[]);
        self.inner.reauthorize();
    }
    fn set_paste_non_ascii(&mut self, on: bool) {
        self.inner.set_paste_non_ascii(on);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::clock::FakeClock;
    use crate::log::{Level, MemorySink};
    use rk_inject::{Call, RecordingInjector};

    fn wrapped(level: Level) -> (LoggingInjector, RecordingInjector, MemorySink) {
        let sink = MemorySink::new();
        let clock = Arc::new(FakeClock::new(1_794_651_630_123));
        let log = Logger::new(Box::new(sink.clone()), clock.clone(), level);
        let recording = RecordingInjector::new();
        (LoggingInjector::new(Box::new(recording.clone()), log, clock), recording, sink)
    }

    #[test]
    fn text_batch_is_logged_with_op_path_units_and_result_but_not_the_text() {
        let (mut inj, rec, sink) = wrapped(Level::Info);
        inj.text("機密🙂").unwrap();
        assert_eq!(rec.calls(), vec![Call::Text("機密🙂".into())]);
        let line = &sink.lines()[0];
        assert!(line.contains("ev=inject op=text path=unicode units=3 ms=0 result=ok"), "{line}");
        assert!(!line.contains("機密"));
    }

    #[test]
    fn failure_is_logged_by_kind_and_still_returned() {
        let (mut inj, rec, sink) = wrapped(Level::Info);
        rec.set_failing(true);
        assert!(inj.backspace().is_err());
        assert!(sink.lines()[0].contains("op=backspace path=unicode units=1 ms=0 result=err:failed"));
    }

    #[test]
    fn what_the_receiver_asks_about_the_backend_comes_through() {
        struct X11WithoutServer;
        impl Injector for X11WithoutServer {
            fn text(&mut self, _: &str) -> Result<(), InjectError> {
                Err(InjectError::NotReady)
            }
            fn backspace(&mut self) -> Result<(), InjectError> {
                Err(InjectError::NotReady)
            }
            fn enter(&mut self) -> Result<(), InjectError> {
                Err(InjectError::NotReady)
            }
            fn pointer_move(&mut self, _: f64, _: f64) -> Result<(), InjectError> {
                Err(InjectError::NotReady)
            }
            fn button(&mut self, _: Button, _: bool) -> Result<(), InjectError> {
                Err(InjectError::NotReady)
            }
            fn click(&mut self, _: Button, _: u8) -> Result<(), InjectError> {
                Err(InjectError::NotReady)
            }
            fn scroll(&mut self, _: f64, _: f64) -> Result<(), InjectError> {
                Err(InjectError::NotReady)
            }
            fn ready(&self) -> bool {
                false
            }
            fn trusted(&self) -> bool {
                false
            }
            fn problem(&self) -> Option<InputProblem> {
                Some(InputProblem::NoBackend)
            }
            fn one_character_at_a_time(&self) -> bool {
                true
            }
        }
        let clock = Arc::new(FakeClock::new(0));
        let log = Logger::new(Box::new(MemorySink::new()), clock.clone(), Level::Info);
        let inj = LoggingInjector::new(Box::new(X11WithoutServer), log, clock);
        assert_eq!(inj.problem(), Some(InputProblem::NoBackend));
        assert!(inj.one_character_at_a_time());
    }

    #[test]
    fn pointer_lines_appear_only_at_debug_level() {
        let (mut quiet, _, quiet_sink) = wrapped(Level::Info);
        quiet.pointer_move(1.0, 2.0).unwrap();
        assert!(quiet_sink.lines().is_empty());
        let (mut loud, _, loud_sink) = wrapped(Level::Debug);
        loud.pointer_move(1.0, 2.0).unwrap();
        let line = &loud_sink.lines()[0];
        assert!(line.contains("lvl=debug ev=inject op=pointer path=pointer units=1"), "{line}");
        assert!(!line.contains("1.0") && !line.contains("2.0"), "no displacement in the log");
    }
}
