# Getting Started

## Prerequisites

- **Windows 10 / Windows 11** (`x64`, `arm64`, or `x86`)
- **PowerShell 7.x (`pwsh.exe`)** in `PATH`:
  ```powershell
  winget install Microsoft.PowerShell
  ```

## Interactive TUI Mode

Double-click or run `ToolchainManager.bat`:

- Use `↑/↓` or `1`–`8` to open a toolchain category.
- Press `/` from anywhere to filter all 51+ toolchains live.
- Press `M` to toggle between **Standard** (official silent installer to custom directory) and **Portable** (`<InstallDir>\data\` isolated mode).
- Press `S` to view all detected installations across Managed, System, Winget, Scoop, and Chocolatey.
- Press `D` to toggle **Dry-Run** mode (preview download URLs, silent arguments, checksums, PATH, and env vars with zero writes).
- Press `Enter` on any toolchain to Install, Update, Configure, Apply Profiles/Workloads, Verify Live Package, or Uninstall ANY existing installation.

## Headless CLI Mode

```bat
ToolchainManager.bat --list
ToolchainManager.bat --verify-pkg go
ToolchainManager.bat --install git --dir D:\tools\Git --dry-run
ToolchainManager.bat --install git --portable --dir D:\tools\Git --dry-run
ToolchainManager.bat --install vs-buildtools --preset cpp-tools --dry-run
ToolchainManager.bat --update all --dry-run
```
