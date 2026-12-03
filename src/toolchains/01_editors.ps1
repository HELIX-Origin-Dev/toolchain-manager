# ==============================================================================
# Category 1: Editors & IDEs (Official Silent Installers + Optional Portable)
# ==============================================================================

return @{
    MenuKey     = '1'
    CategoryId  = 'editors'
    Name        = 'Editors & IDEs'
    Description = 'Visual Studio Community, VS Code, VS Code Insiders, VSCodium, Neovim'
    Toolchains  = @(
        @{
            Id                = 'vs-community'
            Aliases           = @('vs', 'visualstudio', 'vs2022')
            Name              = 'Visual Studio Community'
            Summary           = 'Official Microsoft Visual Studio IDE (silent custom installPath, cachePath & [Workloads])'
            FolderName        = 'VisualStudio'
            CheckExe          = 'Common7\IDE\devenv.exe'
            BinSubDirs        = @('Common7\IDE', 'Common7\Tools')
            AppPathExes       = @('Common7\IDE\devenv.exe')
            DataSubDirs       = @('cache', 'shared')
            StripSingleTopDir = $false
            Tags              = @('ide', 'visualstudio', 'microsoft', 'cpp', 'dotnet', 'csharp', 'workloads')
            UninstallMatch    = @{
                DisplayNames = @('^Visual Studio Community\b')
                WingetIds    = @('Microsoft.VisualStudio.2022.Community')
                ScoopNames   = @()
                ChocoNames   = @('visualstudio2022community')
            }
            ResolveInstaller  = { param([string]$Version, [string]$Arch) Resolve-VisualStudioRelease -Product 'Community' -Version $Version -Arch $Arch }
        },
        @{
            Id                = 'vscode'
            Aliases           = @('code')
            Name              = 'Visual Studio Code'
            Summary           = 'Official User Setup silent installer + optional Portable Mode ZIP (SHA-256)'
            FolderName        = 'VSCode'
            CheckExe          = 'Code.exe'
            BinSubDirs        = @('bin')
            AppPathExes       = @('Code.exe')
            DataSubDirs       = @('user-data', 'extensions', 'tmp')
            StripSingleTopDir = $false
            Tags              = @('editor', 'ide', 'microsoft', 'portable-mode')
            UninstallMatch    = @{
                DisplayNames = @('^Microsoft Visual Studio Code(\s+\(User\)|\s*$)')
                ExcludeNames = @('Insiders')
                WingetIds    = @('Microsoft.VisualStudioCode')
                ScoopNames   = @('vscode')
                ChocoNames   = @('vscode')
            }
            ResolveInstaller  = { param([string]$Version, [string]$Arch) Resolve-VsCodeInstallerRelease -Channel 'stable' -Arch $Arch }
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-VsCodeZipRelease -Channel 'stable' -Arch $Arch }
        },
        @{
            Id                = 'vscode-insiders'
            Aliases           = @('code-insiders')
            Name              = 'VS Code Insiders'
            Summary           = 'Official Insiders User Setup silent installer + optional Portable ZIP (SHA-256)'
            FolderName        = 'VSCode-Insiders'
            CheckExe          = 'Code - Insiders.exe'
            BinSubDirs        = @('bin')
            AppPathExes       = @('Code - Insiders.exe')
            DataSubDirs       = @('user-data', 'extensions', 'tmp')
            StripSingleTopDir = $false
            Tags              = @('editor', 'ide', 'insiders', 'nightly')
            UninstallMatch    = @{
                DisplayNames = @('^Microsoft Visual Studio Code Insiders')
                WingetIds    = @('Microsoft.VisualStudioCode.Insiders')
                ScoopNames   = @('vscode-insiders')
                ChocoNames   = @('vscode-insiders')
            }
            ResolveInstaller  = { param([string]$Version, [string]$Arch) Resolve-VsCodeInstallerRelease -Channel 'insiders' -Arch $Arch }
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-VsCodeZipRelease -Channel 'insiders' -Arch $Arch }
        },
        @{
            Id                = 'vscodium'
            Aliases           = @('codium')
            Name              = 'VSCodium'
            Summary           = 'Telemetry-free FOSS VS Code (User Setup silent installer + optional Portable ZIP)'
            FolderName        = 'VSCodium'
            CheckExe          = 'VSCodium.exe'
            BinSubDirs        = @('bin')
            AppPathExes       = @('VSCodium.exe')
            DataSubDirs       = @('user-data', 'extensions', 'tmp')
            StripSingleTopDir = $false
            Tags              = @('editor', 'ide', 'privacy', 'foss')
            UninstallMatch    = @{
                DisplayNames = @('^VSCodium\b')
                WingetIds    = @('VSCodium.VSCodium')
                ScoopNames   = @('vscodium')
                ChocoNames   = @('vscodium')
            }
            ResolveInstaller  = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubInstallerRelease -Repo 'VSCodium/vscodium' -Version $Version -Arch $Arch `
                    -SilentArgs '/VERYSILENT /NORESTART /MERGETASKS=!runcode,addtopath /DIR="{install_dir}"' `
                    -RequiresAdmin $false -AssetPatterns @{
                        x64   = '^VSCodiumUserSetup-x64-[0-9.]+\.exe$'
                        arm64 = '^VSCodiumUserSetup-arm64-[0-9.]+\.exe$'
                    }
            }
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
            Summary           = 'Hyperextensible Vim-based terminal editor (official MSI + optional Portable ZIP)'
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
            UninstallMatch    = @{
                DisplayNames = @('^Neovim\b')
                WingetIds    = @('Neovim.Neovim')
                ScoopNames   = @('neovim')
                ChocoNames   = @('neovim')
            }
            ResolveInstaller  = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubInstallerRelease -Repo 'neovim/neovim' -Version $Version -Arch $Arch `
                    -SilentArgs '/i "{installer}" /qn /norestart INSTALLDIR="{install_dir}"' `
                    -RequiresAdmin $true -AssetPatterns @{
                        x64   = '^nvim-win64\.msi$'
                        arm64 = '^nvim-win-arm64\.msi$'
                    }
            }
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
