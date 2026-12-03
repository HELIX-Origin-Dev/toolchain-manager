# ==============================================================================
# Category 3: Modern Runtimes & SDKs (Official Portable .zip Archives)
# ==============================================================================

return @{
    MenuKey     = '3'
    CategoryId  = 'runtimes'
    Name        = 'Modern Runtimes & SDKs'
    Description = 'Bun, Deno, Zig, uv (Python), Flutter & Dart, Android SDK CLI'
    Toolchains  = @(
        @{
            Id                = 'bun'
            Aliases           = @('bunjs')
            Name              = 'Bun'
            Summary           = 'Fast all-in-one JS/TS runtime & bundler (official ZIP + SHASUMS256)'
            FolderName        = 'Bun'
            CheckExe          = 'bun.exe'
            BinSubDirs        = @('.', 'data\bun\bin')
            AppPathExes       = @('bun.exe')
            DataSubDirs       = @('bun\bin', 'cache')
            PortableEnv       = [ordered]@{
                BUN_INSTALL           = '{data_dir}\bun'
                BUN_INSTALL_CACHE_DIR = '{data_dir}\cache'
            }
            StripSingleTopDir = $true
            Tags              = @('javascript', 'typescript', 'bun', 'runtime', 'bundler')
            UninstallMatch    = @{ DisplayNames = @('^Bun\b'); WingetIds = @('Oven-sh.Bun'); ScoopNames = @('bun'); ChocoNames = @('bun') }
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'oven-sh/bun' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64 = '^bun-windows-x64\.zip$'
                }
            }
        },
        @{
            Id                = 'deno'
            Aliases           = @('denojs')
            Name              = 'Deno'
            Summary           = 'Secure TypeScript & JavaScript runtime (official ZIP + SHA-256)'
            FolderName        = 'Deno'
            CheckExe          = 'deno.exe'
            BinSubDirs        = @('.', 'data\bin')
            AppPathExes       = @('deno.exe')
            DataSubDirs       = @('cache', 'bin')
            PortableEnv       = [ordered]@{
                DENO_DIR             = '{data_dir}\cache'
                DENO_INSTALL_ROOT    = '{data_dir}'
                DENO_NO_UPDATE_CHECK = '1'
            }
            PortableFlagEnv   = @{ DENO_NO_UPDATE_CHECK = '1' }
            StripSingleTopDir = $true
            Tags              = @('javascript', 'typescript', 'deno', 'runtime')
            UninstallMatch    = @{ DisplayNames = @('^Deno\b'); WingetIds = @('DenoLand.Deno'); ScoopNames = @('deno'); ChocoNames = @('deno') }
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'denoland/deno' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64 = '^deno-x86_64-pc-windows-msvc\.zip$'
                }
            }
        },
        @{
            Id                = 'zig'
            Aliases           = @('ziglang')
            Name              = 'Zig'
            Summary           = 'Official ziglang.org Windows ZIP + SHA-256 & isolated cache dir'
            FolderName        = 'Zig'
            CheckExe          = 'zig.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('zig.exe')
            DataSubDirs       = @('global-cache')
            PortableEnv       = [ordered]@{
                ZIG_GLOBAL_CACHE_DIR = '{data_dir}\global-cache'
            }
            StripSingleTopDir = $true
            Tags              = @('zig', 'systems', 'compiler', 'c-cpp')
            UninstallMatch    = @{ DisplayNames = @('^Zig\b'); WingetIds = @('zig.zig'); ScoopNames = @('zig'); ChocoNames = @('zig') }
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-ZigZipRelease -Version $Version -Arch $Arch }
        },
        @{
            Id                = 'uv'
            Aliases           = @('astral-uv')
            Name              = 'uv (Python Toolchain)'
            Summary           = 'Blazing-fast Astral Python package/venv/build manager (official ZIP)'
            FolderName        = 'uv'
            CheckExe          = 'uv.exe'
            BinSubDirs        = @('.', 'data\bin')
            AppPathExes       = @('uv.exe', 'uvx.exe')
            DataSubDirs       = @('cache', 'python', 'tools', 'bin')
            PortableEnv       = [ordered]@{
                UV_CONFIG_FILE        = '{data_dir}\uv.toml'
                UV_CACHE_DIR          = '{data_dir}\cache'
                UV_PYTHON_INSTALL_DIR = '{data_dir}\python'
                UV_TOOL_DIR           = '{data_dir}\tools'
                UV_TOOL_BIN_DIR       = '{data_dir}\bin'
            }
            StripSingleTopDir = $true
            Tags              = @('python', 'uv', 'pip', 'venv', 'astral')
            UninstallMatch    = @{ DisplayNames = @('^uv\b'); WingetIds = @('astral-sh.uv'); ScoopNames = @('uv'); ChocoNames = @('uv') }
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'astral-sh/uv' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64   = '^uv-x86_64-pc-windows-msvc\.zip$'
                    arm64 = '^uv-aarch64-pc-windows-msvc\.zip$'
                    x86   = '^uv-i686-pc-windows-msvc\.zip$'
                }
            }
        },
        @{
            Id                = 'flutter'
            Aliases           = @('dart')
            Name              = 'Flutter & Dart SDK'
            Summary           = 'Official Google Flutter + Dart Windows ZIP + SHA-256 & PUB_CACHE'
            FolderName        = 'Flutter'
            CheckExe          = 'bin\flutter.bat'
            BinSubDirs        = @('bin', 'bin\cache\dart-sdk\bin', 'data\pub-cache\bin')
            AppPathExes       = @('bin\cache\dart-sdk\bin\dart.exe')
            DataSubDirs       = @('pub-cache\bin', 'config')
            PortableEnv       = [ordered]@{
                FLUTTER_ROOT = '{install_dir}'
                PUB_CACHE    = '{data_dir}\pub-cache'
            }
            StripSingleTopDir = $true
            Tags              = @('flutter', 'dart', 'mobile', 'desktop', 'sdk')
            UninstallMatch    = @{ DisplayNames = @('^Flutter\b'); WingetIds = @('Google.Flutter'); ScoopNames = @('flutter'); ChocoNames = @('flutter') }
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-FlutterZipRelease -Version $Version -Arch $Arch }
        },
        @{
            Id                = 'android-sdk'
            Aliases           = @('android', 'sdkmanager', 'adb')
            Name              = 'Android SDK Command-Line Tools'
            Summary           = 'Official Google Android SDK command-line tools ZIP (sdkmanager, avdmanager) & ANDROID_HOME'
            FolderName        = 'AndroidSDK'
            CheckExe          = 'bin\sdkmanager.bat'
            BinSubDirs        = @('bin', 'platform-tools')
            AppPathExes       = @()
            DataSubDirs       = @('android-home', 'avd')
            PortableEnv       = [ordered]@{
                ANDROID_HOME      = '{install_dir}'
                ANDROID_USER_HOME = '{data_dir}\android-home'
                ANDROID_AVD_HOME  = '{data_dir}\avd'
            }
            StripSingleTopDir = $true
            Tags              = @('android', 'mobile', 'sdk', 'google', 'adb', 'sdkmanager')
            UninstallMatch    = @{ DisplayNames = @('^Android SDK\b'); WingetIds = @('Google.AndroidStudio'); ScoopNames = @('android-clt'); ChocoNames = @('android-sdk') }
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-AndroidCmdLineZipRelease -Version $Version -Arch $Arch }
        }
    )
}
