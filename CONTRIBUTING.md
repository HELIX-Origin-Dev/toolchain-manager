# Contributing

1. Every built-in toolchain, IDE, SDK, runtime, compiler, database, or CLI MUST support **custom installation directory** AND **100% silent installation** (official silent `.exe`/`.msi` installer via `ResolveInstaller` for Standard mode, and/or pure `.zip` / silent portable-mode installer via `Resolve` for Portable mode). Self-extracting `.7z.exe` stubs and interactive installers are not accepted.
2. Write ONLY official Windows `App Paths` and documented official vendor `HKCU` keys with exact directory-boundary cleanup; request UAC elevation only when required by machine-scoped installers/uninstallers.
3. Run the modular test suite (`tests\RunTests.bat --all`, or launch `tests\RunTests.bat` for the interactive Test TUI) alongside `PSScriptAnalyzer` (0 Error findings) before opening a PR.
4. Never commit tokens, personal emails, logs, `backups\`, or machine-specific paths.

![Toolchain Manager Modular Test Suite Preview](docs/assets/tests-preview.png)
