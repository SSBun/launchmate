# Changelog

All notable changes to LaunchMate will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and released versions will follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.1.0] - 2026-07-24

### Added

- Fixed-interval user LaunchAgents with `timer add`.
- Login user LaunchAgents with `startup add`.
- Commands to list, run, enable, disable, and remove managed tasks.
- One-command source installer with post-install verification.
- Swift Package Manager build support for macOS 13 and later.

### Security

- Provenance checks for task names, labels, plist paths, plist labels, file types, symbolic links, and content hashes.
- Failure-safe rollback for task creation and removal operations.

### License

- Released under the MIT License.

[Unreleased]: https://github.com/SSBun/launchmate/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/SSBun/launchmate/releases/tag/v0.1.0
