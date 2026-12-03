# ==============================================================================
# Category 6: Developer CLI Power-Tools (Official Installers + Portable ZIPs)
# ==============================================================================

return @{
    MenuKey     = '6'
    CategoryId  = 'cli-tools'
    Name        = 'CLI Power-Tools'
    Description = 'ripgrep, fd, bat, fzf, lazygit, starship, just, zoxide, delta, FFmpeg'
    Toolchains  = @(
        @{
            Id                = 'ripgrep'
            Aliases           = @('rg')
            Name              = 'ripgrep (rg)'
            Summary           = 'Blazing-fast recursive regex search tool (official Windows ZIP)'
            FolderName        = 'ripgrep'
            CheckExe          = 'rg.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('rg.exe')
            DataSubDirs       = @()
            PortableEnv       = [ordered]@{
                RIPGREP_CONFIG_PATH = '{data_dir}\ripgreprc'
            }
            StripSingleTopDir = $true
            Tags              = @('search', 'grep', 'rg', 'rust', 'cli')
            UninstallMatch    = @{ DisplayNames = @('^ripgrep\b'); WingetIds = @('BurntSushi.ripgrep.MSVC', 'BurntSushi.ripgrep.GNU'); ScoopNames = @('ripgrep'); ChocoNames = @('ripgrep') }
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'BurntSushi/ripgrep' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64   = '^ripgrep-[0-9.]+-x86_64-pc-windows-msvc\.zip$'
                    arm64 = '^ripgrep-[0-9.]+-aarch64-pc-windows-msvc\.zip$'
                }
            }
        },
        @{
            Id                = 'fd'
            Aliases           = @('fd-find')
            Name              = 'fd (Fast Find)'
            Summary           = 'Fast user-friendly alternative to find (official Windows ZIP)'
            FolderName        = 'fd'
            CheckExe          = 'fd.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('fd.exe')
            DataSubDirs       = @()
            StripSingleTopDir = $true
            Tags              = @('find', 'search', 'fd', 'rust', 'cli')
            UninstallMatch    = @{ DisplayNames = @('^fd\b'); WingetIds = @('sharkdp.fd'); ScoopNames = @('fd'); ChocoNames = @('fd') }
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'sharkdp/fd' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64   = '^fd-v[0-9.]+-x86_64-pc-windows-msvc\.zip$'
                    arm64 = '^fd-v[0-9.]+-aarch64-pc-windows-msvc\.zip$'
                }
            }
        },
        @{
            Id                = 'bat'
            Aliases           = @('batcat')
            Name              = 'bat (Syntax Cat)'
            Summary           = 'cat clone with syntax highlighting & Git integration (Windows ZIP)'
            FolderName        = 'bat'
            CheckExe          = 'bat.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('bat.exe')
            DataSubDirs       = @('config', 'cache')
            PortableEnv       = [ordered]@{
                BAT_CONFIG_DIR = '{data_dir}\config'
                BAT_CACHE_DIR  = '{data_dir}\cache'
            }
            StripSingleTopDir = $true
            Tags              = @('cat', 'viewer', 'bat', 'rust', 'cli')
            UninstallMatch    = @{ DisplayNames = @('^bat\b'); WingetIds = @('sharkdp.bat'); ScoopNames = @('bat'); ChocoNames = @('bat') }
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'sharkdp/bat' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64 = '^bat-v[0-9.]+-x86_64-pc-windows-msvc\.zip$'
                }
            }
        },
        @{
            Id                = 'fzf'
            Aliases           = @()
            Name              = 'fzf (Fuzzy Finder)'
            Summary           = 'Interactive fuzzy finder (official MSI + optional Portable ZIP + checksums.txt)'
            FolderName        = 'fzf'
            CheckExe          = 'fzf.exe'
            StandardCheckExe  = 'bin\fzf.exe'
            BinSubDirs        = @('.')
            StandardBinSubDirs = @('bin')
            AppPathExes       = @('fzf.exe')
            DataSubDirs       = @()
            StripSingleTopDir = $true
            Tags              = @('fuzzy', 'search', 'fzf', 'go', 'cli')
            UninstallMatch    = @{ DisplayNames = @('^fzf\b'); WingetIds = @('junegunn.fzf'); ScoopNames = @('fzf'); ChocoNames = @('fzf') }
            ResolveInstaller  = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubInstallerRelease -Repo 'junegunn/fzf' -Version $Version -Arch $Arch `
                    -SilentArgs '/i "{installer}" /qn /norestart APPLICATIONFOLDER="{install_dir}"' `
                    -RequiresAdmin $true -AssetPatterns @{
                        x64   = '^fzf-[0-9.]+-windows_amd64\.msi$'
                        arm64 = '^fzf-[0-9.]+-windows_arm64\.msi$'
                    }
            }
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'junegunn/fzf' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64   = '^fzf-[0-9.]+-windows_amd64\.zip$'
                    arm64 = '^fzf-[0-9.]+-windows_arm64\.zip$'
                }
            }
        },
        @{
            Id                = 'lazygit'
            Aliases           = @('lg')
            Name              = 'lazygit'
            Summary           = 'Terminal UI for Git workflows (official Windows ZIP + checksums)'
            FolderName        = 'lazygit'
            CheckExe          = 'lazygit.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('lazygit.exe')
            DataSubDirs       = @('config')
            PortableEnv       = [ordered]@{
                LG_CONFIG_FILE = '{data_dir}\config\config.yml'
            }
            StripSingleTopDir = $true
            Tags              = @('git', 'tui', 'lazygit', 'cli')
            UninstallMatch    = @{ DisplayNames = @('^lazygit\b'); WingetIds = @('JesseDuffield.lazygit'); ScoopNames = @('lazygit'); ChocoNames = @('lazygit') }
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'jesseduffield/lazygit' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64   = '^lazygit_[0-9.]+_windows_x86_64\.zip$'
                    arm64 = '^lazygit_[0-9.]+_windows_arm64\.zip$'
                }
            }
        },
        @{
            Id                = 'starship'
            Aliases           = @()
            Name              = 'Starship Prompt'
            Summary           = 'Fast cross-shell prompt (official MSI + optional Portable ZIP + .sha256)'
            FolderName        = 'Starship'
            CheckExe          = 'starship.exe'
            StandardCheckExe  = 'bin\starship.exe'
            BinSubDirs        = @('.')
            StandardBinSubDirs = @('bin')
            AppPathExes       = @('starship.exe')
            DataSubDirs       = @('config', 'cache')
            PortableEnv       = [ordered]@{
                STARSHIP_CONFIG = '{data_dir}\config\starship.toml'
                STARSHIP_CACHE  = '{data_dir}\cache'
            }
            StripSingleTopDir = $true
            Tags              = @('prompt', 'shell', 'starship', 'rust', 'cli')
            UninstallMatch    = @{ DisplayNames = @('^Starship\b'); WingetIds = @('Starship.Starship'); ScoopNames = @('starship'); ChocoNames = @('starship') }
            ResolveInstaller  = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubInstallerRelease -Repo 'starship/starship' -Version $Version -Arch $Arch `
                    -SilentArgs '/i "{installer}" /qn /norestart APPLICATIONFOLDER="{install_dir}"' `
                    -RequiresAdmin $true -AssetPatterns @{
                        x64   = '^starship-x86_64-pc-windows-msvc\.msi$'
                        arm64 = '^starship-aarch64-pc-windows-msvc\.msi$'
                        x86   = '^starship-i686-pc-windows-msvc\.msi$'
                    }
            }
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'starship/starship' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64   = '^starship-x86_64-pc-windows-msvc\.zip$'
                    arm64 = '^starship-aarch64-pc-windows-msvc\.zip$'
                }
            }
        },
        @{
            Id                = 'just'
            Aliases           = @('justfile')
            Name              = 'just (Command Runner)'
            Summary           = 'Modern project task runner (official Windows ZIP + SHA-256)'
            FolderName        = 'just'
            CheckExe          = 'just.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('just.exe')
            DataSubDirs       = @()
            StripSingleTopDir = $true
            Tags              = @('runner', 'make', 'tasks', 'just', 'rust')
            UninstallMatch    = @{ DisplayNames = @('^just\b'); WingetIds = @('Casey.Just'); ScoopNames = @('just'); ChocoNames = @('just') }
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'casey/just' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64   = '^just-[0-9.]+-x86_64-pc-windows-msvc\.zip$'
                    arm64 = '^just-[0-9.]+-aarch64-pc-windows-msvc\.zip$'
                }
            }
        },
        @{
            Id                = 'zoxide'
            Aliases           = @('z')
            Name              = 'zoxide (Smart cd)'
            Summary           = 'Smarter cd command for PowerShell & terminals (official ZIP)'
            FolderName        = 'zoxide'
            CheckExe          = 'zoxide.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('zoxide.exe')
            DataSubDirs       = @('db')
            PortableEnv       = [ordered]@{
                _ZO_DATA_DIR = '{data_dir}\db'
            }
            StripSingleTopDir = $true
            Tags              = @('cd', 'navigation', 'zoxide', 'shell', 'rust')
            UninstallMatch    = @{ DisplayNames = @('^zoxide\b'); WingetIds = @('ajeetdsouza.zoxide'); ScoopNames = @('zoxide'); ChocoNames = @('zoxide') }
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'ajeetdsouza/zoxide' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64   = '^zoxide-[0-9.]+-x86_64-pc-windows-msvc\.zip$'
                    arm64 = '^zoxide-[0-9.]+-aarch64-pc-windows-msvc\.zip$'
                }
            }
        },
        @{
            Id                = 'delta'
            Aliases           = @('git-delta')
            Name              = 'git-delta (Diff Viewer)'
            Summary           = 'Syntax-highlighting pager for git & diff output (official ZIP)'
            FolderName        = 'delta'
            CheckExe          = 'delta.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('delta.exe')
            DataSubDirs       = @()
            StripSingleTopDir = $true
            Tags              = @('git', 'diff', 'pager', 'delta', 'rust')
            UninstallMatch    = @{ DisplayNames = @('^(git-delta|delta)\b'); WingetIds = @('dandavison.delta'); ScoopNames = @('delta'); ChocoNames = @('delta') }
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'dandavison/delta' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64 = '^delta-[0-9.]+-x86_64-pc-windows-msvc\.zip$'
                }
            }
        },
        @{
            Id                = 'ffmpeg'
            Aliases           = @('ffprobe', 'ffplay')
            Name              = 'FFmpeg (Essentials ZIP)'
            Summary           = 'Official Gyan.dev FFmpeg release essentials ZIP + SHA-256'
            FolderName        = 'FFmpeg'
            CheckExe          = 'bin\ffmpeg.exe'
            BinSubDirs        = @('bin')
            AppPathExes       = @('bin\ffmpeg.exe', 'bin\ffprobe.exe')
            DataSubDirs       = @('presets')
            StripSingleTopDir = $true
            Tags              = @('media', 'video', 'audio', 'ffmpeg', 'cli')
            UninstallMatch    = @{ DisplayNames = @('^FFmpeg\b'); WingetIds = @('Gyan.FFmpeg', 'Gyan.FFmpeg.Essentials', 'BtbN.FFmpeg.GPL'); ScoopNames = @('ffmpeg'); ChocoNames = @('ffmpeg') }
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-FfmpegZipRelease -Variant 'essentials' -Arch $Arch }
        }
    )
}
