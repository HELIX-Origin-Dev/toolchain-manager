# ==============================================================================
# Category 1: Editors & IDEs (100% Pure Portable .zip Archives)
# ==============================================================================

return @{
    MenuKey     = '1'
    CategoryId  = 'editors'
    Name        = 'Editors & IDEs'
    Description = 'VS Code, VS Code Insiders, VSCodium, Neovim'
    Toolchains  = @(
        @{
            Id                = 'vscode'
            Aliases           = @('code')
            Name              = 'Visual Studio Code'
            Summary           = 'Portable Mode VS Code (official win32 archive ZIP + SHA-256)'
            FolderName        = 'VSCode'
            CheckExe          = 'Code.exe'
            BinSubDirs        = @('bin')
            AppPathExes       = @('Code.exe')
            DataSubDirs       = @('user-data', 'extensions', 'tmp')
            StripSingleTopDir = $false
            Tags              = @('editor', 'ide', 'microsoft', 'portable-mode')
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-VsCodeZipRelease -Channel 'stable' -Arch $Arch }
        },
        @{
            Id                = 'vscode-insiders'
            Aliases           = @('code-insiders')
            Name              = 'VS Code Insiders'
            Summary           = 'Portable Mode VS Code Insiders nightly ZIP + SHA-256'
            FolderName        = 'VSCode-Insiders'
            CheckExe          = 'Code - Insiders.exe'
            BinSubDirs        = @('bin')
            AppPathExes       = @('Code - Insiders.exe')
            DataSubDirs       = @('user-data', 'extensions', 'tmp')
            StripSingleTopDir = $false
            Tags              = @('editor', 'ide', 'insiders', 'nightly')
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-VsCodeZipRelease -Channel 'insiders' -Arch $Arch }
        },
        @{
            Id                = 'vscodium'
            Aliases           = @('codium')
            Name              = 'VSCodium'
            Summary           = 'Telemetry-free FOSS VS Code build (official ZIP + SHA-256)'
            FolderName        = 'VSCodium'
            CheckExe          = 'VSCodium.exe'
            BinSubDirs        = @('bin')
            AppPathExes       = @('VSCodium.exe')
            DataSubDirs       = @('user-data', 'extensions', 'tmp')
            StripSingleTopDir = $false
            Tags              = @('editor', 'ide', 'privacy', 'foss')
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'VSCodium/vscodium' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64   = '^VSCodium-win32-x64-[0-9.]+\.zip$'
                    arm64 = '^VSCodium-win32-arm64-[0-9.]+\.zip$'
                }
            }
        },
        @{
            Id                = 'neovim'
            Aliases           = @('nvim')
            Name              = 'Neovim'
            Summary           = 'Hyperextensible Vim-based terminal editor (win64 ZIP + SHA-256)'
            FolderName        = 'Neovim'
            CheckExe          = 'bin\nvim.exe'
            BinSubDirs        = @('bin')
            AppPathExes       = @('bin\nvim.exe')
            DataSubDirs       = @('config', 'data', 'state', 'cache')
            PortableEnv       = [ordered]@{
                XDG_CONFIG_HOME = '{data_dir}\config'
                XDG_DATA_HOME   = '{data_dir}\data'
                XDG_STATE_HOME  = '{data_dir}\state'
                XDG_CACHE_HOME  = '{data_dir}\cache'
            }
            StripSingleTopDir = $true
            Tags              = @('editor', 'vim', 'terminal', 'tui')
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'neovim/neovim' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64   = '^nvim-win64\.zip$'
                    arm64 = '^nvim-win-arm64\.zip$'
                }
            }
        }
    )
}
