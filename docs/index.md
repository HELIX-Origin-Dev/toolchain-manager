# Toolchain Manager

![Toolchain Manager Interactive TUI Preview](assets/preview.png)

Welcome to the documentation for **Toolchain Manager** — one unified PowerShell 7.x TUI and headless CLI for **51+ Windows developer toolchains, IDEs, SDKs, runtimes, compilers, databases, local AI/LLM engines, and CLI power-tools** with complete directory control and 100% silent installs.

## Core Principles

- **Official Silent Installer First + Optional Portable Mode:** Defaults to official vendor silent `.exe`/`.msi` installers targeting your chosen directory (`standard` mode), with an optional self-contained `<InstallDir>\data\` `portable` mode (`--portable` or TUI `M` toggle) for toolchains that publish portable `.zip` or portable-mode distributions.
- **Custom Directory & Silent Execution Mandatory:** Every supported toolchain honors your target installation directory and runs silently without interactive wizard prompts, verifying PE/MSI or PKZIP headers and official SHA-256/SHA-512 checksums.
- **Universal Uninstaller & Safe Config Migration:** Discovers and removes Managed/Portable, Windows MSI/EXE, Visual Studio Installer, Winget, Scoop, Chocolatey, and external `PATH` copies, with optional config/SSH backup, embedded path remapping, and `packages-manifest.json` package reinstallation (never copying `node_modules` or `venvs`).
- **Sleek Keyboard-Driven TUI:** Flicker-free PowerShell 7 TUI (`↑/↓`, `1`–`8` hotkeys, `/` live search, `M` Mode toggle, `S` status, `D` Dry-Run preview, `L` Log toggle).

## Quick Links

- [Getting started](user/getting-started.md)
- [Configuration & profiles](user/configuration.md)
- [CLI reference](user/cli-reference.md)
- [Architecture](developer/architecture.md)
- [Adding custom toolchains](developer/extending.md)
