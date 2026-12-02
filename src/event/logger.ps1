# ==============================================================================
# Centralized Verbose File Logger & Automatic Log Retention Pruner
# ==============================================================================

if (-not (Get-Command -Name Show-WgetProgress -ErrorAction SilentlyContinue)) {
    . "$PSScriptRoot\progress.ps1"
}

if (-not (Get-Variable -Name LoggerState -Scope Script -ErrorAction SilentlyContinue)) {
    $script:LoggerState = @{
        LogFilePath  = $null
        Component    = "general"
        ProjectName  = "portable-toolchain-manager"
        SessionStart = [DateTime]::MinValue
        Initialized  = $false
        QuietConsole = $false
    }
}

function Resolve-ProjectRoot {
    param([string]$ScriptRoot = "")

    if (-not [string]::IsNullOrWhiteSpace($ScriptRoot)) {
        return $ScriptRoot.Trim().Trim('"').TrimEnd('\')
    }
    return (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent)
}

function Get-SafeFilePrefix {
    param([string]$RawName)

    if ([string]::IsNullOrWhiteSpace($RawName)) {
        return "portable-toolchain-manager"
    }
    $Safe = ($RawName.Trim() -replace '[^a-zA-Z0-9._-]', '-').Trim('-')
    if ([string]::IsNullOrWhiteSpace($Safe)) {
        return "portable-toolchain-manager"
    }
    return $Safe
}

function Invoke-LogPruning {
    param(
        [Parameter(Mandatory = $true)]
        [string]$LogsDir,

        [int]$RetentionDays = 30
    )

    $PrunedFiles = [System.Collections.Generic.List[string]]::new()
    if ($RetentionDays -le 0 -or -not (Test-Path -LiteralPath $LogsDir)) {
        return ,$PrunedFiles
    }

    $Cutoff = (Get-Date).AddDays(-$RetentionDays)
    Get-ChildItem -LiteralPath $LogsDir -Filter "*.log" -File -ErrorAction SilentlyContinue | ForEach-Object {
        if ($_.LastWriteTime -lt $Cutoff) {
            try {
                Remove-Item -LiteralPath $_.FullName -Force -ErrorAction Stop
                $PrunedFiles.Add($_.Name)
            } catch {}
        }
    }

    return ,$PrunedFiles
}

function Initialize-Logger {
    param(
        [string]$ScriptRoot = "",
        [string]$Component = "general",
        [int]$RetentionDays = 30,
        [string]$LogPrefix = "",
        [string]$CustomLogPath = "",
        [hashtable]$Context = $null
    )

    $Root    = Resolve-ProjectRoot -ScriptRoot $ScriptRoot
    $LogsDir = Join-Path $Root "logs"
    $PrunedFiles = [System.Collections.Generic.List[string]]::new()

    if (-not [string]::IsNullOrWhiteSpace($CustomLogPath)) {
        $LogFile   = $CustomLogPath.Trim().Trim('"')
        $ParentDir = Split-Path -Path $LogFile -Parent
        if (-not [string]::IsNullOrWhiteSpace($ParentDir) -and -not (Test-Path -LiteralPath $ParentDir)) {
            New-Item -ItemType Directory -Path $ParentDir -Force | Out-Null
        }
        $ProjectName = Get-SafeFilePrefix -RawName (Split-Path -Path $Root -Leaf)
    } else {
        if (-not (Test-Path -LiteralPath $LogsDir)) {
            New-Item -ItemType Directory -Path $LogsDir -Force | Out-Null
        }
        $ProjectName = if (-not [string]::IsNullOrWhiteSpace($LogPrefix)) {
            Get-SafeFilePrefix -RawName $LogPrefix
        } else {
            Get-SafeFilePrefix -RawName (Split-Path -Path $Root -Leaf)
        }
        $PrunedFiles = Invoke-LogPruning -LogsDir $LogsDir -RetentionDays $RetentionDays
        $DateStamp   = (Get-Date).ToString("yyyy-MM-dd")
        $LogFile     = Join-Path $LogsDir "$ProjectName-$DateStamp.log"
    }

    $Now = Get-Date
    $script:LoggerState.LogFilePath  = $LogFile
    $script:LoggerState.Component    = $Component
    $script:LoggerState.ProjectName  = $ProjectName
    $script:LoggerState.SessionStart = $Now
    $script:LoggerState.Initialized  = $true

    $OsDesc = [System.Runtime.InteropServices.RuntimeInformation]::OSDescription
    $HeaderLines = [System.Collections.Generic.List[string]]::new()
    $HeaderLines.Add("================================================================================")
    $HeaderLines.Add("SESSION START | Timestamp: $($Now.ToString('yyyy-MM-dd HH:mm:ss.fff')) | Project: $ProjectName | Component: $Component")
    $HeaderLines.Add("ENVIRONMENT   | PID: $PID | PSVersion: $($PSVersionTable.PSVersion) | OS: $OsDesc")
    $HeaderLines.Add("LOGGING       | Root: $Root | File: $LogFile | Retention: ${RetentionDays}d | Pruned: $($PrunedFiles.Count)")

    if ($Context -and $Context.Count -gt 0) {
        $Pairs = foreach ($Key in ($Context.Keys | Sort-Object)) {
            $Val = if ($null -eq $Context[$Key] -or [string]::IsNullOrWhiteSpace([string]$Context[$Key])) { "<empty>" } else { [string]$Context[$Key] }
            "$Key='$Val'"
        }
        $HeaderLines.Add("CONTEXT       | $($Pairs -join ' | ')")
    }
    $HeaderLines.Add("================================================================================")

    Add-Content -LiteralPath $LogFile -Value ($HeaderLines -join [Environment]::NewLine) -Encoding UTF8
    return $LogFile
}

function Get-CurrentLogFilePath {
    return $script:LoggerState.LogFilePath
}

function Write-Log {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Message,

        [ValidateSet("INFO", "WARN", "ERROR", "SUCCESS", "DEBUG", "TRACE")]
        [string]$Level = "INFO"
    )

    $Stack  = Get-PSCallStack
    $Caller = if ($Stack.Count -gt 1) { $Stack[1] } else { $null }
    $Loc = if ($Caller -and $Caller.ScriptName) {
        "$(Split-Path $Caller.ScriptName -Leaf):$($Caller.ScriptLineNumber)"
    } else {
        $script:LoggerState.Component
    }

    $Timestamp = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss.fff")
    $Line = "[$Timestamp] [$($Level.PadRight(7))] [$Loc] $Message"

    if ($script:LoggerState.LogFilePath) {
        try {
            Add-Content -LiteralPath $script:LoggerState.LogFilePath -Value $Line -Encoding UTF8 -ErrorAction SilentlyContinue
        } catch {}
    }

    if ($Level -in @("DEBUG", "TRACE") -or $script:LoggerState.QuietConsole) { return }

    Clear-ProgressLine

    $Color = switch ($Level) {
        "INFO"    { "Cyan" }
        "WARN"    { "Yellow" }
        "ERROR"   { "Red" }
        "SUCCESS" { "Green" }
        default   { "White" }
    }

    Write-Host "  [$Level] $Message" -ForegroundColor $Color
}

function Write-ExceptionLog {
    param(
        [Parameter(Mandatory = $true)]
        $ErrorRecord,

        [string]$Context = "Unhandled error"
    )

    $Msg = if ($ErrorRecord.Exception) { $ErrorRecord.Exception.Message } else { [string]$ErrorRecord }
    Write-Log "${Context}: $Msg" "ERROR"

    if ($ErrorRecord.Exception) {
        Write-Log "Exception Type: $($ErrorRecord.Exception.GetType().FullName)" "DEBUG"
        if ($ErrorRecord.Exception.InnerException) {
            Write-Log "Inner Exception: $($ErrorRecord.Exception.InnerException.GetType().FullName): $($ErrorRecord.Exception.InnerException.Message)" "DEBUG"
        }
    }
    if ($ErrorRecord.ScriptStackTrace) {
        $Trace = ($ErrorRecord.ScriptStackTrace -replace '\r?\n', ' <- ').Trim()
        Write-Log "StackTrace: $Trace" "DEBUG"
    }
}

function Close-Logger {
    param([string]$Status = "Completed")

    if (-not $script:LoggerState.Initialized -or -not $script:LoggerState.LogFilePath) { return }

    $Now     = Get-Date
    $Elapsed = $Now - $script:LoggerState.SessionStart
    $Footer  = @(
        "--------------------------------------------------------------------------------",
        "SESSION END   | Timestamp: $($Now.ToString('yyyy-MM-dd HH:mm:ss.fff')) | Component: $($script:LoggerState.Component) | Status: $Status | Duration: $([Math]::Round($Elapsed.TotalSeconds, 2))s",
        "--------------------------------------------------------------------------------"
    ) -join [Environment]::NewLine

    try {
        Add-Content -LiteralPath $script:LoggerState.LogFilePath -Value $Footer -Encoding UTF8 -ErrorAction SilentlyContinue
    } catch {}

    $script:LoggerState.Initialized = $false
    $script:LoggerState.LogFilePath = $null
}
