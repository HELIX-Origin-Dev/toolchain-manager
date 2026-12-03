================================================================================
TOOLCHAIN MANAGER — QUICKSTART (Windows / PowerShell 7.x)
================================================================================

Unified PowerShell 7.x interactive TUI & headless CLI manager for 51+ Windows
developer toolchains, IDEs, SDKs, compilers, databases, AI/LLM runtimes & CLIs.
- Default (Standard Mode): Official silent installer to your chosen directory.
- Optional (Portable Mode): Self-contained <InstallDir>\data\ .zip / portable mode.
- Universal Uninstaller: Detects & removes Managed, MSI/EXE, Winget, Scoop & Choco.

REQUIREMENTS
------------
- Windows 10 or Windows 11 (x64, arm64, or x86)
- PowerShell 7.x (pwsh.exe) in PATH:
    winget install Microsoft.PowerShell

QUICK START
-----------
  ToolchainManager.bat                                (Interactive TUI)
  ToolchainManager.bat --list                         (List all toolchains & modes)
  ToolchainManager.bat --search <query>               (Search catalog)
  ToolchainManager.bat --verify-pkg <id>              (Verify live installer/pkg)
  ToolchainManager.bat --verify-zip <id>              (Verify live portable .zip)
  ToolchainManager.bat --install <id> [--dir <path>]  (Standard silent installer)
  ToolchainManager.bat --install <id> --portable      (Optional Portable mode)
  ToolchainManager.bat --migrate <id> --dir <path>    (Migrate, update paths & dedupe)
  ToolchainManager.bat --install <id> --skip-verify   (Opt out if upstream omits hash)
  ToolchainManager.bat --update <id|all> [--dry-run]  (Update existing installs)
  ToolchainManager.bat --profiles [id]                (List per-tool profiles)
  ToolchainManager.bat --status [id]                  (Show ALL detected installs)
  ToolchainManager.bat --uninstall <id> [--save-config] [--portable-only]
  ToolchainManager.bat --help

TUI SHORTCUTS
-------------
  Up / Down : Move selection          Enter : Open category / manage toolchain
  1 - 8     : Jump to category        /     : Live search across all toolchains
  M         : Toggle Standard/Portable S    : Installed status across all sources
  D         : Toggle Dry-Run preview  L     : Toggle diagnostic log
  Q         : Quit

CONFIGURATION & PLUGINS
-----------------------
  config\manager.ini            BaseInstallDir, DefaultInstallMode (standard|portable), arch
  config\toolchains\<id>.ini    Personal per-toolchain settings & [Workloads] (always win)
  profiles\<id>\*.ini           Per-toolchain opt-in native profiles
  profiles\_bundles\*.ini       Optional multi-toolchain workstation bundles
  src\toolchains\custom\        Drop-in custom toolchain packs

DOCUMENTATION
-------------
  Docs : https://toolchain-manager.helix-origin.club/
  Repo : https://github.com/HELIX-Origin-Dev/toolchain-manager
================================================================================
