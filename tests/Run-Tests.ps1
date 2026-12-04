#Requires -Version 7.0
<#
.SYNOPSIS
    Modular PowerShell 7 Test Suite Runner (Interactive TUI & Headless CLI) for Toolchain Manager.
.DESCRIPTION
    Auto-discovers every *.Tests.ps1 module under tests\suites\.
    - No flags: launches the compact, flicker-free PowerShell 7 Test TUI.
    - CLI flags (--list, --all, --suite <names>, --live, --pester, --native, --verbose, --help):
      headless execution suitable for local scripts and GitHub Actions CI.
#>
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$CliArgs = @()
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:WasPsVerbose   = ($VerbosePreference -eq 'Continue')
$VerbosePreference     = 'SilentlyContinue'

$script:TestsRoot  = $PSScriptRoot
$script:SuitesDir  = Join-Path $PSScriptRoot 'suites'
$script:RepoRoot   = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path

. (Join-Path $PSScriptRoot 'helpers\TestHarness.ps1')

try {
    [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
    [Console]::InputEncoding  = [System.Text.UTF8Encoding]::new($false)
    if (-not [Console]::IsOutputRedirected) { [Console]::Title = 'Toolchain Manager — Test Suite' }
} catch {}

# ============================================================================
# ANSI Styling Palette
# ============================================================================
$script:UseAnsi = $true
try { if ([Console]::IsOutputRedirected -or $env:NO_COLOR) { $script:UseAnsi = $false } } catch { $script:UseAnsi = $false }
$E = [char]27
$script:C = if ($script:UseAnsi) {
    @{
        Reset   = "$E[0m"; Bold = "$E[1m"; Norm = "$E[22m"
        Border  = "$E[38;5;240m"; Muted = "$E[38;5;245m"; Dim = "$E[38;5;242m"
        Text    = "$E[38;5;252m"; Bright = "$E[1;97m"
        Accent  = "$E[38;5;81m"; AccentB = "$E[1;38;5;81m"
        Amber   = "$E[38;5;214m"; AmberB = "$E[1;38;5;214m"
        Green   = "$E[38;5;78m"; GreenB = "$E[1;38;5;78m"
        Red     = "$E[38;5;203m"; RedB = "$E[1;38;5;203m"
        SelBg   = "$E[48;5;236m"; ClearLn = "$E[K"; ClearDn = "$E[J"; ClrAll = "$E[2J$E[H"
    }
} else {
    @{
        Reset = ''; Bold = ''; Norm = ''; Border = ''; Muted = ''; Dim = ''; Text = ''; Bright = ''
        Accent = ''; AccentB = ''; Amber = ''; AmberB = ''; Green = ''; GreenB = ''; Red = ''; RedB = ''
        SelBg = ''; ClearLn = ''; ClearDn = ''; ClrAll = ''
    }
}

function Test-HasPester5 {
    $P5 = Get-Module -ListAvailable -Name Pester -Verbose:$false -ErrorAction SilentlyContinue | Where-Object { $_.Version -ge [version]'5.0.0' } | Select-Object -First 1
    return ($null -ne $P5)
}

function Get-DiscoveredSuites {
    $List = [System.Collections.Generic.List[hashtable]]::new()
    if (-not (Test-Path -LiteralPath $script:SuitesDir -PathType Container)) { return @() }

    $Files = @(Get-ChildItem -LiteralPath $script:SuitesDir -Filter '*.Tests.ps1' -File | Sort-Object Name)
    $Pool  = @('1','2','3','4','5','6','7','8','9','0')
    for ($i = 0; $i -lt $Files.Count; $i++) {
        $F    = $Files[$i]
        $Raw  = Get-Content -LiteralPath $F.FullName -Raw -Encoding UTF8
        $Desc = if ($Raw -match "Describe\s+'([^']+)'") { $Matches[1] -replace '^Toolchain Manager\s+—\s+', '' } else { $F.BaseName -replace '\.Tests$', '' }
        $Live = ($Raw -match '(?m)^\s*#\s*TmTest-Tag:\s*Live\s*$')
        $Slug = ($F.BaseName -replace '\.Tests$', '').ToLowerInvariant()
        $List.Add(@{
            Key      = $(if ($i -lt $Pool.Count) { $Pool[$i] } else { '-' })
            Slug     = $Slug
            FileName = $F.Name
            Path     = $F.FullName
            Title    = $Desc
            IsLive   = $Live
            Tag      = $(if ($Live) { 'LIVE' } else { 'UNIT' })
            Status   = 'UNTESTED'
            Passed   = 0
            Failed   = 0
            Total    = 0
        })
    }
    return $List.ToArray()
}

function Show-TestCliHelp {
    $c = $script:C
    @"
$($c.AccentB)Toolchain Manager — Modular Test Suite Runner$($c.Reset) $($c.Muted)(PowerShell 7.x · Pester 5 & Zero-Dependency Native Engine)$($c.Reset)

$($c.Bright)USAGE$($c.Reset)
  tests\RunTests.bat                             Open interactive Test Suite TUI
  tests\RunTests.bat --list                      List all auto-discovered test suites under tests\suites\
  tests\RunTests.bat --all                       Run all offline/unit suites (excludes 'Live' network suite)
  tests\RunTests.bat --all --live                Run ALL suites including Live upstream endpoint checks
  tests\RunTests.bat --suite <names>             Run specific suite(s) by number, slug, or keyword (comma-separated)
  tests\RunTests.bat --live                      Run only the Live upstream endpoint suite
  tests\RunTests.bat --help                      Show this help

$($c.Bright)OPTIONS$($c.Reset)
  --pester            Force Pester 5 engine (used by GitHub Actions CI)
  --native            Force built-in zero-dependency PowerShell 7 test engine
  --verbose           Show millisecond timings per test case
  --no-pause          Skip interactive pause prompt

$($c.Bright)EXAMPLES$($c.Reset)
  tests\RunTests.bat --all
  tests\RunTests.bat --suite catalog,discovery
  tests\RunTests.bat --suite 01,06 --verbose
  tests\RunTests.bat --all --pester
  tests\RunTests.bat --live
"@ | Write-Output
}

function Invoke-SelectedSuites {
    param(
        [Parameter(Mandatory = $true)][hashtable[]]$Suites,
        [ValidateSet('auto', 'pester', 'native')][string]$Engine = 'auto',
        [switch]$VerboseCases
    )

    $HasP5 = Test-HasPester5
    $UseEngine = if ($Engine -eq 'pester') {
        if (-not $HasP5) { throw "Pester 5+ is not installed. Run 'Install-Module Pester -MinimumVersion 5.0.0 -Scope CurrentUser' or omit --pester to use the built-in native engine." }
        'pester'
    } elseif ($Engine -eq 'native') {
        'native'
    } else {
        if ($HasP5) { 'pester' } else { 'native' }
    }

    $Sw = [System.Diagnostics.Stopwatch]::StartNew()
    $TotalPassed = 0
    $TotalFailed = 0
    $TotalCases  = 0

    Write-Host ""
    Write-Host ("  Running {0} suite(s) via [{1}] engine..." -f $Suites.Count, $UseEngine.ToUpperInvariant()) -ForegroundColor Cyan

    if ($UseEngine -eq 'pester') {
        Import-Module Pester -MinimumVersion 5.0.0 -Force
        foreach ($S in $Suites) {
            $PConfig = New-PesterConfiguration
            $PConfig.Run.Path = $S.Path
            $PConfig.Run.PassThru = $true
            $PConfig.Output.Verbosity = if ($VerboseCases) { 'Detailed' } else { 'Normal' }
            $Res = Invoke-Pester -Configuration $PConfig
            $S.Passed = $Res.PassedCount
            $S.Failed = $Res.FailedCount
            $S.Total  = $Res.TotalCount
            $S.Status = if ($Res.FailedCount -eq 0) { 'PASS' } else { 'FAIL' }
            $TotalPassed += $Res.PassedCount
            $TotalFailed += $Res.FailedCount
            $TotalCases  += $Res.TotalCount
        }
    } else {
        foreach ($S in $Suites) {
            $Res = Invoke-TmNativeSuiteFile -Path $S.Path -VerboseCases:$VerboseCases
            $S.Passed = $Res.Passed
            $S.Failed = $Res.Failed
            $S.Total  = $Res.Total
            $S.Status = if ($Res.Failed -eq 0) { 'PASS' } else { 'FAIL' }
            $TotalPassed += $Res.Passed
            $TotalFailed += $Res.Failed
            $TotalCases  += $Res.Total
        }
    }

    $Sw.Stop()
    $Sec = [Math]::Round($Sw.Elapsed.TotalSeconds, 2)
    Write-Host ""
    $Color = if ($TotalFailed -eq 0) { 'Green' } else { 'Red' }
    $Tag   = if ($TotalFailed -eq 0) { 'PASS' } else { 'FAIL' }
    Write-Host ("  [{0}] {1}/{2} test(s) passed, {3} failed across {4} suite(s) in {5}s." -f $Tag, $TotalPassed, $TotalCases, $TotalFailed, $Suites.Count, $Sec) -ForegroundColor $Color
    Write-Host ""

    return @{ Passed = $TotalPassed; Failed = $TotalFailed; Total = $TotalCases; ElapsedSec = $Sec }
}

# ============================================================================
# CLI Flag Parsing
# ============================================================================
$Suites      = @(Get-DiscoveredSuites)
$CliMode     = $null
$OptSuites   = ''
$OptLive     = $false
$OptEngine   = 'auto'
$OptVerbose  = $script:WasPsVerbose
$NoPause     = $false

if ($CliArgs.Count -gt 0) {
    for ($i = 0; $i -lt $CliArgs.Count; $i++) {
        $arg = $CliArgs[$i]
        switch -Regex ($arg) {
            '^(--help|-h|/\?|-help)$' { Show-TestCliHelp; exit 0 }
            '^(--list|-l)$'           { $CliMode = 'list' }
            '^(--all|-a)$'            { $CliMode = 'all' }
            '^(--suite|-s)$' {
                if (($i + 1) -ge $CliArgs.Count) { [Console]::Error.WriteLine("[ERROR] Missing <names> after $arg."); exit 2 }
                $CliMode = 'suite'; $OptSuites = $CliArgs[++$i]
            }
            '^(--live)$'              { $OptLive = $true; if (-not $CliMode) { $CliMode = 'live' } }
            '^(--pester)$'            { $OptEngine = 'pester' }
            '^(--native)$'            { $OptEngine = 'native' }
            '^(--verbose|-v)$'        { $OptVerbose = $true }
            '^(--no-pause|-nopause)$' { $NoPause = $true }
            default {
                [Console]::Error.WriteLine("[ERROR] Unknown argument: '$arg'. Run with --help for usage.")
                exit 2
            }
        }
    }
}

if ($null -ne $CliMode) {
    switch ($CliMode) {
        'list' {
            $c = $script:C
            Write-Host ''
            Write-Host ("  {0}Toolchain Manager Test Suites{1}  {2}({3} discovered under tests\suites\){1}" -f $c.AccentB, $c.Reset, $c.Muted, $Suites.Count)
            Write-Host ''
            foreach ($S in $Suites) {
                $tCol = if ($S.IsLive) { $c.Amber } else { $c.Accent }
                Write-Host ("  {0}[{1}]{2}  {3}{4,-4}{2}  {5}{6,-28}{2}  {7}{8}{2}" -f $c.Accent, $S.Key, $c.Reset, $tCol, $S.Tag, $c.Text, $S.Slug, $c.Muted, $S.Title)
            }
            Write-Host ''
            exit 0
        }
        'all' {
            $Pick = if ($OptLive) { $Suites } else { @($Suites | Where-Object { -not $_.IsLive }) }
            $Res  = Invoke-SelectedSuites -Suites $Pick -Engine $OptEngine -VerboseCases:$OptVerbose
            exit $(if ($Res.Failed -eq 0) { 0 } else { 1 })
        }
        'live' {
            $Pick = @($Suites | Where-Object { $_.IsLive })
            $Res  = Invoke-SelectedSuites -Suites $Pick -Engine $OptEngine -VerboseCases:$OptVerbose
            exit $(if ($Res.Failed -eq 0) { 0 } else { 1 })
        }
        'suite' {
            $Tokens = @($OptSuites -split '[,;]+' | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            $Pick   = [System.Collections.Generic.List[hashtable]]::new()
            foreach ($Tok in $Tokens) {
                foreach ($S in $Suites) {
                    if ($S.Key -ieq $Tok -or $S.Slug -like "*$Tok*" -or $S.Title -ilike "*$Tok*") {
                        if (-not $Pick.Contains($S)) { $Pick.Add($S) }
                    }
                }
            }
            if ($Pick.Count -eq 0) {
                [Console]::Error.WriteLine("[ERROR] No suites matched '$OptSuites'. Run '--list' to view available suites.")
                exit 2
            }
            $Res = Invoke-SelectedSuites -Suites $Pick.ToArray() -Engine $OptEngine -VerboseCases:$OptVerbose
            exit $(if ($Res.Failed -eq 0) { 0 } else { 1 })
        }
    }
}

# ============================================================================
# Interactive Test Suite TUI
# ============================================================================
$script:CanReadKey = $true
try { if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) { $script:CanReadKey = $false } } catch { $script:CanReadKey = $false }
if (-not $script:CanReadKey) {
    $Pick = @($Suites | Where-Object { -not $_.IsLive })
    $Res  = Invoke-SelectedSuites -Suites $Pick -Engine $OptEngine -VerboseCases:$OptVerbose
    exit $(if ($Res.Failed -eq 0) { 0 } else { 1 })
}

$script:ActiveEngine = if ($OptEngine -ne 'auto') { $OptEngine } elseif (Test-HasPester5) { 'pester' } else { 'native' }
$script:ActiveVerb   = $OptVerbose
$script:Toast        = ''
$script:ToastKind    = 'info'

function Format-TuiTrunc {
    param([string]$Text, [int]$MaxLen)
    if ($MaxLen -le 0) { return '' }
    if ($Text.Length -le $MaxLen) { return $Text }
    if ($MaxLen -eq 1) { return $Text.Substring(0, 1) }
    return ($Text.Substring(0, $MaxLen - 1) + ([char]0x2026))
}

function Render-TestTui {
    param([int]$SelectedIdx, [switch]$FullClear)

    $c = $script:C
    $w = 96
    try { $cw = [Console]::WindowWidth; if ($cw -gt 0) { $w = [Math]::Max(76, [Math]::Min(108, $cw - 2)) } } catch {}
    $inner = $w - 2
    $hbar  = ([string][char]0x2500) * $inner
    $sb    = [System.Text.StringBuilder]::new(2048)
    $ptr   = [char]0x25B8
    $dot   = [char]0x00B7

    $psVer = "PS $($PSVersionTable.PSVersion.Major).$($PSVersionTable.PSVersion.Minor)"
    $engTag = if ($script:ActiveEngine -eq 'pester') { 'PESTER 5' } else { 'NATIVE' }
    $pillsP = @($psVer, $engTag)
    $pillsS = @("$($c.Muted)$psVer$($c.Reset)", "$($c.Accent)$engTag$($c.Reset)")
    if ($script:ActiveVerb) { $pillsP += 'VERBOSE'; $pillsS += "$($c.Amber)VERBOSE$($c.Reset)" }

    $rightP = $pillsP -join " $dot "
    $rightS = $pillsS -join "$($c.Border) $dot $($c.Reset)"
    $leftP  = "$([char]0x25C6) Toolchain Manager Tests $([char]0x203A) Suites ($($Suites.Count))"
    $gap    = [Math]::Max(1, $inner - 2 - $leftP.Length - $rightP.Length)
    $leftS  = "$($c.AccentB)$([char]0x25C6) Toolchain Manager Tests$($c.Reset)$($c.Border) $([char]0x203A) $($c.Reset)$($c.Bright)Suites ($($Suites.Count))$($c.Reset)"

    [void]$sb.AppendLine((" {0}{1}{2}{3}{4}{5}" -f $c.Border, [char]0x256D, $hbar, [char]0x256E, $c.Reset, $c.ClearLn))
    [void]$sb.AppendLine((" {0}{1}{2} {3}{4}{5} {0}{1}{2}{6}" -f $c.Border, [char]0x2502, $c.Reset, $leftS, (' ' * $gap), $rightS, $c.ClearLn))
    [void]$sb.AppendLine((" {0}{1}{2}{3}{4}{5}" -f $c.Border, [char]0x2570, $hbar, [char]0x256F, $c.Reset, $c.ClearLn))
    [void]$sb.AppendLine($c.ClearLn)

    $stW   = 11
    $tagW  = 4
    $nameW = [Math]::Max(24, $w - 14 - $stW - $tagW)

    for ($i = 0; $i -lt $Suites.Count; $i++) {
        $s     = $Suites[$i]
        $isSel = ($i -eq $SelectedIdx)
        $tPad  = (Format-TuiTrunc -Text $s.Title -MaxLen $nameW).PadRight($nameW)
        $stTxt = switch ($s.Status) {
            'PASS'  { ("PASS {0}/{1}" -f $s.Passed, $s.Total).PadRight($stW) }
            'FAIL'  { ("FAIL {0}/{1}" -f $s.Failed, $s.Total).PadRight($stW) }
            default { 'UNTESTED'.PadRight($stW) }
        }
        $stCol = switch ($s.Status) { 'PASS' { $c.Green } 'FAIL' { $c.Red } default { $c.Dim } }
        $tgCol = if ($s.IsLive) { $c.Amber } else { $c.Muted }

        if ($isSel) {
            $line = " {0}{1}{2} [{3}] {4}{5} {6}{7,-4} {8}{9} {10}{11}" -f `
                $c.SelBg, $c.AccentB, $ptr, $s.Key, $c.Bright, $tPad, $tgCol, $s.Tag, $stCol, $stTxt, $c.Reset, $c.ClearLn
        } else {
            $line = "   {0}[{1}]{2} {3}{4}{2} {5}{6,-4}{2} {7}{8}{2} {9}" -f `
                $c.Accent, $s.Key, $c.Reset, $c.Text, $tPad, $tgCol, $s.Tag, $stCol, $stTxt, $c.ClearLn
        }
        [void]$sb.AppendLine($line)
    }

    [void]$sb.AppendLine($c.ClearLn)
    if (-not [string]::IsNullOrWhiteSpace($script:Toast)) {
        $badge = switch ($script:ToastKind) { 'ok' { "$($c.Green)$([char]0x2713)$($c.Reset)" } 'err' { "$($c.Red)$([char]0x2717)$($c.Reset)" } default { "$($c.Accent)$([char]0x2022)$($c.Reset)" } }
        [void]$sb.AppendLine(("  {0} {1}{2}{3}{4}" -f $badge, $c.Text, (Format-TuiTrunc -Text $script:Toast -MaxLen ($w - 4)), $c.Reset, $c.ClearLn))
    }
    $rule = ([string][char]0x2500) * $w
    $hint = "$([char]0x2191)/$([char]0x2193) Move $dot Enter Run $dot 1-$($Suites.Count) Jump $dot A Run Unit Suites $dot E Run All+Live $dot P Engine $dot V Verbose $dot Q Quit"
    [void]$sb.AppendLine((" {0}{1}{2}{3}" -f $c.Border, $rule, $c.Reset, $c.ClearLn))
    [void]$sb.AppendLine(("  {0}{1}{2}{3}" -f $c.Muted, (Format-TuiTrunc -Text $hint -MaxLen ($w - 2)), $c.Reset, $c.ClearLn))

    if ($script:UseAnsi) {
        try { if ($FullClear) { [Console]::Write($c.ClrAll) } else { [Console]::SetCursorPosition(0, 0) } } catch {}
        [Console]::Write($sb.ToString())
        [Console]::Write($c.ClearDn)
    } else {
        try { Clear-Host } catch {}
        [Console]::Write($sb.ToString())
    }
}

$idx = 0
$needsFull = $true
try {
    try { [Console]::CursorVisible = $false } catch {}
    while ($true) {
        Render-TestTui -SelectedIdx $idx -FullClear:$needsFull
        $needsFull = $false
        $k = [Console]::ReadKey($true)
        $toRun = $null

        switch ($k.Key) {
            'Escape'    { break }
            'UpArrow'   { $idx = ($idx - 1 + $Suites.Count) % $Suites.Count; continue }
            'DownArrow' { $idx = ($idx + 1) % $Suites.Count; continue }
            'Enter'     { $toRun = @($Suites[$idx]) }
            default {
                $ch = [char]::ToUpperInvariant($k.KeyChar)
                if ($ch -eq 'Q') { break }
                if ($ch -eq 'A') { $toRun = @($Suites | Where-Object { -not $_.IsLive }) }
                elseif ($ch -eq 'E') { $toRun = $Suites }
                elseif ($ch -eq 'P') {
                    if ($script:ActiveEngine -eq 'native' -and (Test-HasPester5)) { $script:ActiveEngine = 'pester'; $script:Toast = 'Engine switched to Pester 5'; $script:ToastKind = 'info' }
                    elseif ($script:ActiveEngine -eq 'pester') { $script:ActiveEngine = 'native'; $script:Toast = 'Engine switched to built-in Native PS7'; $script:ToastKind = 'info' }
                    else { $script:Toast = 'Pester 5 not installed locally (using Native PS7 engine)'; $script:ToastKind = 'info' }
                    continue
                }
                elseif ($ch -eq 'V') {
                    $script:ActiveVerb = -not $script:ActiveVerb
                    $script:Toast = "Verbose timings $(if ($script:ActiveVerb) { 'ON' } else { 'OFF' })"
                    $script:ToastKind = 'info'
                    continue
                } else {
                    $hit = $Suites | Where-Object { $_.Key -eq [string]$ch } | Select-Object -First 1
                    if ($hit) { $idx = [array]::IndexOf($Suites, $hit); $toRun = @($hit) }
                }
            }
        }
        if ($k.Key -eq 'Escape' -or [char]::ToUpperInvariant($k.KeyChar) -eq 'Q') { break }

        if ($toRun) {
            try { [Console]::CursorVisible = $true; [Console]::Write($script:C.ClrAll) } catch {}
            try {
                $res = Invoke-SelectedSuites -Suites $toRun -Engine $script:ActiveEngine -VerboseCases:$script:ActiveVerb
                $script:Toast = "$($res.Passed)/$($res.Total) passed, $($res.Failed) failed ($($res.ElapsedSec)s)"
                $script:ToastKind = if ($res.Failed -eq 0) { 'ok' } else { 'err' }
            } catch {
                Write-Host "  [ERROR] $_" -ForegroundColor Red
                $script:Toast = "Error: $($_.Exception.Message)"
                $script:ToastKind = 'err'
            }
            if (-not $NoPause) {
                Write-Host "  Press any key to return to the test menu..." -ForegroundColor DarkGray
                $null = [Console]::ReadKey($true)
            }
            try { [Console]::CursorVisible = $false } catch {}
            $needsFull = $true
        }
    }
} finally {
    try { [Console]::CursorVisible = $true } catch {}
}
