# Portable Toolchain Manager

<p>
  <a href="https://portable-toolchain-manager.helix-origin.club/"><img src="https://img.shields.io/badge/Docs-mdBook-06b6d4?style=for-the-badge" alt="Documentation" height="28"></a>
  <a href="https://github.com/HELIX-Origin-Dev/portable-toolchain-manager/releases"><img src="https://img.shields.io/github/v/release/HELIX-Origin-Dev/portable-toolchain-manager?style=for-the-badge&amp;color=818cf8" alt="Latest Release" height="28"></a>
  <a href="https://github.com/HELIX-Origin-Dev/portable-toolchain-manager/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/HELIX-Origin-Dev/portable-toolchain-manager/ci.yml?style=for-the-badge&amp;label=CI" alt="CI Status" height="28"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-10b981?style=for-the-badge" alt="MIT License" height="28"></a>
</p>

![Portable Toolchain Manager Interactive TUI Preview](docs/assets/preview.png)

A unified, zero-Admin **PowerShell 7.x** interactive TUI and headless CLI manager for downloading, checksum-verifying, isolating, configuring, updating, and uninstalling **38+ portable Windows developer toolchains, IDEs, SDKs, compilers, and CLI tools** — strictly using **pure portable `.zip` archives** (zero SFX `.7z.exe` archives or native installers).

> **Note:** This repository includes both `README.md` (for GitHub) and `README.txt` (standalone quickstart for packaged release `.zip` archives).

---

## Highlights

- **Sleek Interactive PowerShell 7 TUI (`windows-utilities-menu` style):** Run `PortableToolchainManager.bat` for a compact, flicker-free keyboard-driven TUI (`↑/↓` navigation, `1`–`6` instant category hotkeys, `/` live search across all toolchains, `S` installed status dashboard, live `D` Dry-Run and `L` Log toggles).
- **Direct Headless CLI Automation:** Run `--list`, `--search <query>`, `--status [id]`, `--install <id>`, `--update <id|all>`, `--configure <id>`, `--uninstall <id>`, `--verify-zip <id>`, `--export`, and `--dry-run` directly without entering the TUI.
- **Strictly Pure Portable `.zip` Only (Zero SFX / Zero Installers):** Every built-in resolver and the download engine enforce pure `.zip` archives with PKZIP magic-byte verification (`50 4B 03 04`), Zip Slip directory-boundary protection, and official SHA-256 / SHA-512 checksum verification. Self-extracting `.7z.exe`, `.exe`, and `.msi` files are blocked.
- **100% Self-Contained `<InstallDir>\data\` Isolation:** Configures toolchain-specific `data\` folders and user-scoped environment variables (`DOTNET_ROOT`, `GOROOT`/`GOPATH`/`GOENV`, `PIP_CONFIG_FILE`, `NPM_CONFIG_PREFIX`, `GIT_CONFIG_GLOBAL`, `GH_CONFIG_DIR`, `JAVA_HOME`, `ZIG_GLOBAL_CACHE_DIR`, `UV_CACHE_DIR`, `FLUTTER_ROOT`, `GRADLE_USER_HOME`, `TF_PLUGIN_CACHE_DIR`, `HELM_*`, `XDG_*`, etc.) so caches and configs stay portable and preserved across updates.
- **Zero Administrator Required (Official Registry Keys Only):** Writes **only** official Windows `App Paths` (`HKCU\Software\Microsoft\Windows\CurrentVersion\App Paths\<exe>`) and documented official vendor HKCU keys (e.g., PEP 514 `HKCU\Software\Python\PythonCore\<tag>`, `HKCU\Software\Node.js`, `HKCU\Software\GitForWindows`) — never synthetic or invented registry keys — alongside User `PATH`, portable User environment variables, and optional Explorer context menus with exact directory-boundary cleanup.
- **Modular Per-Toolchain INI Configs & Profiles:** Core manager defaults live in `config\manager.ini`; each toolchain, IDE, and SDK has its own personal configuration file (`config\toolchains\<id>.ini`) and its own native opt-in profiles (`profiles\<id>\*.ini`) that render directly into native config files (`settings.json`, `pip.ini`, `npmrc`, `NuGet.Config`, `data\env`, `gitconfig`, `config.yml`, `php.ini`, `bunfig.toml`, `uv.toml`, `gradle.properties`, `ripgreprc`, etc.) with personal overrides always winning.
- **Pluggable Modular Catalog:** Built-in categories live under `src\toolchains\*.ps1`, with auto-discovered user drop-in packs under `src\toolchains\custom\*.ps1`.

---

## Toolchain Catalog (6 Categories · 38 Pure-ZIP Toolchains)

| # | Category | Included Pure-ZIP Toolchains, IDEs & SDKs |
|---|---|---|
| 1 | **Editors & IDEs** (`editors`) | `vscode`, `vscode-insiders`, `vscodium`, `neovim` |
| 2 | **Core Languages & SDKs** (`languages`) | `python`, `nodejs`, `dotnet`, `go`, `java` (Temurin), `pwsh`, `php` |
| 3 | **Modern Runtimes & SDKs** (`runtimes`) | `bun`, `deno`, `zig`, `uv`, `flutter` (& Dart) |
| 4 | **Compilers & Build Tools** (`compilers-build`) | `cmake`, `ninja`, `mingw` (WinLibs GCC), `maven`, `gradle` |
| 5 | **Git, VCS & DevOps** (`vcs-devops`) | `git` (MinGit ZIP), `git-busybox` (ZIP), `gh`, `terraform`, `opentofu`, `helm`, `rclone` |
| 6 | **CLI Power-Tools** (`cli-tools`) | `ripgrep`, `fd`, `bat`, `fzf`, `lazygit`, `starship`, `just`, `zoxide`, `delta`, `ffmpeg` |

---

## Requirements

- **OS:** Windows 10 / Windows 11 (`x64`, `arm64`, or `x86`)
- **Shell:** **PowerShell 7.x (`pwsh.exe`)** in `PATH`
  ```powershell
  winget install Microsoft.PowerShell
  ```

---

## Quick Start

```bat
PortableToolchainManager.bat                                :: Launch sleek interactive PowerShell 7 TUI
PortableToolchainManager.bat --list                         :: List all 6 categories and 38 toolchains
PortableToolchainManager.bat --search git                   :: Search toolchains by keyword or tag
PortableToolchainManager.bat --verify-zip go                :: Verify live official .zip URL & checksum
PortableToolchainManager.bat --install git --dry-run        :: Preview install with zero writes
PortableToolchainManager.bat --install go --preset privacy  :: Install Go + privacy env overrides
PortableToolchainManager.bat --update all --dry-run         :: Preview updates for all installed toolchains
PortableToolchainManager.bat --status                       :: View installed portable toolchains
PortableToolchainManager.bat --export                       :: Export installed manifest JSON
```

---

## Architecture

```text
{ROOT}\
├── PortableToolchainManager.bat   UTF-8 launcher -> src\menu.ps1
├── config\
│   ├── manager.ini                Core manager defaults (BaseInstallDir, DefaultArch, StrictZipOnly)
│   └── toolchains\<id>.ini        38 personal per-toolchain config files (always override profiles)
├── profiles\
│   ├── <id>\*.ini                 Per-toolchain opt-in native profiles (VS Code, Python, Node, .NET, Go, Git, gh, ...)
│   └── _bundles\*.ini             Optional multi-toolchain workstation bundles
├── logs\                          Daily timestamped logs (30-day rolling retention)
└── src\
    ├── menu.ps1                   Compact flicker-free TUI & headless CLI dispatcher
    ├── toolchains\                Auto-discovered pure-ZIP toolchain category packs (+ custom\)
    ├── core\                      config, config-apply, resolvers, catalog, lifecycle, ui-helpers
    ├── utility\                   filesystem (ZIP-only + Zip Slip guard), path, registry (official HKCU only)
    └── event\                     logger, progress
```

---

## Documentation

**Published Documentation Site (mdBook):** https://portable-toolchain-manager.helix-origin.club/

- [Getting Started](docs/user/getting-started.md) · [Configuration & Profiles](docs/user/configuration.md) · [CLI Reference](docs/user/cli-reference.md) · [Troubleshooting](docs/user/troubleshooting.md)
- [Architecture](docs/developer/architecture.md) · [Adding Custom Toolchains](docs/developer/extending.md) · [Release Packaging](docs/developer/release-packaging.md)
- [Changelog](CHANGELOG.md) · [Roadmap](ROADMAP.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Privacy](PRIVACY.md) · [Support](SUPPORT.md) · [License (MIT)](LICENSE)
