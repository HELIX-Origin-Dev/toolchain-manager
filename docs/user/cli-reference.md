# CLI Reference

```bat
ToolchainManager.bat                                    :: Interactive TUI ('/' search, 'M' mode toggle)
ToolchainManager.bat --list                             :: List all categories, toolchains & supported modes
ToolchainManager.bat --search <query>                   :: Search by ID, name, category, or tag
ToolchainManager.bat --status [id]                      :: Show ALL detected installs (Managed, System, Winget, Scoop, Choco)
ToolchainManager.bat --verify-pkg <id> [--mode <m>]     :: Verify live upstream installer/package & checksum
ToolchainManager.bat --verify-zip <id> [--arch <a>]     :: Verify live upstream portable .zip & checksum
ToolchainManager.bat --install <id> [options]           :: Install silently to custom dir (Standard default; --portable optional)
ToolchainManager.bat --update <id|all> [options]        :: Update existing installs (preserves data\ in portable mode)
ToolchainManager.bat --configure <id> [options]         :: Apply config\toolchains\<id>.ini, profiles, PATH & Official HKCU Reg
ToolchainManager.bat --profiles [id]                    :: List per-toolchain opt-in profiles (profiles\<id>\*.ini)
ToolchainManager.bat --uninstall <id> [options]         :: Find & uninstall ANY existing install (Managed, MSI/EXE, Winget, Scoop, Choco)
ToolchainManager.bat --export [path]                    :: Export installed manifest JSON
ToolchainManager.bat --help                             :: Show CLI help
```

Common flags: `--mode <standard|portable>`, `--standard`, `--portable`, `--version <v>`, `--arch <x64|arm64|x86>`, `--dir <path>`, `--preset <names>`, `--add-context-menu`, `--with-optional-tools`, `--save-config`, `--restore-config`, `--reinstall-packages`, `--portable-only`, `--registry-only`, `--dry-run`, `--force`, `--no-pause`, `--log [path]`.
