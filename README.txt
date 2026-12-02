================================================================================
PORTABLE TOOLCHAIN MANAGER — QUICKSTART (Windows / PowerShell 7.x)
================================================================================

Unified, zero-Admin PowerShell 7.x interactive TUI & headless CLI manager for
38+ portable Windows developer toolchains, IDEs, SDKs, compilers & CLI tools.
Strictly uses pure portable .zip archives (zero SFX .7z.exe or installers).

REQUIREMENTS
------------
- Windows 10 or Windows 11 (x64, arm64, or x86)
- PowerShell 7.x (pwsh.exe) in PATH:
    winget install Microsoft.PowerShell

QUICK START
-----------
  PortableToolchainManager.bat                                (Interactive TUI)
  PortableToolchainManager.bat --list                         (List all toolchains)
  PortableToolchainManager.bat --search <query>               (Search catalog)
  PortableToolchainManager.bat --verify-zip <id>              (Check live .zip)
  PortableToolchainManager.bat --install <id> [--dry-run]     (Install pure .zip)
  PortableToolchainManager.bat --update <id|all> [--dry-run]  (Update, keep data\)
  PortableToolchainManager.bat --profiles [id]                (List per-tool profiles)
  PortableToolchainManager.bat --status [id]                  (Show status)
  PortableToolchainManager.bat --uninstall <id> [--registry-only]
  PortableToolchainManager.bat --help

TUI SHORTCUTS
-------------
  Up / Down : Move selection          Enter : Open category / manage toolchain
  1 - 6     : Jump to category        /     : Live search across all toolchains
  S         : Installed status        D     : Toggle Dry-Run preview mode
  L         : Toggle diagnostic log   Q     : Quit

CONFIGURATION & PLUGINS
-----------------------
  config\manager.ini            BaseInstallDir (default D:\CLI), arch & defaults
  config\toolchains\<id>.ini    Personal per-toolchain settings (always win)
  profiles\<id>\*.ini           Per-toolchain opt-in native profiles
  profiles\_bundles\*.ini       Optional multi-toolchain workstation bundles
  src\toolchains\custom\        Drop-in custom portable .zip toolchain packs

DOCUMENTATION
-------------
  Docs : https://portable-toolchain-manager.helix-origin.club/
  Repo : https://github.com/HELIX-Origin-Dev/portable-toolchain-manager
================================================================================
