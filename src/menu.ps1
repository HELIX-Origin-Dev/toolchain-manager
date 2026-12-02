#Requires -Version 7.0
<#
.SYNOPSIS
    Unified PowerShell 7 CLI dispatcher and interactive TUI for Portable Toolchain Manager.
.DESCRIPTION
    Backed by src\core\catalog.ps1 (auto-discovering src\toolchains\*.ps1 & custom\*.ps1).
    - No flags: launches the compact, flicker-free PowerShell 7 TUI with '/' live search,
      1-6 category hotkeys, D Dry-Run toggle, and L Log toggle.
    - CLI flags (--list, --search, --status, --install, --update, --configure,
      --uninstall, --verify-zip, --export, --dry-run, --log, --help): headless execution.
#>
param(
    [string]$BaseDir = (Split-Path -Path $PSScriptRoot -Parent),

    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$CliArgs = @()
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try {
    [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
    [Console]::InputEncoding  = [System.Text.UTF8Encoding]::new($false)
    if (-not [Console]::IsOutputRedirected) {
        [Console]::Title = 'Portable Toolchain Manager'
    }
} catch {}

. "$PSScriptRoot\event\progress.ps1"
. "$PSScriptRoot\event\logger.ps1"
. "$PSScriptRoot\utility\filesystem.ps1"
. "$PSScriptRoot\utility\path.ps1"
. "$PSScriptRoot\utility\registry.ps1"
. "$PSScriptRoot\core\config.ps1"
. "$PSScriptRoot\core\config-apply.ps1"
. "$PSScriptRoot\core\resolvers.ps1"
. "$PSScriptRoot\core\catalog.ps1"
. "$PSScriptRoot\core\lifecycle.ps1"
. "$PSScriptRoot\core\ui-helpers.ps1"

$script:Cfg = Get-ManagerConfig -ScriptRoot $BaseDir

# ============================================================================
# ANSI Styling Palette (256-color dark-terminal hierarchy — windows-utilities-menu style)
# ============================================================================
$script:UseAnsi = $true
try {
    if ([Console]::IsOutputRedirected -or $env:NO_COLOR) { $script:UseAnsi = $false }
} catch {
    $script:UseAnsi = $false
}

$E = [char]27
$script:C = if ($script:UseAnsi) {
    @{
        Reset   = "$E[0m"
        Bold    = "$E[1m"
        Norm    = "$E[22m"
        Border  = "$E[38;5;240m"
        Muted   = "$E[38;5;245m"
        Dim     = "$E[38;5;242m"
        Text    = "$E[38;5;252m"
        Bright  = "$E[1;97m"
        Accent  = "$E[38;5;81m"
        AccentB = "$E[1;38;5;81m"
        Amber   = "$E[38;5;214m"
        AmberB  = "$E[1;38;5;214m"
        Green   = "$E[38;5;78m"
        GreenB  = "$E[1;38;5;78m"
        Red     = "$E[38;5;203m"
        SelBg   = "$E[48;5;236m"
        ClearLn = "$E[K"
        ClearDn = "$E[J"
        ClrAll  = "$E[2J$E[H"
    }
} else {
    @{
        Reset = ''; Bold = ''; Norm = ''; Border = ''; Muted = ''; Dim = ''; Text = ''
        Bright = ''; Accent = ''; AccentB = ''; Amber = ''; AmberB = ''
        Green = ''; GreenB = ''; Red = ''; SelBg = ''; ClearLn = ''; ClearDn = ''; ClrAll = ''
    }
}

function Format-Truncate {
    param([string]$Text, [int]$MaxLen)
    if ($MaxLen -le 0) { return '' }
    if ($Text.Length -le $MaxLen) { return $Text }
    if ($MaxLen -eq 1) { return $Text.Substring(0, 1) }
    return ($Text.Substring(0, $MaxLen - 1) + ([char]0x2026))
}

function Get-UiWidth {
    try {
        $w = [Console]::WindowWidth
        if ($w -gt 0) { return [Math]::Max(76, [Math]::Min(108, $w - 2)) }
    } catch {}
    return 96
}

function Show-CliHelp {
    $c = $script:C
    @"
$($c.AccentB)Portable Toolchain Manager$($c.Reset) $($c.Muted)(Windows · PowerShell 7.x · Zero-Admin · Pure Portable ZIPs Only)$($c.Reset)

$($c.Bright)USAGE$($c.Reset)
  PortableToolchainManager.bat                                    Open interactive TUI menu (press '/' to search)
  PortableToolchainManager.bat --list                             List all categories & portable toolchains
  PortableToolchainManager.bat --search <query>                   Search toolchains by name, ID, category, or tag
  PortableToolchainManager.bat --status [id]                      Show installed portable toolchain status
  PortableToolchainManager.bat --install <id> [options]           Download, verify & install pure portable .zip
  PortableToolchainManager.bat --update <id|all> [options]        In-place update preserving data\
  PortableToolchainManager.bat --configure <id> [options]         Apply config\toolchains\<id>.ini, profiles, PATH & official HKCU Reg
  PortableToolchainManager.bat --profiles [id]                    List per-toolchain opt-in profiles (profiles\<id>\*.ini)
  PortableToolchainManager.bat --uninstall <id> [options]         Cleanly uninstall (or --registry-only)
  PortableToolchainManager.bat --verify-zip <id> [options]        Verify live upstream .zip URL & checksum
  PortableToolchainManager.bat --export [path]                    Export installed toolchains manifest (JSON)
  PortableToolchainManager.bat --help                             Show this help

$($c.Bright)OPTIONS$($c.Reset)
  --version <ver>           Pin a specific version or channel (e.g. lts, 21, 1.27.4)
  --arch <x64|arm64|x86>    Target Windows architecture (default from config\manager.ini)
  --dir <path>              Override target install folder
  --preset <names>          Apply comma-separated opt-in profile(s) from profiles\<id>\
  --add-context-menu        Register HKCU Explorer 'Open <Tool> Prompt Here' menu
  --registry-only           With --uninstall: remove Registry/PATH/Env only, keep files
  --dry-run, --what-if      Simulate actions with zero downloads or system changes
  --force                   Skip interactive confirmation prompts
  --no-pause                Skip trailing pause prompts
  --log [path]              Enable diagnostic log file (default: logs\session-YYYY-MM-DD.log)

$($c.Bright)EXAMPLES$($c.Reset)
  PortableToolchainManager.bat --list
  PortableToolchainManager.bat --search python
  PortableToolchainManager.bat --profiles vscode
  PortableToolchainManager.bat --verify-zip go
  PortableToolchainManager.bat --install git --preset privacy,git-aliases --dry-run
  PortableToolchainManager.bat --configure vscode --preset privacy,no-ai --dry-run
  PortableToolchainManager.bat --update all --dry-run
"@ | Write-Output
}

function Show-CatalogListCli {
    $c       = $script:C
    $catalog = Get-PtmCatalog
    $total   = ($catalog | ForEach-Object { $_.Toolchains.Count } | Measure-Object -Sum).Sum

    Write-Host ''
    Write-Host ("  {0}Portable Toolchain Manager{1}  {2}({3} categories, {4} pure-ZIP toolchains){1}" -f $c.AccentB, $c.Reset, $c.Muted, $catalog.Count, $total)
    foreach ($cat in $catalog) {
        Write-Host ''
        Write-Host ("  {0}[{1}]{2} {3}{4}{2}  {5}({6} toolchains){2}" -f $c.Accent, $cat.MenuKey, $c.Reset, $c.Bright, $cat.Name, $c.Muted, $cat.Toolchains.Count)
        foreach ($tc in $cat.Toolchains) {
            $info  = Get-InstalledToolchainInfo -Toolchain $tc -Config $script:Cfg
            $badge = if ($info.Installed) { "$($c.Green)INSTALLED$($c.Reset)" } else { "$($c.Dim)ZIP-ONLY $($c.Reset)" }
            Write-Host ("      {0}{1,-16}{2}  {3}  {4}{5}{2}" -f $c.Accent, $tc.Id, $c.Reset, $badge, $c.Text, $tc.Name)
        }
    }
    Write-Host ''
}

function Show-SearchResultsCli {
    param([string]$Query)
    $c    = $script:C
    $hits = @(Search-PtmCatalog -Query $Query)
    Write-Host ''
    Write-Host ("  {0}Search results for '{1}'{2}  {3}({4} match(es)){2}" -f $c.AccentB, $Query, $c.Reset, $c.Muted, $hits.Count)
    Write-Host ''
    if ($hits.Count -eq 0) {
        Write-Host ("  {0}No matching toolchains found. Run '--list' to browse all entries.{1}" -f $c.Muted, $c.Reset)
        Write-Host ''
        return
    }
    foreach ($h in $hits) {
        $tc = $h.Toolchain
        Write-Host ("  {0}{1,-16}{2}  {3}{4,-28}{2}  {5}{6}{2}" -f $c.Accent, $tc.Id, $c.Reset, $c.Text, $tc.Name, $c.Dim, $h.CategoryName)
    }
    Write-Host ''
}

function Show-ProfilesCli {
    param([string]$TargetId = '')
    $c = $script:C
    Write-Host ''
    if (-not [string]::IsNullOrWhiteSpace($TargetId)) {
        $tc = Find-PtmToolchain -Id $TargetId
        if (-not $tc) { throw "Unknown toolchain ID '$TargetId'. Run '--list' to view valid IDs." }
        $profs   = Get-ToolchainProfilesCatalog -ToolchainId $tc.Id -ScriptRoot $script:Cfg.ScriptRoot
        $cfgPath = Get-ToolchainConfigPath -ToolchainId $tc.Id -ScriptRoot $script:Cfg.ScriptRoot
        Write-Host ("  {0}{1}{2}  {3}(Personal config: {4}){2}" -f $c.AccentB, $tc.Name, $c.Reset, $c.Muted, $cfgPath)
        Write-Host ''
        if ($profs.Count -eq 0) {
            Write-Host ("  {0}No profiles found under profiles\{1}\.{2}" -f $c.Muted, $tc.Id, $c.Reset)
        } else {
            foreach ($k in $profs.Keys) {
                $p = $profs[$k]
                Write-Host ("  {0}{1,-22}{2}  {3}{4}{2}" -f $c.Accent, $k, $c.Reset, $c.Text, $(if ($p.Description) { $p.Description } else { $p.Name }))
            }
        }
        Write-Host ''
        return
    }

    Write-Host ("  {0}Per-Toolchain Profiles & Modular Configs{1}  {2}(config\toolchains\<id>.ini + profiles\<id>\*.ini){1}" -f $c.AccentB, $c.Reset, $c.Muted)
    Write-Host ''
    foreach ($tc in (Get-PtmAllToolchains)) {
        $profs = Get-ToolchainProfilesCatalog -ToolchainId $tc.Id -ScriptRoot $script:Cfg.ScriptRoot
        $names = if ($profs.Count -gt 0) { ($profs.Keys -join ', ') } else { '<none>' }
        Write-Host ("  {0}{1,-16}{2}  {3}{4}{2}" -f $c.Accent, $tc.Id, $c.Reset, $c.Muted, $names)
    }
    Write-Host ''
}

function Show-StatusCli {
    param([string]$TargetId = '')
    $c = $script:C
    $list = if (-not [string]::IsNullOrWhiteSpace($TargetId)) {
        $found = Find-PtmToolchain -Id $TargetId
        if (-not $found) { throw "Unknown toolchain ID '$TargetId'. Run '--list' to view valid IDs." }
        @($found)
    } else {
        @(Get-PtmAllToolchains)
    }

    Write-Host ''
    Write-Host ("  {0}Portable Toolchain Status{1}  {2}(BaseDir: {3}){1}" -f $c.AccentB, $c.Reset, $c.Muted, $script:Cfg.BaseInstallDir)
    Write-Host ''
    $installedCount = 0
    foreach ($tc in $list) {
        $info = Get-InstalledToolchainInfo -Toolchain $tc -Config $script:Cfg
        if ($info.Installed -or -not [string]::IsNullOrWhiteSpace($TargetId)) {
            if ($info.Installed) { $installedCount++ }
            $st = if ($info.Installed) { "$($c.Green)INSTALLED ($($info.Version))$($c.Reset)" } else { "$($c.Dim)NOT INSTALLED$($c.Reset)" }
            Write-Host ("  {0}{1,-16}{2}  {3,-28}  {4}  {5}{6}{2}" -f $c.Accent, $tc.Id, $c.Reset, $tc.Name, $st, $c.Muted, $info.InstallDir)
            if (-not [string]::IsNullOrWhiteSpace($TargetId)) {
                Write-Host ("      data\={0} | PATH={1} | HKCU Reg={2} | Summary: {3}" -f $info.HasDataDir, $info.InUserPath, $info.HasReg, $tc.Summary) -ForegroundColor DarkGray
            }
        }
    }
    if ([string]::IsNullOrWhiteSpace($TargetId) -and $installedCount -eq 0) {
        Write-Host ("  {0}No portable toolchains detected yet under '{1}'. Run '--install <id>' or launch the TUI.{2}" -f $c.Muted, $script:Cfg.BaseInstallDir, $c.Reset)
    }
    Write-Host ''
}

# ============================================================================
# CLI Flag Parsing (Headless / Direct Dispatch)
# ============================================================================
$script:EnableLog     = $false
$script:CustomLogPath = ''
$script:DryRun        = $false
$mode                 = $null
$targetId             = ''
$searchQuery          = ''
$optVersion           = ''
$optArch              = ''
$optDir               = ''
$optPreset            = ''
$optExportPath        = ''
$optAddContextMenu    = $false
$optRegistryOnly      = $false
$optForce             = $false
$noPause              = $false

if ($CliArgs.Count -gt 0) {
    for ($i = 0; $i -lt $CliArgs.Count; $i++) {
        $arg = $CliArgs[$i]
        switch -Regex ($arg) {
            '^(--help|-h|/\?|-help)$' { Show-CliHelp; exit 0 }
            '^(--list|-l|-list)$'     { $mode = 'list' }
            '^(--search|-s|--find)$'  {
                if (($i + 1) -ge $CliArgs.Count) { [Console]::Error.WriteLine("[ERROR] Missing <query> after $arg."); exit 2 }
                $mode = 'search'; $searchQuery = $CliArgs[++$i]
            }
            '^(--status)$' {
                $mode = 'status'
                if ((($i + 1) -lt $CliArgs.Count) -and (-not $CliArgs[$i + 1].StartsWith('-'))) { $targetId = $CliArgs[++$i] }
            }
            '^(--profiles)$' {
                $mode = 'profiles'
                if ((($i + 1) -lt $CliArgs.Count) -and (-not $CliArgs[$i + 1].StartsWith('-'))) { $targetId = $CliArgs[++$i] }
            }
            '^(--install|-i)$' {
                if (($i + 1) -ge $CliArgs.Count) { [Console]::Error.WriteLine("[ERROR] Missing <id> after $arg."); exit 2 }
                $mode = 'install'; $targetId = $CliArgs[++$i]
            }
            '^(--update|-u)$' {
                if (($i + 1) -ge $CliArgs.Count) { [Console]::Error.WriteLine("[ERROR] Missing <id|all> after $arg."); exit 2 }
                $mode = 'update'; $targetId = $CliArgs[++$i]
            }
            '^(--configure|-c)$' {
                if (($i + 1) -ge $CliArgs.Count) { [Console]::Error.WriteLine("[ERROR] Missing <id> after $arg."); exit 2 }
                $mode = 'configure'; $targetId = $CliArgs[++$i]
            }
            '^(--uninstall)$' {
                if (($i + 1) -ge $CliArgs.Count) { [Console]::Error.WriteLine("[ERROR] Missing <id> after $arg."); exit 2 }
                $mode = 'uninstall'; $targetId = $CliArgs[++$i]
            }
            '^(--verify-zip)$' {
                if (($i + 1) -ge $CliArgs.Count) { [Console]::Error.WriteLine("[ERROR] Missing <id> after $arg."); exit 2 }
                $mode = 'verify-zip'; $targetId = $CliArgs[++$i]
            }
            '^(--export)$' {
                $mode = 'export'
                if ((($i + 1) -lt $CliArgs.Count) -and (-not $CliArgs[$i + 1].StartsWith('-'))) { $optExportPath = $CliArgs[++$i] }
            }
            '^(--version|-v)$'        { if (($i + 1) -lt $CliArgs.Count) { $optVersion = $CliArgs[++$i] } }
            '^(--arch|-a)$'           { if (($i + 1) -lt $CliArgs.Count) { $optArch = $CliArgs[++$i] } }
            '^(--dir|-d)$'            { if (($i + 1) -lt $CliArgs.Count) { $optDir = $CliArgs[++$i] } }
            '^(--preset|-p)$'         { if (($i + 1) -lt $CliArgs.Count) { $optPreset = $CliArgs[++$i] } }
            '^(--add-context-menu)$'  { $optAddContextMenu = $true }
            '^(--registry-only)$'     { $optRegistryOnly = $true }
            '^(--force|-f)$'          { $optForce = $true }
            '^(--no-pause|-nopause)$' { $noPause = $true }
            '^(--dry-run|--what-if)$' { $script:DryRun = $true }
            '^(--log|-log)$' {
                $script:EnableLog = $true
                if ((($i + 1) -lt $CliArgs.Count) -and (-not $CliArgs[$i + 1].StartsWith('-'))) { $script:CustomLogPath = $CliArgs[++$i] }
            }
            default {
                [Console]::Error.WriteLine("[ERROR] Unknown argument: '$arg'. Run with --help for usage.")
                exit 2
            }
        }
    }
}

if ($script:EnableLog) {
    [void](Initialize-Logger -ScriptRoot $BaseDir -Component "menu.ps1" -RetentionDays $script:Cfg.LogRetentionDays -LogPrefix $script:Cfg.LogFilePrefix -CustomLogPath $script:CustomLogPath)
}

if ($null -ne $mode) {
    $exitCode = 0
    try {
        switch ($mode) {
            'list'     { Show-CatalogListCli }
            'search'   { Show-SearchResultsCli -Query $searchQuery }
            'status'   { Show-StatusCli -TargetId $targetId }
            'profiles' { Show-ProfilesCli -TargetId $targetId }
            'export'   { $null = Export-ToolchainManifest -Config $script:Cfg -OutputPath $optExportPath }
            'verify-zip' {
                $tc = Find-PtmToolchain -Id $targetId
                if (-not $tc) { throw "Unknown toolchain ID '$targetId'." }
                $useArch = if ($optArch) { $optArch } else { $script:Cfg.DefaultArch }
                $rel = Resolve-ToolchainZip -Toolchain $tc -Version $optVersion -Arch $useArch
                Write-Host "  [VERIFIED ZIP] $($tc.Name) v$($rel.Version) ($($rel.Arch))" -ForegroundColor Green
                Write-Host "    Asset    : $($rel.AssetName)"
                Write-Host "    URL      : $($rel.DownloadUrl)"
                Write-Host "    Checksum : $(if ($rel.ExpectedHash) { $rel.ExpectedHash } else { '<not published>' })"
            }
            'install' {
                $tc = Find-PtmToolchain -Id $targetId
                if (-not $tc) { throw "Unknown toolchain ID '$targetId'." }
                $null = Install-PortableToolchain -Toolchain $tc -Config $script:Cfg -TargetDir $optDir -Version $optVersion -Arch $optArch -Preset $optPreset -AddContextMenu:$optAddContextMenu -DryRun:$script:DryRun -Force:$optForce
            }
            'update' {
                if ($targetId -ieq 'all') {
                    foreach ($tc in (Get-PtmAllToolchains)) {
                        $info = Get-InstalledToolchainInfo -Toolchain $tc -Config $script:Cfg
                        if ($info.Installed) {
                            $null = Install-PortableToolchain -Toolchain $tc -Config $script:Cfg -TargetDir $info.InstallDir -Arch $optArch -IsUpdate -DryRun:$script:DryRun -Force:$optForce
                        }
                    }
                } else {
                    $tc = Find-PtmToolchain -Id $targetId
                    if (-not $tc) { throw "Unknown toolchain ID '$targetId'." }
                    $null = Install-PortableToolchain -Toolchain $tc -Config $script:Cfg -TargetDir $optDir -Version $optVersion -Arch $optArch -IsUpdate -DryRun:$script:DryRun -Force:$optForce
                }
            }
            'configure' {
                $tc = Find-PtmToolchain -Id $targetId
                if (-not $tc) { throw "Unknown toolchain ID '$targetId'." }
                $null = Configure-PortableToolchain -Toolchain $tc -Config $script:Cfg -TargetDir $optDir -Preset $optPreset -AddContextMenu:$optAddContextMenu -DryRun:$script:DryRun
            }
            'uninstall' {
                $tc = Find-PtmToolchain -Id $targetId
                if (-not $tc) { throw "Unknown toolchain ID '$targetId'." }
                $null = Uninstall-PortableToolchain -Toolchain $tc -Config $script:Cfg -TargetDir $optDir -RegistryOnly:$optRegistryOnly -DryRun:$script:DryRun
            }
        }
    } catch {
        Write-ExceptionLog -ErrorRecord $_ -Context "CLI command '$mode' failed"
        $exitCode = 1
    } finally {
        Close-Logger -Status $(if ($exitCode -eq 0) { "Completed" } else { "Failed" })
    }
    exit $exitCode
}

# ============================================================================
# Interactive TUI Menu (Compact, Flicker-Free Keyboard + Hotkey + '/' Search)
# ============================================================================
$Categories        = Get-PtmCatalog
$script:TotalTools = ($Categories | ForEach-Object { $_.Toolchains.Count } | Measure-Object -Sum).Sum
$script:PsShortVer = "PS $($PSVersionTable.PSVersion.Major).$($PSVersionTable.PSVersion.Minor)"
$script:StatusToast = ''
$script:StatusKind  = 'info'
$script:CanReadKey  = $true
try {
    if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) { $script:CanReadKey = $false }
} catch {
    $script:CanReadKey = $false
}

function Set-UiStatus {
    param([string]$Message, [ValidateSet('info', 'ok', 'warn', 'err')][string]$Kind = 'info')
    $script:StatusToast = $Message
    $script:StatusKind  = $Kind
}

function Toggle-LiveLog {
    if (-not $script:EnableLog) {
        $logPath = Initialize-Logger -ScriptRoot $BaseDir -Component "tui" -RetentionDays $script:Cfg.LogRetentionDays -LogPrefix $script:Cfg.LogFilePrefix
        $script:EnableLog = $true
        Set-UiStatus -Message "Diagnostic log ON ($(Split-Path $logPath -Leaf))" -Kind 'ok'
    } else {
        Close-Logger -Status "Disabled"
        $script:EnableLog = $false
        Set-UiStatus -Message 'Diagnostic log OFF' -Kind 'info'
    }
}

function Toggle-LiveDryRun {
    $script:DryRun = -not $script:DryRun
    if ($script:DryRun) { Set-UiStatus -Message 'Dry-Run ON (preview mode, zero downloads/writes)' -Kind 'warn' }
    else { Set-UiStatus -Message 'Dry-Run OFF (live install/update mode)' -Kind 'info' }
}

function Build-HeaderBlock {
    param([System.Text.StringBuilder]$Sb, [string]$Subtitle, [int]$Width)

    $c     = $script:C
    $inner = $Width - 2
    $hbar  = ([string][char]0x2500) * $inner

    $pillsPlain  = [System.Collections.Generic.List[string]]::new()
    $pillsStyled = [System.Collections.Generic.List[string]]::new()

    $pillsPlain.Add($script:PsShortVer);  $pillsStyled.Add("$($c.Muted)$($script:PsShortVer)$($c.Reset)")
    $pillsPlain.Add('ZIP-ONLY');          $pillsStyled.Add("$($c.Green)ZIP-ONLY$($c.Reset)")
    if ($script:DryRun)    { $pillsPlain.Add('DRY-RUN'); $pillsStyled.Add("$($c.AmberB)DRY-RUN$($c.Reset)") }
    if ($script:EnableLog) { $pillsPlain.Add('LOG');     $pillsStyled.Add("$($c.Accent)LOG$($c.Reset)") }

    $dotPlain    = ' ' + [char]0x00B7 + ' '
    $dotStyled   = "$($c.Border)$dotPlain$($c.Reset)"
    $rightPlain  = $pillsPlain -join $dotPlain
    $rightStyled = $pillsStyled -join $dotStyled

    $brandPlain = ([char]0x25C6) + ' Portable Toolchains'
    $sepPlain   = ' ' + ([char]0x203A) + ' '
    $maxSub     = [Math]::Max(8, $inner - 2 - $brandPlain.Length - $sepPlain.Length - $rightPlain.Length - 2)
    $subClip    = Format-Truncate -Text $Subtitle -MaxLen $maxSub
    $leftPlain  = $brandPlain + $sepPlain + $subClip
    $gap        = [Math]::Max(1, $inner - 2 - $leftPlain.Length - $rightPlain.Length)
    $leftStyled = "$($c.AccentB)$([char]0x25C6) Portable Toolchains$($c.Reset)$($c.Border)$sepPlain$($c.Reset)$($c.Bright)$subClip$($c.Reset)"

    [void]$Sb.AppendLine((" {0}{1}{2}{3}{4}{5}" -f $c.Border, [char]0x256D, $hbar, [char]0x256E, $c.Reset, $c.ClearLn))
    [void]$Sb.AppendLine((" {0}{1}{2} {3}{4}{5} {0}{1}{2}{6}" -f $c.Border, [char]0x2502, $c.Reset, $leftStyled, (' ' * $gap), $rightStyled, $c.ClearLn))
    [void]$Sb.AppendLine((" {0}{1}{2}{3}{4}{5}" -f $c.Border, [char]0x2570, $hbar, [char]0x256F, $c.Reset, $c.ClearLn))
    [void]$Sb.AppendLine($c.ClearLn)
}

function Build-FooterBlock {
    param([System.Text.StringBuilder]$Sb, [string]$HintPlain, [int]$Width)

    $c    = $script:C
    $rule = ([string][char]0x2500) * $Width

    [void]$Sb.AppendLine($c.ClearLn)
    if (-not [string]::IsNullOrWhiteSpace($script:StatusToast)) {
        $badge = switch ($script:StatusKind) {
            'ok'    { "$($c.Green)$([char]0x2713)$($c.Reset)" }
            'warn'  { "$($c.Amber)$([char]0x25CF)$($c.Reset)" }
            'err'   { "$($c.Red)$([char]0x2717)$($c.Reset)" }
            default { "$($c.Accent)$([char]0x2022)$($c.Reset)" }
        }
        $msg = Format-Truncate -Text $script:StatusToast -MaxLen ($Width - 4)
        [void]$Sb.AppendLine(("  {0} {1}{2}{3}{4}" -f $badge, $c.Text, $msg, $c.Reset, $c.ClearLn))
    }
    [void]$Sb.AppendLine((" {0}{1}{2}{3}" -f $c.Border, $rule, $c.Reset, $c.ClearLn))
    $hintClip = Format-Truncate -Text $HintPlain -MaxLen ($Width - 2)
    [void]$Sb.AppendLine(("  {0}{1}{2}{3}" -f $c.Muted, $hintClip, $c.Reset, $c.ClearLn))
}

function Write-Frame {
    param([System.Text.StringBuilder]$Sb, [switch]$FullClear)
    if ($script:CanReadKey -and $script:UseAnsi) {
        try {
            if ($FullClear) { [Console]::Write($script:C.ClrAll) } else { [Console]::SetCursorPosition(0, 0) }
        } catch {}
        [Console]::Write($Sb.ToString())
        [Console]::Write($script:C.ClearDn)
    } else {
        if ($script:CanReadKey) { try { Clear-Host } catch {} }
        [Console]::Write($Sb.ToString())
    }
}

function Render-MainMenu {
    param([int]$SelectedIndex, [switch]$FullClear)

    $c    = $script:C
    $w    = Get-UiWidth
    $sb   = [System.Text.StringBuilder]::new(2048)
    $vbar = [char]0x2502
    $ptr  = [char]0x25B8

    Build-HeaderBlock -Sb $sb -Subtitle "Catalog ($($script:TotalTools) toolchains)" -Width $w

    $nameWidth = 24
    $cntWidth  = 8
    $descWidth = [Math]::Max(18, $w - 11 - $nameWidth - $cntWidth)

    for ($i = 0; $i -lt $Categories.Count; $i++) {
        $cat     = $Categories[$i]
        $isSel   = ($i -eq $SelectedIndex)
        $namePad = (Format-Truncate -Text $cat.Name -MaxLen $nameWidth).PadRight($nameWidth)
        $cntStr  = ("{0} tools" -f $cat.Toolchains.Count).PadLeft($cntWidth)
        $descStr = (Format-Truncate -Text $cat.Description -MaxLen $descWidth).PadRight($descWidth)

        if ($isSel) {
            $line = " {0}{1}{2} [{3}] {4}{5} {6}{7}{8} {9}{10} {7}{11} {12}{13}" -f `
                $c.SelBg, $c.AccentB, $ptr, $cat.MenuKey, $c.Bright, $namePad, `
                $c.Norm, $c.Text, $cntStr, $c.Border, $vbar, $descStr, $c.Reset, $c.ClearLn
        } else {
            $line = "   {0}[{1}]{2} {3}{4}{2} {5}{6}{2} {7}{8}{2} {5}{9}{2} {10}" -f `
                $c.Accent, $cat.MenuKey, $c.Reset, $c.Text, $namePad, `
                $c.Muted, $cntStr, $c.Border, $vbar, $descStr, $c.ClearLn
        }
        [void]$sb.AppendLine($line)
    }

    $maxKey = $Categories[$Categories.Count - 1].MenuKey
    $dot    = [char]0x00B7
    $hint   = "$([char]0x2191)/$([char]0x2193) Move $dot Enter Open $dot 1-$maxKey Jump $dot / Search $dot S Status $dot D Dry-Run $dot L Log $dot Q Quit"
    Build-FooterBlock -Sb $sb -HintPlain $hint -Width $w
    Write-Frame -Sb $sb -FullClear:$FullClear
}

function Show-ToolchainProfilePicker {
    param([hashtable]$Toolchain)

    $profs = Get-ToolchainProfilesCatalog -ToolchainId $Toolchain.Id -ScriptRoot $script:Cfg.ScriptRoot
    if ($profs.Count -eq 0) {
        Write-Host "  No opt-in profiles found under profiles\$($Toolchain.Id)\." -ForegroundColor Yellow
        return
    }

    $keys = @($profs.Keys)
    Write-Host "  Available opt-in profiles for $($Toolchain.Name) (profiles\$($Toolchain.Id)\):" -ForegroundColor Cyan
    Write-Host ""
    for ($i = 0; $i -lt $keys.Count; $i++) {
        $p = $profs[$keys[$i]]
        Write-Host ("    [{0}] {1,-22} {2}" -f ($i + 1), $keys[$i], $(if ($p.Description) { $p.Description } else { $p.Name }))
    }
    Write-Host ""
    $pick = (Read-Host "  Enter profile name(s) or number(s), comma-separated (blank to cancel)").Trim()
    if ([string]::IsNullOrWhiteSpace($pick)) { return }

    $chosen = [System.Collections.Generic.List[string]]::new()
    foreach ($tok in ($pick -split '[,;\s]+')) {
        $t = $tok.Trim()
        if ([string]::IsNullOrWhiteSpace($t)) { continue }
        $num = 0
        if ([int]::TryParse($t, [ref]$num) -and $num -ge 1 -and $num -le $keys.Count) {
            $chosen.Add($keys[$num - 1])
        } else {
            $chosen.Add($t)
        }
    }
    if ($chosen.Count -eq 0) { return }

    $presetStr = $chosen -join ','
    $null = Configure-PortableToolchain -Toolchain $Toolchain -Config $script:Cfg -Preset $presetStr -DryRun:$script:DryRun
    Set-UiStatus -Message "Applied profile(s) '$presetStr' to $($Toolchain.Name)" -Kind 'ok'
}

function Show-ToolchainActionMenu {
    param([hashtable]$Toolchain)

    $actions = @(
        @{ Key = '1'; Id = 'install';        Label = 'Install / Reinstall (Pure Portable .zip + Verify)' },
        @{ Key = '2'; Id = 'update';         Label = 'In-Place Update (Preserves portable data\)' },
        @{ Key = '3'; Id = 'configure';      Label = 'Configure (Apply config\toolchains\<id>.ini, PATH & Official Reg)' },
        @{ Key = '4'; Id = 'apply-profile';  Label = 'Apply Per-Toolchain Profile (profiles\<id>\*.ini)' },
        @{ Key = '5'; Id = 'edit-config';    Label = 'Open Personal Config (config\toolchains\<id>.ini)' },
        @{ Key = '6'; Id = 'context-menu';   Label = 'Add HKCU Explorer Context Menu ("Open Prompt Here")' },
        @{ Key = '7'; Id = 'verify-zip';     Label = 'Verify Live Upstream Portable .zip & Checksum' },
        @{ Key = '8'; Id = 'uninstall-reg';  Label = 'Uninstall — Remove Official Registry / PATH / Env Only' },
        @{ Key = '9'; Id = 'uninstall-full'; Label = 'Full Uninstall (Registry + PATH + Env + Folder)' }
    )

    $idx            = 0
    $needsFullClear = $true

    while ($true) {
        $info   = Get-InstalledToolchainInfo -Toolchain $Toolchain -Config $script:Cfg
        $profs  = Get-ToolchainProfilesCatalog -ToolchainId $Toolchain.Id -ScriptRoot $script:Cfg.ScriptRoot
        $cfgRel = "config\toolchains\$($Toolchain.Id).ini"
        $c      = $script:C
        $w      = Get-UiWidth
        $sb     = [System.Text.StringBuilder]::new(2048)
        $ptr    = [char]0x25B8

        Build-HeaderBlock -Sb $sb -Subtitle $Toolchain.Name -Width $w
        $stLine = if ($info.Installed) {
            "  $($c.GreenB)INSTALLED$($c.Reset) $($c.Text)v$($info.Version)$($c.Reset)  $($c.Muted)$($info.InstallDir)$($c.Reset)"
        } else {
            "  $($c.Dim)NOT INSTALLED$($c.Reset)  $($c.Muted)Target: $($info.InstallDir)$($c.Reset)"
        }
        [void]$sb.AppendLine("$stLine$($c.ClearLn)")
        [void]$sb.AppendLine(("  {0}{1}{2}{3}" -f $c.Muted, (Format-Truncate -Text ("$cfgRel · $($profs.Count) profile(s) · $($Toolchain.Summary)") -MaxLen ($w - 4)), $c.Reset, $c.ClearLn))
        [void]$sb.AppendLine($c.ClearLn)

        $lblW = [Math]::Max(24, $w - 7)
        for ($i = 0; $i -lt $actions.Count; $i++) {
            $a     = $actions[$i]
            $isSel = ($i -eq $idx)
            $pad   = (Format-Truncate -Text $a.Label -MaxLen $lblW).PadRight($lblW)
            if ($isSel) {
                [void]$sb.AppendLine((" {0}{1}{2} [{3}] {4}{5} {6}{7}" -f $c.SelBg, $c.AccentB, $ptr, $a.Key, $c.Bright, $pad, $c.Reset, $c.ClearLn))
            } else {
                [void]$sb.AppendLine(("   {0}[{1}]{2} {3}{4}{2} {5}" -f $c.Accent, $a.Key, $c.Reset, $c.Text, $pad, $c.ClearLn))
            }
        }

        $dot  = [char]0x00B7
        $hint = "$([char]0x2191)/$([char]0x2193) Move $dot Enter Run $dot 1-9 Jump $dot B/Esc Back $dot D Dry-Run"
        Build-FooterBlock -Sb $sb -HintPlain $hint -Width $w
        Write-Frame -Sb $sb -FullClear:$needsFullClear
        $needsFullClear = $false

        $keyInfo = [Console]::ReadKey($true)
        $pickedAction = $null
        switch ($keyInfo.Key) {
            'Escape'    { return }
            'UpArrow'   { $idx = ($idx - 1 + $actions.Count) % $actions.Count; continue }
            'DownArrow' { $idx = ($idx + 1) % $actions.Count; continue }
            'Enter'     { $pickedAction = $actions[$idx] }
            default {
                $ch = [char]::ToUpperInvariant($keyInfo.KeyChar)
                if ($ch -eq 'B') { return }
                if ($ch -eq 'D') { Toggle-LiveDryRun; continue }
                if ($ch -eq 'L') { Toggle-LiveLog; continue }
                $hit = $actions | Where-Object { $_.Key -eq [string]$ch } | Select-Object -First 1
                if ($hit) { $pickedAction = $hit }
            }
        }

        if ($pickedAction) {
            if ($script:CanReadKey) { try { [Console]::CursorVisible = $true; [Console]::Write($script:C.ClrAll) } catch {} }
            Write-ActionBanner -Title "$($Toolchain.Name) — $($pickedAction.Label)"
            try {
                switch ($pickedAction.Id) {
                    'install' {
                        $null = Install-PortableToolchain -Toolchain $Toolchain -Config $script:Cfg -DryRun:$script:DryRun
                        Set-UiStatus -Message "Installed $($Toolchain.Name)" -Kind 'ok'
                    }
                    'update' {
                        $null = Install-PortableToolchain -Toolchain $Toolchain -Config $script:Cfg -IsUpdate -DryRun:$script:DryRun
                        Set-UiStatus -Message "Updated $($Toolchain.Name)" -Kind 'ok'
                    }
                    'configure' {
                        $null = Configure-PortableToolchain -Toolchain $Toolchain -Config $script:Cfg -DryRun:$script:DryRun
                        Set-UiStatus -Message "Configured $($Toolchain.Name)" -Kind 'ok'
                    }
                    'apply-profile' {
                        Show-ToolchainProfilePicker -Toolchain $Toolchain
                    }
                    'edit-config' {
                        $cfgPath = Get-ToolchainConfigPath -ToolchainId $Toolchain.Id -ScriptRoot $script:Cfg.ScriptRoot
                        Write-Host "  Personal config path: $cfgPath" -ForegroundColor Cyan
                        if (Test-Path -LiteralPath $cfgPath -PathType Leaf) {
                            Start-Process -FilePath "notepad.exe" -ArgumentList "`"$cfgPath`"" -ErrorAction SilentlyContinue
                            Set-UiStatus -Message "Opened $cfgRel" -Kind 'info'
                        } else {
                            Write-Host "  Config file not found yet; create it at the path above." -ForegroundColor Yellow
                        }
                    }
                    'context-menu' {
                        $null = Configure-PortableToolchain -Toolchain $Toolchain -Config $script:Cfg -AddContextMenu -DryRun:$script:DryRun
                        Set-UiStatus -Message "Registered Explorer context menu for $($Toolchain.Name)" -Kind 'ok'
                    }
                    'verify-zip' {
                        $rel = Resolve-ToolchainZip -Toolchain $Toolchain -Arch $script:Cfg.DefaultArch
                        Write-Host "  [VERIFIED PORTABLE ZIP] $($Toolchain.Name) v$($rel.Version) ($($rel.Arch))" -ForegroundColor Green
                        Write-Host "    Asset    : $($rel.AssetName)"
                        Write-Host "    URL      : $($rel.DownloadUrl)"
                        Write-Host "    Checksum : $(if ($rel.ExpectedHash) { $rel.ExpectedHash } else { '<upstream unsigned>' })"
                        Set-UiStatus -Message "Verified ZIP: $($rel.AssetName)" -Kind 'ok'
                    }
                    'uninstall-reg' {
                        if ($script:DryRun -or (Confirm-PtmAction -Prompt "Remove official HKCU Registry, User PATH & Env vars for $($Toolchain.Name)?")) {
                            $null = Uninstall-PortableToolchain -Toolchain $Toolchain -Config $script:Cfg -RegistryOnly -DryRun:$script:DryRun
                            Set-UiStatus -Message "Cleaned Registry/PATH/Env for $($Toolchain.Name)" -Kind 'ok'
                        }
                    }
                    'uninstall-full' {
                        if ($script:DryRun -or (Confirm-PtmAction -Prompt "PERMANENTLY delete $($Toolchain.Name) folder & data\ at '$($info.InstallDir)'?")) {
                            $null = Uninstall-PortableToolchain -Toolchain $Toolchain -Config $script:Cfg -DryRun:$script:DryRun
                            Set-UiStatus -Message "Uninstalled $($Toolchain.Name)" -Kind 'ok'
                        }
                    }
                }
            } catch {
                Write-ExceptionLog -ErrorRecord $_ -Context "Action failed"
                Set-UiStatus -Message "Failed: $($_.Exception.Message)" -Kind 'err'
            }
            Wait-PtmFinish -NoPause:$noPause
            if ($script:CanReadKey) { try { [Console]::CursorVisible = $false } catch {} }
            $needsFullClear = $true
        }
    }
}

function Show-CategoryMenu {
    param([hashtable]$Category)

    $idx            = 0
    $needsFullClear = $true

    while ($true) {
        $c    = $script:C
        $w    = Get-UiWidth
        $sb   = [System.Text.StringBuilder]::new(2048)
        $ptr  = [char]0x25B8
        $list = $Category.Toolchains

        Build-HeaderBlock -Sb $sb -Subtitle "$($Category.Name) ($($list.Count))" -Width $w

        $idWidth   = 16
        $lblWidth  = [Math]::Max(20, $w - 19 - $idWidth)

        $hotkeyPool = @('1','2','3','4','5','6','7','8','9','0','A','C','E','F','G','H','I','J','K','M','N','O','P','R','S','T','U','V','W','X','Y','Z')
        $keyMap     = @{}

        for ($i = 0; $i -lt $list.Count; $i++) {
            $tc     = $list[$i]
            $info   = Get-InstalledToolchainInfo -Toolchain $tc -Config $script:Cfg
            $isSel  = ($i -eq $idx)
            $keyStr = if ($i -lt $hotkeyPool.Count) { $hotkeyPool[$i] } else { '-' }
            if ($keyStr -ne '-') { $keyMap[$keyStr] = $i }
            $lblPad = (Format-Truncate -Text $tc.Name -MaxLen $lblWidth).PadRight($lblWidth)
            $idPad  = (Format-Truncate -Text $tc.Id -MaxLen $idWidth).PadLeft($idWidth)

            if ($isSel) {
                $stBadge = if ($info.Installed) { "$($c.GreenB)INSTALLED $($c.Norm)" } else { "$($c.Dim)PORTABLE  $($c.Norm)" }
                $line = " {0}{1}{2} [{3}] {4}{5} {6} {7}{8}{9} {10}{11}" -f `
                    $c.SelBg, $c.AccentB, $ptr, $keyStr, $c.Bright, $lblPad, `
                    $stBadge, $c.Norm, $c.Muted, $idPad, $c.Reset, $c.ClearLn
            } else {
                $stBadge = if ($info.Installed) { "$($c.Green)INSTALLED $($c.Reset)" } else { "$($c.Dim)PORTABLE  $($c.Reset)" }
                $line = "   {0}[{1}]{2} {3}{4}{2} {5} {6}{7}{2} {8}" -f `
                    $c.Accent, $keyStr, $c.Reset, $c.Text, $lblPad, `
                    $stBadge, $c.Dim, $idPad, $c.ClearLn
            }
            [void]$sb.AppendLine($line)
        }

        $dot  = [char]0x00B7
        $jumpLabel = if ($list.Count -le 9) { "1-$($list.Count)" } elseif ($list.Count -eq 10) { '1-9/0' } else { '1-9/0/A+' }
        $hint = "$([char]0x2191)/$([char]0x2193) Move $dot Enter Manage $dot $jumpLabel Jump $dot / Search $dot B/Esc Back $dot D Dry-Run $dot Q Quit"
        Build-FooterBlock -Sb $sb -HintPlain $hint -Width $w
        Write-Frame -Sb $sb -FullClear:$needsFullClear
        $needsFullClear = $false

        $keyInfo = [Console]::ReadKey($true)
        switch ($keyInfo.Key) {
            'Escape'    { return 'back' }
            'UpArrow'   { $idx = ($idx - 1 + $list.Count) % $list.Count; continue }
            'DownArrow' { $idx = ($idx + 1) % $list.Count; continue }
            'Enter'     { Show-ToolchainActionMenu -Toolchain $list[$idx]; $needsFullClear = $true; continue }
            default {
                $ch = [char]::ToUpperInvariant($keyInfo.KeyChar)
                if ($ch -eq 'B') { return 'back' }
                if ($ch -eq 'Q') { return 'quit' }
                if ($ch -eq 'D') { Toggle-LiveDryRun; continue }
                if ($ch -eq 'L') { Toggle-LiveLog; continue }
                if ($ch -eq '/') { Show-SearchOverlay; $needsFullClear = $true; continue }
                $chStr = [string]$ch
                if ($keyMap.ContainsKey($chStr)) {
                    $idx = $keyMap[$chStr]
                    Show-ToolchainActionMenu -Toolchain $list[$idx]
                    $needsFullClear = $true
                }
            }
        }
    }
}

function Show-SearchOverlay {
    $query          = ''
    $idx            = 0
    $needsFullClear = $true

    if (-not $script:CanReadKey) {
        $q = (Read-Host '  Search keyword').Trim()
        Show-SearchResultsCli -Query $q
        return
    }

    while ($true) {
        $hits = @(Search-PtmCatalog -Query $query)
        if ($idx -ge $hits.Count) { $idx = [Math]::Max(0, $hits.Count - 1) }

        $c   = $script:C
        $w   = Get-UiWidth
        $sb  = [System.Text.StringBuilder]::new(2048)
        $ptr = [char]0x25B8

        Build-HeaderBlock -Sb $sb -Subtitle "Search ($($hits.Count)/$($script:TotalTools))" -Width $w
        $qDisp = Format-Truncate -Text $query -MaxLen ($w - 20)
        [void]$sb.AppendLine(("  {0}/{1} {2}{3}{4}_{5}{6}" -f $c.AccentB, $c.Reset, $c.Bright, $qDisp, $c.Accent, $c.Reset, $c.ClearLn))
        [void]$sb.AppendLine($c.ClearLn)

        $maxShow = 10
        if ($hits.Count -eq 0) {
            [void]$sb.AppendLine(("   {0}No toolchains match '{1}'. Press Backspace to edit or Esc to return.{2}{3}" -f $c.Muted, $query, $c.Reset, $c.ClearLn))
        } else {
            $start   = if ($idx -ge $maxShow) { $idx - $maxShow + 1 } else { 0 }
            $end     = [Math]::Min($hits.Count - 1, $start + $maxShow - 1)
            $idW     = 16
            $lblW    = [Math]::Max(20, $w - 4 - $idW)

            for ($i = $start; $i -le $end; $i++) {
                $tc     = $hits[$i].Toolchain
                $isSel  = ($i -eq $idx)
                $lblPad = (Format-Truncate -Text $tc.Name -MaxLen $lblW).PadRight($lblW)
                $idPad  = (Format-Truncate -Text $tc.Id -MaxLen $idW).PadLeft($idW)
                if ($isSel) {
                    [void]$sb.AppendLine((" {0}{1}{2} {3}{4} {5}{6}{7} {8}{9}" -f $c.SelBg, $c.AccentB, $ptr, $c.Bright, $lblPad, $c.Norm, $c.Muted, $idPad, $c.Reset, $c.ClearLn))
                } else {
                    [void]$sb.AppendLine(("   {0}{1}{2} {3}{4}{2} {5}" -f $c.Text, $lblPad, $c.Reset, $c.Dim, $idPad, $c.ClearLn))
                }
            }
        }

        $dot  = [char]0x00B7
        $hint = "Type to filter $dot $([char]0x2191)/$([char]0x2193) Move $dot Enter Manage $dot Backspace Delete $dot Esc Back"
        Build-FooterBlock -Sb $sb -HintPlain $hint -Width $w
        Write-Frame -Sb $sb -FullClear:$needsFullClear
        $needsFullClear = $false

        $keyInfo = [Console]::ReadKey($true)
        switch ($keyInfo.Key) {
            'Escape'    { return }
            'UpArrow'   { if ($hits.Count -gt 0) { $idx = ($idx - 1 + $hits.Count) % $hits.Count }; continue }
            'DownArrow' { if ($hits.Count -gt 0) { $idx = ($idx + 1) % $hits.Count }; continue }
            'Backspace' { if ($query.Length -gt 0) { $query = $query.Substring(0, $query.Length - 1); $idx = 0 }; continue }
            'Enter'     { if ($hits.Count -gt 0) { Show-ToolchainActionMenu -Toolchain $hits[$idx].Toolchain; $needsFullClear = $true }; continue }
            default {
                $ch = $keyInfo.KeyChar
                if (-not [char]::IsControl($ch)) { $query += $ch; $idx = 0 }
            }
        }
    }
}

# Main TUI Event Loop
if (-not $script:CanReadKey) {
    Show-CatalogListCli
    exit 0
}

$mainIdx        = 0
$needsFullClear = $true
try {
    try { [Console]::CursorVisible = $false } catch {}
    while ($true) {
        Render-MainMenu -SelectedIndex $mainIdx -FullClear:$needsFullClear
        $needsFullClear = $false

        $keyInfo = [Console]::ReadKey($true)
        switch ($keyInfo.Key) {
            'UpArrow'   { $mainIdx = ($mainIdx - 1 + $Categories.Count) % $Categories.Count; continue }
            'DownArrow' { $mainIdx = ($mainIdx + 1) % $Categories.Count; continue }
            'Enter'     {
                $res = Show-CategoryMenu -Category $Categories[$mainIdx]
                if ($res -eq 'quit') { break }
                $needsFullClear = $true
                continue
            }
            'Escape'    { break }
            default {
                $ch = [char]::ToUpperInvariant($keyInfo.KeyChar)
                if ($ch -eq 'Q') { break }
                if ($ch -eq 'D') { Toggle-LiveDryRun; continue }
                if ($ch -eq 'L') { Toggle-LiveLog; continue }
                if ($ch -eq '/') { Show-SearchOverlay; $needsFullClear = $true; continue }
                if ($ch -eq 'S') {
                    try { [Console]::CursorVisible = $true; [Console]::Write($script:C.ClrAll) } catch {}
                    Show-StatusCli
                    Wait-PtmFinish -NoPause:$noPause
                    try { [Console]::CursorVisible = $false } catch {}
                    $needsFullClear = $true
                    continue
                }
                $hit = $Categories | Where-Object { $_.MenuKey -eq [string]$ch } | Select-Object -First 1
                if ($hit) {
                    $mainIdx = [array]::IndexOf($Categories, $hit)
                    $res = Show-CategoryMenu -Category $hit
                    if ($res -eq 'quit') { break }
                    $needsFullClear = $true
                }
            }
        }
        if ($keyInfo.Key -eq 'Escape' -or [char]::ToUpperInvariant($keyInfo.KeyChar) -eq 'Q') { break }
    }
} finally {
    try { [Console]::CursorVisible = $true } catch {}
    Close-Logger -Status "Completed"
}
