# ==============================================================================
# Throttled wget/docker-Style Inline Terminal Progress Bar
# ==============================================================================

if (-not (Get-Variable -Name ProgressState -Scope Script -ErrorAction SilentlyContinue)) {
    $script:ProgressState = @{
        Active    = $false
        LastTick  = [DateTime]::MinValue
        StartTime = [DateTime]::MinValue
        LastTask  = ""
    }
}

function Test-ConsoleInteractive {
    try {
        if ([Console]::IsOutputRedirected) { return $false }
        $null = [Console]::WindowWidth
        return $true
    } catch {
        return $false
    }
}

function Clear-ProgressLine {
    if (-not $script:ProgressState.Active) { return }

    if (Test-ConsoleInteractive) {
        try {
            $Width = [Console]::WindowWidth - 1
            if ($Width -lt 20) { $Width = 79 }
            [Console]::Write("`r" + (" " * $Width) + "`r")
        } catch {
            Write-Host ""
        }
    }
    $script:ProgressState.Active = $false
}

function Show-WgetProgress {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Task,

        [Parameter(Mandatory = $true)]
        [int]$Percent,

        [string]$Stats = "",

        [int]$ThrottleMs = 75,

        [switch]$Complete
    )

    $Now = Get-Date
    if (-not $script:ProgressState.Active -or $Percent -eq 0 -or $script:ProgressState.LastTask -ne $Task) {
        $script:ProgressState.StartTime = $Now
        $script:ProgressState.LastTask  = $Task
    }

    if (-not $Complete -and $Percent -gt 0 -and ($Now - $script:ProgressState.LastTick).TotalMilliseconds -lt $ThrottleMs) {
        return
    }

    $script:ProgressState.LastTick = $Now
    $script:ProgressState.Active   = $true

    $Clamped = [Math]::Max(0, [Math]::Min(100, $Percent))
    $Elapsed = $Now - $script:ProgressState.StartTime
    $TimeStr = "{0:mm\:ss}" -f $Elapsed

    $BarWidth = 28
    $Filled   = [Math]::Floor(($Clamped / 100) * $BarWidth)
    if ($Clamped -ge 100) {
        $Bar = "=" * $BarWidth
    } elseif ($Filled -gt 0) {
        $Bar = ("=" * ($Filled - 1)) + ">" + (" " * ($BarWidth - $Filled))
    } else {
        $Bar = ">" + (" " * ($BarWidth - 1))
    }

    $Label  = $Task.PadRight(15).Substring(0, 15)
    $PctStr = "{0,3}%" -f $Clamped
    $Line   = if ([string]::IsNullOrWhiteSpace($Stats)) {
        "$Label $PctStr [$Bar] [$TimeStr]"
    } else {
        "$Label $PctStr [$Bar] $Stats [$TimeStr]"
    }

    if (Test-ConsoleInteractive) {
        try {
            $MaxW = [Console]::WindowWidth - 1
            if ($MaxW -gt 20 -and $Line.Length -gt $MaxW) {
                $Line = $Line.Substring(0, $MaxW)
            }
            $Padded = if ($MaxW -gt $Line.Length) { $Line.PadRight($MaxW) } else { $Line }
            [Console]::Write("`r$Padded")
        } catch {
            [Console]::Write("`r$Line")
        }

        if ($Complete) {
            [Console]::WriteLine("")
            $script:ProgressState.Active = $false
        }
    } elseif ($Complete) {
        Write-Host $Line
        $script:ProgressState.Active = $false
    }
}
