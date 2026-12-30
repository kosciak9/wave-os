//! Stream host for Moonlight clients: each mode is an instance of
//! wave-stream@.service, whose instance name is the screen mode it applies.

use anyhow::{Context, Result, ensure};
use clap::{Subcommand, ValueEnum};
use serde::Serialize;
use std::process::Command as Process;

#[derive(Clone, Copy, PartialEq, ValueEnum)]
pub enum Mode {
    /// Docked Switch: 1920x1080
    #[value(name = "1080p")]
    Docked,
    /// Handheld Switch: 1280x720
    #[value(name = "720p")]
    Handheld,
}

const MODES: [Mode; 2] = [Mode::Docked, Mode::Handheld];

impl Mode {
    fn name(self) -> &'static str {
        match self {
            Mode::Docked => "1080p",
            Mode::Handheld => "720p",
        }
    }

    fn unit(self) -> &'static str {
        match self {
            Mode::Docked => "wave-stream@1920x1080.service",
            Mode::Handheld => "wave-stream@1280x720.service",
        }
    }
}

#[derive(Subcommand)]
pub enum Command {
    /// Start the stream host at a resolution, or switch to it when already on
    On {
        #[arg(value_enum, default_value = "1080p")]
        mode: Mode,
    },
    /// Disconnect the client and restore the normal screen mode
    Off,
    /// Print the stream state as JSON
    Status,
}

#[derive(Serialize)]
struct Status {
    active: bool,
    /// The mode whose unit is not inactive, e.g. 720p.
    mode: Option<&'static str>,
    /// systemd's ActiveState, e.g. activating or failed.
    state: String,
}

fn systemctl() -> Process {
    let mut command = Process::new("systemctl");
    command.arg("--user");
    command
}

fn state(mode: Mode) -> Result<String> {
    let output = systemctl()
        .args(["show", mode.unit(), "--property=ActiveState", "--value"])
        .output()
        .context("systemctl start failed")?;
    ensure!(output.status.success(), "cannot read {}", mode.unit());
    Ok(String::from_utf8_lossy(&output.stdout).trim().to_owned())
}

fn change(verb: &str, mode: Mode) -> Result<()> {
    let status = systemctl()
        .args([verb, mode.unit()])
        .status()
        .context("systemctl start failed")?;
    ensure!(
        status.success(),
        "systemctl --user {verb} {} failed",
        mode.unit()
    );
    Ok(())
}

fn status() -> Result<Status> {
    for mode in MODES {
        let state = state(mode)?;
        if state != "inactive" {
            return Ok(Status {
                active: state == "active",
                mode: Some(mode.name()),
                state,
            });
        }
    }
    Ok(Status {
        active: false,
        mode: None,
        state: "inactive".to_owned(),
    })
}

pub fn run(command: Command) -> Result<i32> {
    match command {
        Command::On { mode } => {
            // Only one mode runs at a time: the other's stop restores the screen
            // before this one's start applies its mode.
            for other in MODES.into_iter().filter(|other| *other != mode) {
                if state(other)? != "inactive" {
                    change("stop", other)?;
                }
            }
            change("start", mode)?;
        }
        Command::Off => {
            for mode in MODES {
                if state(mode)? != "inactive" {
                    change("stop", mode)?;
                    // Ends the client's session, which would go on without the mode.
                    // Its start limit (5 per 500 s) would refuse the sixth time.
                    for verb in ["reset-failed", "try-restart"] {
                        systemctl()
                            .args([verb, "sunshine.service"])
                            .status()
                            .context("systemctl start failed")?;
                    }
                }
            }
        }
        Command::Status => println!("{}", serde_json::to_string(&status()?)?),
    }
    Ok(0)
}
