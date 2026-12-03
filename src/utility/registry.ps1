# ==============================================================================
# .NET Microsoft.Win32.Registry Manager (Official Windows & Vendor HKCU Keys Only)
# ==============================================================================
# Strictly writes ONLY official Windows App Paths and documented vendor-standard
# HKCU keys (PEP 514 PythonCore, Node.js, GitForWindows). Never invents custom
# synthetic Software\* registry keys.

if (-not (Get-Command -Name Write-Log -ErrorAction SilentlyContinue)) {
    . "$(Split-Path -Path $PSScriptRoot -Parent)\event\logger.ps1"
}

function Test-RegistryValueMatchesDir {
    param(
        [string]$Value,
        [string]$InstallDir
    )

    if ([string]::IsNullOrWhiteSpace($Value) -or [string]::IsNullOrWhiteSpace($InstallDir)) {
        return $false
    }

    $CleanDir = $InstallDir.Trim().Trim('"').TrimEnd('\')
    $Escaped  = [regex]::Escape($CleanDir)

    # Exact directory-boundary match prevents 'D:\CLI\Go' from matching 'D:\CLI\Go-1.26'
    return ($Value -imatch "(?:^|[""'\s;=])$Escaped(?:\\|[""'\s;]|$)")
}

function Set-OfficialSoftwareRegistryKey {
    param(
        [Parameter(Mandatory = $true)]
        [string]$SubKey,

        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$Values
    )

    $NormalizedSubKey = if ($SubKey -imatch '^Software\\') { $SubKey } else { "Software\$SubKey" }
    $HKCU = [Microsoft.Win32.Registry]::CurrentUser
    $Key  = $null
    try {
        $Key = $HKCU.CreateSubKey($NormalizedSubKey, $true)
        foreach ($Name in $Values.Keys) {
            $ValName = if ($Name -eq "(Default)") { "" } else { [string]$Name }
            $Key.SetValue($ValName, [string]$Values[$Name], [Microsoft.Win32.RegistryValueKind]::String)
        }
        Write-Log "Registered official key 'HKCU\$NormalizedSubKey' ($($Values.Count) value(s))." "DEBUG"
        return $true
    } catch {
        Write-Log "Failed to write official key 'HKCU\$NormalizedSubKey': $_" "WARN"
        return $false
    } finally {
        if ($Key) { $Key.Dispose() }
    }
}

function Add-OfficialAppPathRegistry {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ExePath,

        [string[]]$ExtraPathDirs = @()
    )

    if ([string]::IsNullOrWhiteSpace($ExePath) -or -not (Test-Path -LiteralPath $ExePath -PathType Leaf)) {
        return $false
    }

    $ExeName = [System.IO.Path]::GetFileName($ExePath)
    $ExeDir  = [System.IO.Path]::GetDirectoryName($ExePath)
    $SubKey  = "Software\Microsoft\Windows\CurrentVersion\App Paths\$ExeName"

    $PathList = [System.Collections.Generic.List[string]]::new()
    $PathList.Add($ExeDir)
    foreach ($Dir in $ExtraPathDirs) {
        if (-not [string]::IsNullOrWhiteSpace($Dir) -and -not $PathList.Contains($Dir)) { $PathList.Add($Dir) }
    }

    $HKCU = [Microsoft.Win32.Registry]::CurrentUser
    $Key  = $null
    try {
        $Key = $HKCU.CreateSubKey($SubKey, $true)
        $Key.SetValue("", $ExePath, [Microsoft.Win32.RegistryValueKind]::String)
        $Key.SetValue("Path", ($PathList -join ';'), [Microsoft.Win32.RegistryValueKind]::String)
        Write-Log "Registered official App Paths key 'HKCU\$SubKey' -> '$ExePath'" "DEBUG"
        return $true
    } catch {
        Write-Log "Failed to write App Paths key 'HKCU\$SubKey': $_" "WARN"
        return $false
    } finally {
        if ($Key) { $Key.Dispose() }
    }
}

function Find-ExeInOfficialAppPaths {
    param([Parameter(Mandatory = $true)][string]$ExeName)

    $HKCU = [Microsoft.Win32.Registry]::CurrentUser
    $Key  = $null
    try {
        $Key = $HKCU.OpenSubKey("Software\Microsoft\Windows\CurrentVersion\App Paths\$ExeName", $false)
        if ($Key) {
            $Val = ([string]$Key.GetValue("", "")).Trim().Trim('"')
            if (-not [string]::IsNullOrWhiteSpace($Val)) { return $Val }
        }
    } catch {}
    finally {
        if ($Key) { $Key.Dispose() }
    }
    return $null
}

function Add-PythonPep514Registry {
    param(
        [Parameter(Mandatory = $true)][string]$InstallDir,
        [string]$Version = "3.0",
        [string]$Arch = "x64"
    )

    $CleanDir   = $InstallDir.Trim().Trim('"').TrimEnd('\')
    $PythonExe  = Join-Path $CleanDir "python.exe"
    $PythonwExe = Join-Path $CleanDir "pythonw.exe"
    if (-not (Test-Path -LiteralPath $PythonExe -PathType Leaf)) { return $false }

    $SysVersion = if ($Version -match '^(\d+\.\d+)') { $Matches[1] } else { "3" }
    $ArchSuffix = switch ($Arch.Trim().ToLowerInvariant()) { "arm64" { "-arm64" } "x86" { "-32" } default { "" } }
    $SysArch    = switch ($Arch.Trim().ToLowerInvariant()) { "arm64" { "ARM64" } "x86" { "32bit" } default { "64bit" } }
    $PepTag     = "${SysVersion}${ArchSuffix}"

    $TagKey = "Software\Python\PythonCore\$PepTag"
    $null   = Set-OfficialSoftwareRegistryKey -SubKey $TagKey -Values ([ordered]@{
        DisplayName     = "Python $Version ($SysArch)"
        SupportUrl      = "https://www.python.org/"
        SysArchitecture = $SysArch
        SysVersion      = $SysVersion
        Version         = $Version
    })

    $InstVals = [ordered]@{
        "(Default)"    = "$CleanDir\"
        ExecutablePath = $PythonExe
    }
    if (Test-Path -LiteralPath $PythonwExe -PathType Leaf) {
        $InstVals["WindowedExecutablePath"] = $PythonwExe
    }
    return (Set-OfficialSoftwareRegistryKey -SubKey "$TagKey\InstallPath" -Values $InstVals)
}

function Add-OfficialToolchainRegistry {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [Parameter(Mandatory = $true)][string]$InstallDir,
        [string]$Version = "unknown",
        [string]$Arch = "x64",
        [string]$InstallMode = ""
    )

    $CleanDir  = $InstallDir.Trim().Trim('"').TrimEnd('\')
    $AppExes   = [System.Collections.Generic.List[string]]::new()
    $BaseExes  = if ($Toolchain.ContainsKey('AppPathExes') -and $Toolchain.AppPathExes) { @($Toolchain.AppPathExes) } else { @($Toolchain.CheckExe) }
    foreach ($E in $BaseExes) { if (-not [string]::IsNullOrWhiteSpace($E) -and -not $AppExes.Contains($E)) { $AppExes.Add($E) } }
    if ($Toolchain.ContainsKey('StandardCheckExe') -and -not [string]::IsNullOrWhiteSpace($Toolchain.StandardCheckExe) -and -not $AppExes.Contains($Toolchain.StandardCheckExe)) {
        $AppExes.Add($Toolchain.StandardCheckExe)
    }

    $SubDirs = [System.Collections.Generic.List[string]]::new()
    foreach ($S in @($Toolchain.BinSubDirs)) { if (-not $SubDirs.Contains($S)) { $SubDirs.Add($S) } }
    if ($Toolchain.ContainsKey('StandardBinSubDirs') -and $Toolchain.StandardBinSubDirs) {
        foreach ($S in @($Toolchain.StandardBinSubDirs)) { if (-not $SubDirs.Contains($S)) { $SubDirs.Add($S) } }
    }
    $ExtraDirs = @($SubDirs | ForEach-Object { if ([string]::IsNullOrWhiteSpace($_) -or $_ -eq '.') { $CleanDir } else { Join-Path $CleanDir $_ } } | Where-Object { Test-Path -LiteralPath $_ -PathType Container })

    $Written = 0
    foreach ($RelExe in $AppExes) {
        if ([string]::IsNullOrWhiteSpace($RelExe)) { continue }
        $FullExe = Join-Path $CleanDir $RelExe
        if (Add-OfficialAppPathRegistry -ExePath $FullExe -ExtraPathDirs $ExtraDirs) { $Written++ }
    }

    # Official vendor-documented HKCU Software keys ONLY where an upstream standard exists
    if ($Toolchain.ContainsKey('OfficialRegistryHook') -and $Toolchain.OfficialRegistryHook -is [scriptblock]) {
        $null = & $Toolchain.OfficialRegistryHook -InstallDir $CleanDir -Version $Version -Arch $Arch
        $Written++
    }

    if ($Written -gt 0) {
        Write-Log "Registered official HKCU registry entries for '$($Toolchain.Name)' ($Version)." "SUCCESS"
    }
    return ($Written -gt 0)
}

function Test-OfficialToolchainRegistry {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [Parameter(Mandatory = $true)][string]$InstallDir
    )

    $CleanDir = $InstallDir.Trim().Trim('"').TrimEnd('\')
    $AppExes  = [System.Collections.Generic.List[string]]::new()
    $BaseExes = if ($Toolchain.ContainsKey('AppPathExes') -and $Toolchain.AppPathExes) { @($Toolchain.AppPathExes) } else { @($Toolchain.CheckExe) }
    foreach ($E in $BaseExes) { if (-not [string]::IsNullOrWhiteSpace($E) -and -not $AppExes.Contains($E)) { $AppExes.Add($E) } }
    if ($Toolchain.ContainsKey('StandardCheckExe') -and -not [string]::IsNullOrWhiteSpace($Toolchain.StandardCheckExe) -and -not $AppExes.Contains($Toolchain.StandardCheckExe)) {
        $AppExes.Add($Toolchain.StandardCheckExe)
    }

    foreach ($RelExe in $AppExes) {
        if ([string]::IsNullOrWhiteSpace($RelExe)) { continue }
        $ExeName = [System.IO.Path]::GetFileName($RelExe)
        $RegExe  = Find-ExeInOfficialAppPaths -ExeName $ExeName
        if ($RegExe -and (Test-RegistryValueMatchesDir -Value $RegExe -InstallDir $CleanDir)) {
            return $true
        }
    }
    return $false
}

function Add-ToolchainContextMenu {
    param(
        [Parameter(Mandatory = $true)][string]$RegistryKey,
        [Parameter(Mandatory = $true)][string]$MenuLabel,
        [Parameter(Mandatory = $true)][string]$IconPath,
        [Parameter(Mandatory = $true)][string]$CommandLine
    )

    $Specs = @(
        "Software\Classes\Directory\shell\$RegistryKey",
        "Software\Classes\Directory\Background\shell\$RegistryKey",
        "Software\Classes\Drive\shell\$RegistryKey"
    )
    $HKCU    = [Microsoft.Win32.Registry]::CurrentUser
    $Written = 0

    foreach ($Sub in $Specs) {
        $BaseKey = $null
        $CmdKey  = $null
        try {
            $BaseKey = $HKCU.CreateSubKey($Sub, $true)
            $BaseKey.SetValue("", $MenuLabel, [Microsoft.Win32.RegistryValueKind]::String)
            if (Test-Path -LiteralPath $IconPath -PathType Leaf) {
                $BaseKey.SetValue("Icon", $IconPath, [Microsoft.Win32.RegistryValueKind]::String)
            }
            $CmdKey = $BaseKey.CreateSubKey("command", $true)
            $CmdKey.SetValue("", $CommandLine, [Microsoft.Win32.RegistryValueKind]::String)
            $Written++
        } finally {
            if ($CmdKey)  { $CmdKey.Dispose() }
            if ($BaseKey) { $BaseKey.Dispose() }
        }
    }

    Write-Log "Registered Explorer context menu '$MenuLabel' ($Written/3)." "SUCCESS"
    return ($Written -eq 3)
}

function Get-RegistryStringValuesFromKey {
    param([Microsoft.Win32.RegistryKey]$Key)

    $Values = [System.Collections.Generic.List[string]]::new()
    if (-not $Key) { return ,$Values }

    foreach ($SubRel in @("", "InstallPath", "command", "shell\open\command")) {
        $TargetKey     = $null
        $DisposeTarget = $false
        try {
            if ($SubRel -eq "") { $TargetKey = $Key }
            else { $TargetKey = $Key.OpenSubKey($SubRel, $false); $DisposeTarget = $true }
            if (-not $TargetKey) { continue }

            foreach ($ValName in $TargetKey.GetValueNames()) {
                $Val = $TargetKey.GetValue($ValName, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                if ($Val -is [string] -and -not [string]::IsNullOrWhiteSpace($Val)) { $Values.Add($Val) }
            }
        } catch {}
        finally {
            if ($DisposeTarget -and $TargetKey) { $TargetKey.Dispose() }
        }
    }

    return ,$Values
}

function Remove-ToolchainRegistryForDir {
    param(
        [Parameter(Mandatory = $true)][string]$ToolchainId,
        [Parameter(Mandatory = $true)][string]$InstallDir
    )

    $CleanDir = $InstallDir.Trim().Trim('"').TrimEnd('\')
    $HKCU     = [Microsoft.Win32.Registry]::CurrentUser
    $Deleted  = 0

    # 1. Clean official vendor HKCU Software keys ONLY if their values match exact InstallDir
    foreach ($VendorKey in @("Software\Node.js", "Software\GitForWindows")) {
        $ParentSub = Split-Path -Path $VendorKey -Parent
        $ChildName = Split-Path -Path $VendorKey -Leaf
        $PKey = $null
        try {
            $PKey = $HKCU.OpenSubKey($ParentSub, $true)
            if ($PKey) {
                $CKey = $PKey.OpenSubKey($ChildName, $false)
                if ($CKey) {
                    $Vals = Get-RegistryStringValuesFromKey -Key $CKey
                    $CKey.Dispose()
                    if (@($Vals | Where-Object { Test-RegistryValueMatchesDir -Value $_ -InstallDir $CleanDir }).Count -gt 0) {
                        $PKey.DeleteSubKeyTree($ChildName, $false)
                        $Deleted++
                    }
                }
            }
        } catch {}
        finally {
            if ($PKey) { $PKey.Dispose() }
        }
    }

    # 2. Clean official PEP 514 PythonCore tags matching exact InstallDir
    $PyParent = $null
    try {
        $PyParent = $HKCU.OpenSubKey("Software\Python\PythonCore", $true)
        if ($PyParent) {
            $ToDel = [System.Collections.Generic.List[string]]::new()
            foreach ($Tag in $PyParent.GetSubKeyNames()) {
                $TKey = $PyParent.OpenSubKey($Tag, $false)
                if ($TKey) {
                    $Vals = Get-RegistryStringValuesFromKey -Key $TKey
                    $TKey.Dispose()
                    if (@($Vals | Where-Object { Test-RegistryValueMatchesDir -Value $_ -InstallDir $CleanDir }).Count -gt 0) {
                        $ToDel.Add($Tag)
                    }
                }
            }
            foreach ($Tag in $ToDel) {
                $PyParent.DeleteSubKeyTree($Tag, $false)
                $Deleted++
            }
        }
    } catch {}
    finally {
        if ($PyParent) { $PyParent.Dispose() }
    }

    # 3. Clean official Windows App Paths & Explorer Shell context menu containers matching exact InstallDir
    $Containers = @(
        "Software\Classes\Directory\shell",
        "Software\Classes\Directory\Background\shell",
        "Software\Classes\Drive\shell",
        "Software\Microsoft\Windows\CurrentVersion\App Paths"
    )

    foreach ($SubKey in $Containers) {
        $ParentKey = $null
        try {
            $ParentKey = $HKCU.OpenSubKey($SubKey, $true)
            if (-not $ParentKey) { continue }

            $ToDelete = [System.Collections.Generic.List[string]]::new()
            foreach ($ChildName in $ParentKey.GetSubKeyNames()) {
                $ChildKey = $null
                try {
                    $ChildKey = $ParentKey.OpenSubKey($ChildName, $false)
                    if (-not $ChildKey) { continue }
                    foreach ($Val in (Get-RegistryStringValuesFromKey -Key $ChildKey)) {
                        if (Test-RegistryValueMatchesDir -Value $Val -InstallDir $CleanDir) {
                            $ToDelete.Add($ChildName)
                            break
                        }
                    }
                } catch {}
                finally {
                    if ($ChildKey) { $ChildKey.Dispose() }
                }
            }

            foreach ($Name in $ToDelete) {
                $ParentKey.DeleteSubKeyTree($Name, $false)
                $Deleted++
            }
        } catch {}
        finally {
            if ($ParentKey) { $ParentKey.Dispose() }
        }
    }

    if ($Deleted -gt 0) {
        Write-Log "Removed $Deleted official HKCU registry key(s) matching '$CleanDir'." "SUCCESS"
    }
    return $Deleted
}
