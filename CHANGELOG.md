# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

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

[Unreleased]: https://github.com/HELIX-Origin-Dev/portable-toolchain-manager/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/HELIX-Origin-Dev/portable-toolchain-manager/releases/tag/v0.1.0
