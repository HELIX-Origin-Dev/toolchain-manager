# ==============================================================================
# Category 2: Core Languages & SDKs (100% Pure Portable .zip Archives)
# ==============================================================================

return @{
    MenuKey     = '2'
    CategoryId  = 'languages'
    Name        = 'Core Languages & SDKs'
    Description = 'Python, Node.js, .NET SDK, Go, Java, PowerShell 7, PHP'
    Toolchains  = @(
        @{
            Id                = 'python'
            Aliases           = @('py', 'cpython')
            Name              = 'Python (CPython)'
            Summary           = 'Official PSF standalone Windows ZIP + SHA-256 & isolated pip/venvs'
            FolderName        = 'Python'
            CheckExe          = 'python.exe'
            BinSubDirs        = @('.', 'Scripts')
            AppPathExes       = @('python.exe', 'pythonw.exe')
            DataSubDirs       = @('pip-cache', 'user-site', 'venvs')
            PortableEnv       = [ordered]@{
                PIP_CONFIG_FILE = '{data_dir}\pip.ini'
                PIP_CACHE_DIR   = '{data_dir}\pip-cache'
                PYTHONUSERBASE  = '{data_dir}\user-site'
                PYTHON_HISTORY  = '{data_dir}\python_history'
            }
            StripSingleTopDir = $true
            Tags              = @('python', 'cpython', 'pip', 'venv', 'sdk')
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-PythonZipRelease -Version $Version -Arch $Arch }
            OfficialRegistryHook = {
                param([string]$InstallDir, [string]$Version, [string]$Arch)
                Add-PythonPep514Registry -InstallDir $InstallDir -Version $Version -Arch $Arch
            }
            PostInstall       = {
                param([string]$InstallDir, [hashtable]$Release)
                $PipIni = Join-Path $InstallDir 'data\pip.ini'
                if (-not (Test-Path -LiteralPath $PipIni -PathType Leaf)) {
                    $Cache = Join-Path $InstallDir 'data\pip-cache'
                    "[global]`ncache-dir = $Cache`ndisable-pip-version-check = true`n" | Set-Content -LiteralPath $PipIni -Encoding UTF8
                }
                $PyExe = Join-Path $InstallDir 'python.exe'
                if (Test-Path -LiteralPath $PyExe -PathType Leaf) {
                    try { & $PyExe -m ensurepip --default-pip 2>$null | Out-Null } catch {}
                }
            }
        },
        @{
            Id                = 'nodejs'
            Aliases           = @('node', 'npm')
            Name              = 'Node.js (LTS / Current)'
            Summary           = 'Official nodejs.org Windows ZIP + SHASUMS256 & isolated npm cache'
            FolderName        = 'NodeJS'
            CheckExe          = 'node.exe'
            BinSubDirs        = @('.', 'data\npm-global')
            AppPathExes       = @('node.exe')
            DataSubDirs       = @('npm-global', 'npm-cache', 'corepack')
            PortableEnv       = [ordered]@{
                NPM_CONFIG_PREFIX     = '{data_dir}\npm-global'
                NPM_CONFIG_CACHE      = '{data_dir}\npm-cache'
                NPM_CONFIG_USERCONFIG = '{data_dir}\npmrc'
                COREPACK_HOME         = '{data_dir}\corepack'
                NODE_REPL_HISTORY     = '{data_dir}\node_repl_history'
            }
            StripSingleTopDir = $true
            Tags              = @('javascript', 'typescript', 'node', 'npm', 'runtime')
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-NodeZipRelease -Version $Version -Arch $Arch }
            OfficialRegistryHook = {
                param([string]$InstallDir, [string]$Version, [string]$Arch)
                Set-OfficialSoftwareRegistryKey -SubKey "Software\Node.js" -Values ([ordered]@{
                    InstallPath = "$InstallDir\"
                    Version     = $Version
                })
            }
        },
        @{
            Id                = 'dotnet'
            Aliases           = @('dotnet-sdk', 'csharp')
            Name              = '.NET SDK (LTS / STS)'
            Summary           = 'Official Microsoft .NET SDK ZIP + SHA-512 & isolated NuGet caches'
            FolderName        = 'DotNet'
            CheckExe          = 'dotnet.exe'
            BinSubDirs        = @('.', 'data\.dotnet\tools')
            AppPathExes       = @('dotnet.exe')
            DataSubDirs       = @('.dotnet\tools', 'nuget\packages', 'nuget\http-cache', 'nuget\plugins-cache', 'nuget\scratch')
            PortableEnv       = [ordered]@{
                DOTNET_ROOT              = '{install_dir}'
                DOTNET_CLI_HOME          = '{data_dir}'
                DOTNET_MULTILEVEL_LOOKUP = '0'
                NUGET_PACKAGES           = '{data_dir}\nuget\packages'
                NUGET_HTTP_CACHE_PATH    = '{data_dir}\nuget\http-cache'
                NUGET_PLUGINS_CACHE_PATH = '{data_dir}\nuget\plugins-cache'
                NUGET_SCRATCH            = '{data_dir}\nuget\scratch'
            }
            PortableFlagEnv   = @{ DOTNET_MULTILEVEL_LOOKUP = '0' }
            StripSingleTopDir = $true
            Tags              = @('dotnet', 'csharp', 'fsharp', 'sdk', 'nuget')
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-DotNetZipRelease -Version $Version -Arch $Arch }
        },
        @{
            Id                = 'go'
            Aliases           = @('golang')
            Name              = 'Go (Golang)'
            Summary           = 'Official go.dev Windows ZIP + SHA-256 & isolated GOPATH/GOMODCACHE'
            FolderName        = 'Go'
            CheckExe          = 'bin\go.exe'
            BinSubDirs        = @('bin', 'data\gopath\bin')
            AppPathExes       = @('bin\go.exe', 'bin\gofmt.exe')
            DataSubDirs       = @('gopath\bin', 'pkg\mod', 'go-build', 'tmp', 'telemetry')
            PortableEnv       = [ordered]@{
                GOROOT         = '{install_dir}'
                GOPATH         = '{data_dir}\gopath'
                GOBIN          = '{data_dir}\gopath\bin'
                GOMODCACHE     = '{data_dir}\pkg\mod'
                GOCACHE        = '{data_dir}\go-build'
                GOENV          = '{data_dir}\env'
                GOTMPDIR       = '{data_dir}\tmp'
                GOTELEMETRYDIR = '{data_dir}\telemetry'
                GOTOOLCHAIN    = 'local'
            }
            PortableFlagEnv   = @{ GOTOOLCHAIN = 'local' }
            StripSingleTopDir = $true
            Tags              = @('go', 'golang', 'compiler', 'sdk')
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-GoZipRelease -Version $Version -Arch $Arch }
        },
        @{
            Id                = 'java'
            Aliases           = @('jdk', 'temurin')
            Name              = 'Java JDK (Eclipse Temurin)'
            Summary           = 'Official Adoptium Temurin OpenJDK LTS ZIP + SHA-256 & JAVA_HOME'
            FolderName        = 'Java'
            CheckExe          = 'bin\java.exe'
            BinSubDirs        = @('bin')
            AppPathExes       = @('bin\java.exe', 'bin\javac.exe')
            DataSubDirs       = @('prefs', 'tmp')
            PortableEnv       = [ordered]@{
                JAVA_HOME = '{install_dir}'
            }
            StripSingleTopDir = $true
            Tags              = @('java', 'jdk', 'jvm', 'temurin', 'adoptium', 'sdk')
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-AdoptiumJavaZipRelease -Version $(if ($Version) { $Version } else { '21' }) -Arch $Arch }
        },
        @{
            Id                = 'pwsh'
            Aliases           = @('powershell', 'powershell7')
            Name              = 'PowerShell 7'
            Summary           = 'Official PowerShell 7 Windows ZIP + hashes.sha256 & isolated modules'
            FolderName        = 'PowerShell7'
            CheckExe          = 'pwsh.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('pwsh.exe')
            DataSubDirs       = @('modules', 'profile')
            PortableEnv       = [ordered]@{
                POWERSHELL_TELEMETRY_OPTOUT = '1'
            }
            PortableFlagEnv   = @{ POWERSHELL_TELEMETRY_OPTOUT = '1' }
            StripSingleTopDir = $true
            Tags              = @('shell', 'powershell', 'pwsh', 'scripting')
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'PowerShell/PowerShell' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64   = '^PowerShell-[0-9.]+-win-x64\.zip$'
                    arm64 = '^PowerShell-[0-9.]+-win-arm64\.zip$'
                    x86   = '^PowerShell-[0-9.]+-win-x86\.zip$'
                }
            }
        },
        @{
            Id                = 'php'
            Aliases           = @('php-nts')
            Name              = 'PHP (Windows NTS)'
            Summary           = 'Official windows.php.net NTS ZIP + SHA-256 & isolated PHPRC'
            FolderName        = 'PHP'
            CheckExe          = 'php.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('php.exe')
            DataSubDirs       = @('composer', 'composer-cache')
            PortableEnv       = [ordered]@{
                PHPRC              = '{data_dir}'
                COMPOSER_HOME      = '{data_dir}\composer'
                COMPOSER_CACHE_DIR = '{data_dir}\composer-cache'
            }
            StripSingleTopDir = $false
            Tags              = @('php', 'web', 'composer', 'scripting')
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-PhpZipRelease -Version $Version -Arch $Arch }
        }
    )
}
