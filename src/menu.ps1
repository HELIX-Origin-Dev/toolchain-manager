#Requires -Version 7.0
<#
.SYNOPSIS
    Unified PowerShell 7 CLI dispatcher and interactive TUI for Toolchain Manager.
.DESCRIPTION
    Backed by src\core\catalog.ps1 (auto-discovering src\toolchains\*.ps1 & custom\*.ps1).
    - No flags: launches the compact, flicker-free PowerShell 7 TUI with '/' live search,
      1-8 category hotkeys, M Standard/Portable toggle, D Dry-Run toggle, and L Log toggle.
    - CLI flags (--list, --search, --status, --install, --update, --configure,
      --uninstall, --verify-pkg, --verify-zip, --export, --mode, --standard, --portable,
      --dry-run, --log, --help): headless execution.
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
        [Console]::Title = 'Toolchain Manager'
    }
} catch {}

. "$PSScriptRoot\event\progress.ps1"
. "$PSScriptRoot\event\logger.ps1"
. "$PSScriptRoot\utility\filesystem.ps1"
. "$PSScriptRoot\utility\path.ps1"
. "$PSScriptRoot\utility\registry.ps1"
. "$PSScriptRoot\core\config.ps1"
. "$PSScriptRoot\core\config-apply.ps1"
. "$PSScriptRoot\core\discovery.ps1"
. "$PSScriptRoot\core\migration.ps1"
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
$($c.AccentB)Toolchain Manager$($c.Reset) $($c.Muted)(Windows · PowerShell 7.x · Silent Custom-Directory Installs + Optional Portable Mode)$($c.Reset)

$($c.Bright)USAGE$($c.Reset)
  ToolchainManager.bat                                    Open interactive TUI menu ('/' search, 'M' mode toggle)
  ToolchainManager.bat --list                             List all categories, toolchains & supported modes
  ToolchainManager.bat --search <query>                   Search toolchains by name, ID, category, or tag
  ToolchainManager.bat --status [id]                      Show ALL detected installations (Managed, System, Winget, Scoop, Choco)
  ToolchainManager.bat --install <id> [options]           Install silently to chosen directory (Standard installer default; --portable optional)
  ToolchainManager.bat --migrate <id> [options]           Migrate configs/packages, install Portable (or Standard), update paths & dedupe copies
  ToolchainManager.bat --update <id|all> [options]        Update existing installation (preserves data\ in portable mode)
  ToolchainManager.bat --configure <id> [options]         Apply config\toolchains\<id>.ini, profiles, PATH & official HKCU Reg
  ToolchainManager.bat --profiles [id]                    List per-toolchain opt-in profiles (profiles\<id>\*.ini)
  ToolchainManager.bat --uninstall <id> [options]         Find & uninstall ANY existing installation (Managed, MSI/EXE, Winget, Scoop, Choco)
  ToolchainManager.bat --verify-pkg <id> [options]        Verify live upstream installer/package URL & checksum (--verify-zip for portable)
  ToolchainManager.bat --export [path]                    Export installed toolchains manifest (JSON)
  ToolchainManager.bat --help                             Show this help

$($c.Bright)OPTIONS$($c.Reset)
  --mode <standard|portable>  Select install mode (default: 'standard' official silent installer)
  --standard                  Shortcut for --mode standard (official silent installer to chosen dir)
  --portable                  Shortcut for --mode portable (isolated <InstallDir>\data\ .zip/portable mode)
  --version <ver>             Pin a specific version or channel (e.g. lts, 21, 1.27.4)
  --arch <x64|arm64|x86>      Target Windows architecture (default from config\manager.ini)
  --dir <path>                Override target install folder (always honored in every mode)
  --preset <names>            Apply comma-separated opt-in profile(s) from profiles\<id>\ (incl. VS [Workloads])
  --add-context-menu          Register HKCU Explorer 'Open <Tool> Prompt Here' menu
  --with-optional-tools       With --install: also install optional companion tools (e.g. Node.js native build tools)
  --save-config               With --uninstall: back up internal configs/SSH & package list (skips node_modules/venvs)
  --restore-config            With --install: restore latest saved config backup & remap embedded paths
  --reinstall-packages        With --install: cleanly reinstall packages recorded in saved packages-manifest.json
  --dedupe, --deduplicate     With --install: automatically remove conflicting/duplicate installations elsewhere
  --portable-only             With --uninstall: target ONLY the managed custom-directory installation
  --registry-only             With --uninstall: remove Registry/PATH/Env only, keep files
  --dry-run, --what-if        Simulate actions with zero downloads or system changes
  --skip-verify               Allow install/update when upstream omits a supported checksum
  --force                     Skip uninstall confirmation prompts (never bypasses safety checks)
  --no-pause                  Skip trailing pause prompts
  --log [path]                Enable diagnostic log file (default: logs\session-YYYY-MM-DD.log)

$($c.Bright)EXAMPLES$($c.Reset)
  ToolchainManager.bat --list
  ToolchainManager.bat --install vscode --dir D:\tools\VSCode --dry-run
  ToolchainManager.bat --install vscode --portable --dir D:\tools\VSCode --dry-run
  ToolchainManager.bat --install vs-buildtools --preset cpp-tools --dir D:\tools\VSBT --dry-run
  ToolchainManager.bat --install nodejs --with-optional-tools --dry-run
  ToolchainManager.bat --uninstall git --save-config --dry-run
  ToolchainManager.bat --verify-pkg python
"@ | Write-Output
}

function Show-CatalogListCli {
    $c       = $script:C
    $catalog = Get-PtmCatalog
    $total   = ($catalog | ForEach-Object { $_.Toolchains.Count } | Measure-Object -Sum).Sum

    $modeDisp = if (-not [string]::IsNullOrWhiteSpace($script:Cfg.DefaultInstallMode)) { $script:Cfg.DefaultInstallMode.ToUpperInvariant() } else { 'STANDARD (Prompt in TUI)' }
    Write-Host ''
    Write-Host ("  {0}Toolchain Manager{1}  {2}({3} categories, {4} toolchains · Default Mode: {5}){1}" -f $c.AccentB, $c.Reset, $c.Muted, $catalog.Count, $total, $modeDisp)
    foreach ($cat in $catalog) {
        Write-Host ''
        Write-Host ("  {0}[{1}]{2} {3}{4}{2}  {5}({6} toolchains){2}" -f $c.Accent, $cat.MenuKey, $c.Reset, $c.Bright, $cat.Name, $c.Muted, $cat.Toolchains.Count)
        foreach ($tc in $cat.Toolchains) {
            $info  = Get-InstalledToolchainInfo -Toolchain $tc -Config $script:Cfg
            $modes = Get-ToolchainSupportedModes -Toolchain $tc
            $badge = if ($info.Installed) {
                "$($c.Green)INSTALLED$($c.Reset)"
            } else {
                switch ($modes.Label) {
                    'STD+PORT' { "$($c.Accent)STD+PORT $($c.Reset)" }
                    'STD-ONLY' { "$($c.Amber)STD-ONLY $($c.Reset)" }
                    default    { "$($c.Dim)PORTABLE $($c.Reset)" }
                }
            }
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

    $arpEntries = Get-WindowsUninstallEntries

    $baseDisp = if (-not [string]::IsNullOrWhiteSpace($script:Cfg.BaseInstallDir)) { $script:Cfg.BaseInstallDir } else { "$(Get-FallbackBaseInstallDir) (default; unset in manager.ini)" }
    Write-Host ''
    Write-Host ("  {0}Toolchain Installation Status{1}  {2}(BaseDir: {3}){1}" -f $c.AccentB, $c.Reset, $c.Muted, $baseDisp)
    Write-Host ''
    $detectedTools = 0
    foreach ($tc in $list) {
        $allInst = @(Find-AllToolchainInstallations -Toolchain $tc -Config $script:Cfg -PreloadedUninstallEntries $arpEntries)
        if ($allInst.Count -gt 0 -or -not [string]::IsNullOrWhiteSpace($TargetId)) {
            if ($allInst.Count -gt 0) { $detectedTools++ }
            if ($allInst.Count -eq 0) {
                $pDir = Get-ToolchainInstallDir -Toolchain $tc -Config $script:Cfg
                Write-Host ("  {0}{1,-16}{2}  {3,-28}  {4}NOT INSTALLED{2}  {5}Target: {6}{2}" -f $c.Accent, $tc.Id, $c.Reset, $tc.Name, $c.Dim, $c.Muted, $pDir)
            } else {
                foreach ($inst in $allInst) {
                    $typeColor = if ($inst.Type -eq 'Portable') { $c.Green } else { $c.Amber }
                    $badge     = "{0}[{1}/{2}]{3}" -f $typeColor, $inst.Type, $inst.Scope, $c.Reset
                    $locDisp   = if (-not [string]::IsNullOrWhiteSpace($inst.InstallDir)) { $inst.InstallDir } else { $inst.RegistryKey }
                    Write-Host ("  {0}{1,-16}{2}  {3}  {4}{5}{2} ({6})  {7}{8}{2}" -f $c.Accent, $tc.Id, $c.Reset, $badge, $c.Text, $inst.DisplayName, $inst.Version, $c.Muted, $locDisp)
                    if (-not [string]::IsNullOrWhiteSpace($TargetId)) {
                        Write-Host ("      Uninstall: {0}" -f $inst.UninstallMethod) -ForegroundColor DarkGray
                    }
                }
            }
        }
    }
    if ([string]::IsNullOrWhiteSpace($TargetId) -and $detectedTools -eq 0) {
        Write-Host ("  {0}No toolchain installations detected on this machine. Run '--install <id>' or launch the TUI.{1}" -f $c.Muted, $c.Reset)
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
$optInstallMode       = ''
$optExportPath        = ''
$optAddContextMenu    = $false
$optSaveConfig        = $false
$optRestoreConfig     = $false
$optReinstallPackages = $false
$optWithOptionalTools = $false
$optDedupe            = $false
$optPortableOnly      = $false
$optRegistryOnly      = $false
$optSkipVerify        = $false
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
            '^(--migrate)$' {
                if (($i + 1) -ge $CliArgs.Count) { [Console]::Error.WriteLine("[ERROR] Missing <id> after $arg."); exit 2 }
                $mode = 'migrate'; $targetId = $CliArgs[++$i]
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
            '^(--verify-pkg|--verify-zip)$' {
                if (($i + 1) -ge $CliArgs.Count) { [Console]::Error.WriteLine("[ERROR] Missing <id> after $arg."); exit 2 }
                $mode = if ($arg -ieq '--verify-zip') { 'verify-zip' } else { 'verify-pkg' }
                $targetId = $CliArgs[++$i]
            }
            '^(--export)$' {
                $mode = 'export'
                if ((($i + 1) -lt $CliArgs.Count) -and (-not $CliArgs[$i + 1].StartsWith('-'))) { $optExportPath = $CliArgs[++$i] }
            }
            '^(--mode|-m)$' {
                if (($i + 1) -ge $CliArgs.Count) { [Console]::Error.WriteLine("[ERROR] Missing <standard|portable> after $arg."); exit 2 }
                $val = $CliArgs[++$i].Trim().ToLowerInvariant()
                if ($val -notin @('standard', 'portable')) { [Console]::Error.WriteLine("[ERROR] Invalid --mode '$val'. Expected 'standard' or 'portable'."); exit 2 }
                $optInstallMode = $val
            }
            '^(--standard)$'          { $optInstallMode = 'standard' }
            '^(--portable)$'          { $optInstallMode = 'portable' }
            '^(--version|-v)$'        { if (($i + 1) -lt $CliArgs.Count) { $optVersion = $CliArgs[++$i] } }
            '^(--arch|-a)$'           { if (($i + 1) -lt $CliArgs.Count) { $optArch = $CliArgs[++$i] } }
            '^(--dir|-d)$'            { if (($i + 1) -lt $CliArgs.Count) { $optDir = $CliArgs[++$i] } }
            '^(--preset|-p)$'         { if (($i + 1) -lt $CliArgs.Count) { $optPreset = $CliArgs[++$i] } }
            '^(--add-context-menu)$'    { $optAddContextMenu = $true }
            '^(--save-config|--backup-config)$' { $optSaveConfig = $true }
            '^(--restore-config|--restore-backup)$' { $optRestoreConfig = $true }
            '^(--reinstall-packages)$'  { $optReinstallPackages = $true }
            '^(--with-optional-tools)$' { $optWithOptionalTools = $true }
            '^(--dedupe|--deduplicate)$' { $optDedupe = $true }
            '^(--portable-only)$'       { $optPortableOnly = $true }
            '^(--registry-only)$'       { $optRegistryOnly = $true }
            '^(--skip-verify)$'         { $optSkipVerify = $true }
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
                $useArch = if ($optArch) { $optArch } elseif ($script:Cfg.DefaultArch) { $script:Cfg.DefaultArch } else { Get-DetectedSystemArch }
                $useMode = if ($optInstallMode) { $optInstallMode } else { 'portable' }
                $rel = Resolve-ToolchainPackage -Toolchain $tc -Version $optVersion -Arch $useArch -InstallMode $useMode
                Write-Host "  [VERIFIED $($rel.InstallMode.ToUpperInvariant())] $($tc.Name) v$($rel.Version) ($($rel.Arch))" -ForegroundColor Green
                Write-Host "    Type     : $($rel.ArchiveType)"
                Write-Host "    Asset    : $($rel.AssetName)"
                Write-Host "    URL      : $($rel.DownloadUrl)"
                $chkAlg = if ($rel.ContainsKey('ExpectedHashAlgorithm') -and $rel.ExpectedHashAlgorithm) { " ($($rel.ExpectedHashAlgorithm))" } else { "" }
                Write-Host "    Checksum : $(if ($rel.ExpectedHash) { "$($rel.ExpectedHash)$chkAlg" } else { '<not published — requires --skip-verify>' })"
            }
            'verify-pkg' {
                $tc = Find-PtmToolchain -Id $targetId
                if (-not $tc) { throw "Unknown toolchain ID '$targetId'." }
                $useArch  = if ($optArch) { $optArch } elseif ($script:Cfg.DefaultArch) { $script:Cfg.DefaultArch } else { Get-DetectedSystemArch }
                $modeInfo = Resolve-EffectiveInstallMode -Toolchain $tc -RequestedMode $optInstallMode -Config $script:Cfg -StrictRequested:(-not [string]::IsNullOrWhiteSpace($optInstallMode))
                $rel      = Resolve-ToolchainPackage -Toolchain $tc -Version $optVersion -Arch $useArch -InstallMode $modeInfo.EffectiveMode
                Write-Host "  [VERIFIED $($rel.InstallMode.ToUpperInvariant())] $($tc.Name) v$($rel.Version) ($($rel.Arch))" -ForegroundColor Green
                if ($modeInfo.FallbackReason) { Write-Host "    Note     : $($modeInfo.FallbackReason)" -ForegroundColor DarkYellow }
                Write-Host "    Type     : $($rel.ArchiveType)"
                Write-Host "    Asset    : $($rel.AssetName)"
                Write-Host "    URL      : $($rel.DownloadUrl)"
                $chkAlg = if ($rel.ContainsKey('ExpectedHashAlgorithm') -and $rel.ExpectedHashAlgorithm) { " ($($rel.ExpectedHashAlgorithm))" } else { "" }
                Write-Host "    Checksum : $(if ($rel.ExpectedHash) { "$($rel.ExpectedHash)$chkAlg" } else { '<not published — requires --skip-verify>' })"
            }
            'install' {
                $tc = Find-PtmToolchain -Id $targetId
                if (-not $tc) { throw "Unknown toolchain ID '$targetId'." }
                $null = Install-PortableToolchain -Toolchain $tc -Config $script:Cfg -TargetDir $optDir -Version $optVersion -Arch $optArch -Preset $optPreset -InstallMode $optInstallMode -SkipVerify:$optSkipVerify -AddContextMenu:$optAddContextMenu -RestoreConfig:$optRestoreConfig -ReinstallPackages:$optReinstallPackages -WithOptionalTools:$optWithOptionalTools -Deduplicate:$optDedupe -DryRun:$script:DryRun
            }
            'migrate' {
                $tc = Find-PtmToolchain -Id $targetId
                if (-not $tc) { throw "Unknown toolchain ID '$targetId'." }
                $null = Invoke-ToolchainMigration -Toolchain $tc -Config $script:Cfg -TargetDir $optDir -Version $optVersion -Arch $optArch -Preset $optPreset -InstallMode $optInstallMode -SkipVerify:$optSkipVerify -AddContextMenu:$optAddContextMenu -DryRun:$script:DryRun
            }
            'update' {
                if ($targetId -ieq 'all') {
                    foreach ($tc in (Get-PtmAllToolchains)) {
                        $info = Get-InstalledToolchainInfo -Toolchain $tc -Config $script:Cfg
                        if ($info.Installed) {
                            $useMode = if ($optInstallMode) { $optInstallMode } else { $info.InstallMode }
                            $null = Install-PortableToolchain -Toolchain $tc -Config $script:Cfg -TargetDir $info.InstallDir -Arch $optArch -InstallMode $useMode -IsUpdate -SkipVerify:$optSkipVerify -DryRun:$script:DryRun
                        }
                    }
                } else {
                    $tc = Find-PtmToolchain -Id $targetId
                    if (-not $tc) { throw "Unknown toolchain ID '$targetId'." }
                    $null = Install-PortableToolchain -Toolchain $tc -Config $script:Cfg -TargetDir $optDir -Version $optVersion -Arch $optArch -InstallMode $optInstallMode -IsUpdate -SkipVerify:$optSkipVerify -DryRun:$script:DryRun
                }
            }
            'configure' {
                $tc = Find-PtmToolchain -Id $targetId
                if (-not $tc) { throw "Unknown toolchain ID '$targetId'." }
                $null = Configure-PortableToolchain -Toolchain $tc -Config $script:Cfg -TargetDir $optDir -Preset $optPreset -InstallMode $optInstallMode -AddContextMenu:$optAddContextMenu -DryRun:$script:DryRun
            }
            'uninstall' {
                $tc = Find-PtmToolchain -Id $targetId
                if (-not $tc) { throw "Unknown toolchain ID '$targetId'." }
                $null = Uninstall-AllToolchainInstallations -Toolchain $tc -Config $script:Cfg -TargetDir $optDir -SaveConfig:$optSaveConfig -PortableOnly:$optPortableOnly -RegistryOnly:$optRegistryOnly -DryRun:$script:DryRun -Force:$optForce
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
$Categories              = Get-PtmCatalog
$script:TotalTools       = ($Categories | ForEach-Object { $_.Toolchains.Count } | Measure-Object -Sum).Sum
$script:PsShortVer       = "PS $($PSVersionTable.PSVersion.Major).$($PSVersionTable.PSVersion.Minor)"
$script:ModeExplicit     = (-not [string]::IsNullOrWhiteSpace($optInstallMode)) -or (-not [string]::IsNullOrWhiteSpace($script:Cfg.DefaultInstallMode))
$script:ActiveMode       = if ($optInstallMode) { $optInstallMode } elseif ($script:Cfg.DefaultInstallMode -ieq 'portable') { 'portable' } else { 'standard' }
$script:StatusToast      = ''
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

function Toggle-LiveInstallMode {
    $script:ModeExplicit = $true
    if ($script:ActiveMode -eq 'standard') {
        $script:ActiveMode = 'portable'
        Set-UiStatus -Message 'Install Mode: PORTABLE (isolated <InstallDir>\data\ .zip / portable mode)' -Kind 'ok'
    } else {
        $script:ActiveMode = 'standard'
        Set-UiStatus -Message 'Install Mode: STANDARD (official silent installer to custom dir)' -Kind 'info'
    }
}

function Build-HeaderBlock {
    param([System.Text.StringBuilder]$Sb, [string]$Subtitle, [int]$Width)

    $c     = $script:C
    $inner = $Width - 2
    $hbar  = ([string][char]0x2500) * $inner

    $pillsPlain  = [System.Collections.Generic.List[string]]::new()
    $pillsStyled = [System.Collections.Generic.List[string]]::new()

    $pillsPlain.Add($script:PsShortVer);  $pillsStyled.Add("$($c.Muted)$($script:PsShortVer)$($c.Reset)")
    if ($script:ActiveMode -eq 'portable') {
        $pillsPlain.Add('PORTABLE');      $pillsStyled.Add("$($c.Green)PORTABLE$($c.Reset)")
    } else {
        $pillsPlain.Add('STANDARD');      $pillsStyled.Add("$($c.Accent)STANDARD$($c.Reset)")
    }
    if ($script:DryRun)    { $pillsPlain.Add('DRY-RUN'); $pillsStyled.Add("$($c.AmberB)DRY-RUN$($c.Reset)") }
    if ($script:EnableLog) { $pillsPlain.Add('LOG');     $pillsStyled.Add("$($c.Accent)LOG$($c.Reset)") }

    $dotPlain    = ' ' + [char]0x00B7 + ' '
    $dotStyled   = "$($c.Border)$dotPlain$($c.Reset)"
    $rightPlain  = $pillsPlain -join $dotPlain
    $rightStyled = $pillsStyled -join $dotStyled

    $brandPlain = ([char]0x25C6) + ' Toolchain Manager'
    $sepPlain   = ' ' + ([char]0x203A) + ' '
    $maxSub     = [Math]::Max(8, $inner - 2 - $brandPlain.Length - $sepPlain.Length - $rightPlain.Length - 2)
    $subClip    = Format-Truncate -Text $Subtitle -MaxLen $maxSub
    $leftPlain  = $brandPlain + $sepPlain + $subClip
    $gap        = [Math]::Max(1, $inner - 2 - $leftPlain.Length - $rightPlain.Length)
    $leftStyled = "$($c.AccentB)$([char]0x25C6) Toolchain Manager$($c.Reset)$($c.Border)$sepPlain$($c.Reset)$($c.Bright)$subClip$($c.Reset)"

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
    $hint   = "$([char]0x2191)/$([char]0x2193) Move $dot Enter Open $dot 1-$maxKey Jump $dot / Search $dot M Mode $dot S Status $dot D Dry-Run $dot L Log $dot Q Quit"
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

function Show-UniversalUninstallPicker {
    param([hashtable]$Toolchain)

    $allFound = @(Find-AllToolchainInstallations -Toolchain $Toolchain -Config $script:Cfg)
    if ($allFound.Count -eq 0) {
        Write-Host "  No existing installations (Portable, Windows Installer/MSI, Winget, Scoop, Chocolatey, or PATH) were detected for $($Toolchain.Name)." -ForegroundColor Yellow
        return
    }

    Write-Host "  Detected $($allFound.Count) installation(s) of $($Toolchain.Name):" -ForegroundColor Cyan
    Write-Host ""
    for ($i = 0; $i -lt $allFound.Count; $i++) {
        $inst    = $allFound[$i]
        $uacTag  = if ($inst.RequiresAdmin -and -not (Test-IsCurrentProcessElevated)) { " [UAC]" } else { "" }
        $locText = if (-not [string]::IsNullOrWhiteSpace($inst.InstallDir)) { $inst.InstallDir } else { $inst.RegistryKey }
        Write-Host ("    [{0}] [{1}/{2}] {3} (v{4}){5}" -f ($i + 1), $inst.Type, $inst.Scope, $inst.DisplayName, $inst.Version, $uacTag) -ForegroundColor White
        Write-Host ("        Location : {0}" -f $locText) -ForegroundColor DarkGray
        Write-Host ("        Method   : {0}" -f $inst.UninstallMethod) -ForegroundColor DarkGray
    }
    Write-Host ""
    $pick = (Read-Host "  Enter number(s) to uninstall (e.g. 1 or 1,2), ALL, or blank to cancel").Trim()
    if ([string]::IsNullOrWhiteSpace($pick)) { return }

    $selected = [System.Collections.Generic.List[hashtable]]::new()
    if ($pick -ieq 'ALL') {
        foreach ($inst in $allFound) { $selected.Add($inst) }
    } else {
        foreach ($tok in ($pick -split '[,;\s]+')) {
            $num = 0
            if ([int]::TryParse($tok.Trim(), [ref]$num) -and $num -ge 1 -and $num -le $allFound.Count) {
                $cand = $allFound[$num - 1]
                if (-not $selected.Contains($cand)) { $selected.Add($cand) }
            }
        }
    }

    if ($selected.Count -eq 0) {
        Write-Host "  No valid selections made." -ForegroundColor Yellow
        return
    }

    $summary = ($selected | ForEach-Object { "[$($_.Type)] $($_.DisplayName)" }) -join ', '
    $doSaveCfg = $false
    if (-not $script:DryRun) {
        $saveAns = (Read-Host "  Save internal configs (SSH, settings, rc files + package list; skips node_modules/venvs) for reinstall? [Y/n]").Trim()
        $doSaveCfg = ([string]::IsNullOrWhiteSpace($saveAns) -or $saveAns -imatch '^y')
    } else {
        $doSaveCfg = $true
    }

    if ($script:DryRun -or (Confirm-PtmAction -Prompt "Uninstall $($selected.Count) selected installation(s): $summary?")) {
        $okCount = 0
        $savedOnce = $false
        foreach ($inst in $selected) {
            $saveThis = $doSaveCfg -and (-not $savedOnce)
            if (Uninstall-ToolchainInstallation -Toolchain $Toolchain -Installation $inst -Config $script:Cfg -SaveConfig:$saveThis -DryRun:$script:DryRun) {
                $okCount++
            }
            if ($saveThis) { $savedOnce = $true }
        }
        Set-UiStatus -Message "Processed $okCount/$($selected.Count) uninstall(s) for $($Toolchain.Name)" -Kind 'ok'
    }
}

function Show-ToolchainActionMenu {
    param([hashtable]$Toolchain)

    $idx            = 0
    $needsFullClear = $true
    $needsRefresh   = $true
    $info           = $null
    $allDetected    = @()
    $profs          = [ordered]@{}
    $tcModes        = Get-ToolchainSupportedModes -Toolchain $Toolchain

    while ($true) {
        if ($needsRefresh) {
            $info         = Get-InstalledToolchainInfo -Toolchain $Toolchain -Config $script:Cfg
            $allDetected  = @(Find-AllToolchainInstallations -Toolchain $Toolchain -Config $script:Cfg)
            $profs        = Get-ToolchainProfilesCatalog -ToolchainId $Toolchain.Id -ScriptRoot $script:Cfg.ScriptRoot
            $needsRefresh = $false
        }

        $effModeInfo = Resolve-EffectiveInstallMode -Toolchain $Toolchain -RequestedMode $script:ActiveMode -Config $script:Cfg
        $effMode     = $effModeInfo.EffectiveMode
        $installLbl  = if ($effMode -eq 'standard') {
            'Install / Reinstall (Official Silent Installer -> Custom Dir)'
        } else {
            'Install / Reinstall (Portable Mode -> <InstallDir>\data\)'
        }
        $actions = @(
            @{ Key = '1'; Id = 'install';        Label = $installLbl },
            @{ Key = '2'; Id = 'update';         Label = 'Update Existing Install (Preserves portable data\)' },
            @{ Key = '3'; Id = 'configure';      Label = 'Configure (Apply config\toolchains\<id>.ini, PATH & Official Reg)' },
            @{ Key = '4'; Id = 'apply-profile';  Label = 'Apply Per-Toolchain Profile (profiles\<id>\*.ini)' },
            @{ Key = '5'; Id = 'edit-config';    Label = 'Open Personal Config (config\toolchains\<id>.ini)' },
            @{ Key = '6'; Id = 'context-menu';   Label = 'Add HKCU Explorer Context Menu ("Open Prompt Here")' },
            @{ Key = '7'; Id = 'verify-pkg';     Label = "Verify Live Upstream Package & Checksum ($($effMode.ToUpperInvariant()))" },
            @{ Key = '8'; Id = 'uninstall-reg';  Label = 'Uninstall — Remove Managed Registry / PATH / Env Only' },
            @{ Key = '9'; Id = 'uninstall-any';  Label = 'Uninstall — Find & Remove ANY Install (Managed / System / Winget / Scoop / Choco)' },
            @{ Key = '0'; Id = 'migrate';        Label = 'Migrate & Dedupe -> Portable/Target (Preserve Configs, Update Paths & Clean Copies)' }
        )

        $cfgRel = "config\toolchains\$($Toolchain.Id).ini"
        $c      = $script:C
        $w      = Get-UiWidth
        $sb     = [System.Text.StringBuilder]::new(2048)
        $ptr    = [char]0x25B8

        $nonPortable = @($allDetected | Where-Object { $_.Type -ne 'Portable' })
        $extBadge    = if ($nonPortable.Count -gt 0) {
            $typesStr = (($nonPortable | ForEach-Object { $_.Type } | Select-Object -Unique) -join ', ')
            "  $($c.Amber)+$($nonPortable.Count) system/ext ($typesStr)$($c.Reset)"
        } else { '' }
        $modeDesc    = switch ($tcModes.Label) {
            'STD+PORT' { 'Modes: Standard + Portable' }
            'STD-ONLY' { 'Modes: Standard Installer Only' }
            default    { 'Modes: Portable .zip Only' }
        }

        Build-HeaderBlock -Sb $sb -Subtitle $Toolchain.Name -Width $w
        $stLine = if ($info.Installed) {
            $mTag = if ($info.InstallMode) { $info.InstallMode.ToUpperInvariant() } else { 'MANAGED' }
            "  $($c.GreenB)INSTALLED ($mTag)$($c.Reset) $($c.Text)v$($info.Version)$($c.Reset)  $($c.Muted)$($info.InstallDir)$($c.Reset)$extBadge"
        } elseif ($nonPortable.Count -gt 0) {
            "  $($c.AmberB)EXISTING INSTALL DETECTED$($c.Reset)$extBadge  $($c.Muted)Target: $($info.InstallDir)$($c.Reset)"
        } else {
            "  $($c.Dim)NOT INSTALLED$($c.Reset)  $($c.Muted)Target: $($info.InstallDir)$($c.Reset)"
        }
        [void]$sb.AppendLine("$stLine$($c.ClearLn)")
        [void]$sb.AppendLine(("  {0}{1}{2}{3}" -f $c.Muted, (Format-Truncate -Text ("$modeDesc · $cfgRel · $($profs.Count) profile(s)") -MaxLen ($w - 4)), $c.Reset, $c.ClearLn))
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
        $hint = "$([char]0x2191)/$([char]0x2193) Move $dot Enter Run $dot 1-9,0 Jump $dot M Mode $dot B/Esc Back $dot D Dry-Run"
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
                if ($ch -eq 'M') { Toggle-LiveInstallMode; continue }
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
                        $chosenDir   = ''
                        $chosenMode  = $effMode
                        $chosenPreset = ''
                        $doRestore   = $false
                        $doReinst    = $false
                        $doOpt       = $false

                        $tcResolved  = Resolve-ToolchainConfiguration -ToolchainId $Toolchain.Id -ScriptRoot $script:Cfg.ScriptRoot
                        $hasDirCfg   = (-not [string]::IsNullOrWhiteSpace($tcResolved.Overrides.InstallDir)) -or (-not [string]::IsNullOrWhiteSpace($script:Cfg.BaseInstallDir))
                        if (-not $hasDirCfg) {
                            $dirInput = (Read-Host "  Target install directory [$($info.InstallDir)] (Enter to accept or type custom path)").Trim().Trim('"')
                            if (-not [string]::IsNullOrWhiteSpace($dirInput)) { $chosenDir = $dirInput }
                        }

                        if ($tcModes.Label -eq 'STD+PORT' -and -not $script:ModeExplicit -and [string]::IsNullOrWhiteSpace($tcResolved.Overrides.InstallMode)) {
                            $mAns = (Read-Host "  Install mode: [1] Standard (Official Silent Installer)  [2] Portable (<InstallDir>\data\) [1]").Trim().ToLowerInvariant()
                            if ($mAns -in @('2', 'p', 'portable')) { $chosenMode = 'portable' } else { $chosenMode = 'standard' }
                        }

                        if ($Toolchain.Id -in @('vs-community', 'vs-buildtools') -and (-not $tcResolved.Lists.Contains('Workloads') -or $tcResolved.Lists['Workloads'].Count -eq 0) -and $profs.Count -gt 0) {
                            Write-Host "  Available Visual Studio workload profiles:" -ForegroundColor Cyan
                            $pKeys = @($profs.Keys)
                            for ($pi = 0; $pi -lt $pKeys.Count; $pi++) {
                                Write-Host ("    [{0}] {1,-18} {2}" -f ($pi + 1), $pKeys[$pi], $profs[$pKeys[$pi]].Description) -ForegroundColor DarkGray
                            }
                            $wAns = (Read-Host "  Select workload profile(s) by name/number (comma-separated, blank for core only)").Trim()
                            if (-not [string]::IsNullOrWhiteSpace($wAns)) {
                                $wList = [System.Collections.Generic.List[string]]::new()
                                foreach ($tok in ($wAns -split '[,;\s]+')) {
                                    $n = 0
                                    if ([int]::TryParse($tok.Trim(), [ref]$n) -and $n -ge 1 -and $n -le $pKeys.Count) { $wList.Add($pKeys[$n - 1]) }
                                    elseif (-not [string]::IsNullOrWhiteSpace($tok.Trim())) { $wList.Add($tok.Trim()) }
                                }
                                $chosenPreset = $wList -join ','
                            }
                        }

                        $bks = @(Get-ToolchainConfigBackups -ToolchainId $Toolchain.Id -Config $script:Cfg)
                        if ($bks.Count -gt 0 -and -not $script:DryRun) {
                            $latest = $bks[0]
                            $ansR = (Read-Host "  Saved config backup found ($($latest.Stamp), $($latest.FilesCount) file(s)) — restore & remap paths? [Y/n]").Trim()
                            $doRestore = ([string]::IsNullOrWhiteSpace($ansR) -or $ansR -imatch '^y')
                            if ($latest.PackagesCount -gt 0) {
                                $ansP = (Read-Host "  Captured package list found ($($latest.PackagesCount) package(s)) — cleanly reinstall after setup? [y/N]").Trim()
                                $doReinst = ($ansP -imatch '^y')
                            }
                        }
                        if ($Toolchain.ContainsKey('OptionalToolchains') -and $Toolchain.OptionalToolchains -and -not $script:DryRun) {
                            $optDesc = if ($Toolchain.ContainsKey('OptionalToolsDescription')) { $Toolchain.OptionalToolsDescription } else { ($Toolchain.OptionalToolchains -join ', ') }
                            $ansO = (Read-Host "  Install optional companion tools ($optDesc)? [y/N]").Trim()
                            $doOpt = ($ansO -imatch '^y')
                        }
                        $savedPgSecret = $null
                        $hadPgSecret   = $false
                        try {
                            if ($Toolchain.Id -eq 'postgresql' -and $chosenMode -eq 'standard' -and -not $script:DryRun -and [string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable('PTM_POSTGRES_SUPERUSER_PASSWORD', 'Process'))) {
                                $sec = Read-Host "  Enter superuser password for PostgreSQL unattended setup" -AsSecureString
                                $ptr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
                                try {
                                    $plain = [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)
                                } finally {
                                    [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)
                                }
                                $savedPgSecret = [Environment]::GetEnvironmentVariable('PTM_POSTGRES_SUPERUSER_PASSWORD', 'Process')
                                $hadPgSecret   = $true
                                [Environment]::SetEnvironmentVariable('PTM_POSTGRES_SUPERUSER_PASSWORD', $plain, 'Process')
                                $plain = $null
                            }
                            $null = Install-PortableToolchain -Toolchain $Toolchain -Config $script:Cfg -TargetDir $chosenDir -Preset $chosenPreset -InstallMode $chosenMode -RestoreConfig:$doRestore -ReinstallPackages:$doReinst -WithOptionalTools:$doOpt -DryRun:$script:DryRun
                        } finally {
                            if ($hadPgSecret) {
                                [Environment]::SetEnvironmentVariable('PTM_POSTGRES_SUPERUSER_PASSWORD', $savedPgSecret, 'Process')
                            }
                        }
                        Set-UiStatus -Message "Installed $($Toolchain.Name) [$chosenMode]" -Kind 'ok'
                    }
                    'update' {
                        $null = Install-PortableToolchain -Toolchain $Toolchain -Config $script:Cfg -InstallMode $effMode -IsUpdate -DryRun:$script:DryRun
                        Set-UiStatus -Message "Updated $($Toolchain.Name) [$effMode]" -Kind 'ok'
                    }
                    'configure' {
                        $null = Configure-PortableToolchain -Toolchain $Toolchain -Config $script:Cfg -InstallMode $effMode -DryRun:$script:DryRun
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
                        $null = Configure-PortableToolchain -Toolchain $Toolchain -Config $script:Cfg -InstallMode $effMode -AddContextMenu -DryRun:$script:DryRun
                        Set-UiStatus -Message "Registered Explorer context menu for $($Toolchain.Name)" -Kind 'ok'
                    }
                    'verify-pkg' {
                        $useArch = if ($script:Cfg.DefaultArch) { $script:Cfg.DefaultArch } else { Get-DetectedSystemArch }
                        $rel = Resolve-ToolchainPackage -Toolchain $Toolchain -Arch $useArch -InstallMode $effMode
                        Write-Host "  [VERIFIED $($rel.InstallMode.ToUpperInvariant())] $($Toolchain.Name) v$($rel.Version) ($($rel.Arch))" -ForegroundColor Green
                        Write-Host "    Type     : $($rel.ArchiveType)"
                        Write-Host "    Asset    : $($rel.AssetName)"
                        Write-Host "    URL      : $($rel.DownloadUrl)"
                        $chkAlg = if ($rel.ContainsKey('ExpectedHashAlgorithm') -and $rel.ExpectedHashAlgorithm) { " ($($rel.ExpectedHashAlgorithm))" } else { "" }
                        Write-Host "    Checksum : $(if ($rel.ExpectedHash) { "$($rel.ExpectedHash)$chkAlg" } else { '<not published — requires --skip-verify>' })"
                        Set-UiStatus -Message "Verified $($rel.InstallMode): $($rel.AssetName)" -Kind 'ok'
                    }
                    'uninstall-reg' {
                        if ($script:DryRun -or (Confirm-PtmAction -Prompt "Remove official HKCU Registry, User PATH & Env vars for portable $($Toolchain.Name)?")) {
                            $null = Uninstall-PortableToolchain -Toolchain $Toolchain -Config $script:Cfg -RegistryOnly -DryRun:$script:DryRun
                            Set-UiStatus -Message "Cleaned portable Registry/PATH/Env for $($Toolchain.Name)" -Kind 'ok'
                        }
                    }
                    'uninstall-any' {
                        Show-UniversalUninstallPicker -Toolchain $Toolchain
                    }
                    'migrate' {
                        $chosenDir  = ''
                        $tcResolved = Resolve-ToolchainConfiguration -ToolchainId $Toolchain.Id -ScriptRoot $script:Cfg.ScriptRoot
                        $hasDirCfg  = (-not [string]::IsNullOrWhiteSpace($tcResolved.Overrides.InstallDir)) -or (-not [string]::IsNullOrWhiteSpace($script:Cfg.BaseInstallDir))
                        if (-not $hasDirCfg) {
                            $dirInput = (Read-Host "  Target migration directory [$($info.InstallDir)] (Enter to accept or type custom path)").Trim().Trim('"')
                            if (-not [string]::IsNullOrWhiteSpace($dirInput)) { $chosenDir = $dirInput }
                        }
                        if ($script:DryRun -or (Confirm-PtmAction -Prompt "Migrate $($Toolchain.Name) configs/packages -> Portable/target and remove duplicate installations?")) {
                            $null = Invoke-ToolchainMigration -Toolchain $Toolchain -Config $script:Cfg -TargetDir $chosenDir -InstallMode $script:ActiveMode -DryRun:$script:DryRun
                            Set-UiStatus -Message "Migrated & deduplicated $($Toolchain.Name)" -Kind 'ok'
                        }
                    }
                }
            } catch {
                Write-ExceptionLog -ErrorRecord $_ -Context "Action failed"
                Set-UiStatus -Message "Failed: $($_.Exception.Message)" -Kind 'err'
            }
            Wait-PtmFinish -NoPause:$noPause
            if ($script:CanReadKey) { try { [Console]::CursorVisible = $false } catch {} }
            $needsRefresh   = $true
            $needsFullClear = $true
        }
    }
}

function Show-CategoryMenu {
    param([hashtable]$Category)

    $idx            = 0
    $needsFullClear = $true
    $needsRefresh   = $true
    $statusMap      = @{}

    while ($true) {
        $c    = $script:C
        $w    = Get-UiWidth
        $sb   = [System.Text.StringBuilder]::new(2048)
        $ptr  = [char]0x25B8
        $list = $Category.Toolchains

        if ($needsRefresh) {
            $arp = Get-WindowsUninstallEntries
            $statusMap = @{}
            foreach ($tc in $list) {
                $found = @(Find-AllToolchainInstallations -Toolchain $tc -Config $script:Cfg -PreloadedUninstallEntries $arp)
                if (@($found | Where-Object { $_.Type -eq 'Portable' }).Count -gt 0) {
                    $statusMap[$tc.Id] = 'portable'
                } elseif ($found.Count -gt 0) {
                    $statusMap[$tc.Id] = 'system'
                } else {
                    $statusMap[$tc.Id] = 'none'
                }
            }
            $needsRefresh = $false
        }

        Build-HeaderBlock -Sb $sb -Subtitle "$($Category.Name) ($($list.Count))" -Width $w

        $idWidth   = 16
        $lblWidth  = [Math]::Max(20, $w - 19 - $idWidth)

        $hotkeyPool = @('1','2','3','4','5','6','7','8','9','0','A','C','E','F','G','H','I','J','K','N','O','P','R','S','T','U','V','W','X','Y','Z')
        $keyMap     = @{}

        for ($i = 0; $i -lt $list.Count; $i++) {
            $tc     = $list[$i]
            $stKind = $statusMap[$tc.Id]
            $tModes = Get-ToolchainSupportedModes -Toolchain $tc
            $isSel  = ($i -eq $idx)
            $keyStr = if ($i -lt $hotkeyPool.Count) { $hotkeyPool[$i] } else { '-' }
            if ($keyStr -ne '-') { $keyMap[$keyStr] = $i }
            $lblPad = (Format-Truncate -Text $tc.Name -MaxLen $lblWidth).PadRight($lblWidth)
            $idPad  = (Format-Truncate -Text $tc.Id -MaxLen $idWidth).PadLeft($idWidth)

            if ($isSel) {
                $stBadge = switch ($stKind) {
                    'portable' { "$($c.GreenB)INSTALLED $($c.Norm)" }
                    'system'   { "$($c.AmberB)SYSTEM    $($c.Norm)" }
                    default    {
                        switch ($tModes.Label) {
                            'STD+PORT' { "$($c.AccentB)STD+PORT  $($c.Norm)" }
                            'STD-ONLY' { "$($c.AmberB)STD-ONLY  $($c.Norm)" }
                            default    { "$($c.Dim)PORTABLE  $($c.Norm)" }
                        }
                    }
                }
                $line = " {0}{1}{2} [{3}] {4}{5} {6} {7}{8}{9} {10}{11}" -f `
                    $c.SelBg, $c.AccentB, $ptr, $keyStr, $c.Bright, $lblPad, `
                    $stBadge, $c.Norm, $c.Muted, $idPad, $c.Reset, $c.ClearLn
            } else {
                $stBadge = switch ($stKind) {
                    'portable' { "$($c.Green)INSTALLED $($c.Reset)" }
                    'system'   { "$($c.Amber)SYSTEM    $($c.Reset)" }
                    default    {
                        switch ($tModes.Label) {
                            'STD+PORT' { "$($c.Accent)STD+PORT  $($c.Reset)" }
                            'STD-ONLY' { "$($c.Amber)STD-ONLY  $($c.Reset)" }
                            default    { "$($c.Dim)PORTABLE  $($c.Reset)" }
                        }
                    }
                }
                $line = "   {0}[{1}]{2} {3}{4}{2} {5} {6}{7}{2} {8}" -f `
                    $c.Accent, $keyStr, $c.Reset, $c.Text, $lblPad, `
                    $stBadge, $c.Dim, $idPad, $c.ClearLn
            }
            [void]$sb.AppendLine($line)
        }

        $dot  = [char]0x00B7
        $jumpLabel = if ($list.Count -le 9) { "1-$($list.Count)" } elseif ($list.Count -eq 10) { '1-9/0' } else { '1-9/0/A+' }
        $hint = "$([char]0x2191)/$([char]0x2193) Move $dot Enter Manage $dot $jumpLabel Jump $dot / Search $dot M Mode $dot B/Esc Back $dot D Dry-Run $dot Q Quit"
        Build-FooterBlock -Sb $sb -HintPlain $hint -Width $w
        Write-Frame -Sb $sb -FullClear:$needsFullClear
        $needsFullClear = $false

        $keyInfo = [Console]::ReadKey($true)
        switch ($keyInfo.Key) {
            'Escape'    { return 'back' }
            'UpArrow'   { $idx = ($idx - 1 + $list.Count) % $list.Count; continue }
            'DownArrow' { $idx = ($idx + 1) % $list.Count; continue }
            'Enter'     { Show-ToolchainActionMenu -Toolchain $list[$idx]; $needsRefresh = $true; $needsFullClear = $true; continue }
            default {
                $ch = [char]::ToUpperInvariant($keyInfo.KeyChar)
                if ($ch -eq 'B') { return 'back' }
                if ($ch -eq 'Q') { return 'quit' }
                if ($ch -eq 'M') { Toggle-LiveInstallMode; continue }
                if ($ch -eq 'D') { Toggle-LiveDryRun; continue }
                if ($ch -eq 'L') { Toggle-LiveLog; continue }
                if ($ch -eq '/') { Show-SearchOverlay; $needsRefresh = $true; $needsFullClear = $true; continue }
                $chStr = [string]$ch
                if ($keyMap.ContainsKey($chStr)) {
                    $idx = $keyMap[$chStr]
                    Show-ToolchainActionMenu -Toolchain $list[$idx]
                    $needsRefresh   = $true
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
                if ($ch -eq 'M') { Toggle-LiveInstallMode; continue }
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
