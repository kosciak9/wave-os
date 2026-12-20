mod autodeploy;
#[cfg(target_os = "linux")]
mod caffeinate;
mod dashboard;
#[cfg(target_os = "linux")]
mod dbus;
#[cfg(target_os = "linux")]
mod display;
mod github;
mod health;
#[cfg(target_os = "linux")]
mod location;
mod logging;
mod model;
#[cfg(target_os = "linux")]
mod night_light;
#[cfg(target_os = "linux")]
mod power_profile;
mod presentation;
mod process;
mod remote;
mod source;
mod state;
#[cfg(target_os = "linux")]
mod stream;
mod switch;
#[cfg(target_os = "linux")]
mod watch;

use anyhow::{Result, ensure};
use clap::{CommandFactory, Parser, Subcommand};
use clap_complete::engine::{ArgValueCandidates, CompletionCandidate};
use std::path::PathBuf;

#[derive(Parser)]
#[command(
    name = "wave",
    version,
    about = "wave-os source, switches and deployments"
)]
struct Cli {
    #[command(subcommand)]
    command: Action,
}

#[derive(Subcommand)]
enum Action {
    /// Fetch main and detect updates that passed CI; exit 0=current, 1=available,
    /// 2=unknown revision, 3=CI running on main, 4=CI failed on main, 5=another operation running
    Check {
        #[arg(long)]
        json: bool,
    },
    /// Build latest main for this host, activate it, and roll back if it is unhealthy
    Switch {
        /// Allow switching a deploy target in place, without the remote reachability check
        #[arg(long)]
        local: bool,
    },
    /// Deploy a node of the flake from latest main through deploy-rs over SSH
    Deploy {
        #[arg(value_name = "NODE", add = ArgValueCandidates::new(deploy_nodes))]
        node: String,
    },
    /// Deploy latest main once CI passes: this host first, the nodes on a later run
    Autodeploy {
        #[arg(value_name = "NODE", add = ArgValueCandidates::new(deploy_nodes))]
        nodes: Vec<String>,
    },
    /// Health checks declared by the active system
    Health {
        #[arg(long)]
        json: bool,
        /// Wait until consecutive checks pass; exit 1 at the deadline
        #[arg(long)]
        wait: bool,
        #[arg(long, value_name = "PATH", default_value = health::MANIFEST)]
        manifest: PathBuf,
        #[arg(long, value_name = "SECONDS", default_value_t = 120)]
        timeout: u64,
        #[arg(long, default_value_t = 3)]
        streak: u32,
    },
    /// Register this host's apps on the wave.exposed dashboard
    Dashboard {
        #[command(subcommand)]
        action: DashboardAction,
    },
    /// Print the shell completion script
    #[command(hide = true)]
    Completion { shell: clap_complete::Shell },
    /// Keep background tasks running without preventing lock or DPMS
    #[cfg(target_os = "linux")]
    Caffeinate {
        #[command(subcommand)]
        command: caffeinate::Command,
    },
    /// Session display policy: lid, outputs, workspaces and sleep
    #[cfg(target_os = "linux")]
    Display {
        #[command(subcommand)]
        command: display::Command,
    },
    /// Stream host for Moonlight: Sunshine, a matching screen mode and no idle lock
    #[cfg(target_os = "linux")]
    Stream {
        #[command(subcommand)]
        command: stream::Command,
    },
    /// Run the night light: warm the screen through civil twilight at this location
    #[cfg(target_os = "linux")]
    NightLight,
    /// Run the power profile policy: performance on AC, balanced on battery
    #[cfg(target_os = "linux")]
    PowerProfilePolicy,
    /// Keep the paired InfiniTime watch connected, its clock set and its weather fresh
    #[cfg(target_os = "linux")]
    Watch,
}

#[derive(Subcommand)]
enum DashboardAction {
    /// Expose a local port as an app; prints its URL
    Add {
        project: String,
        branch: String,
        #[arg(long)]
        port: u16,
    },
    /// Unregister an app; succeeds when it was not registered
    Remove { project: String, branch: String },
}

fn deploy_nodes() -> Vec<CompletionCandidate> {
    std::env::var("WAVE_DEPLOY_NODES")
        .ok()
        .and_then(|nodes| serde_json::from_str::<Vec<String>>(&nodes).ok())
        .unwrap_or_default()
        .into_iter()
        .map(CompletionCandidate::new)
        .collect()
}

/// The short hostname names this host's configuration in the flake.
fn hostname() -> Result<String> {
    let mut buffer = [0u8; 256];
    ensure!(
        unsafe { libc::gethostname(buffer.as_mut_ptr().cast(), buffer.len()) } == 0,
        "hostname unavailable"
    );
    let name = std::str::from_utf8(buffer.split(|b| *b == 0).next().unwrap_or_default())?;
    let name = name.split('.').next().unwrap_or_default();
    ensure!(
        !name.is_empty() && name.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'-'),
        "invalid hostname"
    );
    Ok(name.to_owned())
}

fn owner_paths() -> Result<state::Paths> {
    ensure!(
        unsafe { libc::geteuid() } == state::owner_uid()?,
        "run wave-os as its owner, not root"
    );
    state::Paths::installed()
}

fn run(action: Action) -> Result<i32> {
    match action {
        Action::Health {
            json,
            wait,
            manifest,
            timeout,
            streak,
        } => {
            if wait {
                let healthy =
                    health::wait(&manifest, std::time::Duration::from_secs(timeout), streak);
                return Ok(if healthy { 0 } else { 1 });
            }
            let report = health::check_manifest(&manifest);
            if json {
                println!("{}", serde_json::to_string(&report)?);
            } else {
                health::print(&report);
            }
            Ok(if report.ok() { 0 } else { 1 })
        }
        Action::Check { json } => {
            presentation::enable(!json);
            source::check(&owner_paths()?, &hostname()?, json)
        }
        Action::Switch { local } => switch::switch(&owner_paths()?, &hostname()?, local),
        Action::Deploy { node } => remote::deploy(&owner_paths()?, &node),
        Action::Autodeploy { nodes } => autodeploy::run(&owner_paths()?, &hostname()?, &nodes),
        Action::Completion { shell } => {
            clap_complete::generate(shell, &mut Cli::command(), "wave", &mut std::io::stdout());
            Ok(0)
        }
        Action::Dashboard { action } => match action {
            DashboardAction::Add {
                project,
                branch,
                port,
            } => dashboard::add(&project, &branch, port),
            DashboardAction::Remove { project, branch } => dashboard::remove(&project, &branch),
        },
        #[cfg(target_os = "linux")]
        Action::Caffeinate { command } => caffeinate::run(command),
        #[cfg(target_os = "linux")]
        Action::Display { command } => display::run(command),
        #[cfg(target_os = "linux")]
        Action::Stream { command } => stream::run(command),
        #[cfg(target_os = "linux")]
        Action::NightLight => night_light::run(),
        #[cfg(target_os = "linux")]
        Action::PowerProfilePolicy => power_profile::run(),
        #[cfg(target_os = "linux")]
        Action::Watch => watch::run(),
    }
}

fn main() {
    clap_complete::CompleteEnv::with_factory(Cli::command)
        // The public wrapper supplies deployment metadata; argv[0] is .wave-wrapped.
        .completer("wave")
        .complete();
    let code = run(Cli::parse().command).unwrap_or_else(|error| {
        presentation::enable(true);
        presentation::error(&format!("{error:#}"));
        10
    });
    std::process::exit(code);
}
