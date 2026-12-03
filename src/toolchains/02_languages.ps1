# ==============================================================================
# Category 2: Core Languages & SDKs (Official Silent Installers + Portable)
# ==============================================================================

return @{
    MenuKey     = '2'
    CategoryId  = 'languages'
    Name        = 'Core Languages & SDKs'
    Description = 'Python, Node.js, .NET SDK, Go, Rust, Java, PHP, Ruby'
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
            UninstallMatch    = @{
                DisplayNames = @('^Python \d+\.\d+')
                ExcludeNames = @('Launcher')
                WingetIds    = @('Python.Python.3.14', 'Python.Python.3.13', 'Python.Python.3.12', 'Python.Python.3.11')
                ScoopNames   = @('python')
                ChocoNames   = @('python', 'python3')
            }
            ResolveInstaller  = { param([string]$Version, [string]$Arch) Resolve-PythonInstallerRelease -Version $Version -Arch $Arch }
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
            OptionalToolchains       = @('python', 'cmake', 'ninja', 'mingw')
            OptionalToolsDescription = 'Node.js native addon build tools (Python, CMake, Ninja, MinGW-w64) + npmrc node-gyp wiring'
            UninstallMatch    = @{
                DisplayNames = @('^Node\.js\b')
                WingetIds    = @('OpenJS.NodeJS', 'OpenJS.NodeJS.LTS')
                ScoopNames   = @('nodejs', 'nodejs-lts')
                ChocoNames   = @('nodejs', 'nodejs-lts')
            }
            ResolveInstaller  = { param([string]$Version, [string]$Arch) Resolve-NodeInstallerRelease -Version $Version -Arch $Arch }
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
            UninstallMatch    = @{
                DisplayNames = @('^Microsoft \.NET (SDK|Runtime|Core)')
                WingetIds    = @('Microsoft.DotNet.SDK.10', 'Microsoft.DotNet.SDK.9', 'Microsoft.DotNet.SDK.8')
                ScoopNames   = @('dotnet-sdk')
                ChocoNames   = @('dotnet-sdk')
            }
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
            UninstallMatch    = @{
                DisplayNames = @('^Go Programming Language\b')
                WingetIds    = @('GoLang.Go')
                ScoopNames   = @('go')
                ChocoNames   = @('golang')
            }
            ResolveInstaller  = { param([string]$Version, [string]$Arch) Resolve-GoInstallerRelease -Version $Version -Arch $Arch }
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-GoZipRelease -Version $Version -Arch $Arch }
        },
        @{
            Id                = 'rust'
            Aliases           = @('rustup', 'cargo', 'rustc')
            Name              = 'Rust (rustup + cargo)'
            Summary           = 'Official rustup-init silent portable mode + SHA-256 & isolated RUSTUP_HOME/CARGO_HOME'
            FolderName        = 'Rust'
            CheckExe          = 'data\cargo\bin\rustc.exe'
            StandardCheckExe  = 'cargo\bin\rustc.exe'
            BinSubDirs        = @('data\cargo\bin')
            StandardBinSubDirs = @('cargo\bin')
            AppPathExes       = @('data\cargo\bin\rustc.exe', 'data\cargo\bin\cargo.exe')
            DataSubDirs       = @('rustup', 'cargo\bin')
            PortableEnv       = [ordered]@{
                RUSTUP_HOME = '{data_dir}\rustup'
                CARGO_HOME  = '{data_dir}\cargo'
            }
            StandardEnv       = [ordered]@{
                RUSTUP_HOME = '{install_dir}\rustup'
                CARGO_HOME  = '{install_dir}\cargo'
            }
            ArchiveType       = 'portable-installer'
            StripSingleTopDir = $false
            Tags              = @('rust', 'cargo', 'rustc', 'rustup', 'systems', 'compiler', 'sdk')
            UninstallMatch    = @{
                DisplayNames = @('^Rust(\s|$|\s+toolchain)|^rustup')
                WingetIds    = @('Rustlang.Rustup', 'Rustlang.Rust.MSVC', 'Rustlang.Rust.GNU')
                ScoopNames   = @('rustup', 'rustup-msvc', 'rust')
                ChocoNames   = @('rustup.install', 'rust')
            }
            ResolveInstaller  = { param([string]$Version, [string]$Arch) Resolve-RustupStandardRelease -Version $Version -Arch $Arch }
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-RustupPortableRelease -Version $Version -Arch $Arch }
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
            UninstallMatch    = @{
                DisplayNames = @('^(Eclipse Temurin|AdoptOpenJDK|Oracle JDK|Java SE Development Kit|OpenJDK)')
                WingetIds    = @('EclipseAdoptium.Temurin.25.JDK', 'EclipseAdoptium.Temurin.21.JDK', 'EclipseAdoptium.Temurin.17.JDK')
                ScoopNames   = @('temurin-lts-jdk', 'temurin21-jdk', 'openjdk')
                ChocoNames   = @('temurin', 'temurin21', 'openjdk')
            }
            ResolveInstaller  = { param([string]$Version, [string]$Arch) Resolve-AdoptiumJavaInstallerRelease -Version $(if ($Version) { $Version } else { '21' }) -Arch $Arch }
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-AdoptiumJavaZipRelease -Version $(if ($Version) { $Version } else { '21' }) -Arch $Arch }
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
            UninstallMatch    = @{
                DisplayNames = @('^PHP\s+\d')
                WingetIds    = @('PHP.PHP', 'PHP.PHP.8.4', 'PHP.PHP.8.3')
                ScoopNames   = @('php')
                ChocoNames   = @('php')
            }
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-PhpZipRelease -Version $Version -Arch $Arch }
        },
        @{
            Id                = 'ruby'
            Aliases           = @('rubyinstaller', 'gem')
            Name              = 'Ruby + DevKit (RubyInstaller2)'
            Summary           = 'Official RubyInstaller2 with MSYS2 DevKit (silent Inno Setup -> custom dir + SHA-256)'
            FolderName        = 'Ruby'
            CheckExe          = 'bin\ruby.exe'
            BinSubDirs        = @('bin')
            AppPathExes       = @('bin\ruby.exe')
            DataSubDirs       = @('gem-home')
            StripSingleTopDir = $false
            Tags              = @('ruby', 'rails', 'gem', 'scripting', 'language')
            UninstallMatch    = @{
                DisplayNames = @('^Ruby\s+\d')
                WingetIds    = @('RubyInstallerTeam.RubyWithDevKit.3.4', 'RubyInstallerTeam.RubyWithDevKit.3.3', 'RubyInstallerTeam.RubyWithDevKit.4.0')
                ScoopNames   = @('ruby')
                ChocoNames   = @('ruby')
            }
            ResolveInstaller  = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubInstallerRelease -Repo 'oneclick/rubyinstaller2' -Version $Version -Arch $Arch `
                    -SilentArgs '/VERYSILENT /NORESTART /TASKS="modpath" /DIR="{install_dir}"' `
                    -RequiresAdmin $false -AssetPatterns @{
                        x64   = '^rubyinstaller-devkit-[0-9.-]+-x64\.exe$'
                        arm64 = '^rubyinstaller-devkit-[0-9.-]+-arm\.exe$'
                    }
            }
        }
    )
}
