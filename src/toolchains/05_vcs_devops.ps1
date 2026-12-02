# ==============================================================================
# Category 5: Git, VCS & DevOps CLIs (100% Pure Portable .zip Archives)
# ==============================================================================

return @{
    MenuKey     = '5'
    CategoryId  = 'vcs-devops'
    Name        = 'Git, VCS & DevOps'
    Description = 'Git (MinGit ZIP), GitHub CLI, Terraform, OpenTofu, Helm, Rclone'
    Toolchains  = @(
        @{
            Id                = 'git'
            Aliases           = @('mingit', 'git-for-windows')
            Name              = 'Git for Windows (MinGit ZIP)'
            Summary           = 'Pure .zip Git for Windows (no SFX!) + SHA-256 & isolated gitconfig'
            FolderName        = 'Git'
            CheckExe          = 'cmd\git.exe'
            BinSubDirs        = @('cmd')
            AppPathExes       = @('cmd\git.exe')
            DataSubDirs       = @('home', 'ssh', 'gnupg', 'cache')
            PortableEnv       = [ordered]@{
                GIT_PORTABLE_ROOT   = '{install_dir}'
                GIT_CONFIG_GLOBAL   = '{data_dir}\gitconfig'
                GIT_CONFIG_NOSYSTEM = '1'
                GIT_ATTR_NOSYSTEM   = '1'
            }
            PortableFlagEnv   = @{ GIT_CONFIG_NOSYSTEM = '1'; GIT_ATTR_NOSYSTEM = '1' }
            StripSingleTopDir = $false
            Tags              = @('git', 'vcs', 'scm', 'mingit', 'zip')
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'git-for-windows/git' -Version $Version -Arch $Arch -ParseBodySha256Table -AssetPatterns @{
                    x64   = '^MinGit-[0-9.]+-64-bit\.zip$'
                    arm64 = '^MinGit-[0-9.]+-arm64\.zip$'
                    x86   = '^MinGit-[0-9.]+-32-bit\.zip$'
                }
            }
            OfficialRegistryHook = {
                param([string]$InstallDir, [string]$Version, [string]$Arch)
                Set-OfficialSoftwareRegistryKey -SubKey "Software\GitForWindows" -Values ([ordered]@{
                    InstallPath    = $InstallDir
                    CurrentVersion = $Version
                })
            }
            PostInstall       = {
                param([string]$InstallDir, [hashtable]$Release)
                $GitCfg = Join-Path $InstallDir 'data\gitconfig'
                $Ignore = Join-Path $InstallDir 'data\gitignore_global'
                if (-not (Test-Path -LiteralPath $Ignore -PathType Leaf)) {
                    "# Portable Global Git Ignore`nThumbs.db`nDesktop.ini`n.DS_Store`n" | Set-Content -LiteralPath $Ignore -Encoding UTF8
                }
                if (-not (Test-Path -LiteralPath $GitCfg -PathType Leaf)) {
                    $Slash = $Ignore -replace '\\', '/'
                    "[init]`n`tdefaultBranch = main`n[core]`n`tlongpaths = true`n`texcludesFile = $Slash`n" | Set-Content -LiteralPath $GitCfg -Encoding UTF8
                }
            }
        },
        @{
            Id                = 'git-busybox'
            Aliases           = @('mingit-busybox')
            Name              = 'Git BusyBox (Compact ZIP)'
            Summary           = 'Ultra-compact MinGit BusyBox pure .zip + SHA-256 & isolated config'
            FolderName        = 'Git-BusyBox'
            CheckExe          = 'cmd\git.exe'
            BinSubDirs        = @('cmd')
            AppPathExes       = @('cmd\git.exe')
            DataSubDirs       = @('home', 'ssh')
            PortableEnv       = [ordered]@{
                GIT_PORTABLE_ROOT   = '{install_dir}'
                GIT_CONFIG_GLOBAL   = '{data_dir}\gitconfig'
                GIT_CONFIG_NOSYSTEM = '1'
                GIT_ATTR_NOSYSTEM   = '1'
            }
            PortableFlagEnv   = @{ GIT_CONFIG_NOSYSTEM = '1'; GIT_ATTR_NOSYSTEM = '1' }
            StripSingleTopDir = $false
            Tags              = @('git', 'vcs', 'compact', 'busybox', 'zip')
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'git-for-windows/git' -Version $Version -Arch $Arch -ParseBodySha256Table -AssetPatterns @{
                    x64   = '^MinGit-[0-9.]+-busybox-64-bit\.zip$'
                    arm64 = '^MinGit-[0-9.]+-busybox-arm64\.zip$'
                    x86   = '^MinGit-[0-9.]+-busybox-32-bit\.zip$'
                }
            }
        },
        @{
            Id                = 'gh'
            Aliases           = @('github-cli')
            Name              = 'GitHub CLI (gh)'
            Summary           = 'Official GitHub CLI Windows ZIP + checksums.txt & isolated GH_CONFIG_DIR'
            FolderName        = 'GitHubCLI'
            CheckExe          = 'bin\gh.exe'
            BinSubDirs        = @('bin')
            AppPathExes       = @('bin\gh.exe')
            DataSubDirs       = @('config', 'data', 'state')
            PortableEnv       = [ordered]@{
                GH_CONFIG_DIR = '{data_dir}\config'
                GH_DATA_DIR   = '{data_dir}\data'
                GH_STATE_DIR  = '{data_dir}\state'
            }
            StripSingleTopDir = $true
            Tags              = @('github', 'gh', 'git', 'cli', 'devops')
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'cli/cli' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64   = '^gh_[0-9.]+_windows_amd64\.zip$'
                    arm64 = '^gh_[0-9.]+_windows_arm64\.zip$'
                    x86   = '^gh_[0-9.]+_windows_386\.zip$'
                }
            }
        },
        @{
            Id                = 'terraform'
            Aliases           = @('tf')
            Name              = 'Terraform'
            Summary           = 'Official HashiCorp Terraform ZIP + SHA256SUMS & isolated plugin cache'
            FolderName        = 'Terraform'
            CheckExe          = 'terraform.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('terraform.exe')
            DataSubDirs       = @('plugin-cache')
            PortableEnv       = [ordered]@{
                TF_CLI_CONFIG_FILE  = '{data_dir}\terraform.rc'
                TF_PLUGIN_CACHE_DIR = '{data_dir}\plugin-cache'
                CHECKPOINT_DISABLE  = '1'
            }
            PortableFlagEnv   = @{ CHECKPOINT_DISABLE = '1' }
            StripSingleTopDir = $true
            Tags              = @('terraform', 'iac', 'cloud', 'devops', 'hashicorp')
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-TerraformZipRelease -Version $Version -Arch $Arch }
        },
        @{
            Id                = 'opentofu'
            Aliases           = @('tofu')
            Name              = 'OpenTofu'
            Summary           = 'Open-source Terraform fork (official Windows ZIP + SHA256SUMS)'
            FolderName        = 'OpenTofu'
            CheckExe          = 'tofu.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('tofu.exe')
            DataSubDirs       = @('plugin-cache')
            PortableEnv       = [ordered]@{
                TF_CLI_CONFIG_FILE  = '{data_dir}\tofurc'
                TF_PLUGIN_CACHE_DIR = '{data_dir}\plugin-cache'
            }
            StripSingleTopDir = $true
            Tags              = @('opentofu', 'tofu', 'iac', 'cloud', 'devops')
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'opentofu/opentofu' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64   = '^tofu_[0-9.]+_windows_amd64\.zip$'
                    arm64 = '^tofu_[0-9.]+_windows_arm64\.zip$'
                    x86   = '^tofu_[0-9.]+_windows_386\.zip$'
                }
            }
        },
        @{
            Id                = 'helm'
            Aliases           = @('k8s-helm')
            Name              = 'Helm (Kubernetes)'
            Summary           = 'Kubernetes package manager (official get.helm.sh ZIP + SHA-256)'
            FolderName        = 'Helm'
            CheckExe          = 'helm.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('helm.exe')
            DataSubDirs       = @('cache', 'config', 'data')
            PortableEnv       = [ordered]@{
                HELM_CACHE_HOME  = '{data_dir}\cache'
                HELM_CONFIG_HOME = '{data_dir}\config'
                HELM_DATA_HOME   = '{data_dir}\data'
            }
            StripSingleTopDir = $true
            Tags              = @('kubernetes', 'k8s', 'helm', 'devops', 'cloud')
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-HelmZipRelease -Version $Version -Arch $Arch }
        },
        @{
            Id                = 'rclone'
            Aliases           = @()
            Name              = 'Rclone'
            Summary           = 'Cloud storage sync CLI (official Windows ZIP + SHA256SUMS)'
            FolderName        = 'Rclone'
            CheckExe          = 'rclone.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('rclone.exe')
            DataSubDirs       = @('cache', 'temp')
            PortableEnv       = [ordered]@{
                RCLONE_CONFIG    = '{data_dir}\rclone.conf'
                RCLONE_CACHE_DIR = '{data_dir}\cache'
                RCLONE_TEMP_DIR  = '{data_dir}\temp'
            }
            StripSingleTopDir = $true
            Tags              = @('rclone', 'cloud', 'sync', 'backup', 'cli')
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'rclone/rclone' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64   = '^rclone-v[0-9.]+-windows-amd64\.zip$'
                    arm64 = '^rclone-v[0-9.]+-windows-arm64\.zip$'
                    x86   = '^rclone-v[0-9.]+-windows-386\.zip$'
                }
            }
        }
    )
}
