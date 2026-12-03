# Portable Toolchain Manager

![Portable Toolchain Manager Interactive TUI Preview](assets/preview.png)

Welcome to the documentation for **Portable Toolchain Manager** — one unified, zero-Admin PowerShell 7.x TUI and headless CLI for **37+ portable Windows developer toolchains, IDEs, SDKs, compilers, and CLI power-tools**.

## Core Principles

- **Strictly Pure Portable `.zip` Archives Only:** Never downloads or runs `.7z.exe` SFX archives or `.exe`/`.msi` installers. Verifies PKZIP magic bytes (`50 4B 03 04`) and official SHA-256 / SHA-512 checksums.
- **Sleek Keyboard-Driven TUI:** Built on the flicker-free PowerShell 7 TUI architecture from `windows-utilities-menu` (`↑/↓`, `1`–`6` hotkeys, `/` live search, `D` Dry-Run preview, `L` Log toggle).
- **100% Isolated `data\` Folders:** Every toolchain stores configs, caches, and user tools under `<InstallDir>\data\` and preserves them across in-place updates.
- **Zero-Admin Reversible Cleanup:** Strictly scoped to user directories, User `PATH`, User environment variables, and `HKCU`.

## Quick Links

- [Getting started](user/getting-started.md)
- [Configuration & profiles](user/configuration.md)
- [CLI reference](user/cli-reference.md)
- [Architecture](developer/architecture.md)
- [Adding custom toolchains](developer/extending.md)
