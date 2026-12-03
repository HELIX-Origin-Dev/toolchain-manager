# Architecture

**Toolchain Manager** combines a strict 4-layer acyclic PowerShell 7.x core with a modular pluggable toolchain catalog and a flicker-free TUI engine:

```mermaid
flowchart TD
    TUI["Entrypoint: ToolchainManager.bat -> src/menu.ps1<br/>Interactive TUI (windows-utilities-menu style) & Headless CLI"]
    CAT["Catalog & Lifecycle: catalog.ps1 · discovery.ps1 · migration.ps1 · lifecycle.ps1 · resolvers.ps1 · config.ps1 · config-apply.ps1"]
    PACKS["Pluggable Packs: src/toolchains/01..08_*.ps1 + custom/*.ps1 · config/toolchains/*.ini · profiles/<id>/*.ini"]
    UTIL["Utilities: filesystem.ps1 (PE/MSI + PKZIP + Zip Slip) · path.ps1 · registry.ps1 (Official HKCU Only)"]
    EVT["Events: logger.ps1 · progress.ps1"]

    TUI --> CAT
    CAT --> PACKS
    CAT --> UTIL
    CAT --> EVT
    UTIL --> EVT
```
