# ==============================================================================
# User PATH & Environment Variable Manager (Add, Remove, Inspect & Broadcast)
# ==============================================================================

if (-not (Get-Command -Name Write-Log -ErrorAction SilentlyContinue)) {
    . "$(Split-Path -Path $PSScriptRoot -Parent)\event\logger.ps1"
}

function Send-EnvironmentChangeBroadcast {
    try {
        if (-not ("Win32.NativeEnvBroadcast" -as [type])) {
            Add-Type -Namespace Win32 -Name NativeEnvBroadcast -MemberDefinition @"
[DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Auto)]
public static extern IntPtr SendMessageTimeout(
    IntPtr hWnd,
    uint Msg,
    UIntPtr wParam,
    string lParam,
    uint fuFlags,
    uint uTimeout,
    out UIntPtr lpdwResult
);
"@ -ErrorAction Stop
        }

        $Result = [UIntPtr]::Zero
        [void][Win32.NativeEnvBroadcast]::SendMessageTimeout(
            [IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, "Environment", 0x0002, 2000, [ref]$Result
        )
    } catch {
        Write-Log "Skipped WM_SETTINGCHANGE broadcast: $_" "TRACE"
    }
}

function Get-NormalizedPathEntries {
    param([string]$RawPath)

    $Entries = [System.Collections.Generic.List[string]]::new()
    if ([string]::IsNullOrWhiteSpace($RawPath)) { return ,$Entries }

    foreach ($Segment in ($RawPath -split ';')) {
        $Trimmed = $Segment.Trim()
        if (-not [string]::IsNullOrWhiteSpace($Trimmed)) { $Entries.Add($Trimmed) }
    }
    return ,$Entries
}

function Test-UserPathDirectory {
    param([Parameter(Mandatory = $true)][string]$Directory)

    $CleanDir = $Directory.Trim().Trim('"').TrimEnd('\')
    $Entries  = Get-NormalizedPathEntries -RawPath ([Environment]::GetEnvironmentVariable("Path", "User"))
    foreach ($Entry in $Entries) {
        if ($Entry.TrimEnd('\').Equals($CleanDir, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

function Add-UserPathDirectory {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Directory,

        [switch]$Prepend,

        [switch]$AlsoUpdateProcessPath
    )

    $CleanDir = $Directory.Trim().Trim('"').TrimEnd('\')
    if (-not (Test-Path -LiteralPath $CleanDir -PathType Container)) {
        Write-Log "Skipping User PATH update; directory '$CleanDir' does not exist." "DEBUG"
        return $false
    }

    $Entries = Get-NormalizedPathEntries -RawPath ([Environment]::GetEnvironmentVariable("Path", "User"))
    $Already = $false
    foreach ($Entry in $Entries) {
        if ($Entry.TrimEnd('\').Equals($CleanDir, [System.StringComparison]::OrdinalIgnoreCase)) {
            $Already = $true
            break
        }
    }

    if (-not $Already) {
        if ($Prepend) { $Entries.Insert(0, $CleanDir) } else { $Entries.Add($CleanDir) }
        [Environment]::SetEnvironmentVariable("Path", ($Entries -join ';'), "User")
        Send-EnvironmentChangeBroadcast
        Write-Log "Added '$CleanDir' to User PATH." "SUCCESS"
    }

    if ($AlsoUpdateProcessPath) {
        $ProcEntries = Get-NormalizedPathEntries -RawPath $env:Path
        $InProc = $false
        foreach ($PE in $ProcEntries) {
            if ($PE.TrimEnd('\').Equals($CleanDir, [System.StringComparison]::OrdinalIgnoreCase)) { $InProc = $true; break }
        }
        if (-not $InProc) { $env:Path = "$CleanDir;$env:Path" }
    }

    return $true
}

function Remove-UserPathEntry {
    param([Parameter(Mandatory = $true)][string]$TargetDir)

    $CleanDir  = $TargetDir.Trim().Trim('"').TrimEnd('\')
    $DirPrefix = $CleanDir + "\"
    $Current   = [Environment]::GetEnvironmentVariable("Path", "User")
    if ([string]::IsNullOrWhiteSpace($Current)) { return $false }

    $Entries   = Get-NormalizedPathEntries -RawPath $Current
    $Remaining = [System.Collections.Generic.List[string]]::new()
    $Removed   = [System.Collections.Generic.List[string]]::new()

    foreach ($Entry in $Entries) {
        $Normalized = $Entry.TrimEnd('\')
        if ($Normalized.Equals($CleanDir, [System.StringComparison]::OrdinalIgnoreCase) -or
            $Normalized.StartsWith($DirPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
            $Removed.Add($Entry)
        } else {
            $Remaining.Add($Entry)
        }
    }

    if ($Removed.Count -gt 0) {
        [Environment]::SetEnvironmentVariable("Path", ($Remaining -join ';'), "User")
        Send-EnvironmentChangeBroadcast
        Write-Log "Removed $($Removed.Count) User PATH entry(ies) for '$CleanDir'." "SUCCESS"
        return $true
    }
    return $false
}

function Set-UserEnvVar {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name,

        [string]$Value,

        [switch]$SkipBroadcast
    )

    [Environment]::SetEnvironmentVariable($Name, $Value, "User")
    if ([string]::IsNullOrEmpty($Value)) {
        [Environment]::SetEnvironmentVariable($Name, $null, "Process")
    } else {
        [Environment]::SetEnvironmentVariable($Name, $Value, "Process")
    }

    if (-not $SkipBroadcast) { Send-EnvironmentChangeBroadcast }
}

function Set-ToolchainEnvMap {
    param(
        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$EnvMap
    )

    if (-not $EnvMap -or $EnvMap.Count -eq 0) { return 0 }
    foreach ($Name in $EnvMap.Keys) {
        Set-UserEnvVar -Name $Name -Value ([string]$EnvMap[$Name]) -SkipBroadcast
    }
    Send-EnvironmentChangeBroadcast
    Write-Log "Configured $($EnvMap.Count) portable User environment variable(s)." "SUCCESS"
    return $EnvMap.Count
}

function Remove-ToolchainEnvVarsForDir {
    param(
        [Parameter(Mandatory = $true)]
        [string]$InstallDir,

        [string[]]$EnvNames = @(),

        [hashtable]$FlagVars = @{}
    )

    $CleanDir  = $InstallDir.Trim().Trim('"').TrimEnd('\')
    $DirPrefix = $CleanDir + "\"
    $Removed   = 0
    $AnyPath   = $false

    foreach ($Name in $EnvNames) {
        $Cur = [Environment]::GetEnvironmentVariable($Name, "User")
        if ([string]::IsNullOrWhiteSpace($Cur)) { continue }
        $Norm = $Cur.Trim().Trim('"').TrimEnd('\')
        if ($Norm.Equals($CleanDir, [System.StringComparison]::OrdinalIgnoreCase) -or
            $Norm.StartsWith($DirPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
            $AnyPath = $true
            Set-UserEnvVar -Name $Name -Value $null -SkipBroadcast
            $Removed++
        }
    }

    if ($AnyPath -and $FlagVars) {
        foreach ($FlagKey in $FlagVars.Keys) {
            $Cur = [Environment]::GetEnvironmentVariable($FlagKey, "User")
            if ($Cur -ieq [string]$FlagVars[$FlagKey]) {
                Set-UserEnvVar -Name $FlagKey -Value $null -SkipBroadcast
                $Removed++
            }
        }
    }

    if ($Removed -gt 0) {
        Send-EnvironmentChangeBroadcast
        Write-Log "Removed $Removed portable User environment variable(s) pointing to '$CleanDir'." "SUCCESS"
    }
    return $Removed
}
