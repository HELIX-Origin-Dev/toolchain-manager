# ==============================================================================
# Category 4: Compilers & Build Tools (100% Pure Portable .zip Archives)
# ==============================================================================

return @{
    MenuKey     = '4'
    CategoryId  = 'compilers-build'
    Name        = 'Compilers & Build Tools'
    Description = 'CMake, Ninja, MinGW-w64 (GCC), Apache Maven, Gradle'
    Toolchains  = @(
        @{
            Id                = 'cmake'
            Aliases           = @('ctest', 'cpack')
            Name              = 'CMake'
            Summary           = 'Official Kitware CMake Windows ZIP + SHA-256'
            FolderName        = 'CMake'
            CheckExe          = 'bin\cmake.exe'
            BinSubDirs        = @('bin')
            AppPathExes       = @('bin\cmake.exe', 'bin\ctest.exe')
            DataSubDirs       = @('cache')
            StripSingleTopDir = $true
            Tags              = @('cmake', 'cpp', 'c', 'build')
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
            Resolve           = { param([string]$Version, [string]$Arch) Resolve-GradleZipRelease -Version $Version -Arch $Arch }
        }
    )
}
