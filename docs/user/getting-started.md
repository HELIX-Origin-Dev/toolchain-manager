# Getting Started

## Prerequisites

- **Windows 10 / Windows 11** (`x64`, `arm64`, or `x86`)
- **PowerShell 7.x (`pwsh.exe`)** in `PATH`:
  ```powershell
  winget install Microsoft.PowerShell
  ```

## Interactive TUI Mode

Double-click or run `PortableToolchainManager.bat`:

- Use `↑/↓` or `1`–`6` to open a toolchain category.
- Press `/` from anywhere to filter all 37+ toolchains live.
- Press `S` to view all installed portable toolchains.
- Press `D` to toggle **Dry-Run** mode (preview download URLs, checksums, PATH, and env vars with zero writes).
- Press `Enter` on any toolchain to Install, Update (preserving `data\`), Configure, Verify Live `.zip`, or Uninstall.

## Headless CLI Mode

```bat
PortableToolchainManager.bat --list
PortableToolchainManager.bat --verify-zip go
PortableToolchainManager.bat --install git --dry-run
PortableToolchainManager.bat --install go --preset privacy
PortableToolchainManager.bat --update all
```
