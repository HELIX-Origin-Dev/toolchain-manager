# Toolchain Manager

<p>
  <a href="https://toolchain-manager.helix-origin.club/"><img src="https://img.shields.io/badge/Docs-mdBook-06b6d4?style=for-the-badge" alt="Documentation" height="28"></a>
  <a href="https://github.com/HELIX-Origin-Dev/toolchain-manager/releases"><img src="https://img.shields.io/github/v/release/HELIX-Origin-Dev/toolchain-manager?style=for-the-badge&amp;color=818cf8" alt="Latest Release" height="28"></a>
  <a href="https://github.com/HELIX-Origin-Dev/toolchain-manager/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/HELIX-Origin-Dev/toolchain-manager/ci.yml?style=for-the-badge&amp;label=CI" alt="CI Status" height="28"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-10b981?style=for-the-badge" alt="MIT License" height="28"></a>
</p>

![Toolchain Manager Interactive TUI Preview](docs/assets/preview.png)

A unified **PowerShell 7.x** interactive TUI and headless CLI manager giving you **complete control** over **51+ Windows developer toolchains, IDEs, SDKs, runtimes, compilers, databases, local AI/LLM engines, and CLI tools** — defaulting to **official silent installers targeting your chosen directory**, with an **optional Portable mode** (`<InstallDir>\data\` isolated `.zip` / portable-mode installs), universal uninstallation across every Windows install source, and safe config migration.

> **Note:** This repository includes both `README.md` (for GitHub) and `README.txt` (standalone quickstart for packaged release `.zip` archives).

---

## Highlights

- **Custom Directory + 100% Silent Installation Everywhere:** Every supported toolchain, IDE, SDK, compiler, or CLI enforces two mandatory guarantees: (1) full user control over the target installation directory (`BaseInstallDir`, `--dir`, or per-toolchain `InstallDir`), and (2) 100% silent unattended installation.
- **Official Silent Installer First + Optional Portable Mode:**
  - **Standard Mode (Default — `--mode standard`):** Uses the vendor's official Windows `.exe` / `.msi` silent installer targeting your chosen directory (`Visual Studio Community`, `Visual Studio Build Tools`, `VS Code`, `VS Code Insiders`, `VSCodium`, `Neovim`, `Python`, `Node.js`, `Go`, `Eclipse Temurin Java`, `Rust`, `CMake`, `Git for Windows`, `GitHub CLI`, `fzf`, `Starship`) with Windows PE/MSI header checks, official SHA-256/SHA-512 verification, and automatic UAC elevation only when required by machine-scoped installers.
  - **Portable Mode (Optional — `--portable` or TUI `M` toggle):** Self-contained `<InstallDir>\data\` isolated mode using official pure `.zip` archives (PKZIP magic-byte checks + Zip Slip protection + SHA-256/SHA-512) or silent portable-mode installers (e.g., Rust `rustup-init.exe -y --no-modify-path`). Toolchains without a portable distribution expose Standard silent installation only; standalone `.zip`-only upstream tools install cleanly in Portable mode.
- **Visual Studio Support (`vs-community` & `vs-buildtools`):** Silent custom-directory Visual Studio installation (`--installPath`, `--cachePath`, `--sharedPath`) via Microsoft's official release channel (`vs_Setup.exe` + SHA-256) with modular `[Workloads]` INI profiles (`desktop-cpp`, `desktop-dotnet`, `web-net`, `game-cpp`, `cpp-tools`, `dotnet-build`, `web-build`).
- **Sleek Interactive PowerShell 7 TUI (`windows-utilities-menu` style):** Run `ToolchainManager.bat` for a compact, flicker-free keyboard-driven TUI (`↑/↓` navigation, `1`–`8` instant category hotkeys, `/` live search across all toolchains, live `M` Mode toggle between `STANDARD` and `PORTABLE`, `S` installed status dashboard, live `D` Dry-Run and `L` Log toggles).
- **Direct Headless CLI Automation:** Run `--list`, `--search <query>`, `--status [id]`, `--profiles [id]`, `--install <id>`, `--migrate <id>`, `--update <id|all>`, `--configure <id>`, `--uninstall <id>`, `--verify-pkg <id>`, `--verify-zip <id>`, `--export`, `--mode <standard|portable>`, `--standard`, `--portable`, `--dedupe`, `--skip-verify`, and `--dry-run` directly without entering the TUI.
- **Universal Uninstaller + Safe Config Migration:** Uninstall discovers **every** existing copy of a selected toolchain (Managed/Portable, Windows MSI/EXE, Visual Studio Installer, Winget, Scoop, Chocolatey, external `PATH`), optionally backs up internal configs & SSH keys into `backups\<id>\` while **excluding** heavy package directories (`node_modules`, `venvs`, `extensions`, caches), captures a lightweight `packages-manifest.json` for clean native reinstallation, and automatically remaps embedded absolute paths on restore (`--save-config`, `--restore-config`, `--reinstall-packages`).
- **Node.js Optional Native Build Tools (`--with-optional-tools`):** Mirrors the official Node.js installer's optional native build tools step by installing companion `python`, `cmake`, `ninja`, and `mingw` and wiring `python=<python.exe>` into `npmrc` for `node-gyp`.
- **Official Registry Keys Only:** Writes **only** official Windows `App Paths` (`HKCU\Software\Microsoft\Windows\CurrentVersion\App Paths\<exe>`) and documented official vendor HKCU keys (PEP 514 `PythonCore`, `Node.js`, `GitForWindows`) — never synthetic or invented registry keys — with exact directory-boundary cleanup.
- **Modular Per-Toolchain INI Configs & Profiles:** Core defaults live in `config\manager.ini`; each toolchain has its own personal configuration file (`config\toolchains\<id>.ini`) and native opt-in profiles (`profiles\<id>\*.ini`) with personal overrides always winning.
- **Pluggable Modular Catalog:** Built-in categories live under `src\toolchains\*.ps1`, with auto-discovered user drop-in packs under `src\toolchains\custom\*.ps1`.

---

## Toolchain Catalog (8 Categories · 51 Toolchains)

| # | Category | Included Toolchains, IDEs, SDKs, Databases & AI Runtimes |
|---|---|---|
| 1 | **Editors & IDEs** (`editors`) | `vs-community` *(Std)*, `vscode` *(Std+Port)*, `vscode-insiders` *(Std+Port)*, `vscodium` *(Std+Port)*, `neovim` *(Std+Port)* |
| 2 | **Core Languages & SDKs** (`languages`) | `python` *(Std+Port)*, `nodejs` *(Std+Port)*, `dotnet` *(Port)*, `go` *(Std+Port)*, `rust` *(Std+Port)*, `java` *(Std+Port)*, `php` *(Port)*, `ruby` *(Std)* |
| 3 | **Modern Runtimes & SDKs** (`runtimes`) | `bun`, `deno`, `zig`, `uv`, `flutter` (& Dart), `android-sdk` *(Port)* |
| 4 | **Compilers & Build Tools** (`compilers-build`) | `vs-buildtools` *(Std)*, `llvm` (Clang/LLD) *(Std)*, `cmake` *(Std+Port)*, `ninja`, `mingw` (WinLibs GCC), `maven`, `gradle` |
| 5 | **Git, VCS & DevOps** (`vcs-devops`) | `git` *(Std+Port)*, `git-busybox` *(Port)*, `gh` *(Std+Port)*, `terraform`, `opentofu`, `helm`, `rclone` |
| 6 | **CLI Power-Tools** (`cli-tools`) | `ripgrep`, `fd`, `bat`, `fzf` *(Std+Port)*, `lazygit`, `starship` *(Std+Port)*, `just`, `zoxide`, `delta`, `ffmpeg` |
| 7 | **Databases & SQL Engines** (`databases`) | `postgresql` *(Std+Port)*, `mariadb` *(Std+Port)*, `mongodb` *(Std+Port)*, `sqlite` *(Port)*, `duckdb` *(Port)* |
| 8 | **Local AI & LLM Runtimes** (`ai-llm`) | `ollama` *(Std+Port)*, `llamacpp` *(Port)*, `whispercpp` *(Port)* |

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
ToolchainManager.bat                                                      :: Launch interactive PowerShell 7 TUI
ToolchainManager.bat --list                                               :: List all 8 categories, 51 toolchains & supported modes
ToolchainManager.bat --install vscode --dir D:\tools\VSCode --dry-run     :: Preview Standard silent installer to custom dir
ToolchainManager.bat --install vscode --portable --dir D:\tools\VSCode --dry-run :: Preview optional Portable mode (.zip + data\)
ToolchainManager.bat --install vs-buildtools --preset cpp-tools --dry-run :: Preview silent Visual Studio Build Tools + C++ workload
ToolchainManager.bat --install nodejs --with-optional-tools --dry-run     :: Preview Node.js + native addon build tools
ToolchainManager.bat --migrate gh --dir D:\tools\GitHubCLI --dry-run      :: Preview migration (configs, path repair & auto-dedupe)
ToolchainManager.bat --uninstall git --save-config --dry-run              :: Preview universal uninstall + safe config/SSH backup
ToolchainManager.bat --verify-pkg python                                  :: Verify live official installer URL & metadata
ToolchainManager.bat --verify-zip vscode                                  :: Verify live official portable .zip URL & SHA-256
ToolchainManager.bat --status                                             :: Detect ALL installations (Managed, System, Winget, Scoop, Choco)
```

---

## Modular Test Suite (TUI & CLI)

![Toolchain Manager Modular Test Suite Preview](docs/assets/tests-preview.png)

Drop any `*.Tests.ps1` suite under `tests\suites\` and run locally with zero external dependencies (or via Pester 5 in CI):

```bat
tests\RunTests.bat                    :: Launch interactive PowerShell 7 Test Suite TUI
tests\RunTests.bat --all              :: Run all 6 offline/unit suites (01–06)
tests\RunTests.bat --suite catalog    :: Run specific suite(s) by name or number
tests\RunTests.bat --all --live       :: Run all suites including live upstream endpoint checks
tests\RunTests.bat --all --pester     :: Run via Pester 5 engine (used by GitHub Actions CI)
```

---

## Architecture

```text
{ROOT}\
├── ToolchainManager.bat           UTF-8 launcher -> src\menu.ps1
├── config\
│   ├── manager.ini                Core manager defaults (BaseInstallDir, DefaultInstallMode, DefaultArch)
│   └── toolchains\<id>.ini        51 personal per-toolchain config files (always override profiles)
├── profiles\
│   ├── <id>\*.ini                 Per-toolchain opt-in native profiles (incl. VS [Workloads])
│   └── _bundles\*.ini             Optional multi-toolchain workstation bundles
├── backups\                       Git-ignored config/SSH backups & packages-manifest.json
├── logs\                          Daily timestamped logs (30-day rolling retention)
└── src\
    ├── menu.ps1                   Compact flicker-free TUI (M mode toggle) & headless CLI dispatcher
    ├── toolchains\                Auto-discovered toolchain category packs (+ custom\)
    ├── core\                      config, config-apply, discovery, migration, resolvers, catalog, lifecycle, ui-helpers
    ├── utility\                   filesystem (PE/MSI + PKZIP verification + Zip Slip guard), path, registry (official HKCU only)
    └── event\                     logger, progress
```

---

## Documentation

**Published Documentation Site (mdBook):** https://toolchain-manager.helix-origin.club/

- [Getting Started](docs/user/getting-started.md) · [Configuration & Profiles](docs/user/configuration.md) · [CLI Reference](docs/user/cli-reference.md) · [Troubleshooting](docs/user/troubleshooting.md)
- [Architecture](docs/developer/architecture.md) · [Adding Custom Toolchains](docs/developer/extending.md) · [Release Packaging](docs/developer/release-packaging.md)
- [Changelog](CHANGELOG.md) · [Roadmap](ROADMAP.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Privacy](PRIVACY.md) · [Support](SUPPORT.md) · [License (MIT)](LICENSE)
