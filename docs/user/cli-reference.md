# CLI Reference

```bat
PortableToolchainManager.bat                                    :: Interactive TUI
PortableToolchainManager.bat --list                             :: List all categories & toolchains
PortableToolchainManager.bat --search <query>                   :: Search by ID, name, category, or tag
PortableToolchainManager.bat --status [id]                      :: Show installed status
PortableToolchainManager.bat --verify-zip <id> [--arch <a]      :: Verify live upstream .zip & hash
PortableToolchainManager.bat --install <id> [options]           :: Install portable .zip
PortableToolchainManager.bat --update <id|all> [options]        :: In-place update (preserves data\)
PortableToolchainManager.bat --configure <id> [options]         :: Apply config\toolchains\<id>.ini, profiles, PATH & Official HKCU Reg
PortableToolchainManager.bat --profiles [id]                    :: List per-toolchain opt-in profiles (profiles\<id>\*.ini)
PortableToolchainManager.bat --uninstall <id> [--registry-only] :: Cleanly remove toolchain
PortableToolchainManager.bat --export [path]                    :: Export installed manifest JSON
PortableToolchainManager.bat --help                             :: Show CLI help
```

Common flags: `--version <v>`, `--arch <x64|arm64|x86>`, `--dir <path>`, `--preset <names>`, `--add-context-menu`, `--registry-only`, `--dry-run`, `--force`, `--no-pause`, `--log [path]`.
