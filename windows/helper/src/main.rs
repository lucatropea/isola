//! Legge il brano in riproduzione da Windows (lo stesso riquadro dei tasti multimediali)
//! e lo scrive su stdout, una riga JSON alla volta. Accetta comandi su stdin:
//! `toggle`, `next`, `prev`, `seek <secondi>`, `browser <0|1>`, `clipboard <0|1>`, `quit`.
//! Con `clipboard 1` avvisa quando viene copiato qualcosa, senza leggerne il contenuto.
//! Non usa la rete e non scrive file.

use std::io::{BufRead, Write};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{channel, RecvTimeoutError};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use base64::Engine;
use serde_json::{json, Value};
use windows::core::{w, Interface, RuntimeType, PCWSTR};
use windows::Foundation::{AsyncStatus, IAsyncOperation};
use windows::Media::Control::{
    GlobalSystemMediaTransportControlsSession as Session,
    GlobalSystemMediaTransportControlsSessionManager as Manager,
    GlobalSystemMediaTransportControlsSessionPlaybackStatus as Status,
};
use windows::Storage::Streams::{DataReader, IInputStream};
use windows::Win32::System::WinRT::{RoInitialize, RO_INIT_MULTITHREADED};
use windows::Win32::Foundation::{HGLOBAL, HWND, POINT, RECT};
use windows::Win32::System::DataExchange::{
    CloseClipboard, GetClipboardData, GetClipboardSequenceNumber, IsClipboardFormatAvailable,
    OpenClipboard, RegisterClipboardFormatW,
};
use windows::Win32::System::Memory::{GlobalLock, GlobalSize, GlobalUnlock};
use windows::Win32::Graphics::Gdi::{
    GetMonitorInfoW, MonitorFromPoint, MonitorFromWindow, MONITORINFO, MONITOR_DEFAULTTONEAREST,
    MONITOR_DEFAULTTOPRIMARY,
};
use windows::Win32::UI::HiDpi::{
    SetProcessDpiAwarenessContext, DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2,
};
use windows::Win32::UI::Input::KeyboardAndMouse::{
    keybd_event, KEYEVENTF_EXTENDEDKEY, KEYEVENTF_KEYUP, VIRTUAL_KEY, VK_MEDIA_NEXT_TRACK,
    VK_MEDIA_PLAY_PAUSE, VK_MEDIA_PREV_TRACK,
};
use windows::Win32::UI::Shell::{
    SHQueryUserNotificationState, QUNS_PRESENTATION_MODE, QUNS_RUNNING_D3D_FULL_SCREEN,
};
use windows::Win32::UI::WindowsAndMessaging::{
    GetClassNameW, GetDesktopWindow, GetForegroundWindow, GetShellWindow, GetWindowLongW,
    GetWindowRect, IsIconic, IsWindowVisible, IsZoomed, GWL_STYLE, WS_CAPTION,
};

const MUSIC_APPS: &[(&str, &str)] = &[
    ("spotify", "Spotify"),
    ("applemusic", "Apple Music"),
    ("itunes", "iTunes"),
    ("tidal", "TIDAL"),
    ("deezer", "Deezer"),
    ("amazonmusic", "Amazon Music"),
    ("amazon.com.amazonmusic", "Amazon Music"),
    ("amazon music", "Amazon Music"),
    ("qobuz", "Qobuz"),
    ("musicbee", "MusicBee"),
    ("foobar2000", "foobar2000"),
    ("aimp", "AIMP"),
    ("zunemusic", "Lettore multimediale"),
];

const BROWSERS: &[(&str, &str)] = &[
    ("chrome", "Chrome"),
    ("msedge", "Edge"),
    ("firefox", "Firefox"),
    ("308046b0af4a39cb", "Firefox"),
    ("brave", "Brave"),
    ("opera", "Opera"),
    ("vivaldi", "Vivaldi"),
    ("arc", "Arc"),
];

/// (nome da mostrare, è un'app di musica)
fn describe(app: &str) -> (String, bool) {
    let lower = app.to_lowercase();
    for (needle, name) in MUSIC_APPS {
        if lower.contains(needle) {
            return (name.to_string(), true);
        }
    }
    for (needle, name) in BROWSERS {
        if lower.starts_with(needle) || lower.contains(&format!("{needle}.exe")) {
            return (name.to_string(), false);
        }
    }
    let short = app.split('!').next().unwrap_or(app);
    (short.trim_end_matches(".exe").to_string(), false)
}

struct Found {
    session: Session,
    app: String,
    name: String,
    title: String,
    artist: String,
    album: String,
    duration: f64,
    position: f64,
    playing: bool,
    can_seek: bool,
    /// Quando il player ha aggiornato la posizione (ms) e che valore ha dato: servono
    /// a capire se una lettura porta una notizia nuova o ripete quella vecchia.
    stamp: i64,
    anchor: f64,
}

impl Found {
    fn key(&self) -> String {
        format!("{}|{}|{}|{}", self.app, self.title, self.artist, self.album)
    }
}

const PATIENCE: Duration = Duration::from_millis(1500);

/// Aspetta una risposta di Windows, ma non all'infinito: un player che non risponde
/// non deve fermare la lettura di tutti gli altri.
fn wait<T: RuntimeType + 'static>(operation: windows::core::Result<IAsyncOperation<T>>) -> Option<T> {
    let operation = operation.ok()?;
    let deadline = Instant::now() + PATIENCE;
    while operation.Status().ok()? == AsyncStatus::Started {
        if Instant::now() > deadline {
            let _ = operation.Cancel();
            return None;
        }
        std::thread::sleep(Duration::from_millis(5));
    }
    operation.GetResults().ok()
}

fn now_filetime() -> i64 {
    let since = SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default();
    116_444_736_000_000_000 + (since.as_nanos() / 100) as i64
}

fn read(session: Session) -> Option<Found> {
    let app = session.SourceAppUserModelId().ok()?.to_string();
    let props = wait(session.TryGetMediaPropertiesAsync())?;
    let title = props.Title().ok()?.to_string();
    if title.trim().is_empty() {
        return None;
    }
    let mut artist = props.Artist().map(|v| v.to_string()).unwrap_or_default();
    if artist.is_empty() {
        artist = props.AlbumArtist().map(|v| v.to_string()).unwrap_or_default();
    }
    let album = props.AlbumTitle().map(|v| v.to_string()).unwrap_or_default();

    let info = session.GetPlaybackInfo().ok()?;
    let playing = info.PlaybackStatus().ok()? == Status::Playing;
    let can_seek = info
        .Controls()
        .and_then(|c| c.IsPlaybackPositionEnabled())
        .unwrap_or(false);

    let (mut duration, mut position) = (0.0, 0.0);
    let (mut stamp, mut anchor) = (0, 0.0);
    if let Ok(line) = session.GetTimelineProperties() {
        let ticks = |v: windows::core::Result<windows::Foundation::TimeSpan>| {
            v.map(|t| t.Duration).unwrap_or(0)
        };
        let start = ticks(line.StartTime());
        let end = ticks(line.EndTime());
        let mut at = ticks(line.Position());
        anchor = ((at - start).max(0)) as f64 / 1e7;
        stamp = line.LastUpdatedTime().map(|t| t.UniversalTime / 10_000).unwrap_or(0);
        // La posizione è quella dell'ultimo aggiornamento: aggiungo il tempo passato.
        if playing {
            if let Ok(updated) = line.LastUpdatedTime() {
                let elapsed = now_filetime() - updated.UniversalTime;
                if updated.UniversalTime > 0 && elapsed > 0 && elapsed < 12 * 3600 * 10_000_000 {
                    at += elapsed;
                }
            }
        }
        duration = ((end - start).max(0)) as f64 / 1e7;
        position = ((at - start).max(0)) as f64 / 1e7;
        if duration > 0.0 {
            position = position.min(duration);
        }
    }

    let (name, _) = describe(&app);
    Some(Found {
        session,
        app,
        name,
        title,
        artist,
        album,
        duration,
        position,
        playing,
        can_seek,
        stamp,
        anchor,
    })
}

/// Prima chi sta suonando, poi quello di prima, poi quello che Windows considera attuale.
fn choose(manager: &Manager, previous: &str, browsers: bool) -> Option<Found> {
    let current = manager
        .GetCurrentSession()
        .ok()
        .and_then(|s| s.SourceAppUserModelId().ok())
        .map(|v| v.to_string())
        .unwrap_or_default();

    let mut found: Vec<Found> = Vec::new();
    for session in manager.GetSessions().ok()? {
        let app = session
            .SourceAppUserModelId()
            .map(|v| v.to_string())
            .unwrap_or_default();
        if !browsers && !describe(&app).1 {
            continue;
        }
        if let Some(item) = read(session) {
            found.push(item);
        }
    }

    let score = |f: &Found| {
        (f.playing as u8) * 8
            + (describe(&f.app).1 as u8) * 4
            + (f.key() == previous) as u8 * 2
            + (f.app == current) as u8
    };
    found.into_iter().max_by_key(|f| score(f))
}

fn thumbnail(session: &Session) -> Option<(String, Vec<u8>)> {
    let props = wait(session.TryGetMediaPropertiesAsync())?;
    let stream = wait(props.Thumbnail().ok()?.OpenReadAsync())?;
    let size = stream.Size().ok()?;
    if size == 0 || size > 6_000_000 {
        return None;
    }
    let mime = stream.ContentType().ok()?.to_string();
    let input: IInputStream = stream.cast().ok()?;
    let reader = DataReader::CreateDataReader(&input).ok()?;
    let load = reader.LoadAsync(size as u32).ok()?;
    let deadline = Instant::now() + PATIENCE;
    while load.Status().ok()? == AsyncStatus::Started {
        if Instant::now() > deadline {
            let _ = load.Cancel();
            return None;
        }
        std::thread::sleep(Duration::from_millis(5));
    }
    let loaded = load.GetResults().ok()?;
    let mut bytes = vec![0u8; loaded as usize];
    reader.ReadBytes(&mut bytes).ok()?;
    Some((mime, bytes))
}

/// Finestre di Windows stesso: possono coprire tutto lo schermo senza essere "un'app".
const SHELL_CLASSES: &[&str] = &[
    "Progman",
    "WorkerW",
    "Shell_TrayWnd",
    "Shell_SecondaryTrayWnd",
    "Windows.UI.Core.CoreWindow",
    "XamlExplorerHostIslandWindow",
    "MultitaskingViewFrame",
    "ForegroundStaging",
];

/// Che cosa sta occupando tutto lo schermo principale, se qualcosa lo fa.
/// Non mi fido di `QUNS_BUSY`: serve una finestra vera che copra tutto lo schermo.
fn fullscreen() -> Option<String> {
    if let Ok(state) = unsafe { SHQueryUserNotificationState() } {
        if state == QUNS_RUNNING_D3D_FULL_SCREEN {
            return Some("gioco a schermo intero".into());
        }
        if state == QUNS_PRESENTATION_MODE {
            return Some("modalità presentazione".into());
        }
    }
    unsafe {
        let window = GetForegroundWindow();
        if window.is_invalid() || window == GetShellWindow() || window == GetDesktopWindow() {
            return None;
        }
        if !IsWindowVisible(window).as_bool() || IsIconic(window).as_bool() {
            return None;
        }
        let mut buffer = [0u16; 128];
        let length = GetClassNameW(window, &mut buffer).max(0) as usize;
        let class = String::from_utf16_lossy(&buffer[..length]);
        if SHELL_CLASSES.contains(&class.as_str()) {
            return None;
        }
        // Ingrandita ma con la barra del titolo: è una finestra normale (barra nascosta).
        let style = GetWindowLongW(window, GWL_STYLE) as u32;
        if IsZoomed(window).as_bool() && style & WS_CAPTION.0 == WS_CAPTION.0 {
            return None;
        }
        let monitor = MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST);
        if monitor != MonitorFromPoint(POINT { x: 0, y: 0 }, MONITOR_DEFAULTTOPRIMARY) {
            return None;
        }
        let mut info = MONITORINFO {
            cbSize: std::mem::size_of::<MONITORINFO>() as u32,
            ..Default::default()
        };
        let mut area = RECT::default();
        if !GetMonitorInfoW(monitor, &mut info).as_bool() || GetWindowRect(window, &mut area).is_err() {
            return None;
        }
        let screen = info.rcMonitor;
        let covers = area.left <= screen.left
            && area.top <= screen.top
            && area.right >= screen.right
            && area.bottom >= screen.bottom;
        covers.then_some(class)
    }
}

fn emit(value: Value) {
    let out = std::io::stdout();
    let mut out = out.lock();
    if writeln!(out, "{value}").and_then(|_| out.flush()).is_err() {
        // Isola si è chiusa.
        std::process::exit(0);
    }
}

/// La sessione di un'app; se ne ha più di una, quella che sta suonando.
fn session_of(manager: &Manager, app: &str) -> Option<Session> {
    let mut first = None;
    for session in manager.GetSessions().ok()? {
        if session.SourceAppUserModelId().map(|v| v.to_string()).unwrap_or_default() != app {
            continue;
        }
        let playing = session
            .GetPlaybackInfo()
            .and_then(|i| i.PlaybackStatus())
            .is_ok_and(|status| status == Status::Playing);
        if playing {
            return Some(session);
        }
        first.get_or_insert(session);
    }
    first
}

fn press(key: VIRTUAL_KEY) {
    unsafe {
        keybd_event(key.0 as u8, 0, KEYEVENTF_EXTENDEDKEY, 0);
        keybd_event(key.0 as u8, 0, KEYEVENTF_EXTENDEDKEY | KEYEVENTF_KEYUP, 0);
    }
}

fn command(action: &str, value: Option<&str>, app: &str) {
    if app.is_empty() {
        return;
    }
    // Ogni volta un elenco nuovo: la sessione letta poco fa può essere già scaduta.
    let manager = wait(Manager::RequestAsync());
    let session = manager.as_ref().and_then(|m| session_of(m, app));
    let started = Instant::now();
    let result = session.as_ref().and_then(|session| match action {
        "toggle" => wait(session.TryTogglePlayPauseAsync()),
        "next" => wait(session.TrySkipNextAsync()),
        "prev" => wait(session.TrySkipPreviousAsync()),
        "seek" => {
            let seconds: f64 = value?.parse().ok()?;
            let start = session
                .GetTimelineProperties()
                .and_then(|t| t.StartTime())
                .map(|t| t.Duration)
                .unwrap_or(0);
            wait(session.TryChangePlaybackPositionAsync(start + (seconds.max(0.0) * 1e7) as i64))
        }
        _ => None,
    });
    if result == Some(true) {
        return;
    }
    // Se Windows non ha ancora risposto il comando può ancora arrivare: non lo ripeto.
    let late = result.is_none() && started.elapsed() >= PATIENCE;
    // Il player non ha obbedito: per i tre tasti faccio come la tastiera, ma solo se
    // Windows manderebbe il tasto proprio a lui.
    let key = match action {
        "toggle" => Some(VK_MEDIA_PLAY_PAUSE),
        "next" => Some(VK_MEDIA_NEXT_TRACK),
        "prev" => Some(VK_MEDIA_PREV_TRACK),
        _ => None,
    };
    let is_current = manager
        .as_ref()
        .and_then(|m| m.GetCurrentSession().ok())
        .and_then(|s| s.SourceAppUserModelId().ok())
        .is_some_and(|current| current.to_string() == app);
    match key {
        Some(key) if is_current && !late => {
            press(key);
            emit(json!({ "type": "note", "message": format!("{action}: usato il tasto multimediale") }));
        }
        _ => emit(json!({
            "type": "error", "command": action, "message": format!("{action}: il player non ha obbedito"),
        })),
    }
}

fn has_format(name: PCWSTR) -> bool {
    unsafe {
        let format = RegisterClipboardFormatW(name);
        format != 0 && IsClipboardFormatAvailable(format).is_ok()
    }
}

/// I gestori di password segnano quello che copiano: va lasciato fuori dalle cronologie.
/// https://learn.microsoft.com/windows/win32/dataxchg/clipboard-formats#cloud-clipboard-and-clipboard-history-formats
fn clipboard_private() -> bool {
    if has_format(w!("ExcludeClipboardContentFromMonitorProcessing"))
        || has_format(w!("Clipboard Viewer Ignore"))
    {
        return true;
    }
    let name = w!("CanIncludeInClipboardHistory");
    if !has_format(name) {
        return false;
    }
    // C'è un numero: zero vuol dire "non conservarmi". Se non riesco a leggerlo non rischio.
    for _ in 0..10 {
        unsafe {
            if OpenClipboard(HWND::default()).is_ok() {
                let mut allowed = false;
                if let Ok(handle) = GetClipboardData(RegisterClipboardFormatW(name)) {
                    let memory = HGLOBAL(handle.0);
                    let data = GlobalLock(memory) as *const u32;
                    if !data.is_null() {
                        allowed = GlobalSize(memory) >= 4 && data.read_unaligned() != 0;
                        let _ = GlobalUnlock(memory);
                    }
                }
                let _ = CloseClipboard();
                return !allowed;
            }
        }
        std::thread::sleep(Duration::from_millis(30));
    }
    true
}

/// Avvisa quando cambia il contenuto degli appunti, finché qualcuno lo vuole sapere.
fn watch_clipboard(wanted: Arc<AtomicBool>) {
    const CF_HDROP: u32 = 15;
    let mut seen = None;
    loop {
        std::thread::sleep(Duration::from_millis(300));
        if !wanted.load(Ordering::Relaxed) {
            seen = None;
            continue;
        }
        let number = unsafe { GetClipboardSequenceNumber() };
        // La prima volta prendo solo nota: conta quello che si copia da adesso in poi.
        if seen.replace(number).is_some_and(|old| old != number) {
            let files = unsafe { IsClipboardFormatAvailable(CF_HDROP).is_ok() };
            emit(json!({ "type": "clipboard", "private": clipboard_private(), "files": files }));
        }
    }
}

fn main() {
    let _ = unsafe { RoInitialize(RO_INIT_MULTITHREADED) };
    // Misure vere delle finestre anche con lo schermo ingrandito al 125% o 150%.
    let _ = unsafe { SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2) };

    let app = Arc::new(Mutex::new(String::new()));
    let browsers = Arc::new(AtomicBool::new(false));
    let clipboard = Arc::new(AtomicBool::new(false));
    {
        let clipboard = clipboard.clone();
        std::thread::spawn(move || watch_clipboard(clipboard));
    }
    let (wake, woken) = channel::<()>();
    {
        let app = app.clone();
        let browsers = browsers.clone();
        std::thread::spawn(move || {
            let _ = unsafe { RoInitialize(RO_INIT_MULTITHREADED) };
            for line in std::io::stdin().lock().lines() {
                let Ok(line) = line else { break };
                let mut words = line.split_whitespace();
                match (words.next(), words.next()) {
                    (Some("quit"), _) => break,
                    (Some("browser"), value) => browsers.store(value == Some("1"), Ordering::Relaxed),
                    (Some("clipboard"), value) => {
                        clipboard.store(value == Some("1"), Ordering::Relaxed);
                        continue;
                    }
                    (Some(action), value) => {
                        let target = app.lock().map(|name| name.clone()).unwrap_or_default();
                        command(action, value, &target);
                    }
                    _ => continue,
                }
                // Rileggo subito, senza aspettare il giro successivo.
                let _ = wake.send(());
            }
            // Senza più nessuno in ascolto non ha senso restare accesi.
            std::process::exit(0);
        });
    }

    let mut manager: Option<Manager> = None;
    let mut asked = Instant::now();
    let mut stale = false;
    let mut reported = false;
    let mut key = String::new();
    let mut art: Vec<u8> = Vec::new();
    let mut changed = Instant::now();

    loop {
        // L'elenco dei player a volte resta fermo: lo richiedo dopo un comando e ogni 20 secondi.
        if manager.is_none() || stale || asked.elapsed() > Duration::from_secs(20) {
            match wait(Manager::RequestAsync()) {
                Some(value) => manager = Some(value),
                None if manager.is_none() => {
                    if !reported {
                        reported = true;
                        emit(json!({ "type": "unavailable", "message": "controlli multimediali non disponibili" }));
                    }
                    // Sono ancora vivo: sto solo aspettando Windows.
                    emit(json!({ "type": "alive" }));
                }
                None => {}
            }
            asked = Instant::now();
            stale = false;
        }

        if let Some(manager) = &manager {
            let found = choose(manager, &key, browsers.load(Ordering::Relaxed));
            if let (Some(f), Ok(mut name)) = (&found, app.lock()) {
                name.clone_from(&f.app);
            }
            let track = match &found {
                Some(f) => json!({
                    "app": f.app, "appName": f.name, "title": f.title, "artist": f.artist,
                    "album": f.album, "duration": f.duration, "position": f.position,
                    "playing": f.playing, "canSeek": f.can_seek, "stamp": f.stamp, "anchor": f.anchor,
                }),
                None => Value::Null,
            };
            let front = fullscreen();
            emit(json!({ "type": "state", "track": track, "fullscreen": front.is_some(), "front": front }));

            if let Some(f) = &found {
                if f.key() != key {
                    key = f.key();
                    changed = Instant::now();
                    art.clear();
                }
                // Al cambio brano la copertina può arrivare in ritardo: la ricontrollo per un po'.
                let age = changed.elapsed();
                if age < Duration::from_secs(4) || (art.is_empty() && age < Duration::from_secs(15)) {
                    if let Some((mime, bytes)) = thumbnail(&f.session) {
                        if bytes != art {
                            art = bytes;
                            let data = base64::engine::general_purpose::STANDARD.encode(&art);
                            emit(json!({
                                "type": "art", "title": f.title, "artist": f.artist,
                                "album": f.album, "mime": mime, "data": data,
                            }));
                        }
                    }
                }
            }
        }

        let pause = if manager.is_some() { 500 } else { 3000 };
        match woken.recv_timeout(Duration::from_millis(pause)) {
            Ok(()) => {
                // Il player ci mette un attimo a cambiare stato.
                std::thread::sleep(Duration::from_millis(150));
                stale = true;
            }
            Err(RecvTimeoutError::Timeout) => {}
            Err(RecvTimeoutError::Disconnected) => break,
        }
    }
}
