# ==============================================================================
# Toolchain Configuration Backup & Migration Engine (Uninstall -> Reinstall)
# ==============================================================================
# Preserves a toolchain's internal configuration, SSH keys, settings, and user
# data when uninstalling EITHER a normal/system installation OR a portable one,
# storing it under backups\<id>\<timestamp>\data\ for seamless reuse on reinstall.

$SrcRoot = Split-Path -Path $PSScriptRoot -Parent
if (-not (Get-Command -Name Write-Log -ErrorAction SilentlyContinue))         { . "$SrcRoot\event\logger.ps1" }
if (-not (Get-Command -Name Get-ManagerConfig -ErrorAction SilentlyContinue)) { . "$PSScriptRoot\config.ps1" }

# Volatile caches AND toolchain-installed package/runtime directories are NEVER
# copied during config backup (prevents hangs on node_modules, venvs, extensions,
# NuGet/Go/Cargo packages). Instead, installed package names are exported to
# packages-manifest.json so they can be cleanly reinstalled after migration.
$script:ExcludedBackupDirNames = @(
    'cache', 'caches', 'temp', 'tmp', 'pip-cache', 'npm-cache', 'go-build',
    'http-cache', 'plugins-cache', 'scratch', 'global-cache', 'plugin-cache',
    'pub-cache', 'composer-cache', 'Cache', 'CachedData', 'Code Cache',
    'GPUCache', 'logs', 'Crashpad', 'wrapper',
    'node_modules', 'npm-global', 'corepack', 'venvs', 'venv', '.venv',
    'user-site', 'site-packages', '__pycache__', 'extensions', 'packages',
    'gopath', 'pkg', 'repository', 'toolchains', 'registry', 'downloads',
    'tools', 'python', 'composer', 'bun'
)

function Get-HostConfigMigrationRules {
    <#
    .SYNOPSIS
        Returns native Windows host config paths -> portable data\ relative targets
        for migrating settings/SSH/configs from a standard installation to portable.
    #>
    param([Parameter(Mandatory = $true)][string]$ToolchainId)

    $HomeDir   = $env:USERPROFILE
    $AppData   = $env:APPDATA
    $LocalData = $env:LOCALAPPDATA

    switch ($ToolchainId.ToLowerInvariant()) {
        { $_ -in @('git', 'git-busybox') } {
            return @(
                @{ Source = (Join-Path $HomeDir '.gitconfig');               TargetRel = 'gitconfig';        Kind = 'File' },
                @{ Source = (Join-Path $HomeDir '.gitignore_global');        TargetRel = 'gitignore_global'; Kind = 'File' },
                @{ Source = (Join-Path $HomeDir '.config\git\ignore');       TargetRel = 'gitignore_global'; Kind = 'File' },
                @{ Source = (Join-Path $HomeDir '.ssh');                     TargetRel = 'ssh';              Kind = 'Dir' },
                @{ Source = (Join-Path $AppData 'gnupg');                    TargetRel = 'gnupg';            Kind = 'Dir' }
            )
        }
        'gh' {
            return @(
                @{ Source = (Join-Path $AppData 'GitHub CLI');               TargetRel = 'config';           Kind = 'Dir' }
            )
        }
        'vscode' {
            return @(
                @{ Source = (Join-Path $AppData 'Code\User');                TargetRel = 'user-data\User';   Kind = 'Dir' }
            )
        }
        'vscode-insiders' {
            return @(
                @{ Source = (Join-Path $AppData 'Code - Insiders\User');     TargetRel = 'user-data\User';   Kind = 'Dir' }
            )
        }
        'vscodium' {
            return @(
                @{ Source = (Join-Path $AppData 'VSCodium\User');            TargetRel = 'user-data\User';   Kind = 'Dir' }
            )
        }
        'neovim' {
            return @(
                @{ Source = (Join-Path $LocalData 'nvim');                   TargetRel = 'config\nvim';      Kind = 'Dir' }
            )
        }
        'python' {
            return @(
                @{ Source = (Join-Path $AppData 'pip\pip.ini');              TargetRel = 'pip.ini';          Kind = 'File' },
                @{ Source = (Join-Path $HomeDir 'pip\pip.ini');              TargetRel = 'pip.ini';          Kind = 'File' }
            )
        }
        'nodejs' {
            return @(
                @{ Source = (Join-Path $HomeDir '.npmrc');                   TargetRel = 'npmrc';            Kind = 'File' }
            )
        }
        'dotnet' {
            return @(
                @{ Source = (Join-Path $AppData 'NuGet\NuGet.Config');       TargetRel = 'nuget\NuGet.Config'; Kind = 'File' }
            )
        }
        'go' {
            return @(
                @{ Source = (Join-Path $AppData 'go\env');                   TargetRel = 'env';              Kind = 'File' }
            )
        }
        'rust' {
            return @(
                @{ Source = (Join-Path $HomeDir '.cargo\config.toml');       TargetRel = 'cargo\config.toml'; Kind = 'File' },
                @{ Source = (Join-Path $HomeDir '.cargo\credentials.toml');  TargetRel = 'cargo\credentials.toml'; Kind = 'File' },
                @{ Source = (Join-Path $HomeDir '.rustup\settings.toml');    TargetRel = 'rustup\settings.toml'; Kind = 'File' }
            )
        }
        'maven' {
            return @(
                @{ Source = (Join-Path $HomeDir '.m2\settings.xml');         TargetRel = 'settings.xml';     Kind = 'File' }
            )
        }
        'gradle' {
            return @(
                @{ Source = (Join-Path $HomeDir '.gradle\gradle.properties'); TargetRel = 'gradle-user-home\gradle.properties'; Kind = 'File' },
                @{ Source = (Join-Path $HomeDir '.gradle\init.d');           TargetRel = 'gradle-user-home\init.d'; Kind = 'Dir' }
            )
        }
        'terraform' {
            return @(
                @{ Source = (Join-Path $AppData 'terraform.rc');             TargetRel = 'terraform.rc';     Kind = 'File' }
            )
        }
        'opentofu' {
            return @(
                @{ Source = (Join-Path $AppData 'tofurc');                   TargetRel = 'tofurc';           Kind = 'File' },
                @{ Source = (Join-Path $AppData 'terraform.rc');             TargetRel = 'tofurc';           Kind = 'File' }
            )
        }
        'helm' {
            return @(
                @{ Source = (Join-Path $AppData 'helm');                     TargetRel = 'config';           Kind = 'Dir' }
            )
        }
        'rclone' {
            return @(
                @{ Source = (Join-Path $AppData 'rclone\rclone.conf');       TargetRel = 'rclone.conf';      Kind = 'File' }
            )
        }
        'bat' {
            return @(
                @{ Source = (Join-Path $AppData 'bat');                      TargetRel = 'config';           Kind = 'Dir' }
            )
        }
        'starship' {
            return @(
                @{ Source = (Join-Path $HomeDir '.config\starship.toml');    TargetRel = 'config\starship.toml'; Kind = 'File' }
            )
        }
        'lazygit' {
            return @(
                @{ Source = (Join-Path $LocalData 'lazygit\config.yml');     TargetRel = 'config\config.yml'; Kind = 'File' },
                @{ Source = (Join-Path $AppData 'lazygit\config.yml');       TargetRel = 'config\config.yml'; Kind = 'File' }
            )
        }
        'uv' {
            return @(
                @{ Source = (Join-Path $AppData 'uv\uv.toml');               TargetRel = 'uv.toml';          Kind = 'File' }
            )
        }
        'bun' {
            return @(
                @{ Source = (Join-Path $HomeDir '.bunfig.toml');             TargetRel = 'bunfig.toml';      Kind = 'File' }
            )
        }
        default {
            return @()
        }
    }
}

function Copy-DirectoryFiltered {
    param(
        [Parameter(Mandatory = $true)][string]$SourceDir,
        [Parameter(Mandatory = $true)][string]$DestDir,
        [string[]]$ExcludeDirNames = $script:ExcludedBackupDirNames
    )

    $Copied = 0
    if (-not (Test-Path -LiteralPath $SourceDir -PathType Container)) { return 0 }
    if (-not (Test-Path -LiteralPath $DestDir -PathType Container)) {
        New-Item -ItemType Directory -Path $DestDir -Force | Out-Null
    }

    foreach ($Entry in (Get-ChildItem -LiteralPath $SourceDir -Force -ErrorAction SilentlyContinue)) {
        if ($Entry.PSIsContainer) {
            if ($Entry.Name -in $ExcludeDirNames) { continue }
            $Copied += Copy-DirectoryFiltered -SourceDir $Entry.FullName -DestDir (Join-Path $DestDir $Entry.Name) -ExcludeDirNames $ExcludeDirNames
        } else {
            $DestFile = Join-Path $DestDir $Entry.Name
            Copy-Item -LiteralPath $Entry.FullName -Destination $DestFile -Force -ErrorAction SilentlyContinue
            $Copied++
        }
    }
    return $Copied
}

function Export-InstalledToolchainPackages {
    <#
    .SYNOPSIS
        Captures a lightweight list of toolchain-installed packages/extensions/tools
        (never copying node_modules, venvs, extensions, or binary caches) so they
        can be cleanly reinstalled after migrating to a portable installation.
    #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [string]$SourceDir = ""
    )

    $Id   = $Toolchain.Id.ToLowerInvariant()
    $Pkgs = [System.Collections.Generic.List[string]]::new()

    $ResolveTool = {
        param([string]$RelOrName)
        if (-not [string]::IsNullOrWhiteSpace($SourceDir)) {
            $Local = Join-Path $SourceDir $RelOrName
            if (Test-Path -LiteralPath $Local -PathType Leaf) { return $Local }
        }
        $Cmd = Get-Command -Name ([System.IO.Path]::GetFileName($RelOrName)) -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($Cmd) { return $Cmd.Source }
        return $null
    }

    try {
        switch ($Id) {
            { $_ -in @('vscode', 'vscode-insiders', 'vscodium') } {
                $CliName = switch ($Id) { 'vscode-insiders' { 'bin\code-insiders.cmd' } 'vscodium' { 'bin\codium.cmd' } default { 'bin\code.cmd' } }
                $Bin = & $ResolveTool $CliName
                if ($Bin) {
                    foreach ($Line in @(& $Bin --list-extensions 2>$null)) {
                        $T = ([string]$Line).Trim()
                        if ($T -match '^[A-Za-z0-9._-]+\.[A-Za-z0-9._-]+$' -and -not $Pkgs.Contains($T)) { $Pkgs.Add($T) }
                    }
                }
            }
            'nodejs' {
                $Bin = & $ResolveTool 'npm.cmd'
                if ($Bin) {
                    $Json = (& $Bin ls -g --depth=0 --json 2>$null) -join "`n"
                    if (-not [string]::IsNullOrWhiteSpace($Json)) {
                        $Parsed = $Json | ConvertFrom-Json -AsHashtable -ErrorAction SilentlyContinue
                        if ($Parsed -and $Parsed.ContainsKey('dependencies') -and $Parsed['dependencies']) {
                            foreach ($Dep in $Parsed['dependencies'].Keys) {
                                if ($Dep -notin @('npm', 'corepack') -and -not $Pkgs.Contains($Dep)) { $Pkgs.Add($Dep) }
                            }
                        }
                    }
                }
            }
            'python' {
                $Bin = & $ResolveTool 'python.exe'
                if ($Bin) {
                    $Json = (& $Bin -m pip list --not-required --format=json 2>$null) -join "`n"
                    if (-not [string]::IsNullOrWhiteSpace($Json)) {
                        foreach ($Item in @($Json | ConvertFrom-Json -ErrorAction SilentlyContinue)) {
                            $Name = [string]$Item.name
                            if ($Name -and $Name -notin @('pip', 'setuptools', 'wheel') -and -not $Pkgs.Contains($Name)) { $Pkgs.Add($Name) }
                        }
                    }
                }
            }
            'dotnet' {
                $Bin = & $ResolveTool 'dotnet.exe'
                if ($Bin) {
                    $Lines = @(& $Bin tool list -g 2>$null)
                    foreach ($Line in ($Lines | Select-Object -Skip 2)) {
                        $Parts = ([string]$Line).Trim() -split '\s+'
                        if ($Parts.Count -ge 2 -and $Parts[0] -match '^[A-Za-z0-9._-]+$' -and -not $Pkgs.Contains($Parts[0])) {
                            $Pkgs.Add($Parts[0])
                        }
                    }
                }
            }
            'go' {
                $Bin = & $ResolveTool 'bin\go.exe'
                $GoBinDir = if (-not [string]::IsNullOrWhiteSpace($SourceDir) -and (Test-Path (Join-Path $SourceDir 'data\gopath\bin'))) {
                    Join-Path $SourceDir 'data\gopath\bin'
                } elseif (-not [string]::IsNullOrWhiteSpace($env:GOBIN) -and (Test-Path $env:GOBIN)) {
                    $env:GOBIN
                } else {
                    Join-Path $env:USERPROFILE 'go\bin'
                }
                if ($Bin -and (Test-Path -LiteralPath $GoBinDir -PathType Container)) {
                    foreach ($Exe in @(Get-ChildItem -LiteralPath $GoBinDir -Filter '*.exe' -File -ErrorAction SilentlyContinue)) {
                        $Meta = (& $Bin version -m $Exe.FullName 2>$null) -join "`n"
                        if ($Meta -match '(?m)^\s*path\s+(\S+)') {
                            $ModPath = $Matches[1].Trim()
                            if ($ModPath -match '\.' -and -not $Pkgs.Contains("$ModPath@latest")) { $Pkgs.Add("$ModPath@latest") }
                        }
                    }
                }
            }
            'rust' {
                $Bin = & $ResolveTool 'data\cargo\bin\cargo.exe'
                if (-not $Bin) { $Bin = & $ResolveTool 'cargo\bin\cargo.exe' }
                if ($Bin) {
                    foreach ($Line in @(& $Bin install --list 2>$null)) {
                        if (([string]$Line) -match '^([A-Za-z0-9_-]+)\s+v[0-9.]+:') {
                            if (-not $Pkgs.Contains($Matches[1])) { $Pkgs.Add($Matches[1]) }
                        }
                    }
                }
            }
            'gh' {
                $Bin = & $ResolveTool 'bin\gh.exe'
                if ($Bin) {
                    foreach ($Line in @(& $Bin extension list 2>$null)) {
                        if (([string]$Line) -match '([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)') {
                            if (-not $Pkgs.Contains($Matches[1])) { $Pkgs.Add($Matches[1]) }
                        }
                    }
                }
            }
            'uv' {
                $Bin = & $ResolveTool 'uv.exe'
                if ($Bin) {
                    foreach ($Line in @(& $Bin tool list 2>$null)) {
                        if (([string]$Line) -match '^([A-Za-z0-9._-]+)\s+v[0-9.]+') {
                            if (-not $Pkgs.Contains($Matches[1])) { $Pkgs.Add($Matches[1]) }
                        }
                    }
                }
            }
        }
    } catch {
        Write-Log "Skipped package inventory capture for '$Id': $_" "DEBUG"
    }

    return $Pkgs.ToArray()
}

function Invoke-ReinstallBackedUpPackages {
    <#
    .SYNOPSIS
        Cleanly reinstalls packages captured in packages-manifest.json using the
        newly installed portable toolchain's own package manager.
    #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [Parameter(Mandatory = $true)][string]$InstallDir,
        [Parameter(Mandatory = $true)][string]$BackupDir,
        [switch]$DryRun
    )

    $PkgPath = Join-Path $BackupDir "packages-manifest.json"
    if (-not (Test-Path -LiteralPath $PkgPath -PathType Leaf)) {
        return @{ Success = $false; Count = 0; Reinstalled = 0 }
    }

    $Data = Get-Content -LiteralPath $PkgPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $Pkgs = @(if ($Data.packages) { $Data.packages })
    if ($Pkgs.Count -eq 0) {
        return @{ Success = $false; Count = 0; Reinstalled = 0 }
    }

    $Id = $Toolchain.Id.ToLowerInvariant()
    if ($DryRun) {
        Write-Host "  [DRY-RUN] Reinstall $($Pkgs.Count) captured package(s) for $($Toolchain.Name): $($Pkgs -join ', ')" -ForegroundColor Yellow
        return @{ Success = $true; DryRun = $true; Count = $Pkgs.Count; Reinstalled = 0 }
    }

    Write-Log "Reinstalling $($Pkgs.Count) captured package(s) for $($Toolchain.Name)..." "INFO"
    $Ok = 0
    foreach ($Pkg in $Pkgs) {
        try {
            switch ($Id) {
                { $_ -in @('vscode', 'vscode-insiders', 'vscodium') } {
                    $Cli = switch ($Id) { 'vscode-insiders' { 'bin\code-insiders.cmd' } 'vscodium' { 'bin\codium.cmd' } default { 'bin\code.cmd' } }
                    & (Join-Path $InstallDir $Cli) --install-extension $Pkg --force 2>&1 | Out-Null
                }
                'nodejs' { & (Join-Path $InstallDir 'npm.cmd') install -g $Pkg 2>&1 | Out-Null }
                'python' { & (Join-Path $InstallDir 'python.exe') -m pip install $Pkg 2>&1 | Out-Null }
                'dotnet' { & (Join-Path $InstallDir 'dotnet.exe') tool install -g $Pkg 2>&1 | Out-Null }
                'go'     { & (Join-Path $InstallDir 'bin\go.exe') install $Pkg 2>&1 | Out-Null }
                'rust'   {
                    $CargoBin = Join-Path $InstallDir 'data\cargo\bin\cargo.exe'
                    if (-not (Test-Path -LiteralPath $CargoBin -PathType Leaf)) { $CargoBin = Join-Path $InstallDir 'cargo\bin\cargo.exe' }
                    & $CargoBin install $Pkg 2>&1 | Out-Null
                }
                'gh'     { & (Join-Path $InstallDir 'bin\gh.exe') extension install $Pkg 2>&1 | Out-Null }
                'uv'     { & (Join-Path $InstallDir 'uv.exe') tool install $Pkg 2>&1 | Out-Null }
            }
            if ($LASTEXITCODE -eq 0) { $Ok++ }
        } catch {
            Write-Log "Failed to reinstall package '$Pkg' for '$Id': $_" "WARN"
        }
    }

    Write-Log "Reinstalled $Ok/$($Pkgs.Count) package(s) for $($Toolchain.Name)." "SUCCESS"
    return @{ Success = ($Ok -gt 0); Count = $Pkgs.Count; Reinstalled = $Ok }
}

function Get-ToolchainConfigBackups {
    param(
        [Parameter(Mandatory = $true)][string]$ToolchainId,
        [hashtable]$Config = $null
    )

    if (-not $Config) { $Config = Get-ManagerConfig }
    $ToolRoot = Join-Path $Config.ScriptRoot "backups\$($ToolchainId.ToLowerInvariant())"
    if (-not (Test-Path -LiteralPath $ToolRoot -PathType Container)) { return @() }

    $List = [System.Collections.Generic.List[hashtable]]::new()
    $Dirs = @(Get-ChildItem -LiteralPath $ToolRoot -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
    foreach ($D in $Dirs) {
        $DataPath = Join-Path $D.FullName "data"
        if (-not (Test-Path -LiteralPath $DataPath -PathType Container)) { continue }
        $ManPath = Join-Path $D.FullName "backup-manifest.json"
        $Meta    = $null
        if (Test-Path -LiteralPath $ManPath -PathType Leaf) {
            try { $Meta = Get-Content -LiteralPath $ManPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch {}
        }
        $PkgPath = Join-Path $D.FullName "packages-manifest.json"
        $PkgCount = 0
        if (Test-Path -LiteralPath $PkgPath -PathType Leaf) {
            try { $Pm = Get-Content -LiteralPath $PkgPath -Raw -Encoding UTF8 | ConvertFrom-Json; $PkgCount = @($Pm.packages).Count } catch {}
        }
        $List.Add(@{
            ToolchainId   = $ToolchainId.ToLowerInvariant()
            BackupDir     = $D.FullName
            DataDir       = $DataPath
            Stamp         = $D.Name
            SourceType    = $(if ($Meta -and $Meta.sourceType) { [string]$Meta.sourceType } else { "unknown" })
            FilesCount    = $(if ($Meta -and $null -ne $Meta.filesCount) { [int]$Meta.filesCount } else { 0 })
            PackagesCount = $PkgCount
            BackedUpAt    = $(if ($Meta -and $Meta.backedUpAt) { [string]$Meta.backedUpAt } else { $D.Name })
        })
    }
    return $List.ToArray()
}

function Backup-ToolchainConfiguration {
    <#
    .SYNOPSIS
        Saves a toolchain's internal configuration (portable data\ or native host
        configs, SSH keys, user settings) into backups\<id>\<timestamp>\data\ so
        it can be reused automatically upon reinstallation.
    #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [hashtable]$Installation = $null,
        [hashtable]$Config = $null,
        [switch]$DryRun
    )

    if (-not $Config) { $Config = Get-ManagerConfig }
    $Id         = $Toolchain.Id.ToLowerInvariant()
    $Stamp      = (Get-Date).ToString("yyyyMMdd-HHmmss")
    $BackupDir  = Join-Path $Config.ScriptRoot "backups\$Id\$Stamp"
    $BackupData = Join-Path $BackupDir "data"
    $SourceType = if ($Installation -and $Installation.Type) { [string]$Installation.Type } else { "Host" }
    $SourceDir  = if ($Installation -and $Installation.InstallDir) { [string]$Installation.InstallDir } else { "" }

    $SourcesToSave = [System.Collections.Generic.List[hashtable]]::new()

    # 1. If portable (or directory has portable data\), preserve its data\ folder (excluding volatile caches)
    if (-not [string]::IsNullOrWhiteSpace($SourceDir)) {
        $PortData = Join-Path $SourceDir "data"
        if (Test-Path -LiteralPath $PortData -PathType Container) {
            $SourcesToSave.Add(@{ Source = $PortData; TargetRel = ""; Kind = "PortableData" })
        }
    }

    # 2. Check native host config locations (crucial when migrating from normal/MSI/Winget/Scoop/Choco -> portable!)
    $HostRules = @(Get-HostConfigMigrationRules -ToolchainId $Id)
    foreach ($Rule in $HostRules) {
        if ($Rule.Kind -eq 'File' -and (Test-Path -LiteralPath $Rule.Source -PathType Leaf)) {
            $SourcesToSave.Add($Rule)
        } elseif ($Rule.Kind -eq 'Dir' -and (Test-Path -LiteralPath $Rule.Source -PathType Container)) {
            $SourcesToSave.Add($Rule)
        }
    }

    $CapturedPkgs = @(Export-InstalledToolchainPackages -Toolchain $Toolchain -SourceDir $SourceDir)

    if ($SourcesToSave.Count -eq 0 -and $CapturedPkgs.Count -eq 0) {
        Write-Log "No internal configuration files or packages found to back up for '$($Toolchain.Name)'." "INFO"
        return @{ Success = $false; BackupDir = ""; FilesCopied = 0; PackagesCount = 0; Items = @() }
    }

    if ($DryRun) {
        Write-Host "  [DRY-RUN] Save configuration backup for $($Toolchain.Name) -> '$BackupDir' (excludes node_modules/venvs/caches)" -ForegroundColor Yellow
        foreach ($S in $SourcesToSave) {
            $DstPreview = if ([string]::IsNullOrWhiteSpace($S.TargetRel)) { "data\" } else { "data\$($S.TargetRel)" }
            Write-Host "    Config : $($S.Source) -> $DstPreview" -ForegroundColor DarkGray
        }
        if ($CapturedPkgs.Count -gt 0) {
            Write-Host "    Pkgs   : $($CapturedPkgs.Count) package(s) recorded for clean reinstall ($($CapturedPkgs -join ', '))" -ForegroundColor DarkGray
        }
        return @{ Success = $true; DryRun = $true; BackupDir = $BackupDir; FilesCopied = 0; PackagesCount = $CapturedPkgs.Count; Items = @($SourcesToSave) }
    }

    New-Item -ItemType Directory -Path $BackupData -Force | Out-Null
    $TotalFiles = 0
    $SavedItems = [System.Collections.Generic.List[string]]::new()

    foreach ($S in $SourcesToSave) {
        if ($S.Kind -eq 'PortableData') {
            $n = Copy-DirectoryFiltered -SourceDir $S.Source -DestDir $BackupData
            $TotalFiles += $n
            if ($n -gt 0) { $SavedItems.Add("portable-data ($n files)") }
        } elseif ($S.Kind -eq 'Dir') {
            $Dest = Join-Path $BackupData $S.TargetRel
            $n = Copy-DirectoryFiltered -SourceDir $S.Source -DestDir $Dest
            $TotalFiles += $n
            if ($n -gt 0) { $SavedItems.Add("$($S.TargetRel) ($n files)") }
        } elseif ($S.Kind -eq 'File') {
            $Dest = Join-Path $BackupData $S.TargetRel
            $Parent = Split-Path -Path $Dest -Parent
            if (-not (Test-Path -LiteralPath $Parent -PathType Container)) {
                New-Item -ItemType Directory -Path $Parent -Force | Out-Null
            }
            # Don't clobber an already-copied portable file with an older host file
            if (-not (Test-Path -LiteralPath $Dest -PathType Leaf)) {
                Copy-Item -LiteralPath $S.Source -Destination $Dest -Force -ErrorAction SilentlyContinue
                $TotalFiles++
                $SavedItems.Add($S.TargetRel)
            }
        }
    }

    $Manifest = [ordered]@{
        toolchainId    = $Id
        name           = $Toolchain.Name
        sourceType     = $SourceType
        sourceDir      = $SourceDir
        backedUpAt     = (Get-Date).ToString("o")
        filesCount     = $TotalFiles
        items          = @($SavedItems)
        sourceMappings = @($SourcesToSave | ForEach-Object {
            [ordered]@{
                source    = [string]$_.Source
                targetRel = [string]$_.TargetRel
                kind      = [string]$_.Kind
            }
        })
    }
    $Utf8 = [System.Text.UTF8Encoding]::new($false)
    [System.IO.File]::WriteAllText((Join-Path $BackupDir "backup-manifest.json"), ($Manifest | ConvertTo-Json -Depth 5) + [Environment]::NewLine, $Utf8)

    if ($CapturedPkgs.Count -gt 0) {
        $PkgManifest = [ordered]@{
            toolchainId = $Id
            capturedAt  = (Get-Date).ToString("o")
            count       = $CapturedPkgs.Count
            packages    = @($CapturedPkgs)
        }
        [System.IO.File]::WriteAllText((Join-Path $BackupDir "packages-manifest.json"), ($PkgManifest | ConvertTo-Json -Depth 4) + [Environment]::NewLine, $Utf8)
    }

    Write-Log "Saved configuration backup for '$($Toolchain.Name)' ($TotalFiles config file(s), $($CapturedPkgs.Count) package(s) for reinstall) -> '$BackupDir'." "SUCCESS"
    return @{ Success = ($TotalFiles -gt 0 -or $CapturedPkgs.Count -gt 0); BackupDir = $BackupDir; FilesCopied = $TotalFiles; PackagesCount = $CapturedPkgs.Count; Items = @($SavedItems) }
}

function Update-MigratedConfigPaths {
    <#
    .SYNOPSIS
        Rewrites embedded old installation / host config paths inside restored
        text configuration files to point to the new portable InstallDir\data\
        (handling backslash, JSON double-backslash, and forward-slash forms).
    #>
    param(
        [Parameter(Mandatory = $true)][string]$ToolchainId,
        [Parameter(Mandatory = $true)][string]$NewInstallDir,
        [string]$OldSourceDir = "",
        [object[]]$SourceMappings = @()
    )

    $CleanNew   = $NewInstallDir.Trim().Trim('"').TrimEnd('\')
    $NewDataDir = Join-Path $CleanNew "data"
    if (-not (Test-Path -LiteralPath $NewDataDir -PathType Container)) { return 0 }

    # Build ordered list of (OldPath -> NewPath) replacements, longest-first to avoid partial overlaps
    $Pairs = [System.Collections.Generic.List[hashtable]]::new()
    if (-not [string]::IsNullOrWhiteSpace($OldSourceDir)) {
        $OldClean = $OldSourceDir.Trim().Trim('"').TrimEnd('\')
        if (-not $OldClean.Equals($CleanNew, [System.StringComparison]::OrdinalIgnoreCase)) {
            $Pairs.Add(@{ Old = $OldClean; New = $CleanNew })
        }
    }
    foreach ($Map in $SourceMappings) {
        if (-not $Map -or [string]::IsNullOrWhiteSpace([string]$Map.source)) { continue }
        $OldP = ([string]$Map.source).Trim().Trim('"').TrimEnd('\')
        $Rel  = ([string]$Map.targetRel).Trim().TrimStart('\')
        $NewP = if ([string]::IsNullOrWhiteSpace($Rel)) { $NewDataDir } else { Join-Path $NewDataDir $Rel }
        if (-not $OldP.Equals($NewP, [System.StringComparison]::OrdinalIgnoreCase)) {
            $Pairs.Add(@{ Old = $OldP; New = $NewP })
        }
    }

    $SortedPairs = @($Pairs | Sort-Object { $_.Old.Length } -Descending)

    # Strictly limit rewriting to known UTF-8 text config files (never touch binary files or private keys)
    $TextExts  = @('.ini', '.json', '.jsonc', '.toml', '.yml', '.yaml', '.xml', '.rc', '.conf', '.cfg', '.properties', '.lua', '.config')
    $TextNames = @('gitconfig', 'npmrc', 'env', 'config', 'tofurc', 'ripgreprc', 'php.ini', 'pip.ini', 'NuGet.Config', 'settings.xml', 'gradle.properties')

    $UpdatedFiles = 0
    $Utf8NoBom    = [System.Text.UTF8Encoding]::new($false)

    $AllFiles = @(Get-ChildItem -LiteralPath $NewDataDir -Recurse -File -ErrorAction SilentlyContinue)
    foreach ($F in $AllFiles) {
        $ExtOk  = ($F.Extension.ToLowerInvariant() -in $TextExts)
        $NameOk = ($F.Name -in $TextNames)
        if (-not $ExtOk -and -not $NameOk) { continue }
        if ($F.Length -gt 5MB) { continue }

        $Orig = [System.IO.File]::ReadAllText($F.FullName, [System.Text.Encoding]::UTF8)
        $Curr = $Orig

        foreach ($P in $SortedPairs) {
            $OldRaw   = $P.Old
            $NewRaw   = $P.New
            $OldJson  = $OldRaw -replace '\\', '\\'
            $NewJson  = $NewRaw -replace '\\', '\\'
            $OldSlash = $OldRaw -replace '\\', '/'
            $NewSlash = $NewRaw -replace '\\', '/'

            # 1. JSON double-backslash form first (most specific)
            if ($OldJson -ne $OldRaw) {
                $Curr = [regex]::Replace($Curr, [regex]::Escape($OldJson), { param($m) $NewJson }, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            }
            # 2. Standard Windows backslash form
            $Curr = [regex]::Replace($Curr, [regex]::Escape($OldRaw), { param($m) $NewRaw }, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            # 3. Forward-slash form (Git, SSH, Terraform, Go, etc.)
            if ($OldSlash -ne $OldRaw) {
                $Curr = [regex]::Replace($Curr, [regex]::Escape($OldSlash), { param($m) $NewSlash }, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            }
        }

        # Toolchain-specific canonical path directives so portable data\ isolation stays intact
        $DataSlash = $NewDataDir -replace '\\', '/'
        switch ($ToolchainId.ToLowerInvariant()) {
            { $_ -in @('git', 'git-busybox') } {
                if ($F.Name -ieq 'gitconfig') {
                    $Curr = [regex]::Replace($Curr, '(?im)^(\s*excludesFile\s*=\s*).*$', "`${1}$DataSlash/gitignore_global")
                }
            }
            'python' {
                if ($F.Name -ieq 'pip.ini') {
                    $Curr = [regex]::Replace($Curr, '(?im)^(\s*cache-dir\s*=\s*).*$', "`${1}$NewDataDir\pip-cache")
                }
            }
            'nodejs' {
                if ($F.Name -ieq 'npmrc') {
                    $Curr = [regex]::Replace($Curr, '(?im)^(\s*prefix\s*=\s*).*$', "`${1}$NewDataDir\npm-global")
                    $Curr = [regex]::Replace($Curr, '(?im)^(\s*cache\s*=\s*).*$', "`${1}$NewDataDir\npm-cache")
                }
            }
            'dotnet' {
                if ($F.Name -ieq 'NuGet.Config') {
                    $Curr = [regex]::Replace($Curr, '(?i)(<add\s+key="globalPackagesFolder"\s+value=")[^"]*(")', "`${1}$NewDataDir\nuget\packages`${2}")
                }
            }
            'go' {
                if ($F.Name -ieq 'env') {
                    $Curr = [regex]::Replace($Curr, '(?im)^(GOPATH=).*$', "`${1}$NewDataDir\gopath")
                    $Curr = [regex]::Replace($Curr, '(?im)^(GOBIN=).*$', "`${1}$NewDataDir\gopath\bin")
                    $Curr = [regex]::Replace($Curr, '(?im)^(GOMODCACHE=).*$', "`${1}$NewDataDir\pkg\mod")
                    $Curr = [regex]::Replace($Curr, '(?im)^(GOCACHE=).*$', "`${1}$NewDataDir\go-build")
                    $Curr = [regex]::Replace($Curr, '(?im)^(GOTMPDIR=).*$', "`${1}$NewDataDir\tmp")
                    $Curr = [regex]::Replace($Curr, '(?im)^(GOTELEMETRYDIR=).*$', "`${1}$NewDataDir\telemetry")
                }
            }
            { $_ -in @('terraform', 'opentofu') } {
                if ($F.Name -in @('terraform.rc', 'tofurc')) {
                    $Curr = [regex]::Replace($Curr, '(?im)^(\s*plugin_cache_dir\s*=\s*).*$', "`${1}`"$DataSlash/plugin-cache`"")
                }
            }
        }

        if ($Curr -ne $Orig) {
            [System.IO.File]::WriteAllText($F.FullName, $Curr, $Utf8NoBom)
            $UpdatedFiles++
            Write-Log "Remapped migrated paths in '$($F.FullName)'." "DEBUG"
        }
    }

    if ($UpdatedFiles -gt 0) {
        Write-Log "Updated embedded paths in $UpdatedFiles migrated config file(s) for '$ToolchainId'." "SUCCESS"
    }
    return $UpdatedFiles
}

function Restore-ToolchainConfigurationBackup {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [Parameter(Mandatory = $true)][string]$InstallDir,
        [hashtable]$Config = $null,
        [string]$BackupDir = "",
        [string]$InstallMode = "portable",
        [switch]$DryRun
    )

    if (-not $Config) { $Config = Get-ManagerConfig }
    $Chosen = $null
    if (-not [string]::IsNullOrWhiteSpace($BackupDir) -and (Test-Path -LiteralPath (Join-Path $BackupDir "data") -PathType Container)) {
        $Chosen = @{ BackupDir = $BackupDir; DataDir = (Join-Path $BackupDir "data"); Stamp = (Split-Path $BackupDir -Leaf) }
    } else {
        $AllBackups = @(Get-ToolchainConfigBackups -ToolchainId $Toolchain.Id -Config $Config)
        if ($AllBackups.Count -gt 0) { $Chosen = $AllBackups[0] }
    }

    if (-not $Chosen) {
        Write-Log "No saved configuration backup found for '$($Toolchain.Id)'." "INFO"
        return @{ Success = $false; FilesRestored = 0; RemappedFiles = 0; BackupDir = "" }
    }

    $IsStd = ($InstallMode -ieq "standard")
    $TargetData = Join-Path $InstallDir "data"
    if ($DryRun) {
        $DstLabel = if ($IsStd) { "native host config location(s) (Standard mode)" } else { "'$TargetData' (with embedded path remapping)" }
        Write-Host "  [DRY-RUN] Restore saved config backup '$($Chosen.Stamp)' -> $DstLabel" -ForegroundColor Yellow
        return @{ Success = $true; DryRun = $true; FilesRestored = 0; RemappedFiles = 0; BackupDir = $Chosen.BackupDir }
    }

    if ($IsStd) {
        $Rules = @(Get-HostConfigMigrationRules -ToolchainId $Toolchain.Id)
        $SeenRel = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $Count = 0
        foreach ($Rule in $Rules) {
            if ($SeenRel.Contains($Rule.TargetRel)) { continue }
            $SrcItem = Join-Path $Chosen.DataDir $Rule.TargetRel
            if ($Rule.Kind -eq 'Dir' -and (Test-Path -LiteralPath $SrcItem -PathType Container)) {
                $Count += Copy-DirectoryFiltered -SourceDir $SrcItem -DestDir $Rule.Source -ExcludeDirNames @()
                $null = $SeenRel.Add($Rule.TargetRel)
            } elseif ($Rule.Kind -eq 'File' -and (Test-Path -LiteralPath $SrcItem -PathType Leaf)) {
                $DstFile = if ($Toolchain.Id -ieq 'rust') { Join-Path $InstallDir $Rule.TargetRel } else { $Rule.Source }
                $Parent = Split-Path -Path $DstFile -Parent
                if (-not [string]::IsNullOrWhiteSpace($Parent) -and -not (Test-Path -LiteralPath $Parent -PathType Container)) {
                    New-Item -ItemType Directory -Path $Parent -Force | Out-Null
                }
                Copy-Item -LiteralPath $SrcItem -Destination $DstFile -Force -ErrorAction SilentlyContinue
                $Count++
                $null = $SeenRel.Add($Rule.TargetRel)
            }
        }
        Write-Log "Restored $Count saved configuration file(s) from backup '$($Chosen.Stamp)' into Standard host config location(s)." "SUCCESS"
        return @{ Success = ($Count -gt 0); FilesRestored = $Count; RemappedFiles = 0; BackupDir = $Chosen.BackupDir }
    }

    $Count = Copy-DirectoryFiltered -SourceDir $Chosen.DataDir -DestDir $TargetData -ExcludeDirNames @()

    $OldSrcDir = ""
    $Mappings  = @()
    $ManPath   = Join-Path $Chosen.BackupDir "backup-manifest.json"
    if (Test-Path -LiteralPath $ManPath -PathType Leaf) {
        try {
            $Meta = Get-Content -LiteralPath $ManPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($Meta.PSObject.Properties['sourceDir'] -and $Meta.sourceDir) { $OldSrcDir = [string]$Meta.sourceDir }
            if ($Meta.PSObject.Properties['sourceMappings'] -and $Meta.sourceMappings) { $Mappings = @($Meta.sourceMappings) }
        } catch {}
    }

    $Remapped = Update-MigratedConfigPaths -ToolchainId $Toolchain.Id -NewInstallDir $InstallDir -OldSourceDir $OldSrcDir -SourceMappings $Mappings
    Write-Log "Restored $Count saved configuration file(s) from backup '$($Chosen.Stamp)' into '$TargetData' ($Remapped config path(s) updated)." "SUCCESS"
    return @{ Success = ($Count -gt 0); FilesRestored = $Count; RemappedFiles = $Remapped; BackupDir = $Chosen.BackupDir }
}
