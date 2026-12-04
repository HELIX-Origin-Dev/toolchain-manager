# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.4.0] - 2026-12-03

### Added

- **Universal Host-to-Portable Migration & Deduplication (`src\core\migration.ps1`):** Added `--migrate <id>`, `--dedupe`, and interactive TUI `[0] Migrate & Dedupe` to migrate existing host installations into clean Portable installs and remove duplicate installs safely.
- **Format-Aware Config Merging & Path Repair:** Expanded `Get-HostConfigMigrationRules` across 15+ additional toolchains (plus `ruby` and `bun` package capture), added `Merge-MigratedConfigFile` (`JSON`/`JSONC`, `INI`/`TOML`, `XML`, `KV`, `YAML`), `Set-MigratedToolchainRequiredFields`, moved sibling executable/folder path repair, and `Protect-PortableSshPrivateKeys` NTFS ACL lockdown for migrated SSH private keys.
- **`SHA3-256` & Python SPDX Checksum Verification:** Added `SHA3-256` verification (`Get-FileSha3_256`, `Test-FileChecksum -Algorithm`) alongside `SHA-256`/`SHA-512`, wired Python Standard `.spdx.json` `SHA-256` verification (`Resolve-PythonSpdxSha256`), and added official upstream checksums for SQLite CLI tools (`SHA3-256` from CSV), PostgreSQL EDB EXE/ZIP sidecars (`SHA-256`), and MongoDB MSI sidecars (`SHA-256`), plus an explicit `--skip-verify` opt-out flag.
- **Repository Automation Workflows:** Added PR labeler/automation, issue triage, and stale workflows under `.github\workflows\`.

### Changed

- Hardened catalog loading in `src\core\catalog.ps1` (`-Strict` validation rejecting malformed packs plus duplicate category/toolchain ID detection) and extended architecture guards across `src\core\resolvers.ps1` so unsupported `arm64`/`x86` requests fail explicitly instead of silently falling back to `x64` assets.
- Upgraded MSI/EXE/ZIP discovery and verification in `src\core\discovery.ps1` and `src\core\lifecycle.ps1` with strict target directory safety (`Resolve-PtmSafeDirectoryPath`, `Assert-ManagedToolchainDestructiveTarget` with sibling-container protection), opt-in `Program Files` child payload cleanup, and interactive confirmation on CLI `--uninstall` (`--force` bypasses only the confirmation prompt).
- Pinned GitHub Actions workflow actions to full 40-character commit SHAs across `.github\workflows\`, switched `pr-automation.yml` to `pull_request` with a same-repo guard, updated `check-endpoints.yml` to prefer `PAT_TOKEN`, and replaced brittle fixed file-count / release-stage assertions with content-verified checks.

### Fixed

- Resolved `BinSubDirs` parent installation roots (such as `VSCode\bin`) during multi-source discovery via `Resolve-ToolchainRootFromPathSegment` in `src\core\discovery.ps1`.
- Resolved explicit PowerShell 7 (`pwsh.exe`) executables in `ToolchainManager.bat` and `tests\RunTests.bat` (supporting `$env:PWSH_EXE`, `PATH`, and standard installation paths cleanly).
- Stripped unquoted inline `#` comments in `config\manager.ini` and structured `.ini` parsers (`src\core\config.ps1`) while preserving quoted values.
- Aligned `docs\CNAME` with `book.toml` (`toolchain-manager.helix-origin.club`), added Markdown `#heading-slug` anchor validation and CLI/README mode-badge sync checks, documented `--verify-zip` and `--skip-verify` in `README.txt` and `docs\user\cli-reference.md`, honored `-Tag` filtering and stable live-suite detection in `tests\Run-Tests.ps1` / `tests\helpers\TestHarness.ps1`, and fixed the `actions/deploy-pages` commit SHA in `.github\workflows\pages.yml`.

### Security

- Enforced fail-closed checksum verification in `src\core\lifecycle.ps1` when `VerifyChecksum = true` (default) and an upstream release omits a supported checksum, requiring explicit `--skip-verify` opt-out.
- Removed the hardcoded PostgreSQL installer password (`postgres`) in favor of `PTM_POSTGRES_SUPERUSER_PASSWORD` (expanded only at execution and redacted in logs and `--dry-run` previews).
- Locked down NTFS permissions on migrated SSH private keys (`Protect-PortableSshPrivateKeys`) so OpenSSH accepts portable keys cleanly on non-system drives.

### Breaking changes

- Unattended Standard `postgresql` installs now require setting `PTM_POSTGRES_SUPERUSER_PASSWORD` in the environment; the previous hardcoded `postgres` default has been removed.
- Downloads whose upstream vendor does not publish a supported checksum (`SHA-256`, `SHA-512`, or `SHA3-256`) now fail closed by default instead of proceeding with a warning (for example, `android-sdk` whose upstream manifest publishes only SHA-1); pass `--skip-verify` explicitly to override.

## [0.3.0] - 2026-12-03

### Added
- **Dual-Mode Engine (Official Silent Installer First + Optional Portable Mode):**
  - Default `standard` mode (`--mode standard`, `--standard`, TUI `M` toggle) uses official vendor silent installers (`.exe` / `.msi`) targeting the user-chosen installation directory across 22 built-in toolchains (`vs-community`, `vs-buildtools`, `vscode`, `vscode-insiders`, `vscodium`, `neovim`, `python`, `nodejs`, `go`, `java`, `rust`, `ruby`, `llvm`, `cmake`, `git`, `gh`, `fzf`, `starship`, `postgresql`, `mariadb`, `mongodb`, `ollama`) with PE/MSI header verification, official SHA-256/SHA-512 checksum checks, and automatic UAC elevation only when required.
  - Optional `portable` mode (`--mode portable`, `--portable`, TUI `M` toggle, or `InstallMode = portable` in `config\toolchains\<id>.ini`) keeps self-contained `<InstallDir>\data\` isolation via pure `.zip` archives or silent portable-mode installers (`rustup-init.exe`) across 47 portable-capable toolchains. Toolchains without a portable distribution (`STD-ONLY`) cleanly omit portable mode; standalone `.zip`-only upstream tools install cleanly in Portable mode.
- **Expanded Catalog (8 Categories · 51 Toolchains):**
  - Added **Category 7: Databases & SQL Engines** (`src\toolchains\07_databases.ps1`): **PostgreSQL** (`STD+PORT`), **MariaDB** (`STD+PORT`), **MongoDB Community Server** (`STD+PORT`), **SQLite CLI Tools** (`PORTABLE`), and **DuckDB CLI** (`PORTABLE`).
  - Added **Category 8: Local AI & LLM Runtimes** (`src\toolchains\08_ai_llm.ps1`): **Ollama** (`STD+PORT`), **llama.cpp** (`PORTABLE`), and **whisper.cpp** (`PORTABLE`).
  - Added **LLVM / Clang** (`llvm`, official silent MSI), **Ruby + DevKit** (`ruby`, official silent RubyInstaller2), and **Android SDK Command-Line Tools** (`android-sdk`, official Google ZIP), each with modular `config\toolchains\<id>.ini` and `profiles\<id>\*.ini`.
- **Modular Test Suite with Interactive TUI & CLI (`tests\RunTests.bat` / `tests\Run-Tests.ps1`):** Split tests into 7 auto-discovered modular suites under `tests\suites\` (`01_SyntaxAndDocs`, `02_CatalogAndModes`, `03_AssetsAndFiles`, `04_ConfigAndRegistry`, `05_DiscoveryAndMigration`, `06_CliDispatch`, `07_LiveEndpoints`) backed by a shared `tests\helpers\TestHarness.ps1` that supports both Pester 5 (`--pester` in CI) and zero-dependency native PowerShell 7 execution locally, with an interactive Test TUI and full CLI flags (`--list`, `--all`, `--suite`, `--live`, `--verbose`).
- **Prompt-Ready Empty Default Configs & Install/Uninstall Verification:** Left `BaseInstallDir`, `DefaultInstallMode`, and `DefaultArch` blank in `config\manager.ini` so interactive TUI prompts work out of the box (with OS arch auto-detection and `%LOCALAPPDATA%\Toolchains` CLI fallback); scoped managed HKCU registry writes to Portable mode (letting official installers own registry keys in Standard mode) and added `Test-ToolchainInstallVerification` & `Test-ToolchainUninstallVerification`.
- **Visual Studio Support (`vs-community` & `vs-buildtools`):** Silent custom-directory installs via Microsoft's official release channel (`https://aka.ms/vs/17/release/channel`, `vs_Setup.exe` + SHA-256, `--installPath`, `--cachePath`, `--sharedPath`) with modular `[Workloads]` INI configs (`config\toolchains\vs-*.ini`) and workload profiles (`desktop-cpp`, `desktop-dotnet`, `web-net`, `game-cpp`, `cpp-tools`, `dotnet-build`, `web-build`) plus silent Visual Studio Installer uninstallation.
- **Rust (`rust` via `rustup-init.exe`):** Official silent `rustup-init.exe` with mandatory SHA-256 verification supporting both Standard (`{install_dir}\rustup` & `{install_dir}\cargo`) and Portable (`{data_dir}\rustup` & `{data_dir}\cargo`) modes, plus `config\toolchains\rust.ini` and `profiles\rust\*.ini`.
- **Universal Multi-Source Discovery & Uninstaller (`src\core\discovery.ps1`):** Detects and removes **any** existing installation of a selected toolchain — Managed/Portable installs, Windows MSI/EXE installers (`HKCU`, `HKLM`, `WOW6432Node`), Visual Studio Installer instances, Winget, Scoop, Chocolatey, and external `PATH` binaries — with explicit `UninstallMatch` metadata across all 51 built-in toolchains, interactive TUI picker (`[9]`), enhanced `--status [id]`, and `--portable-only`.
- **Optional Config Backup & Path-Remapping Migration (`src\core\migration.ps1`):** `--save-config`, `--restore-config`, and `--reinstall-packages` preserve internal configs, SSH keys, and rc files into git-ignored `backups\<id>\<timestamp>\data\`, strictly exclude heavy package folders (`node_modules`, `venvs`, `extensions`, caches), record lightweight `packages-manifest.json` for clean native package reinstallation, and automatically remap embedded absolute paths (`\`, `\\`, `/`) on restore.
- **Node.js Optional Native Build Tools (`--with-optional-tools`):** Mirrors the official Node.js installer's optional build tools step by installing companion `python`, `cmake`, `ninja`, and `mingw` and wiring `python=<python.exe>` into `npmrc` for `node-gyp`.
- New `--verify-pkg <id>` CLI option (alongside `--verify-zip <id>`), `--mode <standard|portable>`, `--standard`, `--portable`, and live TUI `M` mode toggle with `STD+PORT` / `STD-ONLY` / `PORTABLE` capability badges.

### Changed
- Rebranded the application, repository (`HELIX-Origin-Dev/toolchain-manager`), documentation portal (`https://toolchain-manager.helix-origin.club/`), CLI launcher (`ToolchainManager.bat`), and modular test suite (`tests\RunTests.bat` / `tests\Run-Tests.ps1`) from **Portable Toolchain Manager** to **Toolchain Manager** to reflect official silent custom-directory installation as the primary experience with optional Portable mode.
- Aligned `src\utility\filesystem.ps1`, `src\core\config.ps1`, `config\manager.ini`, and `src\core\resolvers.ps1` to treat verified official silent `.exe` and `.msi` installers as first-class Standard-mode assets while continuing to block unsupported `.7z.exe` SFX stubs and non-silent installers.

### Fixed
- Prevented `src\core\config-apply.ps1` and `src\core\migration.ps1` from creating `<InstallDir>\data\` during Standard-mode installs, preserving native host configuration paths (`%APPDATA%\Code\User\settings.json`, etc.).
- Deduplicated Windows ARP entries ahead of folder scans in `src\core\discovery.ps1` so Standard custom-directory installs always invoke their official vendor uninstaller cleanly.
- Recognized `StandardCheckExe` across `src\core\lifecycle.ps1`, `src\core\discovery.ps1`, `src\utility\registry.ps1`, and `src\core\migration.ps1` for toolchains with distinct Standard-mode binary paths (`rust`, `fzf`, `starship`).
- Added `-IncludePrerelease` support for `llama.cpp` and `whisper.cpp` rolling GitHub releases and enforced `https://` URLs in `Resolve-MariaDbRelease`.
- Standardized `ToolchainManager.bat` and `tests\RunTests.bat` to pure ASCII with Windows CRLF line endings so `cmd.exe` never misparses UTF-8 punctuation or LF batches.

### Security
- Enforced strict asset-type and magic-byte verification across both modes: PE (`MZ`) / MSI OLE header checks for verified Standard silent installers, PKZIP magic-byte checks and Zip Slip directory-boundary validation for Portable `.zip` archives, and continued rejection of `.7z.exe` SFX stubs and non-silent installers.
- Scoped managed HKCU registry writes strictly to Portable mode with exact directory-boundary checks on cleanup, plus post-install and post-uninstall verification.

### Breaking changes
- Replaced `PortableToolchainManager.bat` with `ToolchainManager.bat` and replaced `tests\PortableToolchainManager.Tests.ps1` with `tests\RunTests.bat` / `tests\Run-Tests.ps1`. Update scripts, shortcuts, or automation invoking the launcher or test runner accordingly.
- Repository and documentation site moved from `HELIX-Origin-Dev/portable-toolchain-manager` (`https://portable-toolchain-manager.helix-origin.club/`) to `HELIX-Origin-Dev/toolchain-manager` (`https://toolchain-manager.helix-origin.club/`).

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

[Unreleased]: https://github.com/HELIX-Origin-Dev/toolchain-manager/compare/v0.4.0...HEAD
[0.4.0]: https://github.com/HELIX-Origin-Dev/toolchain-manager/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/HELIX-Origin-Dev/toolchain-manager/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/HELIX-Origin-Dev/toolchain-manager/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/HELIX-Origin-Dev/toolchain-manager/releases/tag/v0.1.0
