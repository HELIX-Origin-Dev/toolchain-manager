#Requires -Version 7.0
# ==============================================================================
# Toolchain Manager — Shared Modular Test Harness & Native Fallback Engine
# ==============================================================================
# Provides:
#   1. Import-TmTestModules: Loads all Toolchain Manager core modules once.
#   2. Lightweight native Describe/BeforeAll/It/Should engine when Pester 5 is
#      not installed locally (so every *.Tests.ps1 suite runs identically under
#      BOTH Pester 5 in CI and zero-dependency PowerShell 7 locally!).

function Get-TmRepoRoot {
    return (Resolve-Path (Join-Path (Split-Path -Path $PSScriptRoot -Parent) '..')).Path
}

function Get-TmCoreModulePaths {
    param([string]$RepoRoot = "")

    if ([string]::IsNullOrWhiteSpace($RepoRoot)) { $RepoRoot = Get-TmRepoRoot }
    return @(
        'src\event\progress.ps1',
        'src\event\logger.ps1',
        'src\utility\filesystem.ps1',
        'src\utility\path.ps1',
        'src\utility\registry.ps1',
        'src\core\config.ps1',
        'src\core\config-apply.ps1',
        'src\core\discovery.ps1',
        'src\core\migration.ps1',
        'src\core\resolvers.ps1',
        'src\core\catalog.ps1',
        'src\core\lifecycle.ps1'
    ) | ForEach-Object { Join-Path $RepoRoot $_ }
}

function Invoke-TmNativeSuiteFile {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [switch]$VerboseCases
    )

    # Prevent Windows built-in legacy Pester 3.4.0 from auto-loading over the PS7 native shim
    if (Get-Module -Name Pester -ErrorAction SilentlyContinue) {
        Remove-Module -Name Pester -Force -ErrorAction SilentlyContinue
    }

    # Preload repo modules in Invoke-TmNativeSuiteFile scope so all Describe/It blocks see them
    $script:RepoRoot = Get-TmRepoRoot
    foreach ($ModPath in (Get-TmCoreModulePaths -RepoRoot $script:RepoRoot)) {
        . $ModPath
    }

    $script:TmNativeResults         = [System.Collections.Generic.List[hashtable]]::new()
    $script:TmNativeCurrentDescribe = ''
    $script:TmNativeCurrentTags     = @()
    $script:TmNativeVerbose         = $VerboseCases.IsPresent

    function BeforeAll {
        param([Parameter(Mandatory = $true)][scriptblock]$Scriptblock)
        . $Scriptblock
    }

    function Describe {
        param(
            [Parameter(Mandatory = $true, Position = 0)][string]$Name,
            [Parameter(Mandatory = $true, Position = 1)][scriptblock]$Fixture,
            [string[]]$Tag = @()
        )
        $script:TmNativeCurrentDescribe = $Name
        $script:TmNativeCurrentTags     = @($Tag)
        Write-Host ""
        Write-Host "  Describe $Name" -ForegroundColor Cyan
        & $Fixture
    }

    function It {
        param(
            [Parameter(Mandatory = $true)][string]$Name,
            [Parameter(Mandatory = $true)][scriptblock]$Test
        )
        $Sw = [System.Diagnostics.Stopwatch]::StartNew()
        try {
            & $Test
            $Sw.Stop()
            $Ms = [Math]::Round($Sw.Elapsed.TotalMilliseconds)
            $script:TmNativeResults.Add(@{ Describe = $script:TmNativeCurrentDescribe; Name = $Name; Tags = $script:TmNativeCurrentTags; Passed = $true; Error = ''; ElapsedMs = $Ms })
            if ($script:TmNativeVerbose) {
                Write-Host ("    [+] {0} ({1}ms)" -f $Name, $Ms) -ForegroundColor Green
            } else {
                Write-Host ("    [+] {0}" -f $Name) -ForegroundColor Green
            }
        } catch {
            $Sw.Stop()
            $Ms = [Math]::Round($Sw.Elapsed.TotalMilliseconds)
            $ErrText = $_.Exception.Message
            $script:TmNativeResults.Add(@{ Describe = $script:TmNativeCurrentDescribe; Name = $Name; Tags = $script:TmNativeCurrentTags; Passed = $false; Error = $ErrText; ElapsedMs = $Ms })
            Write-Host ("    [-] {0}" -f $Name) -ForegroundColor Red
            Write-Host ("        {0}" -f $ErrText) -ForegroundColor DarkRed
        }
    }

    function Should {
        param(
            [Parameter(ValueFromPipeline = $true)]$ActualValue,
            [switch]$Not,
            [switch]$Be,
            [switch]$BeTrue,
            [switch]$BeFalse,
            [switch]$BeNullOrEmpty,
            [switch]$BeGreaterOrEqual,
            [switch]$Match,
            [switch]$Contain,
            [switch]$BeIn,
            [switch]$Throw,
            [Parameter(Position = 0)]$ExpectedValue
        )
        begin {
            $Collected = [System.Collections.Generic.List[object]]::new()
        }
        process {
            $Collected.Add($ActualValue)
        }
        end {
            $Val = if ($Collected.Count -eq 0) { $null }
                   elseif ($Collected.Count -eq 1) { $Collected[0] }
                   else { $Collected.ToArray() }

            $Pass = $false
            $Msg  = ''

            if ($Throw) {
                $Threw = $false
                $CaughtMsg = ''
                try { & $Val | Out-Null } catch { $Threw = $true; $CaughtMsg = $_.Exception.Message }
                if ($Threw) {
                    if ($null -ne $ExpectedValue -and -not [string]::IsNullOrWhiteSpace([string]$ExpectedValue)) {
                        $Pass = ($CaughtMsg -like [string]$ExpectedValue)
                        $Msg  = "Expected exception matching '$ExpectedValue', got '$CaughtMsg'"
                    } else {
                        $Pass = $true
                    }
                } else {
                    $Pass = $false
                    $Msg  = "Expected scriptblock to throw, but no exception was thrown"
                }
            } elseif ($BeTrue) {
                $Pass = ([bool]$Val -eq $true)
                $Msg  = "Expected `$true, got '$Val'"
            } elseif ($BeFalse) {
                $Pass = ([bool]$Val -eq $false)
                $Msg  = "Expected `$false, got '$Val'"
            } elseif ($BeNullOrEmpty) {
                $Pass = ($null -eq $Val -or ([string]::IsNullOrEmpty([string]$Val) -and @($Val).Count -le 1) -or (@($Val).Count -eq 0))
                $Msg  = "Expected null or empty, got '$Val'"
            } elseif ($BeGreaterOrEqual) {
                $Pass = ($Val -ge $ExpectedValue)
                $Msg  = "Expected '$Val' >= '$ExpectedValue'"
            } elseif ($Match) {
                $Pass = (([string]$Val) -imatch [string]$ExpectedValue)
                $Msg  = "Expected '$Val' to match regex '$ExpectedValue'"
            } elseif ($Contain) {
                $Arr  = @($Val)
                $Pass = ($Arr -contains $ExpectedValue)
                $Msg  = "Expected collection to contain '$ExpectedValue'"
            } elseif ($BeIn) {
                $Arr  = @($ExpectedValue)
                $Pass = ($Arr -contains $Val)
                $Msg  = "Expected '$Val' to be in [$($Arr -join ', ')]"
            } elseif ($Be) {
                $Pass = ($Val -eq $ExpectedValue)
                $Msg  = "Expected '$ExpectedValue', got '$Val'"
            } else {
                throw "Native Should shim received unsupported assertion parameter."
            }

            if ($Not) {
                $Pass = -not $Pass
                if (-not $Pass) { $Msg = "Negated assertion failed: $Msg" }
            }
            if (-not $Pass) { throw $Msg }
        }
    }

    . $Path
    $All  = $script:TmNativeResults.ToArray()
    $Pass = @($All | Where-Object { $_.Passed }).Count
    $Fail = @($All | Where-Object { -not $_.Passed }).Count
    return @{
        SuiteFile = $Path
        Total     = $All.Count
        Passed    = $Pass
        Failed    = $Fail
        Cases     = $All
    }
}
