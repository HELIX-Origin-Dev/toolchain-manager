# ==============================================================================
# Category 4: Compilers & Build Tools (Official Silent Installers + Portable)
# ==============================================================================

return @{
    MenuKey     = '4'
    CategoryId  = 'compilers-build'
    Name        = 'Compilers & Build Tools'
    Description = 'Visual Studio Build Tools, LLVM/Clang, CMake, Ninja, MinGW-w64, Maven, Gradle'
    Toolchains  = @(
        @{
            Id                = 'vs-buildtools'
            Aliases           = @('msvc', 'vsbt', 'buildtools')
            Name              = 'Visual Studio Build Tools'
            Summary           = 'Official Microsoft MSVC/MSBuild CLI tools (silent custom installPath & [Workloads])'
            FolderName        = 'VisualStudio-BuildTools'
            CheckExe          = 'MSBuild\Current\Bin\MSBuild.exe'
            BinSubDirs        = @('MSBuild\Current\Bin', 'Common7\Tools')
            AppPathExes       = @('MSBuild\Current\Bin\MSBuild.exe')
            DataSubDirs       = @('cache', 'shared')
            StripSingleTopDir = $false
            Tags              = @('msvc', 'msbuild', 'visualstudio', 'cpp', 'dotnet', 'compiler', 'build', 'workloads')
            UninstallMatch    = @{
                DisplayNames = @('^Visual Studio Build Tools\b')
                WingetIds    = @('Microsoft.VisualStudio.2022.BuildTools')
                ScoopNames   = @()
                ChocoNames   = @('visualstudio2022buildtools')
            }
            ResolveInstaller  = { param([string]$Version, [string]$Arch) Resolve-VisualStudioRelease -Product 'BuildTools' -Version $Version -Arch $Arch }
        },
        @{
            Id                = 'llvm'
            Aliases           = @('clang', 'clang++', 'lld')
            Name              = 'LLVM / Clang'
            Summary           = 'Official LLVM/Clang compiler toolchain (silent MSI -> custom dir + SHA-256)'
            FolderName        = 'LLVM'
            CheckExe          = 'bin\clang.exe'
            BinSubDirs        = @('bin')
            AppPathExes       = @('bin\clang.exe', 'bin\clang++.exe', 'bin\lld.exe')
            DataSubDirs       = @()
            StripSingleTopDir = $false
            Tags              = @('llvm', 'clang', 'c', 'cpp', 'compiler', 'lld', 'lldb')
            UninstallMatch    = @{
                DisplayNames = @('^LLVM\b')
                WingetIds    = @('LLVM.LLVM')
                ScoopNames   = @('llvm')
                ChocoNames   = @('llvm')
            }
            ResolveInstaller  = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubInstallerRelease -Repo 'llvm/llvm-project' -Version $Version -Arch $Arch `
                    -SilentArgs '/i "{installer}" /qn /norestart INSTALL_ROOT="{install_dir}"' `
                    -RequiresAdmin $true -AssetPatterns @{
                        x64   = '^LLVM-[0-9.]+-win64\.msi$'
                        arm64 = '^LLVM-[0-9.]+-woa64\.msi$'
                    }
            }
        },
        @{
            Id                = 'cmake'
            Aliases           = @('ctest', 'cpack')
            Name              = 'CMake'
            Summary           = 'Official Kitware CMake (silent MSI + optional Portable ZIP + SHA-256)'
            FolderName        = 'CMake'
            CheckExe          = 'bin\cmake.exe'
            BinSubDirs        = @('bin')
            AppPathExes       = @('bin\cmake.exe', 'bin\ctest.exe')
            DataSubDirs       = @('cache')
            StripSingleTopDir = $true
            Tags              = @('cmake', 'cpp', 'c', 'build')
            UninstallMatch    = @{ DisplayNames = @('^CMake\b'); WingetIds = @('Kitware.CMake'); ScoopNames = @('cmake'); ChocoNames = @('cmake') }
            ResolveInstaller  = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubInstallerRelease -Repo 'Kitware/CMake' -Version $Version -Arch $Arch `
                    -SilentArgs '/i "{installer}" /qn /norestart INSTALL_ROOT="{install_dir}" ADD_CMAKE_TO_PATH=User' `
                    -RequiresAdmin $true -AssetPatterns @{
                        x64   = '^cmake-[0-9.]+-windows-x86_64\.msi$'
                        arm64 = '^cmake-[0-9.]+-windows-arm64\.msi$'
                    }
            }
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'Kitware/CMake' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64   = '^cmake-[0-9.]+-windows-x86_64\.zip$'
                    arm64 = '^cmake-[0-9.]+-windows-arm64\.zip$'
                }
            }
        },
        @{
            Id                = 'ninja'
            Aliases           = @('ninja-build')
            Name              = 'Ninja Build'
            Summary           = 'Fast small build system for C/C++ & CMake (official Windows ZIP)'
            FolderName        = 'Ninja'
            CheckExe          = 'ninja.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('ninja.exe')
            DataSubDirs       = @()
            StripSingleTopDir = $true
            Tags              = @('ninja', 'build', 'cpp', 'cmake')
            UninstallMatch    = @{ DisplayNames = @('^Ninja\b'); WingetIds = @('Ninja-build.Ninja'); ScoopNames = @('ninja'); ChocoNames = @('ninja') }
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'ninja-build/ninja' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64   = '^ninja-win\.zip$'
                    arm64 = '^ninja-winarm64\.zip$'
                }
            }
        },
        @{
            Id                = 'mingw'
            Aliases           = @('gcc', 'winlibs')
            Name              = 'MinGW-w64 (WinLibs GCC)'
            Summary           = 'Standalone GCC, G++, GDB, Make & Ninja UCRT ZIP + SHA-256'
            FolderName        = 'MinGW64'
            CheckExe          = 'bin\gcc.exe'
            BinSubDirs        = @('bin')
            AppPathExes       = @('bin\gcc.exe', 'bin\g++.exe', 'bin\gdb.exe')
            DataSubDirs       = @('cache')
            StripSingleTopDir = $true
            Tags              = @('gcc', 'g++', 'mingw', 'c', 'cpp', 'compiler')
            UninstallMatch    = @{ DisplayNames = @('^(MinGW-w64|WinLibs|TDM-GCC)'); WingetIds = @('BrechtSanders.WinLibs.POSIX.UCRT'); ScoopNames = @('mingw', 'mingw-winlibs'); ChocoNames = @('mingw') }
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'brechtsanders/winlibs_mingw' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64 = '^winlibs-x86_64-posix-seh-gcc-[0-9.]+-mingw-w64ucrt-[0-9.]+-r\d+\.zip$'
                }
            }
        },
        @{
            Id                = 'maven'
            Aliases           = @('mvn')
            Name              = 'Apache Maven'
            Summary           = 'Official Apache Maven binary ZIP + SHA-512 & isolated MAVEN_HOME'
            FolderName        = 'Maven'
            CheckExe          = 'bin\mvn.cmd'
            BinSubDirs        = @('bin')
            AppPathExes       = @()
            DataSubDirs       = @('repository')
            PortableEnv       = [ordered]@{
                MAVEN_HOME = '{install_dir}'
                M2_HOME    = '{install_dir}'
            }
            StripSingleTopDir = $true
            Tags              = @('java', 'jvm', 'maven', 'build')
            UninstallMatch    = @{ DisplayNames = @('^Apache Maven\b'); WingetIds = @('Apache.Maven'); ScoopNames = @('maven'); ChocoNames = @('maven') }
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-MavenZipRelease -Version $Version -Arch $Arch }
        },
        @{
            Id                = 'gradle'
            Aliases           = @('gradlew')
            Name              = 'Gradle'
            Summary           = 'Official Gradle binary ZIP + SHA-256 & isolated GRADLE_USER_HOME'
            FolderName        = 'Gradle'
            CheckExe          = 'bin\gradle.bat'
            BinSubDirs        = @('bin')
            AppPathExes       = @()
            DataSubDirs       = @('gradle-user-home')
            PortableEnv       = [ordered]@{
                GRADLE_HOME      = '{install_dir}'
                GRADLE_USER_HOME = '{data_dir}\gradle-user-home'
            }
            StripSingleTopDir = $true
            Tags              = @('java', 'kotlin', 'jvm', 'gradle', 'build')
            UninstallMatch    = @{ DisplayNames = @('^Gradle\b'); WingetIds = @('Gradle.Gradle'); ScoopNames = @('gradle'); ChocoNames = @('gradle') }
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-GradleZipRelease -Version $Version -Arch $Arch }
        }
    )
}
