# ==============================================================================
# Unified Toolchain Lifecycle Engine (Standard Silent Installer + Optional Portable)
# ==============================================================================

$SrcRoot = Split-Path -Path $PSScriptRoot -Parent
if (-not (Get-Command -Name Write-Log -ErrorAction SilentlyContinue))         { . "$SrcRoot\event\logger.ps1" }
if (-not (Get-Command -Name Expand-ZipWithProgress -ErrorAction SilentlyContinue)) { . "$SrcRoot\utility\filesystem.ps1" }
if (-not (Get-Command -Name Add-UserPathDirectory -ErrorAction SilentlyContinue))  { . "$SrcRoot\utility\path.ps1" }
if (-not (Get-Command -Name Add-OfficialToolchainRegistry -ErrorAction SilentlyContinue)) { . "$SrcRoot\utility\registry.ps1" }
if (-not (Get-Command -Name Get-ManagerConfig -ErrorAction SilentlyContinue))      { . "$PSScriptRoot\config.ps1" }
if (-not (Get-Command -Name Invoke-ApplyToolchainConfiguration -ErrorAction SilentlyContinue)) { . "$PSScriptRoot\config-apply.ps1" }
if (-not (Get-Command -Name Find-AllToolchainInstallations -ErrorAction SilentlyContinue))     { . "$PSScriptRoot\discovery.ps1" }
if (-not (Get-Command -Name Backup-ToolchainConfiguration -ErrorAction SilentlyContinue))      { . "$PSScriptRoot\migration.ps1" }
if (-not (Get-Command -Name Get-PtmCatalog -ErrorAction SilentlyContinue))         { . "$PSScriptRoot\catalog.ps1" }

function Assert-ManagedToolchainDestructiveTarget {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [Parameter(Mandatory = $true)][string]$InstallDir,
        [hashtable]$Config = $null
    )

    $Full = Resolve-PtmSafeDirectoryPath -Directory $InstallDir -AllowProgramFilesChildren
    $IsManaged = $false

    # A valid metadata marker identifies an install recorded by Toolchain Manager.
    $MetaPath = Join-Path $Full 'toolchain-portable.json'
    if (Test-Path -LiteralPath $MetaPath -PathType Leaf) {
        try {
            $Meta = Get-Content -LiteralPath $MetaPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($Meta.id -and ([string]$Meta.id) -ieq [string]$Toolchain.Id) {
                $IsManaged = $true
            }
        } catch {
            Write-Log "Ignoring invalid managed-install metadata at '$MetaPath'." "WARN"
        }
    }

    # Refuse if immediate child folders hold other managed toolchains (parent container guard)
    foreach ($ChildDir in @(Get-ChildItem -LiteralPath $Full -Directory -ErrorAction SilentlyContinue)) {
        $ChildMetaPath = Join-Path $ChildDir.FullName 'toolchain-portable.json'
        if (Test-Path -LiteralPath $ChildMetaPath -PathType Leaf) {
            try {
                $ChildMeta = Get-Content -LiteralPath $ChildMetaPath -Raw -Encoding UTF8 | ConvertFrom-Json
                if ($ChildMeta.id -and ([string]$ChildMeta.id) -ine [string]$Toolchain.Id) {
                    throw "Refusing to delete or clear '$Full': it is a parent container holding sibling managed toolchain '$($ChildMeta.id)' at '$($ChildDir.FullName)'."
                }
            } catch {
                if ($_.Exception.Message -like 'Refusing to delete or clear*') { throw }
            }
        }
    }

    # Legacy installs without metadata are allowed only at the canonical configured
    # toolchain path, never at an arbitrary user-supplied directory.
    if (-not $IsManaged) {
        if (-not $Config) { $Config = Get-ManagerConfig }
        $Base = if (-not [string]::IsNullOrWhiteSpace([string]$Config.BaseInstallDir)) { [string]$Config.BaseInstallDir } else { Get-FallbackBaseInstallDir }
        try {
            $Canonical = Resolve-PtmSafeDirectoryPath -Directory (Join-Path $Base $Toolchain.FolderName) -AllowProgramFilesChildren
            if ($Full.Equals($Canonical, [System.StringComparison]::OrdinalIgnoreCase)) {
                $IsManaged = $true
            }
        } catch {}
    }

    if (-not $IsManaged) {
        throw "Refusing to delete or clear '$Full': it is not a recorded managed install for '$($Toolchain.Id)' and is not the canonical <BaseInstallDir>\\<$($Toolchain.FolderName)> path."
    }

    return $Full
}

function Get-ToolchainInstallDir {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Toolchain,

        [hashtable]$Config = $null,

        [string]$OverrideDir = ""
    )

    if (-not [string]::IsNullOrWhiteSpace($OverrideDir)) {
        return (Resolve-PtmSafeDirectoryPath -Directory $OverrideDir -AllowProgramFilesChildren)
    }

    # Check per-toolchain config\toolchains\<id>.ini InstallDir override first
    $ScriptRoot = if ($Config -and $Config.ContainsKey('ScriptRoot')) { $Config.ScriptRoot } else { "" }
    $TcCfgPath  = Get-ToolchainConfigPath -ToolchainId $Toolchain.Id -ScriptRoot $ScriptRoot
    if (Test-Path -LiteralPath $TcCfgPath -PathType Leaf) {
        $Parsed = Import-StructuredIniFile -Path $TcCfgPath
        if (-not [string]::IsNullOrWhiteSpace($Parsed.Toolchain.InstallDir)) {
            return (Resolve-PtmSafeDirectoryPath -Directory $Parsed.Toolchain.InstallDir -AllowProgramFilesChildren)
        }
    }

    # Check official Windows App Paths for the primary executable first
    if ($Toolchain.CheckExe) {
        $ExeName = [System.IO.Path]::GetFileName($Toolchain.CheckExe)
        $RegExe  = Find-ExeInOfficialAppPaths -ExeName $ExeName
        if ($RegExe -and (Test-Path -LiteralPath $RegExe -PathType Leaf)) {
            $RelCands = [System.Collections.Generic.List[string]]::new()
            $RelCands.Add($Toolchain.CheckExe)
            if ($Toolchain.ContainsKey('StandardCheckExe') -and -not [string]::IsNullOrWhiteSpace($Toolchain.StandardCheckExe) -and -not $RelCands.Contains($Toolchain.StandardCheckExe)) {
                $RelCands.Add($Toolchain.StandardCheckExe)
            }
            foreach ($RelExe in $RelCands) {
                $RelDir    = Split-Path -Path $RelExe -Parent
                $Candidate = Split-Path -Path $RegExe -Parent
                if (-not [string]::IsNullOrWhiteSpace($RelDir)) {
                    $Depth = ($RelDir -split '[\\/]').Count
                    for ($d = 0; $d -lt $Depth; $d++) { $Candidate = Split-Path -Path $Candidate -Parent }
                }
                $IsSystemDir = Test-IsSystemProtectedDirectory -Directory $Candidate -AllowProgramFilesChildren
                if ($Candidate -and -not $IsSystemDir -and (Test-Path -LiteralPath (Join-Path $Candidate $RelExe) -PathType Leaf) -and (
                    (Test-Path -LiteralPath (Join-Path $Candidate "toolchain-portable.json") -PathType Leaf) -or
                    (Test-Path -LiteralPath (Join-Path $Candidate "data") -PathType Container)
                )) {
                    return (Resolve-PtmSafeDirectoryPath -Directory $Candidate -AllowProgramFilesChildren)
                }
            }
        }
    }

    $Base = if ($Config -and -not [string]::IsNullOrWhiteSpace($Config.BaseInstallDir)) { $Config.BaseInstallDir } else { Get-FallbackBaseInstallDir }
    return (Resolve-PtmSafeDirectoryPath -Directory (Join-Path $Base.TrimEnd('\') $Toolchain.FolderName) -AllowProgramFilesChildren)
}

function Get-ToolchainSupportedModes {
    param([Parameter(Mandatory = $true)][hashtable]$Toolchain)

    $HasInstaller = ($Toolchain.ContainsKey('ResolveInstaller') -and $Toolchain.ResolveInstaller -is [scriptblock])
    $HasPortable  = ($Toolchain.ContainsKey('Resolve') -and $Toolchain.Resolve -is [scriptblock])
    return @{
        HasOfficialInstaller = $HasInstaller
        HasPortablePackage   = $HasPortable
        Label                = if ($HasInstaller -and $HasPortable) {
            "STD+PORT"
        } elseif ($HasInstaller) {
            "STD-ONLY"
        } else {
            "PORTABLE"
        }
    }
}

function Resolve-EffectiveInstallMode {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [string]$RequestedMode = "",
        [hashtable]$TcConfig = $null,
        [hashtable]$Config = $null,
        [switch]$StrictRequested
    )

    if (-not $Config) { $Config = Get-ManagerConfig }
    $RawMode = if (-not [string]::IsNullOrWhiteSpace($RequestedMode)) {
        $RequestedMode
    } elseif ($TcConfig -and $TcConfig.Overrides -and -not [string]::IsNullOrWhiteSpace($TcConfig.Overrides.InstallMode)) {
        $TcConfig.Overrides.InstallMode
    } elseif (-not [string]::IsNullOrWhiteSpace($Config.DefaultInstallMode)) {
        $Config.DefaultInstallMode
    } else {
        "standard"
    }

    $Desired = switch ($RawMode.Trim().ToLowerInvariant()) {
        "portable" { "portable" }
        "zip"      { "portable" }
        default    { "standard" }
    }

    $Modes = Get-ToolchainSupportedModes -Toolchain $Toolchain
    if ($Desired -eq "standard") {
        if ($Modes.HasOfficialInstaller) {
            return @{ DesiredMode = "standard"; EffectiveMode = "standard"; FallbackReason = "" }
        }
        return @{
            DesiredMode    = "standard"
            EffectiveMode  = "portable"
            FallbackReason = "Upstream does not ship a native Windows installer; using Portable mode (.zip)"
        }
    }

    # Portable mode requested
    if ($Modes.HasPortablePackage) {
        return @{ DesiredMode = "portable"; EffectiveMode = "portable"; FallbackReason = "" }
    }
    if ($StrictRequested -and -not [string]::IsNullOrWhiteSpace($RequestedMode)) {
        throw "'$($Toolchain.Name)' does not support Portable mode. Use Standard mode ('--mode standard') for silent custom-directory installation."
    }
    return @{
        DesiredMode    = "portable"
        EffectiveMode  = "standard"
        FallbackReason = "Toolchain does not have a portable distribution; using Standard mode (official silent installer to custom directory)"
    }
}

function Get-ToolchainCheckExeCandidates {
    param([Parameter(Mandatory = $true)][hashtable]$Toolchain)

    $List = [System.Collections.Generic.List[string]]::new()
    if (-not [string]::IsNullOrWhiteSpace($Toolchain.CheckExe)) { $List.Add($Toolchain.CheckExe) }
    if ($Toolchain.ContainsKey('StandardCheckExe') -and -not [string]::IsNullOrWhiteSpace($Toolchain.StandardCheckExe) -and -not $List.Contains($Toolchain.StandardCheckExe)) {
        $List.Add($Toolchain.StandardCheckExe)
    }
    return $List.ToArray()
}

function Test-ToolchainInstalled {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Toolchain,

        [Parameter(Mandatory = $true)]
        [string]$InstallDir
    )

    if ([string]::IsNullOrWhiteSpace($InstallDir) -or -not (Test-Path -LiteralPath $InstallDir -PathType Container)) {
        return $false
    }
    foreach ($RelExe in (Get-ToolchainCheckExeCandidates -Toolchain $Toolchain)) {
        $ExePath = Join-Path $InstallDir $RelExe
        if (Test-Path -LiteralPath $ExePath -PathType Leaf) { return $true }
    }
    return $false
}

function Get-InstalledToolchainInfo {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Toolchain,

        [hashtable]$Config = $null,

        [string]$OverrideDir = ""
    )

    $InstallDir = Get-ToolchainInstallDir -Toolchain $Toolchain -Config $Config -OverrideDir $OverrideDir
    $Installed  = Test-ToolchainInstalled -Toolchain $Toolchain -InstallDir $InstallDir
    $MetaPath   = Join-Path $InstallDir "toolchain-portable.json"

    $Version     = ""
    $Arch        = ""
    $Asset       = ""
    $InstallMode = ""
    $ArchiveType = ""
    if ($Installed -and (Test-Path -LiteralPath $MetaPath -PathType Leaf)) {
        try {
            $Meta = Get-Content -LiteralPath $MetaPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($Meta.version)     { $Version     = [string]$Meta.version }
            if ($Meta.arch)        { $Arch        = [string]$Meta.arch }
            if ($Meta.assetName)   { $Asset       = [string]$Meta.assetName }
            if ($Meta.installMode) { $InstallMode = [string]$Meta.installMode }
            if ($Meta.archiveType) { $ArchiveType = [string]$Meta.archiveType }
        } catch {}
    }
    if ($Installed -and [string]::IsNullOrWhiteSpace($Version)) { $Version = "detected" }
    if ($Installed -and [string]::IsNullOrWhiteSpace($InstallMode)) {
        $InstallMode = if ($ArchiveType -eq "standard-installer") { "standard" } else { "portable" }
    }

    $SubDirs = [System.Collections.Generic.List[string]]::new()
    foreach ($S in @($Toolchain.BinSubDirs)) { if (-not $SubDirs.Contains($S)) { $SubDirs.Add($S) } }
    if ($Toolchain.ContainsKey('StandardBinSubDirs') -and $Toolchain.StandardBinSubDirs) {
        foreach ($S in @($Toolchain.StandardBinSubDirs)) { if (-not $SubDirs.Contains($S)) { $SubDirs.Add($S) } }
    }
    $BinDirs  = @($SubDirs | ForEach-Object { if ([string]::IsNullOrWhiteSpace($_) -or $_ -eq '.') { $InstallDir } else { Join-Path $InstallDir $_ } })
    $PathHits = @($BinDirs | Where-Object { Test-UserPathDirectory -Directory $_ })
    $HasReg   = Test-OfficialToolchainRegistry -Toolchain $Toolchain -InstallDir $InstallDir

    return @{
        Id          = $Toolchain.Id
        Name        = $Toolchain.Name
        InstallDir  = $InstallDir
        Installed   = $Installed
        Version     = $Version
        Arch        = $Arch
        AssetName   = $Asset
        InstallMode = $InstallMode
        ArchiveType = $ArchiveType
        HasDataDir  = (Test-Path -LiteralPath (Join-Path $InstallDir "data") -PathType Container)
        InUserPath  = ($PathHits.Count -gt 0)
        HasReg      = $HasReg
    }
}

function Write-ToolchainMetadata {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [Parameter(Mandatory = $true)][string]$InstallDir,
        [Parameter(Mandatory = $true)][hashtable]$Release,
        [string]$InstallMode = "portable"
    )

    $MetaPath    = Join-Path $InstallDir "toolchain-portable.json"
    $ArchiveType = if ($Release.ContainsKey('ArchiveType') -and $Release.ArchiveType) { [string]$Release.ArchiveType } else { "zip" }
    $Obj = [ordered]@{
        id          = $Toolchain.Id
        name        = $Toolchain.Name
        version     = $Release.Version
        arch        = $Release.Arch
        assetName   = $Release.AssetName
        downloadUrl = $Release.DownloadUrl
        installMode = $InstallMode
        archiveType = $ArchiveType
        updatedAt   = (Get-Date).ToString("o")
    }
    $Utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    [System.IO.File]::WriteAllText($MetaPath, ($Obj | ConvertTo-Json -Depth 5) + [Environment]::NewLine, $Utf8NoBom)
}

function Ensure-ToolchainDataLayout {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [Parameter(Mandatory = $true)][string]$InstallDir
    )

    $DataDir = Join-Path $InstallDir "data"
    if (-not (Test-Path -LiteralPath $DataDir -PathType Container)) {
        New-Item -ItemType Directory -Path $DataDir -Force | Out-Null
    }

    if ($Toolchain.ContainsKey('DataSubDirs') -and $Toolchain.DataSubDirs) {
        foreach ($Sub in $Toolchain.DataSubDirs) {
            $Full = Join-Path $DataDir $Sub
            if (-not (Test-Path -LiteralPath $Full -PathType Container)) {
                New-Item -ItemType Directory -Path $Full -Force | Out-Null
            }
        }
    }

    return $DataDir
}

function Resolve-ToolchainEnvMap {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [Parameter(Mandatory = $true)][string]$InstallDir,
        [string]$InstallMode = "portable"
    )

    $Map = [ordered]@{}
    if ($InstallMode -ieq "standard") {
        if ($Toolchain.ContainsKey('StandardEnv') -and $Toolchain.StandardEnv) {
            foreach ($K in $Toolchain.StandardEnv.Keys) {
                $Map[$K] = Expand-PtmTokens -Value ([string]$Toolchain.StandardEnv[$K]) -InstallDir $InstallDir
            }
        }
        return $Map
    }

    if ($Toolchain.ContainsKey('PortableEnv') -and $Toolchain.PortableEnv) {
        foreach ($K in $Toolchain.PortableEnv.Keys) {
            $Map[$K] = Expand-PtmTokens -Value ([string]$Toolchain.PortableEnv[$K]) -InstallDir $InstallDir
        }
    }
    return $Map
}

function Build-VisualStudioWorkloadArgs {
    param(
        [Parameter(Mandatory = $true)][string]$BaseSilentArgs,
        [hashtable]$ResolvedConfig = $null
    )

    $Workloads = [System.Collections.Generic.List[string]]::new()
    if ($ResolvedConfig -and $ResolvedConfig.Lists -and $ResolvedConfig.Lists.Contains('Workloads')) {
        foreach ($W in $ResolvedConfig.Lists['Workloads']) {
            $Clean = ([string]$W).Trim()
            if (-not [string]::IsNullOrWhiteSpace($Clean) -and -not $Workloads.Contains($Clean)) {
                $Workloads.Add($Clean)
            }
        }
    }

    if ($Workloads.Count -eq 0) {
        return @{ Args = $BaseSilentArgs; Workloads = @() }
    }

    $AddFlags = ($Workloads | ForEach-Object { "--add $_" }) -join ' '
    return @{
        Args      = "$BaseSilentArgs $AddFlags --includeRecommended"
        Workloads = $Workloads.ToArray()
    }
}

function Resolve-ToolchainPackage {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [string]$Version = "",
        [string]$Arch = "x64",
        [string]$InstallMode = "standard"
    )

    $WantStandard = ($InstallMode -ieq "standard")
    $HasInstaller = ($Toolchain.ContainsKey('ResolveInstaller') -and $Toolchain.ResolveInstaller -is [scriptblock])
    $HasPortable  = ($Toolchain.ContainsKey('Resolve') -and $Toolchain.Resolve -is [scriptblock])

    if ($WantStandard) {
        if ($HasInstaller) {
            $Rel = & $Toolchain.ResolveInstaller -Version $Version -Arch $Arch
            Assert-SilentInstallerAsset -AssetName $Rel.AssetName -SilentArgs ([string]$Rel.SilentArgs) -DownloadUrl $Rel.DownloadUrl
            $Rel.InstallMode = "standard"
            return $Rel
        }
        if (-not $HasPortable) {
            throw "Toolchain '$($Toolchain.Id)' defines neither ResolveInstaller nor Resolve."
        }
    }

    if (-not $HasPortable) {
        throw "'$($Toolchain.Name)' does not support Portable mode. Use Standard mode ('--mode standard') for official silent installation to your chosen directory."
    }

    $Rel = & $Toolchain.Resolve -Version $Version -Arch $Arch
    $ArchiveType = if ($Rel.ContainsKey('ArchiveType') -and $Rel.ArchiveType) { [string]$Rel.ArchiveType } else { "zip" }
    if ($ArchiveType -eq "portable-installer") {
        Assert-SilentPortableInstallerAsset -AssetName $Rel.AssetName -SilentPortableArgs ([string]$Rel.SilentPortableArgs) -DownloadUrl $Rel.DownloadUrl
    } else {
        Assert-PortableZipAsset -AssetName $Rel.AssetName -DownloadUrl $Rel.DownloadUrl
    }
    $Rel.InstallMode = "portable"
    return $Rel
}

function Resolve-ToolchainZip {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [string]$Version = "",
        [string]$Arch = "x64"
    )

    return (Resolve-ToolchainPackage -Toolchain $Toolchain -Version $Version -Arch $Arch -InstallMode "portable")
}

function Install-ToolchainOptionalTools {
    <#
    .SYNOPSIS
        Installs optional companion toolchains (e.g. Node.js native addon
        build tools: Python, CMake, Ninja, MinGW-w64) and wires native config links.
    #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [Parameter(Mandatory = $true)][string]$InstallDir,
        [hashtable]$Config = $null,
        [string]$Arch = "",
        [string]$InstallMode = "",
        [switch]$DryRun
    )

    if (-not $Config) { $Config = Get-ManagerConfig }
    $OptIds = @(if ($Toolchain.ContainsKey('OptionalToolchains') -and $Toolchain.OptionalToolchains) { $Toolchain.OptionalToolchains })
    if ($OptIds.Count -eq 0) { return @() }

    $Processed = [System.Collections.Generic.List[string]]::new()
    Write-Log "Processing optional companion toolchains for $($Toolchain.Name): $($OptIds -join ', ')..." "INFO"

    foreach ($OptId in $OptIds) {
        $OptTc = Find-PtmToolchain -Id $OptId
        if (-not $OptTc) {
            Write-Log "Optional toolchain '$OptId' not found in catalog (skipping)." "WARN"
            continue
        }
        $OptInfo = Get-InstalledToolchainInfo -Toolchain $OptTc -Config $Config
        if ($OptInfo.Installed) {
            Write-Log "Optional toolchain '$($OptTc.Name)' already installed at '$($OptInfo.InstallDir)'." "INFO"
            $Processed.Add("$OptId (existing)")
        } else {
            $null = Install-PortableToolchain -Toolchain $OptTc -Config $Config -Arch $Arch -InstallMode $InstallMode -DryRun:$DryRun
            $Processed.Add($OptId)
        }
    }

    # For Node.js, wire Python directly into npmrc for node-gyp
    if ($Toolchain.Id -ieq 'nodejs') {
        $PyTc = Find-PtmToolchain -Id 'python'
        if ($PyTc) {
            $PyDir = Get-ToolchainInstallDir -Toolchain $PyTc -Config $Config
            $PyExe = Join-Path $PyDir 'python.exe'
            $NpmRc = if ($InstallMode -ieq 'standard') { Join-Path $env:USERPROFILE '.npmrc' } else { Join-Path $InstallDir 'data\npmrc' }
            if ($DryRun) {
                Write-Host "    [DRY-RUN] Wire node-gyp python=$PyExe into '$NpmRc'" -ForegroundColor DarkGray
            } elseif (Test-Path -LiteralPath $PyExe -PathType Leaf) {
                $null = Merge-KeyValueFile -Path $NpmRc -Values ([ordered]@{ python = $PyExe }) -InstallDir $InstallDir -Delimiter "="
                Write-Log "Configured node-gyp python='$PyExe' in '$NpmRc'." "SUCCESS"
            }
        }
    }

    return $Processed.ToArray()
}

$script:PtmPostgresSecretEnvVar = 'PTM_POSTGRES_SUPERUSER_PASSWORD'

function ConvertTo-PtmRedactedSilentArgs {
    param([string]$SilentArgs = "")

    if ([string]::IsNullOrWhiteSpace($SilentArgs)) { return "" }
    $Redacted = $SilentArgs -replace '\{pg_super_password\}', "<REDACTED:$($script:PtmPostgresSecretEnvVar)>"
    $Redacted = $Redacted -replace '(--superpassword\s+)(?:"[^"]*"|\S+)', "`$1<REDACTED:$($script:PtmPostgresSecretEnvVar)>"
    return $Redacted
}

function Expand-PtmInstallSecretArgs {
    param([string]$SilentArgs = "")

    if ([string]::IsNullOrWhiteSpace($SilentArgs) -or $SilentArgs -notmatch '\{pg_super_password\}') {
        return $SilentArgs
    }

    $SecretVal = [Environment]::GetEnvironmentVariable($script:PtmPostgresSecretEnvVar, 'Process')
    if ([string]::IsNullOrWhiteSpace($SecretVal)) {
        throw "PostgreSQL unattended Standard installation requires process environment variable '$($script:PtmPostgresSecretEnvVar)' to be set to a non-empty superuser password before launching."
    }
    if ($SecretVal -match '[\r\n"]') {
        throw "Environment variable '$($script:PtmPostgresSecretEnvVar)' cannot contain CR, LF, or double-quote characters."
    }

    return ($SilentArgs.Replace('{pg_super_password}', $SecretVal))
}

function Install-PortableToolchain {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [hashtable]$Config = $null,
        [string]$TargetDir = "",
        [string]$Version = "",
        [string]$Arch = "",
        [string]$Preset = "",
        [string]$InstallMode = "",
        [switch]$IsUpdate,
        [switch]$SkipVerify,
        [switch]$AddContextMenu,
        [switch]$RestoreConfig,
        [switch]$ReinstallPackages,
        [switch]$WithOptionalTools,
        [switch]$Deduplicate,
        [switch]$DryRun
    )

    if (-not $Config) { $Config = Get-ManagerConfig }
    $TcConfig   = Resolve-ToolchainConfiguration -ToolchainId $Toolchain.Id -Preset $Preset -ScriptRoot $Config.ScriptRoot
    $UseArch    = if (-not [string]::IsNullOrWhiteSpace($Arch)) { $Arch } elseif (-not [string]::IsNullOrWhiteSpace($TcConfig.Overrides.Arch)) { $TcConfig.Overrides.Arch } elseif (-not [string]::IsNullOrWhiteSpace($Config.DefaultArch)) { $Config.DefaultArch } else { Get-DetectedSystemArch }
    $UseVersion = if (-not [string]::IsNullOrWhiteSpace($Version)) { $Version } elseif (-not [string]::IsNullOrWhiteSpace($TcConfig.Overrides.Version)) { $TcConfig.Overrides.Version } else { "" }
    $InstallDir = Get-ToolchainInstallDir -Toolchain $Toolchain -Config $Config -OverrideDir $TargetDir
    $Existing   = Test-ToolchainInstalled -Toolchain $Toolchain -InstallDir $InstallDir
    $DoOptTools = $WithOptionalTools -or ((Resolve-ConfigBool -Value ([string]$TcConfig.Overrides.InstallOptionalTools)) -eq $true)
    $ModeInfo   = Resolve-EffectiveInstallMode -Toolchain $Toolchain -RequestedMode $InstallMode -TcConfig $TcConfig -Config $Config -StrictRequested:(-not [string]::IsNullOrWhiteSpace($InstallMode))
    $EffMode    = $ModeInfo.EffectiveMode

    if (-not [string]::IsNullOrWhiteSpace($ModeInfo.FallbackReason)) {
        Write-Log "$($Toolchain.Name): $($ModeInfo.FallbackReason)." "INFO"
    }

    Write-Log "Resolving official $EffMode package for $($Toolchain.Name) ($UseArch)..." "INFO"
    $Release         = Resolve-ToolchainPackage -Toolchain $Toolchain -Version $UseVersion -Arch $UseArch -InstallMode $EffMode
    $ArchiveType     = if ($Release.ContainsKey('ArchiveType') -and $Release.ArchiveType) { [string]$Release.ArchiveType } else { "zip" }
    $IsStdInstaller  = ($ArchiveType -eq "standard-installer")
    $IsPortInstaller = ($ArchiveType -eq "portable-installer")
    $IsAnyInstaller  = ($IsStdInstaller -or $IsPortInstaller)
    $InstallerKind   = if ($Release.ContainsKey('InstallerKind') -and $Release.InstallerKind) { [string]$Release.InstallerKind } else { "EXE" }
    $RequiresAdmin   = if ($Release.ContainsKey('RequiresAdmin')) { [bool]$Release.RequiresAdmin } else { $false }

    $RawSilentArgs   = if ($IsStdInstaller) { [string]$Release.SilentArgs } elseif ($IsPortInstaller) { [string]$Release.SilentPortableArgs } else { "" }
    $VsWorkloadList  = @()
    if ($IsStdInstaller -and $Release.ContainsKey('SupportsWorkloads') -and $Release.SupportsWorkloads) {
        $WsRes          = Build-VisualStudioWorkloadArgs -BaseSilentArgs $RawSilentArgs -ResolvedConfig $TcConfig
        $RawSilentArgs  = $WsRes.Args
        $VsWorkloadList = $WsRes.Workloads
    }

    $ActionWord = if ($IsUpdate) { "Update" } else { "Install" }
    if ($DryRun) {
        $EnvMap      = Resolve-ToolchainEnvMap -Toolchain $Toolchain -InstallDir $InstallDir -InstallMode $EffMode
        $ActiveBins  = if ($EffMode -eq "standard" -and $Toolchain.ContainsKey('StandardBinSubDirs') -and $Toolchain.StandardBinSubDirs) { $Toolchain.StandardBinSubDirs } else { $Toolchain.BinSubDirs }
        Write-Host ""
        Write-Host "  [DRY-RUN] $ActionWord $($Toolchain.Name) v$($Release.Version) ($($Release.Arch))" -ForegroundColor Yellow
        if (-not [string]::IsNullOrWhiteSpace($ModeInfo.FallbackReason)) {
            Write-Host "    Note         : $($ModeInfo.FallbackReason)" -ForegroundColor DarkYellow
        }
        if ($IsStdInstaller) {
            $UacNote = if ($RequiresAdmin -and -not (Test-IsCurrentProcessElevated)) { " [requests UAC elevation]" } else { "" }
            Write-Host "    Mode         : Standard — Official Silent $InstallerKind Installer$UacNote" -ForegroundColor DarkGray
            Write-Host "    Installer    : $($Release.AssetName)" -ForegroundColor DarkGray
            $PreviewArgs = ConvertTo-PtmRedactedSilentArgs -SilentArgs ((Expand-PtmTokens -Value $RawSilentArgs -InstallDir $InstallDir) -replace '\{installer\}', $Release.AssetName)
            Write-Host "    Silent Args  : $PreviewArgs" -ForegroundColor DarkGray
            if ($Release.ContainsKey('SupportsWorkloads') -and $Release.SupportsWorkloads) {
                $WLabel = if ($VsWorkloadList.Count -gt 0) { $VsWorkloadList -join ', ' } else { '<core IDE/tools only — pass --preset or edit [Workloads] in config>' }
                Write-Host "    Workloads    : $WLabel" -ForegroundColor DarkGray
            }
        } elseif ($IsPortInstaller) {
            Write-Host "    Mode         : Portable — Official Silent Portable-Mode Installer" -ForegroundColor DarkGray
            Write-Host "    Installer    : $($Release.AssetName)" -ForegroundColor DarkGray
            Write-Host "    Silent Args  : $(ConvertTo-PtmRedactedSilentArgs -SilentArgs (Expand-PtmTokens -Value $RawSilentArgs -InstallDir $InstallDir))" -ForegroundColor DarkGray
        } else {
            Write-Host "    Mode         : Portable — Official .zip Archive" -ForegroundColor DarkGray
            Write-Host "    Portable ZIP : $($Release.AssetName)" -ForegroundColor DarkGray
        }
        Write-Host "    Download URL : $($Release.DownloadUrl)" -ForegroundColor DarkGray
        $AlgLabel = if ($Release.ContainsKey('ExpectedHashAlgorithm') -and $Release.ExpectedHashAlgorithm) { " ($($Release.ExpectedHashAlgorithm))" } else { "" }
        $HashDisplay = if ($Release.ExpectedHash) {
            "$($Release.ExpectedHash)$AlgLabel"
        } elseif ($SkipVerify -or ((Resolve-ConfigBool -Value $Config.VerifyChecksum) -eq $false)) {
            "<not published — skipped by explicit configuration>"
        } else {
            "<not published — will fail closed unless --skip-verify is passed>"
        }
        Write-Host "    Checksum     : $HashDisplay" -ForegroundColor DarkGray
        $DirNote = if ($EffMode -eq "portable") { "(self-contained; preserves data\ on update)" } else { "(custom user target directory)" }
        Write-Host "    Install Dir  : $InstallDir $DirNote" -ForegroundColor DarkGray
        Write-Host "    PATH Dirs    : $(($ActiveBins | ForEach-Object { if ($_ -eq '.') { $InstallDir } else { Join-Path $InstallDir $_ } }) -join '; ')" -ForegroundColor DarkGray
        if ($EnvMap.Count -gt 0) {
            Write-Host "    Env Vars     : $(($EnvMap.Keys | ForEach-Object { "$_=$($EnvMap[$_])" }) -join ', ')" -ForegroundColor DarkGray
        }
        $null = Invoke-ApplyToolchainConfiguration -Toolchain $Toolchain -InstallDir $InstallDir -ResolvedConfig $TcConfig -InstallMode $EffMode -DryRun
        if ($RestoreConfig) {
            $null = Restore-ToolchainConfigurationBackup -Toolchain $Toolchain -InstallDir $InstallDir -Config $Config -InstallMode $EffMode -DryRun
        }
        if ($ReinstallPackages) {
            $bks = @(Get-ToolchainConfigBackups -ToolchainId $Toolchain.Id -Config $Config)
            if ($bks.Count -gt 0) {
                $null = Invoke-ReinstallBackedUpPackages -Toolchain $Toolchain -InstallDir $InstallDir -BackupDir $bks[0].BackupDir -DryRun
            }
        }
        if ($DoOptTools -and $Toolchain.ContainsKey('OptionalToolchains') -and $Toolchain.OptionalToolchains) {
            $null = Install-ToolchainOptionalTools -Toolchain $Toolchain -InstallDir $InstallDir -Config $Config -Arch $UseArch -InstallMode $EffMode -DryRun
        }
        if ($Deduplicate) {
            $null = Remove-DuplicateToolchainInstallations -Toolchain $Toolchain -KeepInstallDir $InstallDir -KeepInstallMode $EffMode -Config $Config -DryRun
        }
        return @{ Success = $true; DryRun = $true; Release = $Release; InstallDir = $InstallDir; InstallMode = $EffMode }
    }

    $Ext = if ($IsStdInstaller -and $InstallerKind -eq "MSI") { ".msi" } elseif ($IsAnyInstaller) { ".exe" } else { ".zip" }
    $TempFile = Join-Path $env:TEMP "ptm-$($Toolchain.Id)-$($Release.Version)-$PID$Ext"
    try {
        if (-not (Test-Path -LiteralPath $InstallDir)) {
            New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
        }

        $null = Invoke-FileDownloadWithProgress -Uri $Release.DownloadUrl -OutFile $TempFile -TaskLabel "Downloading" `
            -AllowSilentInstaller:$IsStdInstaller -AllowSilentPortableInstaller:$IsPortInstaller

        $DoVerify = $IsPortInstaller -or ((-not $SkipVerify) -and ((Resolve-ConfigBool -Value $Config.VerifyChecksum) -ne $false))
        $HashAlg  = if ($Release.ContainsKey('ExpectedHashAlgorithm') -and $Release.ExpectedHashAlgorithm) { [string]$Release.ExpectedHashAlgorithm } else { "" }
        if ($DoVerify -and -not [string]::IsNullOrWhiteSpace($Release.ExpectedHash)) {
            if (-not (Test-FileChecksum -FilePath $TempFile -ExpectedHash $Release.ExpectedHash -Algorithm $HashAlg)) {
                throw "Checksum verification failed for '$($Release.AssetName)'. Aborting."
            }
        } elseif ($IsPortInstaller) {
            throw "Silent portable-mode installer '$($Release.AssetName)' requires a valid upstream checksum."
        } elseif ($DoVerify) {
            throw "Checksum verification is required for '$($Toolchain.Id)' ($($Release.AssetName)), but upstream did not publish a supported checksum. Aborting for safety. Re-run with --skip-verify (or set VerifyChecksum = false in config\manager.ini) only if you explicitly trust this download."
        } else {
            $HeaderKind = if ($IsAnyInstaller) { "Windows PE/MSI header" } else { "PKZIP structure" }
            Write-Log "Checksum verification skipped for '$($Toolchain.Id)' ($($Release.AssetName)) via explicit opt-out; verified $HeaderKind." "WARN"
        }

        if ($IsStdInstaller) {
            if ($Release.ContainsKey('SupportsWorkloads') -and $Release.SupportsWorkloads) {
                $null = Ensure-ToolchainDataLayout -Toolchain $Toolchain -InstallDir $InstallDir
            }
            $SavedEnv = @{}
            if ($Release.ContainsKey('InstallEnv') -and $Release.InstallEnv) {
                foreach ($EK in $Release.InstallEnv.Keys) {
                    $SavedEnv[$EK] = [Environment]::GetEnvironmentVariable($EK, "Process")
                    [Environment]::SetEnvironmentVariable($EK, (Expand-PtmTokens -Value ([string]$Release.InstallEnv[$EK]) -InstallDir $InstallDir), "Process")
                }
            }
            try {
                $TokenArgs    = (Expand-PtmTokens -Value $RawSilentArgs -InstallDir $InstallDir) -replace '\{installer\}', $TempFile
                $ExpandedArgs = Expand-PtmInstallSecretArgs -SilentArgs $TokenArgs
                $LoggedArgs   = ConvertTo-PtmRedactedSilentArgs -SilentArgs $TokenArgs
                $LaunchExe    = if ($InstallerKind -eq "MSI") { "msiexec.exe" } else { $TempFile }
                $NeedUac      = $RequiresAdmin -and (-not (Test-IsCurrentProcessElevated))

                Write-Log "Running official silent $InstallerKind installer: '$LaunchExe' $LoggedArgs" "INFO"
                $StartParams = @{
                    FilePath     = $LaunchExe
                    ArgumentList = $ExpandedArgs
                    Wait         = $true
                    PassThru     = $true
                }
                if ($NeedUac) {
                    Write-Log "Requesting Windows UAC elevation for official $InstallerKind installer..." "INFO"
                    $StartParams["Verb"] = "RunAs"
                } else {
                    $StartParams["NoNewWindow"] = $true
                }
                $Proc = Start-Process @StartParams
                $Code = if ($null -ne $Proc) { [int]$Proc.ExitCode } else { 0 }
                if ($Code -notin @(0, 3010, 1641)) {
                    throw "Official silent installer '$($Release.AssetName)' exited with code $Code."
                }
                if ($Code -in @(3010, 1641)) {
                    Write-Log "Installer succeeded (exit code $Code — reboot recommended to finalize components)." "WARN"
                }
            } finally {
                foreach ($EK in $SavedEnv.Keys) {
                    [Environment]::SetEnvironmentVariable($EK, $SavedEnv[$EK], "Process")
                }
            }
        } elseif ($IsPortInstaller) {
            $null = Ensure-ToolchainDataLayout -Toolchain $Toolchain -InstallDir $InstallDir
            $SavedEnv = @{}
            if ($Release.ContainsKey('InstallEnv') -and $Release.InstallEnv) {
                foreach ($EK in $Release.InstallEnv.Keys) {
                    $SavedEnv[$EK] = [Environment]::GetEnvironmentVariable($EK, "Process")
                    [Environment]::SetEnvironmentVariable($EK, (Expand-PtmTokens -Value ([string]$Release.InstallEnv[$EK]) -InstallDir $InstallDir), "Process")
                }
            }
            try {
                $ExpandedArgs = Expand-PtmTokens -Value $RawSilentArgs -InstallDir $InstallDir
                Write-Log "Running silent portable-mode installer: '$($Release.AssetName)' $ExpandedArgs" "INFO"
                $Proc = Start-Process -FilePath $TempFile -ArgumentList $ExpandedArgs -Wait -NoNewWindow -PassThru
                if ($null -ne $Proc -and $Proc.ExitCode -ne 0) {
                    throw "Silent portable-mode installer exited with code $($Proc.ExitCode)."
                }
            } finally {
                foreach ($EK in $SavedEnv.Keys) {
                    [Environment]::SetEnvironmentVariable($EK, $SavedEnv[$EK], "Process")
                }
            }
        } else {
            if ($Existing) {
                $InstallDir = Assert-ManagedToolchainDestructiveTarget -Toolchain $Toolchain -InstallDir $InstallDir -Config $Config
                $null = Stop-ProcessesInDir -InstallDir $InstallDir
                $Preserve = if ($Toolchain.ContainsKey('PreserveNames') -and $Toolchain.PreserveNames) { $Toolchain.PreserveNames } else { @("data", "toolchain-portable.json") }
                $null = Clear-ToolchainRuntimePayload -InstallDir $InstallDir -PreserveNames $Preserve -AllowProgramFilesChildren
            }

            $StripTop = if ($Toolchain.ContainsKey('StripSingleTopDir')) { [bool]$Toolchain.StripSingleTopDir } else { $true }
            $null     = Expand-ZipWithProgress -ZipPath $TempFile -DestinationPath $InstallDir -StripSingleTopDir:$StripTop -PreserveData:([bool]$Existing) -TaskLabel "Extracting"
        }

        if ($EffMode -eq "portable" -or ($Release.ContainsKey('SupportsWorkloads') -and $Release.SupportsWorkloads)) {
            $null = Ensure-ToolchainDataLayout -Toolchain $Toolchain -InstallDir $InstallDir
        }
        Write-ToolchainMetadata -Toolchain $Toolchain -InstallDir $InstallDir -Release $Release -InstallMode $EffMode

        # Optional restore of backed-up configuration (with automatic path remapping!)
        $RestoredBackupDir = ""
        if ($RestoreConfig) {
            $Res = Restore-ToolchainConfigurationBackup -Toolchain $Toolchain -InstallDir $InstallDir -Config $Config -InstallMode $EffMode
            if ($Res.BackupDir) { $RestoredBackupDir = $Res.BackupDir }
        }

        # Optional toolchain-specific post-install hook (portable bootstrap steps)
        if ($EffMode -eq "portable" -and $Toolchain.ContainsKey('PostInstall') -and $Toolchain.PostInstall -is [scriptblock]) {
            & $Toolchain.PostInstall -InstallDir $InstallDir -Release $Release
        }

        # Wire User PATH, Env, Official HKCU Registry & optional Context Menu
        $null = Configure-PortableToolchain -Toolchain $Toolchain -Config $Config -TargetDir $InstallDir -Version $Release.Version -Arch $Release.Arch -Preset $Preset -InstallMode $EffMode -AddContextMenu:$AddContextMenu

        # Optional clean reinstall of packages captured during migration backup
        if ($ReinstallPackages) {
            if ([string]::IsNullOrWhiteSpace($RestoredBackupDir)) {
                $bks = @(Get-ToolchainConfigBackups -ToolchainId $Toolchain.Id -Config $Config)
                if ($bks.Count -gt 0) { $RestoredBackupDir = $bks[0].BackupDir }
            }
            if (-not [string]::IsNullOrWhiteSpace($RestoredBackupDir)) {
                $null = Invoke-ReinstallBackedUpPackages -Toolchain $Toolchain -InstallDir $InstallDir -BackupDir $RestoredBackupDir
            }
        }

        # Optional companion toolchains (e.g. Node.js native build tools)
        if ($DoOptTools -and $Toolchain.ContainsKey('OptionalToolchains') -and $Toolchain.OptionalToolchains) {
            $null = Install-ToolchainOptionalTools -Toolchain $Toolchain -InstallDir $InstallDir -Config $Config -Arch $UseArch -InstallMode $EffMode
        }

        if ($Deduplicate) {
            $null = Remove-DuplicateToolchainInstallations -Toolchain $Toolchain -KeepInstallDir $InstallDir -KeepInstallMode $EffMode -Config $Config
        }

        $Verify = Test-ToolchainInstallVerification -Toolchain $Toolchain -InstallDir $InstallDir -InstallMode $EffMode
        Write-Log "$ActionWord completed [$EffMode]: $($Toolchain.Name) v$($Release.Version) at '$InstallDir' ($($Verify.Summary))." "SUCCESS"
        return @{ Success = $true; DryRun = $false; Release = $Release; InstallDir = $InstallDir; InstallMode = $EffMode; Verification = $Verify }
    }
    finally {
        if (Test-Path -LiteralPath $TempFile) {
            Remove-Item -LiteralPath $TempFile -Force -ErrorAction SilentlyContinue
        }
    }
}

function Test-ToolchainInstallVerification {
    <#
    .SYNOPSIS
        Post-install verification checking that expected binaries, registry entries
        (installer-managed in Standard mode; HKCU-managed in Portable mode), and
        PATH wiring are actually in place.
    #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [Parameter(Mandatory = $true)][string]$InstallDir,
        [string]$InstallMode = "standard"
    )

    $CleanDir = $InstallDir.Trim().Trim('"').TrimEnd('\')
    $FilesOk  = Test-ToolchainInstalled -Toolchain $Toolchain -InstallDir $CleanDir
    $RegOk    = $false

    if ($InstallMode -ieq "portable") {
        $RegOk = Test-OfficialToolchainRegistry -Toolchain $Toolchain -InstallDir $CleanDir
    } else {
        # In Standard mode, verify the official installer's own ARP entry or App Paths registration
        if (Test-OfficialToolchainRegistry -Toolchain $Toolchain -InstallDir $CleanDir) {
            $RegOk = $true
        } else {
            $Arp = @(Get-WindowsUninstallEntries | Where-Object { Test-UninstallEntryMatchesToolchain -Entry $_ -Toolchain $Toolchain })
            $RegOk = ($Arp.Count -gt 0)
        }
    }

    $ActiveBins = if ($InstallMode -ieq "standard" -and $Toolchain.ContainsKey('StandardBinSubDirs') -and $Toolchain.StandardBinSubDirs) { $Toolchain.StandardBinSubDirs } else { $Toolchain.BinSubDirs }
    $PathOk = $false
    foreach ($Sub in @($ActiveBins)) {
        $Dir = if ([string]::IsNullOrWhiteSpace($Sub) -or $Sub -eq '.') { $CleanDir } else { Join-Path $CleanDir $Sub }
        if ((Test-UserPathDirectory -Directory $Dir) -or (([Environment]::GetEnvironmentVariable("Path", "Machine")) -imatch ([regex]::Escape($Dir)))) {
            $PathOk = $true
            break
        }
    }

    $Summary = "Files=$(if ($FilesOk) { 'OK' } else { 'MISSING' }), Registry=$(if ($RegOk) { 'OK' } else { 'none' }), PATH=$(if ($PathOk) { 'OK' } else { 'unwired' })"
    if (-not $FilesOk) {
        Write-Log "Post-install verification warning for $($Toolchain.Name) at '$CleanDir': $Summary" "WARN"
    } else {
        Write-Log "Post-install verified [$InstallMode] for $($Toolchain.Name): $Summary" "INFO"
    }
    return @{ FilesOk = $FilesOk; RegistryOk = $RegOk; PathOk = $PathOk; Summary = $Summary }
}

function Test-ToolchainUninstallVerification {
    <#
    .SYNOPSIS
        Post-uninstall verification checking that target files/executables and
        associated registry/ARP pointers were cleanly removed.
    #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [string]$InstallDir = "",
        [switch]$RegistryOnly
    )

    $CleanDir   = if (-not [string]::IsNullOrWhiteSpace($InstallDir)) { $InstallDir.Trim().Trim('"').TrimEnd('\') } else { "" }
    $FilesClean = if ($RegistryOnly -or [string]::IsNullOrWhiteSpace($CleanDir)) {
        $true
    } else {
        (-not (Test-ToolchainInstalled -Toolchain $Toolchain -InstallDir $CleanDir))
    }

    $RegClean = $true
    if (-not [string]::IsNullOrWhiteSpace($CleanDir)) {
        if (Test-OfficialToolchainRegistry -Toolchain $Toolchain -InstallDir $CleanDir) { $RegClean = $false }
        $LeftArp = @(Get-WindowsUninstallEntries | Where-Object {
            (Test-UninstallEntryMatchesToolchain -Entry $_ -Toolchain $Toolchain) -and
            (-not [string]::IsNullOrWhiteSpace($_.InstallLocation)) -and
            ($_.InstallLocation.TrimEnd('\').Equals($CleanDir, [System.StringComparison]::OrdinalIgnoreCase))
        })
        if ($LeftArp.Count -gt 0) { $RegClean = $false }
    }

    $Summary = "Files=$(if ($FilesClean) { 'REMOVED' } else { 'REMAINING' }), Registry=$(if ($RegClean) { 'CLEAN' } else { 'RESIDUAL' })"
    if (-not $FilesClean -or -not $RegClean) {
        Write-Log "Post-uninstall verification notice for $($Toolchain.Name): $Summary" "WARN"
    } else {
        Write-Log "Post-uninstall verified for $($Toolchain.Name): $Summary" "INFO"
    }
    return @{ FilesClean = $FilesClean; RegistryClean = $RegClean; Summary = $Summary }
}

function Configure-PortableToolchain {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [hashtable]$Config = $null,
        [string]$TargetDir = "",
        [string]$Version = "",
        [string]$Arch = "",
        [string]$Preset = "",
        [string]$InstallMode = "",
        [switch]$AddContextMenu,
        [switch]$DryRun
    )

    if (-not $Config) { $Config = Get-ManagerConfig }
    $TcConfig   = Resolve-ToolchainConfiguration -ToolchainId $Toolchain.Id -Preset $Preset -ScriptRoot $Config.ScriptRoot
    $InstallDir = Get-ToolchainInstallDir -Toolchain $Toolchain -Config $Config -OverrideDir $TargetDir
    $Info       = Get-InstalledToolchainInfo -Toolchain $Toolchain -Config $Config -OverrideDir $InstallDir
    $UseVer     = if (-not [string]::IsNullOrWhiteSpace($Version)) { $Version } else { $Info.Version }
    $UseArch    = if (-not [string]::IsNullOrWhiteSpace($Arch)) { $Arch } else { $Info.Arch }
    $EffMode    = if (-not [string]::IsNullOrWhiteSpace($InstallMode)) {
        $InstallMode.Trim().ToLowerInvariant()
    } elseif (-not [string]::IsNullOrWhiteSpace($Info.InstallMode)) {
        $Info.InstallMode
    } else {
        (Resolve-EffectiveInstallMode -Toolchain $Toolchain -TcConfig $TcConfig -Config $Config).EffectiveMode
    }

    $EnvMap     = Resolve-ToolchainEnvMap -Toolchain $Toolchain -InstallDir $InstallDir -InstallMode $EffMode
    $ActiveBins = if ($EffMode -eq "standard" -and $Toolchain.ContainsKey('StandardBinSubDirs') -and $Toolchain.StandardBinSubDirs) { $Toolchain.StandardBinSubDirs } else { $Toolchain.BinSubDirs }

    $DoPath   = if (-not [string]::IsNullOrWhiteSpace($TcConfig.Overrides.AutoAddPath))        { (Resolve-ConfigBool -Value $TcConfig.Overrides.AutoAddPath) -ne $false }        else { (Resolve-ConfigBool -Value $Config.AutoAddPath) -ne $false }
    $DoEnv    = if (-not [string]::IsNullOrWhiteSpace($TcConfig.Overrides.AutoSetPortableEnv)) { (Resolve-ConfigBool -Value $TcConfig.Overrides.AutoSetPortableEnv) -ne $false } else { (Resolve-ConfigBool -Value $Config.AutoSetPortableEnv) -ne $false }
    $DoReg    = if (-not [string]::IsNullOrWhiteSpace($TcConfig.Overrides.AutoAddRegistry))    { (Resolve-ConfigBool -Value $TcConfig.Overrides.AutoAddRegistry) -ne $false }    else { (Resolve-ConfigBool -Value $Config.AutoAddRegistry) -ne $false }
    $DoCtx    = $AddContextMenu -or $(if (-not [string]::IsNullOrWhiteSpace($TcConfig.Overrides.AutoAddContextMenu)) { (Resolve-ConfigBool -Value $TcConfig.Overrides.AutoAddContextMenu) -eq $true } else { (Resolve-ConfigBool -Value $Config.AutoAddContextMenu) -eq $true })

    if ($DryRun) {
        $RegLabel = if ($EffMode -eq "portable") { "$DoReg (HKCU Portable)" } else { "installer-managed (Standard)" }
        Write-Host "  [DRY-RUN] Configure $($Toolchain.Name) [$EffMode] at '$InstallDir'" -ForegroundColor Yellow
        Write-Host "    User PATH=$DoPath, Registry=$RegLabel, Env Vars=$($EnvMap.Count)." -ForegroundColor DarkGray
        $null = Invoke-ApplyToolchainConfiguration -Toolchain $Toolchain -InstallDir $InstallDir -ResolvedConfig $TcConfig -InstallMode $EffMode -DryRun
        return $true
    }

    if ($EffMode -eq "portable") {
        $null = Ensure-ToolchainDataLayout -Toolchain $Toolchain -InstallDir $InstallDir
    }

    if ($DoPath) {
        foreach ($Sub in $ActiveBins) {
            $Dir = if ([string]::IsNullOrWhiteSpace($Sub) -or $Sub -eq '.') { $InstallDir } else { Join-Path $InstallDir $Sub }
            if (Test-Path -LiteralPath $Dir -PathType Container) {
                $null = Add-UserPathDirectory -Directory $Dir -AlsoUpdateProcessPath
            }
        }
    }

    if ($DoEnv -and $EnvMap.Count -gt 0) {
        $null = Set-ToolchainEnvMap -EnvMap $EnvMap
    }

    # Registry keys are managed by Toolchain Manager ONLY in Portable mode;
    # in Standard mode, the official vendor installer registers its own keys.
    if ($DoReg -and $EffMode -eq "portable") {
        $null = Add-OfficialToolchainRegistry -Toolchain $Toolchain -InstallDir $InstallDir -Version $UseVer -Arch $UseArch -InstallMode $EffMode
    }

    # Apply per-toolchain opt-in profiles (profiles\<id>\*.ini) + personal config\toolchains\<id>.ini
    $null = Invoke-ApplyToolchainConfiguration -Toolchain $Toolchain -InstallDir $InstallDir -ResolvedConfig $TcConfig -InstallMode $EffMode

    if ($DoCtx) {
        $IconExe  = if ($EffMode -eq "standard" -and $Toolchain.ContainsKey('StandardCheckExe') -and $Toolchain.StandardCheckExe) { $Toolchain.StandardCheckExe } else { $Toolchain.CheckExe }
        $IconPath = Join-Path $InstallDir $IconExe
        $BinDir   = if ($ActiveBins -and $ActiveBins.Count -gt 0 -and $ActiveBins[0] -ne '.') {
            Join-Path $InstallDir $ActiveBins[0]
        } else { $InstallDir }
        $CmdLine  = "cmd.exe /s /k `"set `"PATH=$BinDir;%PATH%`" && cd /d `"%V`" && title $($Toolchain.Name)`""
        $null     = Add-ToolchainContextMenu -RegistryKey $Toolchain.FolderName -MenuLabel "Open $($Toolchain.Name) Prompt Here" -IconPath $IconPath -CommandLine $CmdLine
    }

    return $true
}

function Uninstall-PortableToolchain {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [hashtable]$Config = $null,
        [string]$TargetDir = "",
        [switch]$RegistryOnly,
        [switch]$DryRun
    )

    if (-not $Config) { $Config = Get-ManagerConfig }
    $InstallDir = Get-ToolchainInstallDir -Toolchain $Toolchain -Config $Config -OverrideDir $TargetDir

    if ($DryRun) {
        $ModeStr = if ($RegistryOnly) { "Registry/PATH/Env only" } else { "FULL UNINSTALL including folder & data\" }
        Write-Host "  [DRY-RUN] Uninstall $($Toolchain.Name) ($ModeStr) at '$InstallDir'" -ForegroundColor Yellow
        return $true
    }

    if (-not $RegistryOnly) {
        $InstallDir = Assert-ManagedToolchainDestructiveTarget -Toolchain $Toolchain -InstallDir $InstallDir -Config $Config
        Write-Log "Destructive uninstall target verified: '$InstallDir'." "WARN"
    }

    $null = Remove-ToolchainRegistryForDir -ToolchainId $Toolchain.Id -InstallDir $InstallDir
    $null = Remove-UserPathEntry -TargetDir $InstallDir

    $EnvNames = if ($Toolchain.ContainsKey('PortableEnv') -and $Toolchain.PortableEnv) { @($Toolchain.PortableEnv.Keys) } else { @() }
    $FlagVars = if ($Toolchain.ContainsKey('PortableFlagEnv') -and $Toolchain.PortableFlagEnv) { $Toolchain.PortableFlagEnv } else { @{} }
    $null = Remove-ToolchainEnvVarsForDir -InstallDir $InstallDir -EnvNames $EnvNames -FlagVars $FlagVars

    if (-not $RegistryOnly) {
        $null = Stop-ProcessesInDir -InstallDir $InstallDir
        $null = Remove-FolderWithProgress -FolderPath $InstallDir -AllowProgramFilesChildren
    }

    $Verify = Test-ToolchainUninstallVerification -Toolchain $Toolchain -InstallDir $InstallDir -RegistryOnly:$RegistryOnly
    Write-Log "Uninstall completed for $($Toolchain.Name) at '$InstallDir' ($($Verify.Summary))." "SUCCESS"
    return $true
}

function Invoke-ExternalUninstallProcess {
    param(
        [Parameter(Mandatory = $true)][hashtable]$UninstallCmd,
        [bool]$RequiresAdmin = $false,
        [string]$Label = "uninstaller"
    )

    $FilePath = [string]$UninstallCmd.FilePath
    $ArgStr   = [string]$UninstallCmd.Arguments
    $NeedUac  = $RequiresAdmin -and (-not (Test-IsCurrentProcessElevated))

    $StartParams = @{
        FilePath = $FilePath
        Wait     = $true
        PassThru = $true
    }
    if (-not [string]::IsNullOrWhiteSpace($ArgStr)) { $StartParams["ArgumentList"] = $ArgStr }
    if ($NeedUac) {
        Write-Log "Requesting Windows UAC elevation to run machine-scoped $Label..." "INFO"
        $StartParams["Verb"] = "RunAs"
    } else {
        $StartParams["NoNewWindow"] = $true
    }

    $Proc = Start-Process @StartParams
    $Code = if ($null -ne $Proc) { [int]$Proc.ExitCode } else { 0 }

    # MSI exit codes: 0 = success, 3010 = success (reboot required), 1641 = reboot initiated, 1605 = already uninstalled
    $OkCodes = if ($UninstallCmd.Kind -eq "MSI") { @(0, 3010, 1641, 1605) } else { @(0, 3010) }
    if ($Code -notin $OkCodes) {
        throw "Uninstaller '$($UninstallCmd.Display)' exited with code $Code."
    }
    return $Code
}

function Uninstall-ToolchainInstallation {
    <#
    .SYNOPSIS
        Uninstalls a single discovered installation of ANY type:
        Portable, WindowsMSI, WindowsInstaller, Winget, Scoop, Chocolatey, or ExternalPath.
        Optionally saves internal configs + package list (never node_modules/venvs) first.
    #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [Parameter(Mandatory = $true)][hashtable]$Installation,
        [hashtable]$Config = $null,
        [switch]$SaveConfig,
        [switch]$RegistryOnly,
        [switch]$DryRun
    )

    if (-not $Config) { $Config = Get-ManagerConfig }
    $Type    = [string]$Installation.Type
    $Scope   = [string]$Installation.Scope
    $Disp    = [string]$Installation.DisplayName
    $Loc     = [string]$Installation.InstallDir
    $NeedAdm = [bool]$Installation.RequiresAdmin

    if ($SaveConfig) {
        $null = Backup-ToolchainConfiguration -Toolchain $Toolchain -Installation $Installation -Config $Config -DryRun:$DryRun
    }

    if ($DryRun) {
        $AdmNote = if ($NeedAdm -and -not (Test-IsCurrentProcessElevated)) { " [requires UAC elevation]" } else { "" }
        Write-Host "  [DRY-RUN] Uninstall [$Type / $Scope] $Disp (v$($Installation.Version))$AdmNote" -ForegroundColor Yellow
        if (-not [string]::IsNullOrWhiteSpace($Loc)) {
            Write-Host "    Location : $Loc" -ForegroundColor DarkGray
        }
        Write-Host "    Method   : $($Installation.UninstallMethod)" -ForegroundColor DarkGray
        return $true
    }

    switch ($Type) {
        "Portable" {
            return (Uninstall-PortableToolchain -Toolchain $Toolchain -Config $Config -TargetDir $Loc -RegistryOnly:$RegistryOnly)
        }
        { $_ -in @("WindowsMSI", "WindowsInstaller", "Winget", "Scoop", "Chocolatey") } {
            if ($RegistryOnly) {
                if (-not [string]::IsNullOrWhiteSpace($Loc)) {
                    $null = Remove-ToolchainRegistryForDir -ToolchainId $Toolchain.Id -InstallDir $Loc
                    $null = Remove-UserPathEntry -TargetDir $Loc
                }
                Write-Log "RegistryOnly mode: skipped external uninstaller for '$Disp'." "INFO"
                return $true
            }
            if (-not $Installation.UninstallCmd) {
                throw "No uninstall command found for '$Disp'."
            }
            if (-not [string]::IsNullOrWhiteSpace($Loc) -and (Test-Path -LiteralPath $Loc -PathType Container)) {
                $null = Stop-ProcessesInDir -InstallDir $Loc
            }
            $Code = Invoke-ExternalUninstallProcess -UninstallCmd $Installation.UninstallCmd -RequiresAdmin:$NeedAdm -Label "$Disp ($Type)"
            if (-not [string]::IsNullOrWhiteSpace($Loc)) {
                $null = Remove-ToolchainRegistryForDir -ToolchainId $Toolchain.Id -InstallDir $Loc
                $null = Remove-UserPathEntry -TargetDir $Loc
                $EnvNames = if ($Toolchain.ContainsKey('PortableEnv') -and $Toolchain.PortableEnv) { @($Toolchain.PortableEnv.Keys) } else { @() }
                $FlagVars = if ($Toolchain.ContainsKey('PortableFlagEnv') -and $Toolchain.PortableFlagEnv) { $Toolchain.PortableFlagEnv } else { @{} }
                $null = Remove-ToolchainEnvVarsForDir -InstallDir $Loc -EnvNames $EnvNames -FlagVars $FlagVars
            }
            $Verify  = Test-ToolchainUninstallVerification -Toolchain $Toolchain -InstallDir $Loc
            $RebNote = if ($Code -eq 3010) { " (reboot recommended)" } else { "" }
            Write-Log "Uninstalled [$Type] '$Disp'$RebNote ($($Verify.Summary))." "SUCCESS"
            return $true
        }
        "ExternalPath" {
            if (-not [string]::IsNullOrWhiteSpace($Loc)) {
                $null = Remove-ToolchainRegistryForDir -ToolchainId $Toolchain.Id -InstallDir $Loc
                $null = Remove-UserPathEntry -TargetDir $Loc
                $EnvNames = if ($Toolchain.ContainsKey('PortableEnv') -and $Toolchain.PortableEnv) { @($Toolchain.PortableEnv.Keys) } else { @() }
                $FlagVars = if ($Toolchain.ContainsKey('PortableFlagEnv') -and $Toolchain.PortableFlagEnv) { $Toolchain.PortableFlagEnv } else { @{} }
                $null = Remove-ToolchainEnvVarsForDir -InstallDir $Loc -EnvNames $EnvNames -FlagVars $FlagVars

                if (-not $RegistryOnly) {
                    if (Test-IsSystemProtectedDirectory -Directory $Loc) {
                        Write-Log "Protected system directory '$Loc' was NOT auto-deleted; remove via Windows Settings -> Installed apps or manually if still present." "WARN"
                    } else {
                        $null = Stop-ProcessesInDir -InstallDir $Loc
                        $null = Remove-FolderWithProgress -FolderPath $Loc
                    }
                }
            }
            Write-Log "Cleaned external PATH installation '$Disp' at '$Loc'." "SUCCESS"
            return $true
        }
        default {
            throw "Unsupported installation type '$Type' for '$Disp'."
        }
    }
}

function Uninstall-AllToolchainInstallations {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [hashtable]$Config = $null,
        [string]$TargetDir = "",
        [switch]$SaveConfig,
        [switch]$PortableOnly,
        [switch]$RegistryOnly,
        [switch]$DryRun,
        [switch]$Force
    )

    if (-not $Config) { $Config = Get-ManagerConfig }

    if ($PortableOnly) {
        $pDir = Get-ToolchainInstallDir -Toolchain $Toolchain -Config $Config -OverrideDir $TargetDir
        if (-not $DryRun -and -not $RegistryOnly -and -not $Force) {
            Write-Host "  Destructive uninstall target: $pDir" -ForegroundColor Yellow
            if (-not (Confirm-PtmAction -Prompt "Permanently uninstall $($Toolchain.Name) and delete this folder, including data\?")) {
                Write-Log "Uninstall cancelled by user; no files were deleted." "INFO"
                return $false
            }
        }
        if ($SaveConfig) {
            $null = Backup-ToolchainConfiguration -Toolchain $Toolchain -Installation @{ Type = 'Portable'; InstallDir = $pDir } -Config $Config -DryRun:$DryRun
        }
        return (Uninstall-PortableToolchain -Toolchain $Toolchain -Config $Config -TargetDir $pDir -RegistryOnly:$RegistryOnly -DryRun:$DryRun)
    }

    $AllFound = @(Find-AllToolchainInstallations -Toolchain $Toolchain -Config $Config -TargetDir $TargetDir)
    if ($AllFound.Count -eq 0) {
        Write-Log "No existing installations (portable, system, Winget, Scoop, Chocolatey, or PATH) detected for $($Toolchain.Name)." "WARN"
        return $false
    }

    if (-not $DryRun -and -not $RegistryOnly -and -not $Force) {
        Write-Host "  Found $($AllFound.Count) installation(s) of $($Toolchain.Name):" -ForegroundColor Yellow
        foreach ($Inst in $AllFound) {
            $InstLoc = if ([string]::IsNullOrWhiteSpace([string]$Inst.InstallDir)) { '<location not recorded>' } else { [string]$Inst.InstallDir }
            Write-Host "    [$($Inst.Type)] $($Inst.DisplayName)" -ForegroundColor Yellow
            Write-Host "      $InstLoc" -ForegroundColor DarkGray
        }
        if (-not (Confirm-PtmAction -Prompt "Uninstall all listed installations and permanently delete managed folders/data?")) {
            Write-Log "Uninstall cancelled by user; no uninstallers were run and no files were deleted." "INFO"
            return $false
        }
    }

    $RemovedCount = 0
    $BackedUpOnce = $false
    foreach ($Inst in $AllFound) {
        $DoBackupThis = $SaveConfig -and (-not $BackedUpOnce)
        if ($DoBackupThis) {
            $null = Backup-ToolchainConfiguration -Toolchain $Toolchain -Installations $AllFound -Config $Config -DryRun:$DryRun
            $BackedUpOnce = $true
        }
        $Ok = Uninstall-ToolchainInstallation -Toolchain $Toolchain -Installation $Inst -Config $Config -SaveConfig:$false -RegistryOnly:$RegistryOnly -DryRun:$DryRun
        if ($Ok) { $RemovedCount++ }
    }
    Write-Log "Processed $RemovedCount/$($AllFound.Count) installation(s) of $($Toolchain.Name)." "SUCCESS"
    return ($RemovedCount -gt 0)
}

function Remove-DuplicateToolchainInstallations {
    <#
    .SYNOPSIS
        Deduplicates conflicting / secondary installations of a toolchain outside
        the canonical target directory (plus conflicting MSI/Winget/Scoop/Choco
        entries when migrating to Portable mode) and cleans stale PATH entries.
    #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [Parameter(Mandatory = $true)][string]$KeepInstallDir,
        [string]$KeepInstallMode = "portable",
        [hashtable]$Config = $null,
        [switch]$DryRun
    )

    if (-not $Config) { $Config = Get-ManagerConfig }
    $KeepClean  = $KeepInstallDir.Trim().Trim('"').TrimEnd('\')
    $AllFound   = @(Find-AllToolchainInstallations -Toolchain $Toolchain -Config $Config -TargetDir $KeepClean)
    $Duplicates = [System.Collections.Generic.List[hashtable]]::new()

    foreach ($Inst in $AllFound) {
        $InstLoc = if ($Inst.InstallDir) { ([string]$Inst.InstallDir).Trim().Trim('"').TrimEnd('\') } else { "" }
        $SameDir = (-not [string]::IsNullOrWhiteSpace($InstLoc) -and $InstLoc.Equals($KeepClean, [System.StringComparison]::OrdinalIgnoreCase))

        if ($KeepInstallMode -ieq "portable") {
            if ($Inst.Type -eq "Portable" -and $SameDir) { continue }
            $Duplicates.Add($Inst)
        } else {
            if ($Inst.Type -in @("WindowsMSI", "WindowsInstaller") -and ($SameDir -or [string]::IsNullOrWhiteSpace($InstLoc))) { continue }
            if ($Inst.Type -eq "Portable" -and $SameDir) { continue }
            $Duplicates.Add($Inst)
        }
    }

    # Also clean stray root binary dropped directly in the parent base container (e.g. D:\tools\gh.exe)
    $ParentDir = Split-Path -Path $KeepClean -Parent
    $ExeLeaf   = [System.IO.Path]::GetFileName($Toolchain.CheckExe)
    $StrayExe  = if (-not [string]::IsNullOrWhiteSpace($ParentDir) -and -not [string]::IsNullOrWhiteSpace($ExeLeaf)) { Join-Path $ParentDir $ExeLeaf } else { "" }
    $StrayMeta = if (-not [string]::IsNullOrWhiteSpace($ParentDir)) { Join-Path $ParentDir "toolchain-portable.json" } else { "" }
    $HasStrayRootMeta = $false
    if (-not [string]::IsNullOrWhiteSpace($StrayMeta) -and (Test-Path -LiteralPath $StrayMeta -PathType Leaf)) {
        try {
            $Rm = Get-Content -LiteralPath $StrayMeta -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($Rm.id -and ([string]$Rm.id) -ieq $Toolchain.Id) { $HasStrayRootMeta = $true }
        } catch {}
    }

    if ($DryRun) {
        foreach ($Dup in $Duplicates) {
            $null = Uninstall-ToolchainInstallation -Toolchain $Toolchain -Installation $Dup -Config $Config -DryRun
        }
        if (-not [string]::IsNullOrWhiteSpace($StrayExe) -and (Test-Path -LiteralPath $StrayExe -PathType Leaf)) {
            Write-Host "  [DRY-RUN] Remove stray parent binary '$StrayExe'" -ForegroundColor Yellow
        }
        if ($HasStrayRootMeta) {
            Write-Host "  [DRY-RUN] Remove stray root metadata '$StrayMeta'" -ForegroundColor Yellow
        }
        return @{ Found = $Duplicates.Count; Removed = 0; AdminSkipped = 0; DryRun = $true }
    }

    $Removed      = 0
    $AdminSkipped = 0
    foreach ($Dup in $Duplicates) {
        try {
            if (Uninstall-ToolchainInstallation -Toolchain $Toolchain -Installation $Dup -Config $Config) {
                $Removed++
            }
        } catch {
            if ($Dup.RequiresAdmin -and -not (Test-IsCurrentProcessElevated)) {
                $AdminSkipped++
                Write-Log "Skipped Machine/Admin duplicate '$($Dup.DisplayName)' ($($Dup.UninstallMethod)) because current session is not elevated. Run in an elevated PowerShell prompt to finish Machine-scope cleanup." "WARN"
            } else {
                Write-Log "Could not remove duplicate '$($Dup.DisplayName)': $_" "WARN"
            }
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($StrayExe) -and (Test-Path -LiteralPath $StrayExe -PathType Leaf)) {
        Remove-Item -LiteralPath $StrayExe -Force -ErrorAction SilentlyContinue
        $Removed++
        Write-Log "Removed stray parent-directory binary '$StrayExe'." "SUCCESS"
    }
    if ($HasStrayRootMeta) {
        Remove-Item -LiteralPath $StrayMeta -Force -ErrorAction SilentlyContinue
        Write-Log "Removed stray root metadata '$StrayMeta'." "SUCCESS"
    }

    if ($Removed -gt 0 -or $Duplicates.Count -gt 0) {
        Write-Log "Deduplication for $($Toolchain.Name): removed $Removed/$($Duplicates.Count) duplicate(s) (admin-skipped=$AdminSkipped)." "INFO"
    }
    return @{ Found = $Duplicates.Count; Removed = $Removed; AdminSkipped = $AdminSkipped; DryRun = $false }
}

function Invoke-ToolchainMigration {
    <#
    .SYNOPSIS
        End-to-end migration for any toolchain: discovers all existing copies, merges
        portable + host configs and packages into backups\, installs/updates cleanly
        into the target directory with path/field updates, and deduplicates duplicates.
    #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [hashtable]$Config = $null,
        [string]$TargetDir = "",
        [string]$Version = "",
        [string]$Arch = "",
        [string]$Preset = "",
        [string]$InstallMode = "",
        [switch]$SkipVerify,
        [switch]$AddContextMenu,
        [switch]$SkipPackageReinstall,
        [switch]$SkipDedupe,
        [switch]$DryRun
    )

    if (-not $Config) { $Config = Get-ManagerConfig }
    $TcConfig   = Resolve-ToolchainConfiguration -ToolchainId $Toolchain.Id -Preset $Preset -ScriptRoot $Config.ScriptRoot
    $ModesInfo  = Get-ToolchainSupportedModes -Toolchain $Toolchain
    $ReqMode    = if (-not [string]::IsNullOrWhiteSpace($InstallMode)) {
        $InstallMode.Trim().ToLowerInvariant()
    } elseif ($ModesInfo.HasPortablePackage) {
        "portable"
    } else {
        "standard"
    }
    $ModeRes    = Resolve-EffectiveInstallMode -Toolchain $Toolchain -RequestedMode $ReqMode -TcConfig $TcConfig -Config $Config -StrictRequested:(-not [string]::IsNullOrWhiteSpace($InstallMode))
    $EffMode    = $ModeRes.EffectiveMode
    $InstallDir = Get-ToolchainInstallDir -Toolchain $Toolchain -Config $Config -OverrideDir $TargetDir

    $AllFound = @(Find-AllToolchainInstallations -Toolchain $Toolchain -Config $Config -TargetDir $InstallDir)
    Write-Log "Migrating $($Toolchain.Name) -> [$EffMode] '$InstallDir' ($($AllFound.Count) existing installation(s) detected)..." "INFO"

    $Bk = Backup-ToolchainConfiguration -Toolchain $Toolchain -Installations $AllFound -Config $Config -DryRun:$DryRun

    if (-not $DryRun -and $EffMode -eq "portable") {
        foreach ($Inst in $AllFound) {
            $InstLoc = if ($Inst.InstallDir) { ([string]$Inst.InstallDir).Trim().Trim('"').TrimEnd('\') } else { "" }
            if ($Inst.Type -ne "Portable" -and $InstLoc.Equals($InstallDir.TrimEnd('\'), [System.StringComparison]::OrdinalIgnoreCase)) {
                $null = Uninstall-ToolchainInstallation -Toolchain $Toolchain -Installation $Inst -Config $Config
            }
        }
    }

    $DoRestore = ($Bk.Success -or (@(Get-ToolchainConfigBackups -ToolchainId $Toolchain.Id -Config $Config).Count -gt 0))
    $DoReinst  = (-not $SkipPackageReinstall) -and ($Bk.PackagesCount -gt 0)

    $InstRes = Install-PortableToolchain `
        -Toolchain $Toolchain -Config $Config -TargetDir $InstallDir `
        -Version $Version -Arch $Arch -Preset $Preset -InstallMode $EffMode `
        -SkipVerify:$SkipVerify -AddContextMenu:$AddContextMenu `
        -RestoreConfig:$DoRestore -ReinstallPackages:$DoReinst `
        -Deduplicate:(-not $SkipDedupe) -DryRun:$DryRun

    return @{
        Success     = $InstRes.Success
        DryRun      = $DryRun.IsPresent
        InstallDir  = $InstallDir
        InstallMode = $EffMode
        Backup      = $Bk
        Install     = $InstRes
    }
}

function Export-ToolchainManifest {
    param(
        [hashtable]$Config = $null,
        [string]$OutputPath = ""
    )

    if (-not $Config) { $Config = Get-ManagerConfig }
    if ([string]::IsNullOrWhiteSpace($OutputPath)) {
        $Stamp      = (Get-Date).ToString("yyyy-MM-dd_HH-mm-ss")
        $OutputPath = Join-Path $Config.ScriptRoot "portable-toolchains-manifest-$Stamp.json"
    }

    $Items = [System.Collections.Generic.List[hashtable]]::new()
    foreach ($tc in (Get-PtmAllToolchains)) {
        $Info = Get-InstalledToolchainInfo -Toolchain $tc -Config $Config
        if ($Info.Installed) {
            $Items.Add([ordered]@{
                id         = $tc.Id
                name       = $tc.Name
                version    = $Info.Version
                arch       = $Info.Arch
                installDir = $Info.InstallDir
            })
        }
    }

    $Manifest = [ordered]@{
        exportedAt = (Get-Date).ToString("o")
        baseDir    = $Config.BaseInstallDir
        count      = $Items.Count
        toolchains = @($Items)
    }

    $Utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    [System.IO.File]::WriteAllText($OutputPath, ($Manifest | ConvertTo-Json -Depth 6) + [Environment]::NewLine, $Utf8NoBom)
    Write-Log "Exported $($Items.Count) installed toolchain(s) -> '$OutputPath'." "SUCCESS"
    return $OutputPath
}
