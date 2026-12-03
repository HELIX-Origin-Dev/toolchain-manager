# ==============================================================================
# Unified Portable Toolchain Lifecycle Engine (Install, Update, Configure, Remove)
# ==============================================================================

$SrcRoot = Split-Path -Path $PSScriptRoot -Parent
if (-not (Get-Command -Name Write-Log -ErrorAction SilentlyContinue))         { . "$SrcRoot\event\logger.ps1" }
if (-not (Get-Command -Name Expand-ZipWithProgress -ErrorAction SilentlyContinue)) { . "$SrcRoot\utility\filesystem.ps1" }
if (-not (Get-Command -Name Add-UserPathDirectory -ErrorAction SilentlyContinue))  { . "$SrcRoot\utility\path.ps1" }
if (-not (Get-Command -Name Add-OfficialToolchainRegistry -ErrorAction SilentlyContinue)) { . "$SrcRoot\utility\registry.ps1" }
if (-not (Get-Command -Name Get-ManagerConfig -ErrorAction SilentlyContinue))      { . "$PSScriptRoot\config.ps1" }
if (-not (Get-Command -Name Invoke-ApplyToolchainConfiguration -ErrorAction SilentlyContinue)) { . "$PSScriptRoot\config-apply.ps1" }
if (-not (Get-Command -Name Get-PtmCatalog -ErrorAction SilentlyContinue))         { . "$PSScriptRoot\catalog.ps1" }

function Get-ToolchainInstallDir {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Toolchain,

        [hashtable]$Config = $null,

        [string]$OverrideDir = ""
    )

    if (-not [string]::IsNullOrWhiteSpace($OverrideDir)) {
        return $OverrideDir.Trim().Trim('"').TrimEnd('\')
    }

    # Check per-toolchain config\toolchains\<id>.ini InstallDir override first
    $ScriptRoot = if ($Config -and $Config.ContainsKey('ScriptRoot')) { $Config.ScriptRoot } else { "" }
    $TcCfgPath  = Get-ToolchainConfigPath -ToolchainId $Toolchain.Id -ScriptRoot $ScriptRoot
    if (Test-Path -LiteralPath $TcCfgPath -PathType Leaf) {
        $Parsed = Import-StructuredIniFile -Path $TcCfgPath
        if (-not [string]::IsNullOrWhiteSpace($Parsed.Toolchain.InstallDir)) {
            return $Parsed.Toolchain.InstallDir.Trim().Trim('"').TrimEnd('\')
        }
    }

    # Check official Windows App Paths for the primary executable first
    if ($Toolchain.CheckExe) {
        $ExeName = [System.IO.Path]::GetFileName($Toolchain.CheckExe)
        $RegExe  = Find-ExeInOfficialAppPaths -ExeName $ExeName
        if ($RegExe -and (Test-Path -LiteralPath $RegExe -PathType Leaf)) {
            $RelDir = Split-Path -Path $Toolchain.CheckExe -Parent
            $Candidate = Split-Path -Path $RegExe -Parent
            if (-not [string]::IsNullOrWhiteSpace($RelDir)) {
                $Depth = ($RelDir -split '[\\/]').Count
                for ($d = 0; $d -lt $Depth; $d++) { $Candidate = Split-Path -Path $Candidate -Parent }
            }
            $IsSystemDir = ($Candidate -imatch '^[A-Za-z]:\\(Windows|Program Files|Program Files \(x86\))(\\|$)')
            if ($Candidate -and -not $IsSystemDir -and (
                (Test-Path -LiteralPath (Join-Path $Candidate "toolchain-portable.json") -PathType Leaf) -or
                (Test-Path -LiteralPath (Join-Path $Candidate "data") -PathType Container)
            )) {
                return $Candidate
            }
        }
    }

    $Base = if ($Config -and -not [string]::IsNullOrWhiteSpace($Config.BaseInstallDir)) { $Config.BaseInstallDir } else { "D:\CLI" }
    return (Join-Path $Base.TrimEnd('\') $Toolchain.FolderName)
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
    $ExePath = Join-Path $InstallDir $Toolchain.CheckExe
    return (Test-Path -LiteralPath $ExePath -PathType Leaf)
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

    $Version = ""
    $Arch    = ""
    $Asset   = ""
    if ($Installed -and (Test-Path -LiteralPath $MetaPath -PathType Leaf)) {
        try {
            $Meta = Get-Content -LiteralPath $MetaPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($Meta.version)   { $Version = [string]$Meta.version }
            if ($Meta.arch)      { $Arch    = [string]$Meta.arch }
            if ($Meta.assetName) { $Asset   = [string]$Meta.assetName }
        } catch {}
    }
    if ($Installed -and [string]::IsNullOrWhiteSpace($Version)) { $Version = "detected" }

    $BinDirs  = @($Toolchain.BinSubDirs | ForEach-Object { if ([string]::IsNullOrWhiteSpace($_) -or $_ -eq '.') { $InstallDir } else { Join-Path $InstallDir $_ } })
    $PathHits = @($BinDirs | Where-Object { Test-UserPathDirectory -Directory $_ })
    $HasReg   = Test-OfficialToolchainRegistry -Toolchain $Toolchain -InstallDir $InstallDir

    return @{
        Id         = $Toolchain.Id
        Name       = $Toolchain.Name
        InstallDir = $InstallDir
        Installed  = $Installed
        Version    = $Version
        Arch       = $Arch
        AssetName  = $Asset
        HasDataDir = (Test-Path -LiteralPath (Join-Path $InstallDir "data") -PathType Container)
        InUserPath = ($PathHits.Count -gt 0)
        HasReg     = $HasReg
    }
}

function Write-ToolchainMetadata {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [Parameter(Mandatory = $true)][string]$InstallDir,
        [Parameter(Mandatory = $true)][hashtable]$Release
    )

    $MetaPath = Join-Path $InstallDir "toolchain-portable.json"
    $Obj = [ordered]@{
        id          = $Toolchain.Id
        name        = $Toolchain.Name
        version     = $Release.Version
        arch        = $Release.Arch
        assetName   = $Release.AssetName
        downloadUrl = $Release.DownloadUrl
        archiveType = "zip"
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
        [Parameter(Mandatory = $true)][string]$InstallDir
    )

    $Map = [ordered]@{}
    if ($Toolchain.ContainsKey('PortableEnv') -and $Toolchain.PortableEnv) {
        foreach ($K in $Toolchain.PortableEnv.Keys) {
            $Map[$K] = Expand-PtmTokens -Value ([string]$Toolchain.PortableEnv[$K]) -InstallDir $InstallDir
        }
    }
    return $Map
}

function Resolve-ToolchainZip {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [string]$Version = "",
        [string]$Arch = "x64"
    )

    $Rel = & $Toolchain.Resolve -Version $Version -Arch $Arch
    Assert-PortableZipAsset -AssetName $Rel.AssetName -DownloadUrl $Rel.DownloadUrl
    return $Rel
}

function Install-PortableToolchain {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [hashtable]$Config = $null,
        [string]$TargetDir = "",
        [string]$Version = "",
        [string]$Arch = "",
        [string]$Preset = "",
        [switch]$IsUpdate,
        [switch]$SkipVerify,
        [switch]$AddContextMenu,
        [switch]$DryRun,
        [switch]$Force
    )

    if (-not $Config) { $Config = Get-ManagerConfig }
    $TcConfig   = Resolve-ToolchainConfiguration -ToolchainId $Toolchain.Id -Preset $Preset -ScriptRoot $Config.ScriptRoot
    $UseArch    = if (-not [string]::IsNullOrWhiteSpace($Arch)) { $Arch } elseif (-not [string]::IsNullOrWhiteSpace($TcConfig.Overrides.Arch)) { $TcConfig.Overrides.Arch } else { $Config.DefaultArch }
    $UseVersion = if (-not [string]::IsNullOrWhiteSpace($Version)) { $Version } elseif (-not [string]::IsNullOrWhiteSpace($TcConfig.Overrides.Version)) { $TcConfig.Overrides.Version } else { "" }
    $InstallDir = Get-ToolchainInstallDir -Toolchain $Toolchain -Config $Config -OverrideDir $TargetDir
    $Existing   = Test-ToolchainInstalled -Toolchain $Toolchain -InstallDir $InstallDir

    Write-Log "Resolving official portable .zip for $($Toolchain.Name) ($UseArch)..." "INFO"
    $Release = Resolve-ToolchainZip -Toolchain $Toolchain -Version $UseVersion -Arch $UseArch

    $ActionWord = if ($IsUpdate) { "Update" } else { "Install" }
    if ($DryRun) {
        $EnvMap = Resolve-ToolchainEnvMap -Toolchain $Toolchain -InstallDir $InstallDir
        Write-Host ""
        Write-Host "  [DRY-RUN] $ActionWord $($Toolchain.Name) v$($Release.Version) ($($Release.Arch))" -ForegroundColor Yellow
        Write-Host "    Portable ZIP : $($Release.AssetName)" -ForegroundColor DarkGray
        Write-Host "    Download URL : $($Release.DownloadUrl)" -ForegroundColor DarkGray
        Write-Host "    Checksum     : $(if ($Release.ExpectedHash) { $Release.ExpectedHash } else { '<upstream unsigned>' })" -ForegroundColor DarkGray
        Write-Host "    Install Dir  : $InstallDir (preserves data\ on update)" -ForegroundColor DarkGray
        Write-Host "    PATH Dirs    : $(($Toolchain.BinSubDirs | ForEach-Object { if ($_ -eq '.') { $InstallDir } else { Join-Path $InstallDir $_ } }) -join '; ')" -ForegroundColor DarkGray
        if ($EnvMap.Count -gt 0) {
            Write-Host "    Env Vars     : $(($EnvMap.Keys | ForEach-Object { "$_=$($EnvMap[$_])" }) -join ', ')" -ForegroundColor DarkGray
        }
        $null = Invoke-ApplyToolchainConfiguration -Toolchain $Toolchain -InstallDir $InstallDir -ResolvedConfig $TcConfig -DryRun
        return @{ Success = $true; DryRun = $true; Release = $Release; InstallDir = $InstallDir }
    }

    $ZipPath = Join-Path $env:TEMP "ptm-$($Toolchain.Id)-$($Release.Version)-$PID.zip"
    try {
        if (-not (Test-Path -LiteralPath $InstallDir)) {
            New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
        }

        $null = Invoke-FileDownloadWithProgress -Uri $Release.DownloadUrl -OutFile $ZipPath -TaskLabel "Downloading"

        $DoVerify = (-not $SkipVerify) -and ((Resolve-ConfigBool -Value $Config.VerifyChecksum) -ne $false)
        if ($DoVerify -and -not [string]::IsNullOrWhiteSpace($Release.ExpectedHash)) {
            if (-not (Test-FileChecksum -FilePath $ZipPath -ExpectedHash $Release.ExpectedHash)) {
                throw "Checksum verification failed for '$($Release.AssetName)'. Aborting."
            }
        } elseif ($DoVerify) {
            Write-Log "Upstream release for '$($Toolchain.Id)' did not publish a checksum; verified PKZIP structure." "WARN"
        }

        if ($Existing) {
            $null = Stop-ProcessesInDir -InstallDir $InstallDir
            $Preserve = if ($Toolchain.ContainsKey('PreserveNames') -and $Toolchain.PreserveNames) { $Toolchain.PreserveNames } else { @("data", "toolchain-portable.json") }
            $null = Clear-ToolchainRuntimePayload -InstallDir $InstallDir -PreserveNames $Preserve
        }

        $StripTop = if ($Toolchain.ContainsKey('StripSingleTopDir')) { [bool]$Toolchain.StripSingleTopDir } else { $true }
        $null     = Expand-ZipWithProgress -ZipPath $ZipPath -DestinationPath $InstallDir -StripSingleTopDir:$StripTop -PreserveData:([bool]$Existing) -TaskLabel "Extracting"

        $null = Ensure-ToolchainDataLayout -Toolchain $Toolchain -InstallDir $InstallDir
        Write-ToolchainMetadata -Toolchain $Toolchain -InstallDir $InstallDir -Release $Release

        # Optional toolchain-specific post-install hook (e.g. Python ensurepip, Git gitconfig, .NET NuGet.Config)
        if ($Toolchain.ContainsKey('PostInstall') -and $Toolchain.PostInstall -is [scriptblock]) {
            & $Toolchain.PostInstall -InstallDir $InstallDir -Release $Release
        }

        # Wire User PATH, Portable Env, HKCU Registry & optional Context Menu
        $null = Configure-PortableToolchain -Toolchain $Toolchain -Config $Config -TargetDir $InstallDir -Version $Release.Version -Arch $Release.Arch -Preset $Preset -AddContextMenu:$AddContextMenu

        Write-Log "$ActionWord completed: $($Toolchain.Name) v$($Release.Version) at '$InstallDir'." "SUCCESS"
        return @{ Success = $true; DryRun = $false; Release = $Release; InstallDir = $InstallDir }
    }
    finally {
        if (Test-Path -LiteralPath $ZipPath) {
            Remove-Item -LiteralPath $ZipPath -Force -ErrorAction SilentlyContinue
        }
    }
}

function Configure-PortableToolchain {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [hashtable]$Config = $null,
        [string]$TargetDir = "",
        [string]$Version = "",
        [string]$Arch = "",
        [string]$Preset = "",
        [switch]$AddContextMenu,
        [switch]$DryRun
    )

    if (-not $Config) { $Config = Get-ManagerConfig }
    $TcConfig   = Resolve-ToolchainConfiguration -ToolchainId $Toolchain.Id -Preset $Preset -ScriptRoot $Config.ScriptRoot
    $InstallDir = Get-ToolchainInstallDir -Toolchain $Toolchain -Config $Config -OverrideDir $TargetDir
    $Info       = Get-InstalledToolchainInfo -Toolchain $Toolchain -Config $Config -OverrideDir $InstallDir
    $UseVer     = if (-not [string]::IsNullOrWhiteSpace($Version)) { $Version } else { $Info.Version }
    $UseArch    = if (-not [string]::IsNullOrWhiteSpace($Arch)) { $Arch } else { $Info.Arch }
    $EnvMap     = Resolve-ToolchainEnvMap -Toolchain $Toolchain -InstallDir $InstallDir

    $DoPath   = if (-not [string]::IsNullOrWhiteSpace($TcConfig.Overrides.AutoAddPath))        { (Resolve-ConfigBool -Value $TcConfig.Overrides.AutoAddPath) -ne $false }        else { (Resolve-ConfigBool -Value $Config.AutoAddPath) -ne $false }
    $DoEnv    = if (-not [string]::IsNullOrWhiteSpace($TcConfig.Overrides.AutoSetPortableEnv)) { (Resolve-ConfigBool -Value $TcConfig.Overrides.AutoSetPortableEnv) -ne $false } else { (Resolve-ConfigBool -Value $Config.AutoSetPortableEnv) -ne $false }
    $DoReg    = if (-not [string]::IsNullOrWhiteSpace($TcConfig.Overrides.AutoAddRegistry))    { (Resolve-ConfigBool -Value $TcConfig.Overrides.AutoAddRegistry) -ne $false }    else { (Resolve-ConfigBool -Value $Config.AutoAddRegistry) -ne $false }
    $DoCtx    = $AddContextMenu -or $(if (-not [string]::IsNullOrWhiteSpace($TcConfig.Overrides.AutoAddContextMenu)) { (Resolve-ConfigBool -Value $TcConfig.Overrides.AutoAddContextMenu) -eq $true } else { (Resolve-ConfigBool -Value $Config.AutoAddContextMenu) -eq $true })

    if ($DryRun) {
        Write-Host "  [DRY-RUN] Configure $($Toolchain.Name) at '$InstallDir'" -ForegroundColor Yellow
        Write-Host "    Ensure data\ layout, User PATH=$DoPath, Official HKCU Reg=$DoReg & $($EnvMap.Count) portable env var(s)." -ForegroundColor DarkGray
        $null = Invoke-ApplyToolchainConfiguration -Toolchain $Toolchain -InstallDir $InstallDir -ResolvedConfig $TcConfig -DryRun
        return $true
    }

    $null = Ensure-ToolchainDataLayout -Toolchain $Toolchain -InstallDir $InstallDir

    if ($DoPath) {
        foreach ($Sub in $Toolchain.BinSubDirs) {
            $Dir = if ([string]::IsNullOrWhiteSpace($Sub) -or $Sub -eq '.') { $InstallDir } else { Join-Path $InstallDir $Sub }
            if (Test-Path -LiteralPath $Dir -PathType Container) {
                $null = Add-UserPathDirectory -Directory $Dir -AlsoUpdateProcessPath
            }
        }
    }

    if ($DoEnv -and $EnvMap.Count -gt 0) {
        $null = Set-ToolchainEnvMap -EnvMap $EnvMap
    }

    if ($DoReg) {
        $null = Add-OfficialToolchainRegistry -Toolchain $Toolchain -InstallDir $InstallDir -Version $UseVer -Arch $UseArch
    }

    # Apply per-toolchain opt-in profiles (profiles\<id>\*.ini) + personal config\toolchains\<id>.ini
    $null = Invoke-ApplyToolchainConfiguration -Toolchain $Toolchain -InstallDir $InstallDir -ResolvedConfig $TcConfig

    if ($DoCtx) {
        $IconPath = Join-Path $InstallDir $Toolchain.CheckExe
        $BinDir   = if ($Toolchain.BinSubDirs -and $Toolchain.BinSubDirs.Count -gt 0 -and $Toolchain.BinSubDirs[0] -ne '.') {
            Join-Path $InstallDir $Toolchain.BinSubDirs[0]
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

    $null = Remove-ToolchainRegistryForDir -ToolchainId $Toolchain.Id -InstallDir $InstallDir
    $null = Remove-UserPathEntry -TargetDir $InstallDir

    $EnvNames = if ($Toolchain.ContainsKey('PortableEnv') -and $Toolchain.PortableEnv) { @($Toolchain.PortableEnv.Keys) } else { @() }
    $FlagVars = if ($Toolchain.ContainsKey('PortableFlagEnv') -and $Toolchain.PortableFlagEnv) { $Toolchain.PortableFlagEnv } else { @{} }
    $null = Remove-ToolchainEnvVarsForDir -InstallDir $InstallDir -EnvNames $EnvNames -FlagVars $FlagVars

    if (-not $RegistryOnly) {
        $null = Stop-ProcessesInDir -InstallDir $InstallDir
        $null = Remove-FolderWithProgress -FolderPath $InstallDir
    }

    Write-Log "Uninstall completed for $($Toolchain.Name) at '$InstallDir' (RegistryOnly=$($RegistryOnly.IsPresent))." "SUCCESS"
    return $true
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
