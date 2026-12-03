# ==============================================================================
# Universal Multi-Source Toolchain Discovery Engine
# ==============================================================================
# Discovers ALL existing installations of a selected toolchain on Windows:
#   1. Portable installs (configured dir, App Paths, User PATH, official HKCU vendor keys)
#   2. Windows Installer / ARP apps (HKCU, HKLM 64-bit, HKLM WOW6432Node Uninstall hives)
#   3. Winget portable packages (%LOCALAPPDATA%\Microsoft\WinGet\Packages & Program Files)
#   4. Scoop packages (user & global Scoop apps)
#   5. Chocolatey packages (%ChocolateyInstall%\lib)
#   6. External / standalone PATH binaries (excluding WindowsApps Store stubs)

$SrcRoot = Split-Path -Path $PSScriptRoot -Parent
if (-not (Get-Command -Name Write-Log -ErrorAction SilentlyContinue))               { . "$SrcRoot\event\logger.ps1" }
if (-not (Get-Command -Name Test-IsSystemProtectedDirectory -ErrorAction SilentlyContinue)) { . "$SrcRoot\utility\filesystem.ps1" }
if (-not (Get-Command -Name Get-NormalizedPathEntries -ErrorAction SilentlyContinue)) { . "$SrcRoot\utility\path.ps1" }
if (-not (Get-Command -Name Find-ExeInOfficialAppPaths -ErrorAction SilentlyContinue)) { . "$SrcRoot\utility\registry.ps1" }
if (-not (Get-Command -Name Get-ManagerConfig -ErrorAction SilentlyContinue))      { . "$PSScriptRoot\config.ps1" }

function Test-IsCurrentProcessElevated {
    try {
        $Id  = [System.Security.Principal.WindowsIdentity]::GetCurrent()
        $Pri = [System.Security.Principal.WindowsPrincipal]::new($Id)
        return $Pri.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

function Resolve-RootDirFromExe {
    param(
        [Parameter(Mandatory = $true)][string]$ExePath,
        [Parameter(Mandatory = $true)][string]$RelativeCheckExe
    )

    if ([string]::IsNullOrWhiteSpace($ExePath)) { return "" }
    $Candidate = Split-Path -Path $ExePath -Parent
    $RelDir    = Split-Path -Path $RelativeCheckExe -Parent
    if (-not [string]::IsNullOrWhiteSpace($RelDir) -and $RelDir -ne '.') {
        $Depth = ($RelDir -split '[\\/]').Count
        for ($d = 0; $d -lt $Depth; $d++) {
            if ([string]::IsNullOrWhiteSpace($Candidate)) { break }
            $Candidate = Split-Path -Path $Candidate -Parent
        }
    }
    return $(if ($Candidate) { $Candidate.TrimEnd('\') } else { "" })
}

function Resolve-ToolchainRootFromPathSegment {
    <#
    .SYNOPSIS
        Resolves the toolchain root directory from a PATH segment, handling both
        segments that directly hold CheckExe and child BinSubDirs (e.g. VSCode\bin).
    #>
    param(
        [Parameter(Mandatory = $true)][string]$PathSegment,
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [Parameter(Mandatory = $true)][string[]]$CheckCandidates
    )

    $SegClean = $PathSegment.Trim().Trim('"').TrimEnd('\')
    if ([string]::IsNullOrWhiteSpace($SegClean) -or -not (Test-Path -LiteralPath $SegClean -PathType Container)) {
        return ""
    }

    $LeafNames = [System.Collections.Generic.List[string]]::new()
    foreach ($RelCand in $CheckCandidates) {
        $Leaf = [System.IO.Path]::GetFileName($RelCand)
        if (-not [string]::IsNullOrWhiteSpace($Leaf) -and -not $LeafNames.Contains($Leaf)) {
            $LeafNames.Add($Leaf)
        }
    }

    foreach ($Leaf in $LeafNames) {
        $MaybeExe = Join-Path $SegClean $Leaf
        if (-not (Test-Path -LiteralPath $MaybeExe -PathType Leaf)) { continue }
        foreach ($RelCand in $CheckCandidates) {
            $Root = Resolve-RootDirFromExe -ExePath $MaybeExe -RelativeCheckExe $RelCand
            if ($Root -and (Test-Path -LiteralPath (Join-Path $Root $RelCand) -PathType Leaf)) {
                return $Root.TrimEnd('\')
            }
        }
        return $SegClean
    }

    $BinSubs = [System.Collections.Generic.List[string]]::new()
    foreach ($Key in @('BinSubDirs', 'StandardBinSubDirs')) {
        if ($Toolchain.ContainsKey($Key) -and $Toolchain[$Key]) {
            foreach ($Sub in @($Toolchain[$Key])) {
                $NormSub = ([string]$Sub).Trim().Trim('\', '/')
                if (-not [string]::IsNullOrWhiteSpace($NormSub) -and $NormSub -ne '.' -and -not $BinSubs.Contains($NormSub)) {
                    $BinSubs.Add($NormSub)
                }
            }
        }
    }

    foreach ($Sub in $BinSubs) {
        $Suffix = "\$Sub"
        if ($SegClean.Length -le $Suffix.Length -or -not $SegClean.EndsWith($Suffix, [System.StringComparison]::OrdinalIgnoreCase)) {
            continue
        }
        $CandidateRoot = $SegClean.Substring(0, $SegClean.Length - $Suffix.Length).TrimEnd('\')
        if ([string]::IsNullOrWhiteSpace($CandidateRoot)) { continue }
        foreach ($RelCand in $CheckCandidates) {
            if (Test-Path -LiteralPath (Join-Path $CandidateRoot $RelCand) -PathType Leaf) {
                return $CandidateRoot
            }
        }
    }

    return ""
}

function Split-UninstallCommandLine {
    param(
        [Parameter(Mandatory = $true)][string]$CommandLine,
        [bool]$IsMsi = $false
    )

    $Raw = $CommandLine.Trim()
    if ([string]::IsNullOrWhiteSpace($Raw)) { return $null }

    # MSI normalization: convert /I{GUID} or /X{GUID} into clean msiexec /x {GUID} /qn /norestart
    if ($IsMsi -or $Raw -imatch 'msiexec(?:\.exe)?\s+/[IX]\s*(\{[0-9A-Fa-f-]+\})') {
        if ($Raw -imatch '(\{[0-9A-Fa-f-]{36}\})') {
            $Guid = $Matches[1]
            return @{
                FilePath  = "msiexec.exe"
                Arguments = "/x $Guid /qn /norestart"
                Display   = "msiexec.exe /x $Guid /qn /norestart"
                Kind      = "MSI"
            }
        }
    }

    # Parse quoted or unquoted executable path + arguments
    $ExePath = ""
    $ArgStr  = ""
    if ($Raw.StartsWith('"')) {
        $CloseIdx = $Raw.IndexOf('"', 1)
        if ($CloseIdx -gt 1) {
            $ExePath = $Raw.Substring(1, $CloseIdx - 1).Trim()
            $ArgStr  = $Raw.Substring($CloseIdx + 1).Trim()
        }
    } else {
        # Match up to .exe/.bat/.cmd boundary even when unquoted path has spaces
        if ($Raw -imatch '^(.+?\.(?:exe|bat|cmd))(?:\s+(.*))?$') {
            $ExePath = $Matches[1].Trim()
            $ArgStr  = if ($Matches[2]) { $Matches[2].Trim() } else { "" }
        } else {
            $Parts   = $Raw -split '\s+', 2
            $ExePath = $Parts[0].Trim()
            $ArgStr  = if ($Parts.Count -gt 1) { $Parts[1].Trim() } else { "" }
        }
    }

    if ([string]::IsNullOrWhiteSpace($ExePath)) { return $null }

    # Add quiet flags for standard Inno Setup (unins000.exe) if no silent flag present
    $Leaf = [System.IO.Path]::GetFileName($ExePath)
    if ($Leaf -imatch '^unins\d+\.exe$' -and $ArgStr -inotmatch '(/VERYSILENT|/SILENT)') {
        $ArgStr = ("$ArgStr /VERYSILENT /NORESTART").Trim()
    }
    # Ensure Visual Studio Installer uninstall runs silently with --quiet --wait --norestart
    if ($Leaf -imatch '^(vs_installer|setup)\.exe$' -and $ArgStr -imatch '--installPath') {
        $ArgStr = $ArgStr -replace '^\s*modify\b', 'uninstall'
        if ($ArgStr -inotmatch '\buninstall\b') { $ArgStr = "uninstall $ArgStr" }
        if ($ArgStr -inotmatch '--quiet') { $ArgStr = ("$ArgStr --quiet --wait --norestart").Trim() }
    }

    $Disp = if ([string]::IsNullOrWhiteSpace($ArgStr)) { "`"$ExePath`"" } else { "`"$ExePath`" $ArgStr" }
    return @{
        FilePath  = $ExePath
        Arguments = $ArgStr
        Display   = $Disp
        Kind      = "EXE"
    }
}

function Get-WindowsUninstallEntries {
    <#
    .SYNOPSIS
        Enumerates standard Windows Uninstall entries across HKCU, HKLM (64-bit),
        and HKLM (WOW6432Node) using fast .NET Microsoft.Win32.Registry APIs.
    #>
    $Results = [System.Collections.Generic.List[hashtable]]::new()

    $Hives = @(
        @{ Root = [Microsoft.Win32.Registry]::CurrentUser;  SubKey = "Software\Microsoft\Windows\CurrentVersion\Uninstall";             Scope = "User";    HiveName = "HKCU" },
        @{ Root = [Microsoft.Win32.Registry]::LocalMachine; SubKey = "Software\Microsoft\Windows\CurrentVersion\Uninstall";             Scope = "Machine"; HiveName = "HKLM" },
        @{ Root = [Microsoft.Win32.Registry]::LocalMachine; SubKey = "Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall"; Scope = "Machine"; HiveName = "HKLM32" }
    )

    foreach ($H in $Hives) {
        $Parent = $null
        try {
            $Parent = $H.Root.OpenSubKey($H.SubKey, $false)
            if (-not $Parent) { continue }

            foreach ($SubName in $Parent.GetSubKeyNames()) {
                $Child = $null
                try {
                    $Child = $Parent.OpenSubKey($SubName, $false)
                    if (-not $Child) { continue }

                    $SysComp = $Child.GetValue("SystemComponent", 0)
                    if ($SysComp -eq 1) { continue }

                    $DisplayName = [string]$Child.GetValue("DisplayName", "")
                    if ([string]::IsNullOrWhiteSpace($DisplayName)) { continue }

                    $QuietStr = [string]$Child.GetValue("QuietUninstallString", "")
                    $UninstStr = [string]$Child.GetValue("UninstallString", "")
                    if ([string]::IsNullOrWhiteSpace($QuietStr) -and [string]::IsNullOrWhiteSpace($UninstStr)) { continue }

                    $IsMsi = ($Child.GetValue("WindowsInstaller", 0) -eq 1)
                    $Loc   = ([string]$Child.GetValue("InstallLocation", "")).Trim().Trim('"').TrimEnd('\')

                    $Results.Add(@{
                        RegistryKey          = "$($H.HiveName)\$($H.SubKey)\$SubName"
                        KeyName              = $SubName
                        Scope                = $H.Scope
                        DisplayName          = $DisplayName.Trim()
                        DisplayVersion       = ([string]$Child.GetValue("DisplayVersion", "")).Trim()
                        Publisher            = ([string]$Child.GetValue("Publisher", "")).Trim()
                        InstallLocation      = $Loc
                        QuietUninstallString = $QuietStr.Trim()
                        UninstallString      = $UninstStr.Trim()
                        IsMsi                = $IsMsi
                    })
                } catch {}
                finally {
                    if ($Child) { $Child.Dispose() }
                }
            }
        } catch {}
        finally {
            if ($Parent) { $Parent.Dispose() }
        }
    }

    return $Results.ToArray()
}

function Test-UninstallEntryMatchesToolchain {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Entry,
        [Parameter(Mandatory = $true)][hashtable]$Toolchain
    )

    if (-not $Toolchain.ContainsKey('UninstallMatch') -or -not $Toolchain.UninstallMatch) {
        return $false
    }

    $MatchCfg = $Toolchain.UninstallMatch
    $DispPats = @(if ($MatchCfg.ContainsKey('DisplayNames') -and $MatchCfg.DisplayNames) { $MatchCfg.DisplayNames })
    if ($DispPats.Count -eq 0) {
        return $false
    }

    $NameMatched = $false
    foreach ($Pat in $DispPats) {
        if ($Entry.DisplayName -imatch $Pat) { $NameMatched = $true; break }
    }
    if (-not $NameMatched) { return $false }

    if ($MatchCfg.ContainsKey('ExcludeNames') -and $MatchCfg.ExcludeNames) {
        foreach ($Ex in @($MatchCfg.ExcludeNames)) {
            if ($Entry.DisplayName -imatch $Ex) { return $false }
        }
    }

    $PubPats = @(if ($MatchCfg.ContainsKey('Publishers') -and $MatchCfg.Publishers) { $MatchCfg.Publishers })
    if ($PubPats.Count -gt 0) {
        if ([string]::IsNullOrWhiteSpace($Entry.Publisher)) { return $false }
        $PubOk = $false
        foreach ($PubPat in $PubPats) {
            if ($Entry.Publisher -imatch $PubPat) { $PubOk = $true; break }
        }
        if (-not $PubOk) { return $false }
    }

    return $true
}

function Find-AllToolchainInstallations {
    <#
    .SYNOPSIS
        Finds ALL existing installations of a toolchain (Portable, Windows Installer/ARP,
        Winget portable, Scoop, Chocolatey, and external PATH binaries).
    #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [hashtable]$Config = $null,
        [string]$TargetDir = "",
        [hashtable[]]$PreloadedUninstallEntries = $null
    )

    if (-not $Config) { $Config = Get-ManagerConfig }
    $Found     = [System.Collections.Generic.List[hashtable]]::new()
    $SeenDirs  = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $SeenKeys  = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

    $AddUniqueDir = {
        param([string]$Dir)
        if ([string]::IsNullOrWhiteSpace($Dir)) { return }
        $null = $SeenDirs.Add($Dir.Trim().Trim('"').TrimEnd('\'))
    }

    $CheckCandidates = [System.Collections.Generic.List[string]]::new()
    if (-not [string]::IsNullOrWhiteSpace($Toolchain.CheckExe)) { $CheckCandidates.Add($Toolchain.CheckExe) }
    if ($Toolchain.ContainsKey('StandardCheckExe') -and -not [string]::IsNullOrWhiteSpace($Toolchain.StandardCheckExe) -and -not $CheckCandidates.Contains($Toolchain.StandardCheckExe)) {
        $CheckCandidates.Add($Toolchain.StandardCheckExe)
    }

    # --------------------------------------------------------------------------
    # 1. Windows Installed Programs (HKCU + HKLM 64-bit + HKLM WOW6432Node)
    #    Scanned first so Standard-mode installs with an official MSI/EXE ARP
    #    entry are NEVER double-listed or deleted without running their uninstaller.
    # --------------------------------------------------------------------------
    $ArpEntries     = if ($null -ne $PreloadedUninstallEntries) { $PreloadedUninstallEntries } else { Get-WindowsUninstallEntries }
    $ArpCoveredDirs = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

    foreach ($Entry in $ArpEntries) {
        if (-not (Test-UninstallEntryMatchesToolchain -Entry $Entry -Toolchain $Toolchain)) { continue }
        if ($SeenKeys.Contains($Entry.RegistryKey)) { continue }
        $null = $SeenKeys.Add($Entry.RegistryKey)

        $RawCmd = if (-not [string]::IsNullOrWhiteSpace($Entry.QuietUninstallString)) { $Entry.QuietUninstallString } else { $Entry.UninstallString }
        $Parsed = Split-UninstallCommandLine -CommandLine $RawCmd -IsMsi:$Entry.IsMsi
        if (-not $Parsed) { continue }

        if (-not [string]::IsNullOrWhiteSpace($Entry.InstallLocation)) {
            $CleanArpDir = $Entry.InstallLocation.Trim().Trim('"').TrimEnd('\')
            & $AddUniqueDir -Dir $CleanArpDir
            $null = $ArpCoveredDirs.Add($CleanArpDir)
        }

        $TypeTag = if ($Parsed.Kind -eq "MSI") { "WindowsMSI" } else { "WindowsInstaller" }
        $Found.Add(@{
            Type            = $TypeTag
            Scope           = $Entry.Scope
            RequiresAdmin   = ($Entry.Scope -eq "Machine")
            DisplayName     = $Entry.DisplayName
            Version         = $(if ($Entry.DisplayVersion) { $Entry.DisplayVersion } else { "installed" })
            InstallDir      = $Entry.InstallLocation
            UninstallMethod = $Parsed.Display
            UninstallCmd    = $Parsed
            PackageId       = $Entry.KeyName
            RegistryKey     = $Entry.RegistryKey
        })
    }

    # --------------------------------------------------------------------------
    # 2. Managed Custom-Directory & Portable Installations
    # --------------------------------------------------------------------------
    $PortableCandidates = [System.Collections.Generic.List[string]]::new()
    if (Get-Command -Name Get-ToolchainInstallDir -ErrorAction SilentlyContinue) {
        $PrimaryDir = Get-ToolchainInstallDir -Toolchain $Toolchain -Config $Config -OverrideDir $TargetDir
        if (-not [string]::IsNullOrWhiteSpace($PrimaryDir) -and
            -not (Test-IsSystemProtectedDirectory -Directory $PrimaryDir -AllowProgramFilesChildren)) {
            $PortableCandidates.Add($PrimaryDir)
        }
    } elseif (-not [string]::IsNullOrWhiteSpace($TargetDir)) {
        $PortableCandidates.Add($TargetDir.Trim().Trim('"').TrimEnd('\'))
    } else {
        $PortableCandidates.Add((Join-Path $Config.BaseInstallDir.TrimEnd('\') $Toolchain.FolderName))
    }

    # Check HKCU App Paths & User PATH for other non-system managed/portable copies
    $ExeName = [System.IO.Path]::GetFileName($Toolchain.CheckExe)
    $AppExe  = Find-ExeInOfficialAppPaths -ExeName $ExeName
    if ($AppExe -and (Test-Path -LiteralPath $AppExe -PathType Leaf)) {
        foreach ($RelCand in $CheckCandidates) {
            $Root = Resolve-RootDirFromExe -ExePath $AppExe -RelativeCheckExe $RelCand
            if ($Root -and (Test-Path -LiteralPath (Join-Path $Root $RelCand) -PathType Leaf) -and -not (Test-IsSystemProtectedDirectory -Directory $Root)) {
                $PortableCandidates.Add($Root)
                break
            }
        }
    }

    foreach ($Seg in (Get-NormalizedPathEntries -RawPath ([Environment]::GetEnvironmentVariable("Path", "User")))) {
        $Root = Resolve-ToolchainRootFromPathSegment -PathSegment $Seg -Toolchain $Toolchain -CheckCandidates $CheckCandidates.ToArray()
        if ($Root -and -not (Test-IsSystemProtectedDirectory -Directory $Root) -and
            $Root -inotmatch '\\(scoop|chocolatey|WinGet\\Packages)(\\|$)') {
            $PortableCandidates.Add($Root)
        }
    }

    foreach ($Cand in $PortableCandidates) {
        $Clean = $Cand.Trim().Trim('"').TrimEnd('\')
        if ([string]::IsNullOrWhiteSpace($Clean) -or $SeenDirs.Contains($Clean)) { continue }
        if (Test-IsSystemProtectedDirectory -Directory $Clean -AllowProgramFilesChildren) { continue }

        $MatchedExe = $false
        foreach ($RelCand in $CheckCandidates) {
            if (Test-Path -LiteralPath (Join-Path $Clean $RelCand) -PathType Leaf) { $MatchedExe = $true; break }
        }
        if (-not $MatchedExe) { continue }

        $HasMeta   = Test-Path -LiteralPath (Join-Path $Clean "toolchain-portable.json") -PathType Leaf
        $HasData   = Test-Path -LiteralPath (Join-Path $Clean "data") -PathType Container
        $IsPrimary = ($Clean.Equals($PortableCandidates[0].TrimEnd('\'), [System.StringComparison]::OrdinalIgnoreCase))

        if ($HasMeta -or $HasData -or $IsPrimary) {
            $Ver      = "portable"
            $MetaMode = "portable"
            if ($HasMeta) {
                try {
                    $Meta = Get-Content -LiteralPath (Join-Path $Clean "toolchain-portable.json") -Raw -Encoding UTF8 | ConvertFrom-Json
                    if ($Meta.id -and ([string]$Meta.id) -ine $Toolchain.Id) { continue }
                    if ($Meta.version) { $Ver = [string]$Meta.version }
                    if ($Meta.PSObject.Properties['installMode'] -and $Meta.installMode) { $MetaMode = [string]$Meta.installMode }
                } catch {}
            }
            # Avoid duplicating a Standard-mode install already covered by an ARP entry
            if ($MetaMode -ieq 'standard' -and $ArpCoveredDirs.Contains($Clean)) { continue }

            & $AddUniqueDir -Dir $Clean
            $DispSuffix = if ($MetaMode -ieq 'standard') { "(Managed Standard)" } else { "(Portable)" }
            $Found.Add(@{
                Type            = "Portable"
                Scope           = "User"
                RequiresAdmin   = $false
                DisplayName     = "$($Toolchain.Name) $DispSuffix"
                Version         = $Ver
                InstallDir      = $Clean
                InstallMode     = $MetaMode
                UninstallMethod = "Managed cleanup (HKCU Registry, User PATH, Env & Folder)"
                UninstallCmd    = $null
                PackageId       = $Toolchain.Id
                RegistryKey     = ""
            })
        }
    }

    # --------------------------------------------------------------------------
    # 3. Winget Portable Packages (%LOCALAPPDATA%\Microsoft\WinGet\Packages & Program Files)
    # --------------------------------------------------------------------------
    $MatchCfg  = if ($Toolchain.ContainsKey('UninstallMatch') -and $Toolchain.UninstallMatch) { $Toolchain.UninstallMatch } else { @{} }
    $WingetIds = @(if ($MatchCfg.ContainsKey('WingetIds') -and $MatchCfg.WingetIds) { $MatchCfg.WingetIds })

    if ($WingetIds.Count -gt 0) {
        $WgRoots = @(
            @{ Path = (Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Packages"); Scope = "User";    Admin = $false },
            @{ Path = (Join-Path $env:ProgramFiles  "WinGet\Packages");          Scope = "Machine"; Admin = $true }
        )
        foreach ($Wr in $WgRoots) {
            if ([string]::IsNullOrWhiteSpace($Wr.Path) -or -not (Test-Path -LiteralPath $Wr.Path -PathType Container)) { continue }
            foreach ($WgId in $WingetIds) {
                $Dirs = @(Get-ChildItem -LiteralPath $Wr.Path -Directory -Filter "${WgId}_*" -ErrorAction SilentlyContinue)
                foreach ($D in $Dirs) {
                    if ($SeenDirs.Contains($D.FullName.TrimEnd('\'))) { continue }
                    & $AddUniqueDir -Dir $D.FullName
                    $Found.Add(@{
                        Type            = "Winget"
                        Scope           = $Wr.Scope
                        RequiresAdmin   = $Wr.Admin
                        DisplayName     = "$($Toolchain.Name) (Winget: $WgId)"
                        Version         = "winget"
                        InstallDir      = $D.FullName
                        UninstallMethod = "winget uninstall --id $WgId --exact --silent --accept-source-agreements"
                        UninstallCmd    = @{
                            FilePath  = "winget.exe"
                            Arguments = "uninstall --id `"$WgId`" --exact --silent --accept-source-agreements"
                            Display   = "winget uninstall --id $WgId --exact --silent"
                            Kind      = "Winget"
                        }
                        PackageId       = $WgId
                        RegistryKey     = ""
                    })
                }
            }
        }
    }

    # --------------------------------------------------------------------------
    # 4. Scoop Installations (User & Global)
    # --------------------------------------------------------------------------
    $ScoopNames = @(if ($MatchCfg.ContainsKey('ScoopNames') -and $MatchCfg.ScoopNames) { $MatchCfg.ScoopNames } else { $Toolchain.Id })
    $ScoopRoots = @()
    $UserScoop  = if (-not [string]::IsNullOrWhiteSpace($env:SCOOP)) { $env:SCOOP } else { Join-Path $env:USERPROFILE "scoop" }
    $GlobScoop  = if (-not [string]::IsNullOrWhiteSpace($env:SCOOP_GLOBAL)) { $env:SCOOP_GLOBAL } else { Join-Path $env:ProgramData "scoop" }
    $ScoopRoots += @{ Path = (Join-Path $UserScoop "apps"); Scope = "User";    Admin = $false; GlobalFlag = "" }
    $ScoopRoots += @{ Path = (Join-Path $GlobScoop "apps"); Scope = "Machine"; Admin = $true;  GlobalFlag = " -g" }

    foreach ($Sr in $ScoopRoots) {
        if (-not (Test-Path -LiteralPath $Sr.Path -PathType Container)) { continue }
        foreach ($SName in $ScoopNames) {
            $AppDir = Join-Path $Sr.Path "$SName\current"
            if ((Test-Path -LiteralPath $AppDir -PathType Container) -and -not $SeenDirs.Contains($AppDir.TrimEnd('\'))) {
                & $AddUniqueDir -Dir $AppDir
                $Ver = "scoop"
                $Man = Join-Path $AppDir "manifest.json"
                if (Test-Path -LiteralPath $Man -PathType Leaf) {
                    try { $M = Get-Content -LiteralPath $Man -Raw | ConvertFrom-Json; if ($M.version) { $Ver = [string]$M.version } } catch {}
                }
                $Found.Add(@{
                    Type            = "Scoop"
                    Scope           = $Sr.Scope
                    RequiresAdmin   = $Sr.Admin
                    DisplayName     = "$($Toolchain.Name) (Scoop: $SName)"
                    Version         = $Ver
                    InstallDir      = $AppDir
                    UninstallMethod = "scoop uninstall$($Sr.GlobalFlag) $SName"
                    UninstallCmd    = @{
                        FilePath  = "pwsh.exe"
                        Arguments = "-NoProfile -Command `"scoop uninstall$($Sr.GlobalFlag) $SName`""
                        Display   = "scoop uninstall$($Sr.GlobalFlag) $SName"
                        Kind      = "Scoop"
                    }
                    PackageId       = $SName
                    RegistryKey     = ""
                })
            }
        }
    }

    # --------------------------------------------------------------------------
    # 5. Chocolatey Installations
    # --------------------------------------------------------------------------
    $ChocoNames = @(if ($MatchCfg.ContainsKey('ChocoNames') -and $MatchCfg.ChocoNames) { $MatchCfg.ChocoNames })
    $ChocoRoot  = if (-not [string]::IsNullOrWhiteSpace($env:ChocolateyInstall)) { $env:ChocolateyInstall } else { Join-Path $env:ProgramData "chocolatey" }
    $ChocoLib   = Join-Path $ChocoRoot "lib"
    if ($ChocoNames.Count -gt 0 -and (Test-Path -LiteralPath $ChocoLib -PathType Container)) {
        foreach ($CName in $ChocoNames) {
            $PkgDir = Join-Path $ChocoLib $CName
            if ((Test-Path -LiteralPath $PkgDir -PathType Container) -and -not $SeenDirs.Contains($PkgDir.TrimEnd('\'))) {
                & $AddUniqueDir -Dir $PkgDir
                $Found.Add(@{
                    Type            = "Chocolatey"
                    Scope           = "Machine"
                    RequiresAdmin   = $true
                    DisplayName     = "$($Toolchain.Name) (Chocolatey: $CName)"
                    Version         = "choco"
                    InstallDir      = $PkgDir
                    UninstallMethod = "choco uninstall $CName -y"
                    UninstallCmd    = @{
                        FilePath  = "choco.exe"
                        Arguments = "uninstall $CName -y"
                        Display   = "choco uninstall $CName -y"
                        Kind      = "Chocolatey"
                    }
                    PackageId       = $CName
                    RegistryKey     = ""
                })
            }
        }
    }

    # --------------------------------------------------------------------------
    # 6. Any Remaining External / Standalone PATH Binaries (User + Machine PATH)
    # --------------------------------------------------------------------------
    $PathScopes = @(
        @{ Raw = ([Environment]::GetEnvironmentVariable("Path", "User"));    Scope = "User" },
        @{ Raw = ([Environment]::GetEnvironmentVariable("Path", "Machine")); Scope = "Machine" }
    )
    foreach ($Ps in $PathScopes) {
        foreach ($Seg in (Get-NormalizedPathEntries -RawPath $Ps.Raw)) {
            $SegClean = $Seg.Trim().Trim('"').TrimEnd('\')
            if ([string]::IsNullOrWhiteSpace($SegClean) -or -not (Test-Path -LiteralPath $SegClean -PathType Container)) { continue }
            # Skip WindowsApps Microsoft Store execution aliases & package manager shims
            if ($SegClean -imatch '\\(WindowsApps|scoop\\shims|chocolatey\\bin|WinGet\\Links)(\\|$)') { continue }

            $RootClean = Resolve-ToolchainRootFromPathSegment -PathSegment $SegClean -Toolchain $Toolchain -CheckCandidates $CheckCandidates.ToArray()
            if ([string]::IsNullOrWhiteSpace($RootClean)) { continue }

            # Skip if this folder is managed by a DIFFERENT portable toolchain ID (e.g. git vs git-busybox)
            $OtherMeta = Join-Path $RootClean "toolchain-portable.json"
            if (Test-Path -LiteralPath $OtherMeta -PathType Leaf) {
                try {
                    $Om = Get-Content -LiteralPath $OtherMeta -Raw -Encoding UTF8 | ConvertFrom-Json
                    if ($Om.id -and ([string]$Om.id) -ine $Toolchain.Id) { continue }
                } catch {}
            }

            # Skip if already represented by Portable, ARP/MSI, Winget, Scoop, or Chocolatey
            $AlreadyCovered = $false
            foreach ($Seen in $SeenDirs) {
                if ($RootClean.Equals($Seen, [System.StringComparison]::OrdinalIgnoreCase) -or
                    $RootClean.StartsWith("$Seen\", [System.StringComparison]::OrdinalIgnoreCase) -or
                    $Seen.StartsWith("$RootClean\", [System.StringComparison]::OrdinalIgnoreCase)) {
                    $AlreadyCovered = $true
                    break
                }
            }
            if ($AlreadyCovered) { continue }

            & $AddUniqueDir -Dir $RootClean
            $IsProtected = Test-IsSystemProtectedDirectory -Directory $RootClean
            $Found.Add(@{
                Type            = "ExternalPath"
                Scope           = $Ps.Scope
                RequiresAdmin   = ($Ps.Scope -eq "Machine" -or $IsProtected)
                DisplayName     = "$($Toolchain.Name) (External PATH)"
                Version         = "detected"
                InstallDir      = $RootClean
                UninstallMethod = $(if ($IsProtected) { "Remove User PATH / inspect system folder (protected dir — not auto-deleted)" } else { "Remove PATH/HKCU entries & delete standalone folder" })
                UninstallCmd    = $null
                PackageId       = $Toolchain.Id
                RegistryKey     = ""
                IsProtectedDir  = $IsProtected
            })
        }
    }

    return $Found.ToArray()
}
