# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.2.0] - 2026-12-02

### Changed
- Improved portable installation detection in `Get-ToolchainInstallDir` (`src\core\lifecycle.ps1`) to recognize existing non-system portable installs registered in `HKCU` `App Paths` that contain a portable `data\` folder (even before `toolchain-portable.json` is written), while continuing to ignore system directories (`C:\Windows`, `C:\Program Files*`).
- Updated `profiles\_bundles\dev-essentials.ini`, documentation, TUI preview (`docs\assets\preview.png`), social preview (`.github\social-preview.png`), and `tests\PortableToolchainManager.Tests.ps1` to reflect the 37 built-in pure-ZIP toolchains.

### Removed
- Removed the redundant `pwsh` (PowerShell 7) catalog entry (`src\toolchains\02_languages.ps1`), its personal config (`config\toolchains\pwsh.ini`), and its opt-in profiles (`profiles\pwsh\`) because PowerShell 7.0+ is already a hard runtime prerequisite to launch Portable Toolchain Manager.

### Breaking changes
- Removed the `pwsh` toolchain ID from the built-in catalog; headless CLI invocations targeting `pwsh` (e.g. `--install pwsh`, `--configure pwsh`, `--profiles pwsh`) are no longer supported.

## [0.1.0] - 2026-12-02

### Added
- Unified **Portable Toolchain Manager** consolidating portable Windows IDEs, languages, SDKs, runtimes, compilers, build tools, VCS/DevOps CLIs, and developer power-tools into one modular PowerShell 7.x repository.
- Compact, flicker-free PowerShell 7 TUI (`src\menu.ps1`) modeled on `windows-utilities-menu` (`↑/↓`, `1`–`6` category hotkeys, `/` live search, `S` status view, live `D` Dry-Run and `L` Log toggles) plus full headless CLI flags (`PortableToolchainManager.bat`).
- 38 built-in pure-ZIP portable toolchains across 6 auto-discovered category modules (`src\toolchains\01_editors.ps1` through `06_cli_tools.ps1`) plus drop-in custom plugin support (`src\toolchains\custom\*.ps1`).
- Modular INI configuration folder architecture (`config\manager.ini`, 38 per-toolchain personal configs under `config\toolchains\<id>.ini`, 76 per-toolchain native opt-in profiles under `profiles\<id>\*.ini`, and `profiles\_bundles\*.ini`) with native config applicators (`src\core\config-apply.ps1`) and personal-always-wins precedence.
- Zero-Admin official-only HKCU registry integration (strictly Windows `App Paths` and documented official vendor keys such as PEP 514 `PythonCore`, `Node.js`, and `GitForWindows` — zero synthetic keys), User `PATH` wiring, `<InstallDir>\data\` isolation, in-place updates preserving `data\`, JSON manifest export, mdBook documentation, and Pester 5 test suite.

### Security
- Enforced strict **pure portable `.zip`-only allowlisting** (`Test-PortableZipUrl`, `Assert-PortableZipAsset`, and `Test-FileIsPkZip` magic-byte guard) blocking `.7z.exe` SFX archives and `.exe`/`.msi` installers.
- Verified downloaded archives against official SHA-256 / SHA-512 upstream checksums and enforced Zip Slip directory-boundary checks during extraction.
- Enforced exact directory-boundary matching on HKCU registry, User `PATH`, and User environment cleanup.

[Unreleased]: https://github.com/HELIX-Origin-Dev/portable-toolchain-manager/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/HELIX-Origin-Dev/portable-toolchain-manager/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/HELIX-Origin-Dev/portable-toolchain-manager/releases/tag/v0.1.0
