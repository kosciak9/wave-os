use crate::dbus::{
    LoginManagerProxyBlocking, SystemdManagerProxyBlocking, SystemdUnitProxyBlocking,
};
use anyhow::{Context, Result, bail, ensure};
use clap::Subcommand;
use serde::Serialize;
use std::io::Write;
use std::os::unix::net::UnixDatagram;
use std::path::{Path, PathBuf};
use std::process::{Command as Process, Stdio};
use std::sync::mpsc;
use std::time::Duration;
use zbus::blocking::Connection;

const UNIT: &str = "wave-caffeinate.service";
const INHIBITOR_WHO: &str = "wave-caffeinate";
const JOB_TIMEOUT: Duration = Duration::from_secs(15);
const OPENCODE_ACTIVE: &str = "http://127.0.0.1:49374/api/session/active";
/// Well inside the 15-minute idle timeout.
const AGENTS_POLL: Duration = Duration::from_secs(60);

#[derive(Subcommand)]
pub enum Command {
    /// Keep background tasks running: block idle sleep, allow lock and DPMS
    On,
    /// Let the session sleep again
    Off,
    Toggle,
    /// Print the service state as JSON
    Status,
    /// Print the service state as JSON now and after every change
    Watch,
    /// Hold the sleep inhibitor; run by wave-caffeinate.service
    #[command(hide = true)]
    Hold,
    /// Turn caffeinate on while opencode sessions run; run by wave-caffeinate-agents.service
    #[command(hide = true)]
    Agents,
}

#[derive(PartialEq, Serialize)]
struct Status {
    active: bool,
    /// systemd's ActiveState, e.g. activating or failed.
    state: String,
}

impl Status {
    fn new(state: String) -> Self {
        Self {
            active: state == "active",
            state,
        }
    }
}

pub fn run(command: Command) -> Result<i32> {
    if let Command::Hold = command {
        hold()?;
    }
    let bus = Connection::session().context("session bus unavailable")?;
    let manager = SystemdManagerProxyBlocking::new(&bus)?;
    let unit = SystemdUnitProxyBlocking::builder(&bus)
        .path(manager.load_unit(UNIT)?)?
        .build()?;
    match command {
        Command::On => change_by_hand(&manager, true)?,
        Command::Off => change_by_hand(&manager, false)?,
        Command::Toggle => {
            let active = unit.active_state()? == "active";
            change_by_hand(&manager, !active)?
        }
        Command::Status => {}
        Command::Watch => {
            watch(&manager, &unit)?;
            return Ok(1);
        }
        Command::Agents => match follow_agents(&bus, &manager)? {},
        Command::Hold => unreachable!("hold never returns"),
    }
    let state = SystemdUnitProxyBlocking::builder(&bus)
        .path(manager.load_unit(UNIT)?)?
        .cache_properties(zbus::proxy::CacheProperties::No)
        .build()?
        .active_state()?;
    println!("{}", serde_json::to_string(&Status::new(state))?);
    Ok(0)
}

/// A manual change decides caffeinate until the running sessions end.
fn change_by_hand(manager: &SystemdManagerProxyBlocking<'static>, start: bool) -> Result<()> {
    write_owner(&owner_path()?, Owner::Hand)?;
    change(manager, start)
}

/// Who decided caffeinate's state while agents run. The record lives in the
/// runtime directory, so daemon restarts and a new session keep it; the daemon
/// clears it once it sees no run.
#[derive(Clone, Copy, PartialEq)]
enum Owner {
    Agents,
    Hand,
}

fn owner_path() -> Result<PathBuf> {
    let directory = std::env::var_os("XDG_RUNTIME_DIR").context("XDG_RUNTIME_DIR is not set")?;
    Ok(PathBuf::from(directory).join("wave-caffeinate-owner"))
}

fn read_owner(path: &Path) -> Result<Option<Owner>> {
    match std::fs::read_to_string(path) {
        Ok(owner) if owner == "agents" => Ok(Some(Owner::Agents)),
        Ok(_) => Ok(Some(Owner::Hand)),
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => Ok(None),
        Err(error) => Err(error).context("cannot read the caffeinate owner"),
    }
}

fn write_owner(path: &Path, owner: Owner) -> Result<()> {
    let owner = match owner {
        Owner::Agents => "agents",
        Owner::Hand => "hand",
    };
    std::fs::write(path, owner).context("cannot record the caffeinate owner")
}

/// Keeps caffeinate on while any opencode session is running, unless it was
/// already on when they began or someone changed it by hand since. Each poll
/// derives the action from the sessions, the owner record and the unit, so nothing is lost
/// when this daemon or the session restarts.
fn follow_agents(
    bus: &Connection,
    manager: &SystemdManagerProxyBlocking<'static>,
) -> Result<std::convert::Infallible> {
    let owner_path = owner_path()?;
    let unit = SystemdUnitProxyBlocking::builder(bus)
        .path(manager.load_unit(UNIT)?)?
        .cache_properties(zbus::proxy::CacheProperties::No)
        .build()?;
    loop {
        match agents_running() {
            Ok(true) => {
                let owner = read_owner(&owner_path)?;
                // Ending the session stops caffeinate; the agents still own it after.
                if owner != Some(Owner::Hand) && unit.active_state()? != "active" {
                    // Recorded first, so a failed start is retried after a restart.
                    write_owner(&owner_path, Owner::Agents)?;
                    change(manager, true)?;
                    eprintln!("wave caffeinate: on while opencode sessions run");
                }
            }
            Ok(false) => {
                if let Some(owner) = read_owner(&owner_path)? {
                    // Cleared only after the stop, so a failed one is retried.
                    if owner == Owner::Agents {
                        change(manager, false)?;
                        eprintln!("wave caffeinate: off, no opencode session is running");
                    }
                    std::fs::remove_file(&owner_path)?;
                }
            }
            Err(error) => eprintln!("wave caffeinate: cannot read opencode sessions: {error:#}"),
        }
        std::thread::sleep(AGENTS_POLL);
    }
}

/// Any session the server reports as running counts, subagents included.
fn agents_running() -> Result<bool> {
    let password = opencode_password()?;
    let mut child = Process::new("curl")
        .args([
            "-q",
            "--silent",
            "--show-error",
            "--max-time",
            "20",
            // The password travels on stdin, never in the argument list.
            "--config",
            "-",
            "--write-out",
            "\n%{http_code}",
            OPENCODE_ACTIVE,
        ])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .context("cannot start curl")?;
    writeln!(
        child.stdin.take().context("curl input unavailable")?,
        "user = \"opencode:{password}\""
    )?;
    let output = child.wait_with_output()?;
    ensure!(output.status.success(), "opencode is unreachable");
    let split = output.stdout.iter().rposition(|&byte| byte == b'\n');
    let (body, status) = output
        .stdout
        .split_at(split.context("curl printed no status")?);
    match &status[1..] {
        b"200" => {}
        other => bail!("opencode answered {}", String::from_utf8_lossy(other)),
    }
    let active: serde_json::Value =
        serde_json::from_slice(body).context("unreadable opencode answer")?;
    let sessions = active["data"]
        .as_object()
        .context("opencode lists no active sessions")?;
    Ok(!sessions.is_empty())
}

/// The server's CLI writes the password once and every client reads it from there.
fn opencode_password() -> Result<String> {
    let home = std::env::var_os("HOME").context("HOME is not set")?;
    let path = PathBuf::from(home).join(".config/opencode/service.json");
    let service: serde_json::Value = serde_json::from_slice(
        &std::fs::read(&path).with_context(|| format!("cannot read {}", path.display()))?,
    )
    .context("unreadable opencode service file")?;
    let password = service["password"]
        .as_str()
        .context("the opencode service file has no password")?;
    // Checked here because the password is spliced into curl's configuration.
    ensure!(
        !password.is_empty() && !password.bytes().any(|b| b"\"\\\r\n".contains(&b)),
        "the opencode password has unexpected characters"
    );
    Ok(password.to_owned())
}

/// Starts or stops the unit and waits for systemd to finish the job.
fn change(manager: &SystemdManagerProxyBlocking<'static>, start: bool) -> Result<()> {
    // The agents daemon changes the unit repeatedly over one connection.
    match manager.subscribe() {
        Err(zbus::Error::MethodError(name, _, _))
            if name.as_str() == "org.freedesktop.systemd1.AlreadySubscribed" => {}
        result => result?,
    }
    let removed = manager.receive_job_removed()?;
    let job = if start {
        manager.start_unit(UNIT, "replace")?
    } else {
        manager.stop_unit(UNIT, "replace")?
    };
    let (finished, result) = mpsc::channel();
    std::thread::spawn(move || {
        for signal in removed {
            if let Ok(args) = signal.args()
                && args.job.as_str() == job.as_str()
            {
                let _ = finished.send(args.result.to_owned());
                return;
            }
        }
    });
    let result = result
        .recv_timeout(JOB_TIMEOUT)
        .context("systemd did not finish the caffeinate job")?;
    ensure!(
        result == "done",
        "{UNIT} {}: {result}",
        if start { "start" } else { "stop" }
    );
    Ok(())
}

fn watch(
    manager: &SystemdManagerProxyBlocking<'static>,
    unit: &SystemdUnitProxyBlocking<'static>,
) -> Result<()> {
    manager.subscribe()?;
    let changes = unit.receive_active_state_changed();
    let mut published = Status::new(unit.active_state()?);
    println!("{}", serde_json::to_string(&published)?);
    for change in changes {
        let status = Status::new(change.get()?);
        if status != published {
            println!("{}", serde_json::to_string(&status)?);
            published = status;
        }
    }
    bail!("the session bus closed")
}

/// A weak sleep lock still lets root hibernate on a critical battery.
fn hold() -> Result<()> {
    let bus = Connection::system().context("system bus unavailable")?;
    let _inhibitor = LoginManagerProxyBlocking::new(&bus)?
        .inhibit(
            "sleep",
            INHIBITOR_WHO,
            "Keep background tasks running",
            "block-weak",
        )
        .context("logind refused the sleep inhibitor")?;
    notify_ready()?;
    loop {
        std::thread::park();
    }
}

fn notify_ready() -> Result<()> {
    let path = std::env::var("NOTIFY_SOCKET").context("NOTIFY_SOCKET is not set")?;
    let socket = UnixDatagram::unbound()?;
    if let Some(name) = path.strip_prefix('@') {
        use std::os::linux::net::SocketAddrExt;
        let address = std::os::unix::net::SocketAddr::from_abstract_name(name)?;
        socket.send_to_addr(b"READY=1", &address)?;
    } else {
        socket.send_to(b"READY=1", &path)?;
    }
    Ok(())
}
