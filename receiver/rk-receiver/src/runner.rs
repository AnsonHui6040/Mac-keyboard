//! Joins the application to the outside world: the link channels, the tray, the clock and the UDP socket of the Wi-Fi assist.

use crate::app::{App, Effect};
use crate::clock::Clock;
use crate::ui::{UiCommand, UiEvent};
use crate::wifi::WifiCommand;
use rk_ble::{LinkCommand, LinkEvent};
use std::io;
use std::net::{SocketAddr, SocketAddrV4};
use std::sync::Arc;
use std::time::Duration;
use tokio::net::UdpSocket;
use tokio::sync::mpsc;

/// Where tray updates go; the shell implements it for its window system.
pub trait UiSink: Send + 'static {
    fn send(&self, event: UiEvent);
}

/// Room for one datagram. A pointer packet is 41 bytes (§8.1); a longer datagram is not one and the application drops it on
/// its length. The buffer is far larger than any packet of ours so that a datagram of any ordinary size arrives whole:
/// where the buffer is too small Windows fails the receive instead of cutting the datagram, and an error per datagram is a
/// lever for anyone on the network.
const WIFI_BUFFER_LEN: usize = 2048;
/// Receive errors in a row, with no datagram between them, after which the loop pauses before it listens again.
const WIFI_ERRORS_BEFORE_PAUSE: u32 = 8;
/// The pause that keeps an error which repeats by itself from spinning the loop.
const WIFI_ERROR_PAUSE: Duration = Duration::from_millis(5);
/// `WSAEMSGSIZE`: a datagram did not fit the buffer (Windows). It consumed that datagram; the next receive is clean.
const WSAEMSGSIZE: i32 = 10_040;

/// Which receive errors may make the loop pause. A reset (Windows reports an ICMP port-unreachable that way) and a message
/// too big each belong to one datagram or one packet from outside and end with it, so they never pause and never count;
/// pausing on them would let anyone who sends them keep the loop from listening. Any other error is one that can repeat on
/// its own: after eight in a row without a datagram between them the loop pauses before each further wait.
#[derive(Debug, Default)]
struct RecvGuard {
    errors_in_a_row: u32,
}

impl RecvGuard {
    fn new() -> Self {
        Self::default()
    }

    /// How long to wait before listening again after `error`; `None` to listen at once.
    fn after_error(&mut self, error: &io::Error) -> Option<Duration> {
        if error.kind() == io::ErrorKind::ConnectionReset || error.kind() == io::ErrorKind::Interrupted || error.raw_os_error() == Some(WSAEMSGSIZE) {
            return None;
        }
        self.errors_in_a_row = self.errors_in_a_row.saturating_add(1);
        (self.errors_in_a_row >= WIFI_ERRORS_BEFORE_PAUSE).then_some(WIFI_ERROR_PAUSE)
    }

    /// A datagram arrived: whatever went wrong before it is over.
    fn after_datagram(&mut self) {
        self.errors_in_a_row = 0;
    }
}

/// What one wait on the Wi-Fi socket gave.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum WifiRecv {
    Datagram(usize, SocketAddr),
    Error(io::ErrorKind),
}

/// Runs the application until the tray says `Quit` or a channel closes. Returns once the farewell (`bye`, `Disconnect`) has
/// been handed to the link.
///
/// One UDP socket, bound to every interface on a port the system picks, serves the Wi-Fi assist (§8.6). If it cannot be
/// made the receiver runs without Wi-Fi and says so once in the log; nothing else is affected.
pub async fn run(
    app: App,
    link_events: mpsc::Receiver<LinkEvent>,
    link_commands: mpsc::Sender<LinkCommand>,
    ui_commands: mpsc::UnboundedReceiver<UiCommand>,
    ui: impl UiSink,
    clock: Arc<dyn Clock>,
) {
    let wifi = UdpSocket::bind("0.0.0.0:0").await;
    run_with_wifi(app, link_events, link_commands, ui_commands, ui, clock, wifi).await;
}

/// `run` with the Wi-Fi socket (or the reason there is none) supplied by the caller.
pub async fn run_with_wifi(
    mut app: App,
    mut link_events: mpsc::Receiver<LinkEvent>,
    link_commands: mpsc::Sender<LinkCommand>,
    mut ui_commands: mpsc::UnboundedReceiver<UiCommand>,
    ui: impl UiSink,
    clock: Arc<dyn Clock>,
    wifi: io::Result<UdpSocket>,
) {
    let mut effects = app.start();
    let wifi = match wifi {
        Ok(socket) => Some(socket),
        Err(error) => {
            app.on_wifi_unavailable(error.kind());
            None
        }
    };
    let mut buf = [0u8; WIFI_BUFFER_LEN];
    let mut guard = RecvGuard::new();
    let mut typing = TypingTimer::default();
    loop {
        if !dispatch(effects, &link_commands, &ui, wifi.as_ref(), &mut app).await {
            return;
        }
        let wait = app.next_wake_ms().map(|at| Duration::from_millis(at.saturating_sub(clock.mono_ms())));
        let (next, quit) = tokio::select! {
            event = link_events.recv() => match event {
                Some(event) => (app.on_link(event), false),
                None => return,
            },
            command = ui_commands.recv() => match command {
                Some(command) => {
                    let quit = command == UiCommand::Quit;
                    (app.on_ui(command), quit)
                }
                None => return,
            },
            received = next_datagram(wifi.as_ref(), &mut buf, &mut guard) => match received {
                WifiRecv::Datagram(len, from) => (app.on_wifi_datagram(from, &buf[..len]), false),
                WifiRecv::Error(kind) => {
                    app.on_wifi_io("recv", kind);
                    (Vec::new(), false)
                }
            },
            () = sleep_or_forever(wait) => (app.on_tick(), false),
            () = typing.due(app.next_piece_wake_ms(), clock.mono_ms()) => (app.on_tick(), false),
        };
        let delivered = dispatch(next, &link_commands, &ui, wifi.as_ref(), &mut app).await;
        if quit || !delivered {
            return;
        }
        effects = Vec::new();
    }
}

async fn sleep_or_forever(wait: Option<Duration>) {
    match wait {
        Some(duration) => tokio::time::sleep(duration).await,
        None => std::future::pending().await,
    }
}

/// The longest wait the typing timer blocks a thread for. A longer one is left to the ordinary sleep: a thread that sleeps
/// on would hold up shutdown.
const TYPING_TIMER_MAX_MS: u64 = 100;

/// Wakes the loop for the next typed character. On Windows the runtime's timer has a resolution of about 15.6 ms, which
/// turns a 20 ms gap into 31 ms; `std::thread::sleep` is precise there, so the wait is done on a blocking thread.
#[derive(Default)]
struct TypingTimer {
    /// The deadline (monotonic ms) being slept towards, and the thread doing it.
    armed: Option<(u64, tokio::task::JoinHandle<()>)>,
}

impl TypingTimer {
    /// Ready at `at`; never without a deadline or with one that is far off. Cancel safe: `select!` drops and recreates this
    /// future at every event, and the sleep already under way for the same deadline is used again, so a flood of events
    /// does not start a flood of threads.
    async fn due(&mut self, at: Option<u64>, now: u64) {
        let Some(at) = at else { return std::future::pending().await };
        let remaining = at.saturating_sub(now);
        if remaining > TYPING_TIMER_MAX_MS {
            return std::future::pending().await;
        }
        if !matches!(&self.armed, Some((deadline, _)) if *deadline == at) {
            let sleep = tokio::task::spawn_blocking(move || std::thread::sleep(Duration::from_millis(remaining)));
            self.armed = Some((at, sleep));
        }
        if let Some((_, sleep)) = &mut self.armed {
            // It only sleeps: there is no error to look at.
            let _ = sleep.await;
        }
        self.armed = None;
    }
}

/// The next datagram on the Wi-Fi socket; never ready without one.
async fn next_datagram(socket: Option<&UdpSocket>, buf: &mut [u8], guard: &mut RecvGuard) -> WifiRecv {
    match socket {
        Some(socket) => recv_datagram(socket, buf, guard).await,
        None => std::future::pending().await,
    }
}

/// One datagram and where it came from, or the kind of error that stopped the wait. A datagram, or an error that belongs to
/// one packet (see `RecvGuard`), is handed on at once; only an error that keeps coming makes the loop wait a moment.
async fn recv_datagram(socket: &UdpSocket, buf: &mut [u8], guard: &mut RecvGuard) -> WifiRecv {
    match socket.recv_from(buf).await {
        Ok((len, from)) => {
            guard.after_datagram();
            WifiRecv::Datagram(len, from)
        }
        Err(error) => {
            if let Some(pause) = guard.after_error(&error) {
                tokio::time::sleep(pause).await;
            }
            WifiRecv::Error(error.kind())
        }
    }
}

/// Sends `bytes` to each target. A target that cannot be reached gives an error kind and the others still get theirs.
async fn send_wifi(socket: &UdpSocket, targets: &[SocketAddrV4], bytes: &[u8]) -> Vec<io::ErrorKind> {
    let mut errors = Vec::new();
    for target in targets {
        if let Err(error) = socket.send_to(bytes, target).await {
            errors.push(error.kind());
        }
    }
    errors
}

/// Hands effects on. `false` when the link has gone away.
async fn dispatch(effects: Vec<Effect>, link: &mpsc::Sender<LinkCommand>, ui: &impl UiSink, wifi: Option<&UdpSocket>, app: &mut App) -> bool {
    for effect in effects {
        match effect {
            Effect::Link(command) => {
                if link.send(command).await.is_err() {
                    return false;
                }
            }
            Effect::Ui(event) => ui.send(event),
            Effect::Wifi(WifiCommand::Send { to, bytes }) => {
                if let Some(socket) = wifi {
                    for kind in send_wifi(socket, &to, &bytes).await {
                        app.on_wifi_io("send", kind);
                    }
                }
            }
        }
    }
    true
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::app::AppDeps;
    use crate::clock::SystemClock;
    use crate::config::Config;
    use crate::log::{Level, Logger, MemorySink};
    use crate::random::SequenceRandom;
    use crate::store::{MemoryConfigStore, MemoryPhoneStore};
    use rk_ble::{DeviceKey, Route};
    use rk_core::identity::HostPlatform;
    use rk_inject::RecordingInjector;
    use std::net::{SocketAddr, SocketAddrV4};
    use std::sync::Mutex;

    #[derive(Clone, Default)]
    struct CollectUi(Arc<Mutex<Vec<UiEvent>>>);

    impl UiSink for CollectUi {
        fn send(&self, event: UiEvent) {
            self.0.lock().unwrap().push(event);
        }
    }

    fn app() -> App {
        let clock: Arc<dyn Clock> = Arc::new(SystemClock::new());
        App::new(AppDeps {
            config: Config::new([9; 16], HostPlatform::Windows),
            platform: HostPlatform::Windows,
            store: Box::new(MemoryPhoneStore::new()),
            config_store: Box::new(MemoryConfigStore::new()),
            injector: Box::new(RecordingInjector::new()),
            clock: clock.clone(),
            random: Box::new(SequenceRandom::default()),
            logger: Logger::new(Box::new(MemorySink::new()), clock, Level::Info),
            pair_at_start: false,
        })
    }

    #[tokio::test]
    async fn link_events_become_link_commands_and_quit_ends_the_loop() {
        let (event_tx, event_rx) = mpsc::channel(8);
        let (command_tx, mut command_rx) = mpsc::channel(8);
        let (ui_tx, ui_rx) = mpsc::unbounded_channel();
        let collected = CollectUi::default();
        let clock: Arc<dyn Clock> = Arc::new(SystemClock::new());
        let task = tokio::spawn(run(app(), event_rx, command_tx, ui_rx, collected.clone(), clock));

        // Nobody is paired, so a connection through the selected UUID fails at once: authFailed, hang up, hold off.
        event_tx.send(LinkEvent::Connected { conn: 1, device: DeviceKey(5), route: Route::Selected, mtu: 185 }).await.unwrap();
        assert!(matches!(command_rx.recv().await, Some(LinkCommand::Write(_))));
        assert_eq!(command_rx.recv().await, Some(LinkCommand::Disconnect));
        assert!(matches!(command_rx.recv().await, Some(LinkCommand::Hold { .. })));

        ui_tx.send(UiCommand::Quit).unwrap();
        task.await.unwrap();
        assert!(collected.0.lock().unwrap().iter().any(|e| matches!(e, UiEvent::State(_))));
    }

    #[tokio::test]
    async fn the_pairing_window_closes_by_itself_through_the_timer() {
        let (event_tx, event_rx) = mpsc::channel(8);
        let (command_tx, mut command_rx) = mpsc::channel(8);
        let (ui_tx, ui_rx) = mpsc::unbounded_channel();
        let clock: Arc<dyn Clock> = Arc::new(SystemClock::new());
        let task = tokio::spawn(run(app(), event_rx, command_tx, ui_rx, CollectUi::default(), clock));
        ui_tx.send(UiCommand::StartPairing).unwrap();
        assert_eq!(command_rx.recv().await, Some(LinkCommand::SetPairingScan(true)));
        ui_tx.send(UiCommand::Quit).unwrap();
        assert_eq!(command_rx.recv().await, Some(LinkCommand::SetPairingScan(false)));
        task.await.unwrap();
        drop(event_tx);
    }

    // ---- the typing timer

    #[tokio::test]
    async fn the_typing_timer_fires_no_earlier_than_its_deadline() {
        let clock = SystemClock::new();
        let at = clock.mono_ms() + 30;
        let mut timer = TypingTimer::default();
        tokio::time::timeout(Duration::from_secs(2), timer.due(Some(at), clock.mono_ms())).await.expect("it fires");
        assert!(clock.mono_ms() >= at);
        assert!(timer.armed.is_none());
    }

    #[tokio::test]
    async fn the_typing_timer_keeps_the_sleep_it_has_when_asked_again_for_the_same_deadline() {
        let mut timer = TypingTimer::default();
        // Dropped before it is done, as `select!` does when something else happens first.
        assert!(tokio::time::timeout(Duration::from_millis(1), timer.due(Some(80), 0)).await.is_err());
        let first = timer.armed.as_ref().expect("a sleep is under way").1.id();
        assert!(tokio::time::timeout(Duration::from_millis(1), timer.due(Some(80), 0)).await.is_err());
        assert_eq!(timer.armed.as_ref().unwrap().1.id(), first, "no second thread");
        assert!(tokio::time::timeout(Duration::from_millis(1), timer.due(Some(90), 0)).await.is_err());
        assert_ne!(timer.armed.as_ref().unwrap().1.id(), first, "a new deadline, a new sleep");
    }

    #[tokio::test]
    async fn the_typing_timer_never_fires_without_a_deadline_or_for_one_far_off() {
        let mut timer = TypingTimer::default();
        for at in [None, Some(TYPING_TIMER_MAX_MS + 1)] {
            assert!(tokio::time::timeout(Duration::from_millis(150), timer.due(at, 0)).await.is_err(), "{at:?}");
            assert!(timer.armed.is_none(), "no thread for it");
        }
    }

    // ---- Wi-Fi assist: the UDP socket

    fn loopback_target(socket: &UdpSocket) -> SocketAddrV4 {
        match socket.local_addr().unwrap() {
            SocketAddr::V4(addr) => addr,
            SocketAddr::V6(_) => panic!("an IPv4 socket"),
        }
    }

    #[tokio::test]
    async fn a_send_command_puts_the_same_datagram_on_the_wire_for_every_target() {
        let (a, b) = (UdpSocket::bind("127.0.0.1:0").await.unwrap(), UdpSocket::bind("127.0.0.1:0").await.unwrap());
        let ours = UdpSocket::bind("127.0.0.1:0").await.unwrap();
        let errors = send_wifi(&ours, &[loopback_target(&a), loopback_target(&b)], &[7; 41]).await;
        assert_eq!(errors, vec![]);
        for socket in [&a, &b] {
            let mut buf = [0u8; 64];
            let (n, from) = tokio::time::timeout(Duration::from_secs(2), socket.recv_from(&mut buf)).await.unwrap().unwrap();
            assert_eq!((&buf[..n], from), (&[7u8; 41][..], ours.local_addr().unwrap()));
        }
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn a_target_that_cannot_be_sent_to_is_an_error_kind_and_the_others_still_get_their_datagram() {
        let good = UdpSocket::bind("127.0.0.1:0").await.unwrap();
        let ours = UdpSocket::bind("127.0.0.1:0").await.unwrap();
        // A broadcast address needs SO_BROADCAST, which this socket does not set: the send is refused.
        let refused = SocketAddrV4::new(std::net::Ipv4Addr::BROADCAST, 9);
        let errors = send_wifi(&ours, &[refused, loopback_target(&good)], &[1; 41]).await;
        assert_eq!(errors.len(), 1, "one error, for the one target");
        let mut buf = [0u8; 64];
        let (n, _) = tokio::time::timeout(Duration::from_secs(2), good.recv_from(&mut buf)).await.unwrap().unwrap();
        assert_eq!(n, 41);
    }

    #[tokio::test]
    async fn a_datagram_is_received_with_the_address_it_came_from() {
        let ours = UdpSocket::bind("127.0.0.1:0").await.unwrap();
        let theirs = UdpSocket::bind("127.0.0.1:0").await.unwrap();
        theirs.send_to(&[3; 41], ours.local_addr().unwrap()).await.unwrap();
        let mut buf = [0u8; WIFI_BUFFER_LEN];
        match recv_datagram(&ours, &mut buf, &mut RecvGuard::new()).await {
            WifiRecv::Datagram(n, from) => assert_eq!((n, from), (41, theirs.local_addr().unwrap())),
            WifiRecv::Error(kind) => panic!("a datagram was waiting, got {kind:?}"),
        }
    }

    #[tokio::test]
    async fn an_oversized_datagram_arrives_whole_and_the_next_one_is_not_held_up() {
        let ours = UdpSocket::bind("127.0.0.1:0").await.unwrap();
        let theirs = UdpSocket::bind("127.0.0.1:0").await.unwrap();
        theirs.send_to(&[9; 1_500], ours.local_addr().unwrap()).await.unwrap();
        theirs.send_to(&[3; 41], ours.local_addr().unwrap()).await.unwrap();
        let mut buf = [0u8; WIFI_BUFFER_LEN];
        let mut guard = RecvGuard::new();
        let started = std::time::Instant::now();
        let first = tokio::time::timeout(Duration::from_secs(2), recv_datagram(&ours, &mut buf, &mut guard)).await.unwrap();
        assert!(matches!(first, WifiRecv::Datagram(1_500, _)), "no error, no truncation: {first:?}");
        let second = tokio::time::timeout(Duration::from_secs(2), recv_datagram(&ours, &mut buf, &mut guard)).await.unwrap();
        assert!(matches!(second, WifiRecv::Datagram(41, _)), "{second:?}");
        assert!(started.elapsed() < Duration::from_millis(500));
    }

    #[test]
    fn a_reset_or_a_message_too_big_never_pauses_and_never_counts() {
        let mut guard = RecvGuard::new();
        let reset = io::Error::from(io::ErrorKind::ConnectionReset);
        let too_big = io::Error::from_raw_os_error(10_040); // WSAEMSGSIZE
        for _ in 0..1_000 {
            assert_eq!(guard.after_error(&reset), None);
            assert_eq!(guard.after_error(&too_big), None);
        }
        // Not even a thousand of them brought the other errors any closer to a pause.
        for _ in 0..7 {
            assert_eq!(guard.after_error(&io::Error::from(io::ErrorKind::Other)), None);
        }
    }

    #[test]
    fn other_errors_pause_only_after_eight_in_a_row_and_a_datagram_ends_the_run() {
        let mut guard = RecvGuard::new();
        let other = io::Error::from(io::ErrorKind::Other);
        for _ in 0..7 {
            assert_eq!(guard.after_error(&other), None);
        }
        assert_eq!(guard.after_error(&other), Some(WIFI_ERROR_PAUSE), "the eighth");
        assert_eq!(guard.after_error(&other), Some(WIFI_ERROR_PAUSE), "and every one after it: the loop cannot spin");
        guard.after_datagram();
        for _ in 0..7 {
            assert_eq!(guard.after_error(&other), None, "a datagram in between starts the count again");
        }
    }

    fn app_with_logs() -> (App, MemorySink) {
        let clock: Arc<dyn Clock> = Arc::new(SystemClock::new());
        let sink = MemorySink::new();
        let app = App::new(AppDeps {
            config: Config::new([9; 16], HostPlatform::Windows),
            platform: HostPlatform::Windows,
            store: Box::new(MemoryPhoneStore::new()),
            config_store: Box::new(MemoryConfigStore::new()),
            injector: Box::new(RecordingInjector::new()),
            clock: clock.clone(),
            random: Box::new(SequenceRandom::default()),
            logger: Logger::new(Box::new(sink.clone()), clock, Level::Debug),
            pair_at_start: false,
        });
        (app, sink)
    }

    #[tokio::test]
    async fn datagrams_reach_the_application_and_a_socket_does_not_keep_the_loop_from_ending() {
        let (app, logs) = app_with_logs();
        let socket = UdpSocket::bind("127.0.0.1:0").await.unwrap();
        let addr = socket.local_addr().unwrap();
        let (_event_tx, event_rx) = mpsc::channel(8);
        let (command_tx, _command_rx) = mpsc::channel(8);
        let (ui_tx, ui_rx) = mpsc::unbounded_channel();
        let clock: Arc<dyn Clock> = Arc::new(SystemClock::new());
        let task = tokio::spawn(run_with_wifi(app, event_rx, command_tx, ui_rx, CollectUi::default(), clock, Ok(socket)));

        // Nobody is connected and nothing is probed, so the application drops it, and says why.
        UdpSocket::bind("127.0.0.1:0").await.unwrap().send_to(&[3; 41], addr).await.unwrap();
        let heard = async {
            loop {
                if logs.lines().iter().any(|l| l.contains("ev=wifi_drop") && l.contains("why=no_probing")) {
                    return;
                }
                tokio::time::sleep(Duration::from_millis(10)).await;
            }
        };
        tokio::time::timeout(Duration::from_secs(3), heard).await.expect("the application was handed the datagram");

        ui_tx.send(UiCommand::Quit).unwrap();
        tokio::time::timeout(Duration::from_secs(3), task).await.expect("the loop ends on quit").unwrap();
    }
}
