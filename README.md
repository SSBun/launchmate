# LaunchMate

English | [简体中文](README.zh-CN.md)

LaunchMate is a small macOS CLI for creating and managing user `launchd` timer and login tasks.

## Features

- Run a command at a fixed interval such as `15m`, `1h`, or `1d`.
- Run a command when its user LaunchAgent is loaded, including at login.
- List, run, enable, disable, and remove LaunchMate-managed tasks.
- Refuse to manage untracked, modified, or symlinked task definitions.

LaunchMate only manages the current user's LaunchAgents. It does not create system LaunchDaemons or require root access.

## Requirements

- macOS 13 or later
- Swift 6.2 toolchain when building from source

## Install

With mise:

```sh
mise use -g github:SSBun/launchmate@0.1.0
```

Or install from the repository root:

```sh
./install.sh
```

The script builds a release binary, installs it to `~/.local/bin/launchmate`, and verifies the installed command. To use another directory:

```sh
LAUNCHMATE_INSTALL_DIR="$HOME/bin" ./install.sh
```

## Build

```sh
swift build -c release
export PATH="$PWD/.build/release:$PATH"
launchmate --help
```

The `PATH` change applies to the current shell session and makes the commands below directly runnable.

## Usage

Create an hourly timer:

```sh
launchmate timer add speedtest-report --every 1h -- /path/to/report-speedtest
```

Supported interval suffixes are `s`, `m`, `h`, and `d`.

Create a login task:

```sh
launchmate startup add my-service -- /path/to/program --serve
```

`startup add` bootstraps the LaunchAgent immediately. Because it uses `RunAtLoad`, the command may run when added as well as when loaded at a later login.

Manage tasks:

```sh
launchmate list
launchmate run speedtest-report
launchmate disable speedtest-report
launchmate enable speedtest-report
launchmate remove speedtest-report
```

Task names may contain letters, numbers, hyphens, and underscores.

## Storage and safety

LaunchMate writes task definitions to:

```text
~/Library/LaunchAgents/dev.launchmate.<name>.plist
```

It records ownership metadata in:

```text
~/Library/Application Support/LaunchMate/managed-tasks.json
```

Lifecycle commands require the recorded label, path, plist label, file type, and content hash to match. Tasks changed outside LaunchMate become read-only to the CLI.

## Exit codes

| Code | Meaning |
| ---: | --- |
| `0` | Success |
| `2` | Invalid command or input |
| `4` | Safety check rejected the operation |
| `5` | `launchctl`, filesystem, or manifest operation failed |

## Development

```sh
swift test
```

See [CHANGELOG.md](CHANGELOG.md) for changes. The current version is `0.1.0`.

## License

LaunchMate is available under the [MIT License](LICENSE).
