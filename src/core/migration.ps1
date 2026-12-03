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
        'php' {
            return @(
                @{ Source = (Join-Path $AppData 'Composer\composer.json');   TargetRel = 'composer\composer.json'; Kind = 'File' },
                @{ Source = (Join-Path $AppData 'Composer\config.json');     TargetRel = 'composer\config.json';   Kind = 'File' },
                @{ Source = (Join-Path $AppData 'Composer\auth.json');       TargetRel = 'composer\auth.json';     Kind = 'File' }
            )
        }
        'ruby' {
            return @(
                @{ Source = (Join-Path $HomeDir '.gemrc');                   TargetRel = 'gemrc';            Kind = 'File' },
                @{ Source = (Join-Path $HomeDir '.bundle\config');           TargetRel = 'bundle\config';    Kind = 'File' }
            )
        }
        'deno' {
            return @(
                @{ Source = (Join-Path $HomeDir '.deno\credentials.json');   TargetRel = 'credentials.json'; Kind = 'File' },
                @{ Source = (Join-Path $AppData 'deno');                     TargetRel = 'config';           Kind = 'Dir' }
            )
        }
        'flutter' {
            return @(
                @{ Source = (Join-Path $AppData '.flutter');                 TargetRel = 'config\.flutter';          Kind = 'File' },
                @{ Source = (Join-Path $AppData '.flutter_settings');        TargetRel = 'config\.flutter_settings'; Kind = 'File' },
                @{ Source = (Join-Path $LocalData 'Pub\Cache\credentials.json'); TargetRel = 'pub-cache\credentials.json'; Kind = 'File' }
            )
        }
        'android-sdk' {
            return @(
                @{ Source = (Join-Path $HomeDir '.android\repositories.cfg'); TargetRel = 'android-home\repositories.cfg'; Kind = 'File' },
                @{ Source = (Join-Path $HomeDir '.android\androidtool.cfg');  TargetRel = 'android-home\androidtool.cfg';  Kind = 'File' },
                @{ Source = (Join-Path $HomeDir '.android\adbkey');           TargetRel = 'android-home\adbkey';           Kind = 'File' },
                @{ Source = (Join-Path $HomeDir '.android\adbkey.pub');       TargetRel = 'android-home\adbkey.pub';       Kind = 'File' }
            )
        }
        'java' {
            return @(
                @{ Source = (Join-Path $HomeDir '.java\.userPrefs');         TargetRel = 'prefs';            Kind = 'Dir' }
            )
        }
        'ripgrep' {
            return @(
                @{ Source = (Join-Path $HomeDir '.ripgreprc');               TargetRel = 'ripgreprc';        Kind = 'File' },
                @{ Source = (Join-Path $AppData 'ripgrep\ripgreprc');        TargetRel = 'ripgreprc';        Kind = 'File' }
            )
        }
        'fd' {
            return @(
                @{ Source = (Join-Path $HomeDir '.fdignore');                TargetRel = 'fdignore';         Kind = 'File' },
                @{ Source = (Join-Path $AppData 'fd\ignore');                TargetRel = 'ignore';           Kind = 'File' }
            )
        }
        'zoxide' {
            return @(
                @{ Source = (Join-Path $LocalData 'zoxide');                 TargetRel = 'db';               Kind = 'Dir' }
            )
        }
        'ffmpeg' {
            return @(
                @{ Source = (Join-Path $HomeDir '.ffmpeg');                  TargetRel = 'presets';          Kind = 'Dir' }
            )
        }
        'postgresql' {
            return @(
                @{ Source = (Join-Path $AppData 'postgresql\pgpass.conf');   TargetRel = 'pgpass.conf';      Kind = 'File' },
                @{ Source = (Join-Path $AppData 'postgresql\pg_service.conf'); TargetRel = 'pg_service.conf'; Kind = 'File' }
            )
        }
        'mariadb' {
            return @(
                @{ Source = (Join-Path $AppData 'MySQL\.my.ini');            TargetRel = 'my.ini';           Kind = 'File' },
                @{ Source = (Join-Path $HomeDir '.my.cnf');                  TargetRel = 'my.ini';           Kind = 'File' }
            )
        }
        'sqlite' {
            return @(
                @{ Source = (Join-Path $HomeDir '.sqliterc');                TargetRel = 'sqliterc';         Kind = 'File' }
            )
        }
        'duckdb' {
            return @(
                @{ Source = (Join-Path $HomeDir '.duckdbrc');                TargetRel = 'duckdbrc';         Kind = 'File' }
            )
        }
        'ollama' {
            return @(
                @{ Source = (Join-Path $HomeDir '.ollama\config.json');      TargetRel = 'config.json';      Kind = 'File' },
                @{ Source = (Join-Path $HomeDir '.ollama\id_ed25519');       TargetRel = 'id_ed25519';       Kind = 'File' },
                @{ Source = (Join-Path $HomeDir '.ollama\id_ed25519.pub');   TargetRel = 'id_ed25519.pub';   Kind = 'File' }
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
        [string[]]$ExcludeDirNames = $script:ExcludedBackupDirNames,
        [switch]$MergeExisting
    )

    $Copied = 0
    if (-not (Test-Path -LiteralPath $SourceDir -PathType Container)) { return 0 }
    if (-not (Test-Path -LiteralPath $DestDir -PathType Container)) {
        New-Item -ItemType Directory -Path $DestDir -Force | Out-Null
    }

    foreach ($Entry in (Get-ChildItem -LiteralPath $SourceDir -Force -ErrorAction SilentlyContinue)) {
        if ($Entry.PSIsContainer) {
            if ($Entry.Name -in $ExcludeDirNames) { continue }
            $Copied += Copy-DirectoryFiltered -SourceDir $Entry.FullName -DestDir (Join-Path $DestDir $Entry.Name) -ExcludeDirNames $ExcludeDirNames -MergeExisting:$MergeExisting
        } else {
            $DestFile = Join-Path $DestDir $Entry.Name
            if ($MergeExisting -and (Test-Path -LiteralPath $DestFile -PathType Leaf)) {
                if (Merge-MigratedConfigFile -DestFile $DestFile -SrcFile $Entry.FullName) { $Copied++ }
            } else {
                Copy-Item -LiteralPath $Entry.FullName -Destination $DestFile -Force -ErrorAction SilentlyContinue
                $Copied++
            }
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
            'ruby' {
                $Bin = & $ResolveTool 'bin\gem.cmd'
                if (-not $Bin) { $Bin = & $ResolveTool 'bin\gem.bat' }
                if ($Bin) {
                    foreach ($Line in @(& $Bin list --no-versions 2>$null)) {
                        $T = ([string]$Line).Trim()
                        if ($T -match '^[A-Za-z0-9._-]+$' -and -not $Pkgs.Contains($T)) { $Pkgs.Add($T) }
                    }
                }
            }
            'bun' {
                $Bin = & $ResolveTool 'bun.exe'
                if ($Bin) {
                    foreach ($Line in @(& $Bin pm ls -g 2>$null)) {
                        if (([string]$Line) -match '[├└]──\s*([^\s@]+)@') {
                            $PkgName = $Matches[1].Trim()
                            if ($PkgName -and -not $Pkgs.Contains($PkgName)) { $Pkgs.Add($PkgName) }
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
                'ruby'   {
                    $GemBin = Join-Path $InstallDir 'bin\gem.cmd'
                    if (-not (Test-Path -LiteralPath $GemBin -PathType Leaf)) { $GemBin = Join-Path $InstallDir 'bin\gem.bat' }
                    & $GemBin install $Pkg 2>&1 | Out-Null
                }
                'bun'    { & (Join-Path $InstallDir 'bun.exe') add -g $Pkg 2>&1 | Out-Null }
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

function Merge-JsonDictionaryMissingFields {
    param(
        [Parameter(Mandatory = $true)][System.Collections.IDictionary]$Target,
        [Parameter(Mandatory = $true)][System.Collections.IDictionary]$Source
    )

    $Changed = $false
    foreach ($Key in $Source.Keys) {
        if (-not $Target.Contains($Key)) {
            $Target[$Key] = $Source[$Key]
            $Changed = $true
        } elseif (($Target[$Key] -is [System.Collections.IDictionary]) -and ($Source[$Key] -is [System.Collections.IDictionary])) {
            if (Merge-JsonDictionaryMissingFields -Target $Target[$Key] -Source $Source[$Key]) {
                $Changed = $true
            }
        }
    }
    return $Changed
}

function Merge-IniSectionsAndKeys {
    <#
    .SYNOPSIS
        Merges missing [section] blocks and missing key=value entries within matching
        sections from SrcFile into DestFile without overwriting existing DestFile keys.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$DestFile,
        [Parameter(Mandatory = $true)][string]$SrcFile
    )

    if (-not (Test-Path -LiteralPath $SrcFile -PathType Leaf)) { return $false }
    if (-not (Test-Path -LiteralPath $DestFile -PathType Leaf)) {
        Copy-Item -LiteralPath $SrcFile -Destination $DestFile -Force
        return $true
    }

    $DestRaw = [System.IO.File]::ReadAllText($DestFile, [System.Text.Encoding]::UTF8)
    $SrcRaw  = [System.IO.File]::ReadAllText($SrcFile,  [System.Text.Encoding]::UTF8)

    $ParseIni = {
        param([string]$Text)
        $Preamble = [System.Collections.Generic.List[string]]::new()
        $Sections = [System.Collections.Generic.List[hashtable]]::new()
        $ByName   = @{}
        $Cur      = $null
        foreach ($Line in ($Text -split "`r?`n")) {
            if ($Line -match '^\s*\[([^\]]+)\]\s*$') {
                $Hdr = $Matches[1].Trim()
                $Cur = @{ Header = $Hdr; Lines = [System.Collections.Generic.List[string]]::new(); Keys = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase) }
                $Sections.Add($Cur)
                $ByName[$Hdr.ToLowerInvariant()] = $Cur
            } elseif ($null -ne $Cur) {
                $Cur.Lines.Add($Line)
                if ($Line -match '^\s*([^;#=\s][^=]*?)\s*=') {
                    $null = $Cur.Keys.Add($Matches[1].Trim())
                }
            } else {
                $Preamble.Add($Line)
            }
        }
        return @{ Preamble = $Preamble; Sections = $Sections; ByName = $ByName }
    }

    $D = & $ParseIni $DestRaw
    $S = & $ParseIni $SrcRaw
    $Changed = $false

    foreach ($Ss in $S.Sections) {
        $KeyLow = $Ss.Header.ToLowerInvariant()
        if ($D.ByName.ContainsKey($KeyLow)) {
            $Ds = $D.ByName[$KeyLow]
            foreach ($Line in $Ss.Lines) {
                if ($Line -match '^\s*([^;#=\s][^=]*?)\s*=') {
                    $KName = $Matches[1].Trim()
                    if (-not $Ds.Keys.Contains($KName)) {
                        $Ds.Lines.Add($Line)
                        $null = $Ds.Keys.Add($KName)
                        $Changed = $true
                    }
                }
            }
        } else {
            $NewSec = @{ Header = $Ss.Header; Lines = [System.Collections.Generic.List[string]]::new(); Keys = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase) }
            foreach ($Line in $Ss.Lines) { $NewSec.Lines.Add($Line) }
            $D.Sections.Add($NewSec)
            $D.ByName[$KeyLow] = $NewSec
            $Changed = $true
        }
    }

    if (-not $Changed) { return $false }

    $Out = [System.Collections.Generic.List[string]]::new()
    $PreText = ($D.Preamble -join [Environment]::NewLine).TrimEnd()
    if (-not [string]::IsNullOrWhiteSpace($PreText)) { $Out.Add($PreText) }
    foreach ($Sec in $D.Sections) {
        $Body = ($Sec.Lines -join [Environment]::NewLine).TrimEnd()
        $Out.Add("[$($Sec.Header)]$([Environment]::NewLine)$Body")
    }

    $Utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    [System.IO.File]::WriteAllText($DestFile, ($Out -join ([Environment]::NewLine + [Environment]::NewLine)) + [Environment]::NewLine, $Utf8NoBom)
    return $true
}

function Merge-GitConfigMissingSections {
    param(
        [Parameter(Mandatory = $true)][string]$PortableGitConfigPath,
        [Parameter(Mandatory = $true)][string]$HostGitConfigPath
    )
    return (Merge-IniSectionsAndKeys -DestFile $PortableGitConfigPath -SrcFile $HostGitConfigPath)
}

function Merge-XmlMissingElements {
    param(
        [Parameter(Mandatory = $true)][string]$DestFile,
        [Parameter(Mandatory = $true)][string]$SrcFile
    )

    try {
        [xml]$DestXml = [System.IO.File]::ReadAllText($DestFile, [System.Text.Encoding]::UTF8)
        [xml]$SrcXml  = [System.IO.File]::ReadAllText($SrcFile,  [System.Text.Encoding]::UTF8)
    } catch { return $false }

    $DRoot = $DestXml.DocumentElement
    $SRoot = $SrcXml.DocumentElement
    if (-not $DRoot -or -not $SRoot -or $DRoot.Name -ine $SRoot.Name) { return $false }

    $Changed = $false
    foreach ($SChild in $SRoot.ChildNodes) {
        if ($SChild.NodeType -ne [System.Xml.XmlNodeType]::Element) { continue }
        $DMatch = $null
        foreach ($DC in $DRoot.ChildNodes) {
            if ($DC.NodeType -eq [System.Xml.XmlNodeType]::Element -and $DC.Name -eq $SChild.Name) { $DMatch = $DC; break }
        }
        if (-not $DMatch) {
            [void]$DRoot.AppendChild($DestXml.ImportNode($SChild, $true))
            $Changed = $true
        } else {
            foreach ($SSub in $SChild.ChildNodes) {
                if ($SSub.NodeType -ne [System.Xml.XmlNodeType]::Element) { continue }
                $KeyAttr = $SSub.GetAttribute('key')
                $Already = $false
                foreach ($DSub in $DMatch.ChildNodes) {
                    if ($DSub.NodeType -ne [System.Xml.XmlNodeType]::Element) { continue }
                    if ($KeyAttr) {
                        if ($DSub.Name -eq $SSub.Name -and $DSub.GetAttribute('key') -ieq $KeyAttr) { $Already = $true; break }
                    } elseif ($DSub.OuterXml -eq $SSub.OuterXml) {
                        $Already = $true; break
                    }
                }
                if (-not $Already) {
                    [void]$DMatch.AppendChild($DestXml.ImportNode($SSub, $true))
                    $Changed = $true
                }
            }
        }
    }

    if (-not $Changed) { return $false }
    $Settings = [System.Xml.XmlWriterSettings]::new()
    $Settings.Indent = $true
    $Settings.Encoding = [System.Text.UTF8Encoding]::new($false)
    $Writer = [System.Xml.XmlWriter]::Create($DestFile, $Settings)
    try { $DestXml.Save($Writer) } finally { $Writer.Dispose() }
    return $true
}

function Merge-FlatKeyValueMissingFields {
    param(
        [Parameter(Mandatory = $true)][string]$DestFile,
        [Parameter(Mandatory = $true)][string]$SrcFile
    )

    $DestRaw  = [System.IO.File]::ReadAllText($DestFile, [System.Text.Encoding]::UTF8)
    $SrcRaw   = [System.IO.File]::ReadAllText($SrcFile,  [System.Text.Encoding]::UTF8)
    $SeenKeys = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $Out      = [System.Collections.Generic.List[string]]::new()

    foreach ($Line in ($DestRaw -split "`r?`n")) {
        $Out.Add($Line)
        $T = $Line.Trim()
        if ($T -and -not ($T.StartsWith('#') -or $T.StartsWith(';'))) {
            if ($T -match '^([^=:\s]+)\s*[=:]') { $null = $SeenKeys.Add($Matches[1].Trim()) }
            else { $null = $SeenKeys.Add($T) }
        }
    }

    $Changed = $false
    foreach ($Line in ($SrcRaw -split "`r?`n")) {
        $T = $Line.Trim()
        if ([string]::IsNullOrWhiteSpace($T) -or $T.StartsWith('#') -or $T.StartsWith(';')) { continue }
        $Key = if ($T -match '^([^=:\s]+)\s*[=:]') { $Matches[1].Trim() } else { $T }
        if (-not $SeenKeys.Contains($Key)) {
            $Out.Add($Line)
            $null = $SeenKeys.Add($Key)
            $Changed = $true
        }
    }

    if (-not $Changed) { return $false }
    $Utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    [System.IO.File]::WriteAllText($DestFile, (($Out -join [Environment]::NewLine).TrimEnd() + [Environment]::NewLine), $Utf8NoBom)
    return $true
}

function Merge-MigratedConfigFile {
    <#
    .SYNOPSIS
        Merges missing keys/sections from an incoming config file (host or backup)
        into an existing destination config across JSON, INI/TOML, XML, YAML, and KV formats.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$DestFile,
        [Parameter(Mandatory = $true)][string]$SrcFile
    )

    if (-not (Test-Path -LiteralPath $SrcFile -PathType Leaf)) { return $false }
    if (-not (Test-Path -LiteralPath $DestFile -PathType Leaf)) {
        $Parent = Split-Path -Path $DestFile -Parent
        if (-not [string]::IsNullOrWhiteSpace($Parent) -and -not (Test-Path -LiteralPath $Parent -PathType Container)) {
            New-Item -ItemType Directory -Path $Parent -Force | Out-Null
        }
        Copy-Item -LiteralPath $SrcFile -Destination $DestFile -Force -ErrorAction SilentlyContinue
        return $true
    }

    $Ext  = [System.IO.Path]::GetExtension($DestFile).ToLowerInvariant()
    $Name = [System.IO.Path]::GetFileName($DestFile)

    if ($Ext -in @('.json', '.jsonc')) {
        try {
            $DestRaw = [System.IO.File]::ReadAllText($DestFile, [System.Text.Encoding]::UTF8)
            $SrcRaw  = [System.IO.File]::ReadAllText($SrcFile,  [System.Text.Encoding]::UTF8)
            $StripComments = {
                param([string]$Txt)
                return ([regex]::Replace($Txt, '(?m)^\s*//.*$', ''))
            }
            $DObj = (& $StripComments $DestRaw) | ConvertFrom-Json -AsHashtable -ErrorAction Stop
            $SObj = (& $StripComments $SrcRaw)  | ConvertFrom-Json -AsHashtable -ErrorAction Stop
            if (($DObj -is [System.Collections.IDictionary]) -and ($SObj -is [System.Collections.IDictionary])) {
                if (Merge-JsonDictionaryMissingFields -Target $DObj -Source $SObj) {
                    $Utf8NoBom = [System.Text.UTF8Encoding]::new($false)
                    [System.IO.File]::WriteAllText($DestFile, (($DObj | ConvertTo-Json -Depth 12) + [Environment]::NewLine), $Utf8NoBom)
                    return $true
                }
            }
        } catch {}
        return $false
    }

    if ($Ext -in @('.ini', '.toml', '.conf', '.cfg') -or $Name -in @('gitconfig', 'php.ini', 'pip.ini', 'rclone.conf', 'uv.toml', 'bunfig.toml', 'starship.toml')) {
        return (Merge-IniSectionsAndKeys -DestFile $DestFile -SrcFile $SrcFile)
    }

    if ($Ext -in @('.xml', '.config') -or $Name -in @('NuGet.Config', 'settings.xml')) {
        return (Merge-XmlMissingElements -DestFile $DestFile -SrcFile $SrcFile)
    }

    if ($Ext -in @('.properties', '.rc') -or $Name -in @('npmrc', 'env', 'gradle.properties', 'ripgreprc', 'gitignore_global', 'terraform.rc', 'tofurc')) {
        return (Merge-FlatKeyValueMissingFields -DestFile $DestFile -SrcFile $SrcFile)
    }

    if ($Ext -in @('.yml', '.yaml')) {
        $DestRaw = [System.IO.File]::ReadAllText($DestFile, [System.Text.Encoding]::UTF8)
        if ([string]::IsNullOrWhiteSpace($DestRaw)) {
            Copy-Item -LiteralPath $SrcFile -Destination $DestFile -Force
            return $true
        }
        return (Merge-FlatKeyValueMissingFields -DestFile $DestFile -SrcFile $SrcFile)
    }

    return $false
}

function Protect-PortableSshPrivateKeys {
    <#
    .SYNOPSIS
        Locks down NTFS ACLs on restored SSH private keys under data\ssh\ so
        OpenSSH/Git on non-profile drives (e.g. D:\tools\Git\data\ssh) does not
        reject keys due to inherited Authenticated Users / Users permissions.
    #>
    param([Parameter(Mandatory = $true)][string]$SshDir)

    if (-not (Test-Path -LiteralPath $SshDir -PathType Container)) { return 0 }

    $Protected = 0
    $MeSid     = [System.Security.Principal.WindowsIdentity]::GetCurrent().User
    $SystemSid = [System.Security.Principal.SecurityIdentifier]::new([System.Security.Principal.WellKnownSidType]::LocalSystemSid, $null)
    $AdminSid  = [System.Security.Principal.SecurityIdentifier]::new([System.Security.Principal.WellKnownSidType]::BuiltinAdministratorsSid, $null)
    $PublicNames = @('known_hosts', 'known_hosts.old', 'allowed_signers', 'config')

    foreach ($F in @(Get-ChildItem -LiteralPath $SshDir -File -ErrorAction SilentlyContinue)) {
        if ($F.Extension -ieq '.pub' -or $F.Name -in $PublicNames) { continue }
        try {
            $Acl = [System.Security.AccessControl.FileSecurity]::new()
            $Acl.SetAccessRuleProtection($true, $false)
            foreach ($Sid in @($MeSid, $SystemSid, $AdminSid)) {
                $Rule = [System.Security.AccessControl.FileSystemAccessRule]::new(
                    $Sid,
                    [System.Security.AccessControl.FileSystemRights]::FullControl,
                    [System.Security.AccessControl.AccessControlType]::Allow
                )
                $Acl.AddAccessRule($Rule)
            }
            [System.IO.FileSystemAclExtensions]::SetAccessControl($F, $Acl)
            $Protected++
        } catch {
            Write-Log "Could not restrict ACL on SSH private key '$($F.FullName)': $_" "WARN"
        }
    }

    if ($Protected -gt 0) {
        Write-Log "Restricted NTFS permissions on $Protected portable SSH private key(s) in '$SshDir'." "SUCCESS"
    }
    return $Protected
}

function Backup-ToolchainConfiguration {
    <#
    .SYNOPSIS
        Saves a toolchain's internal configuration (portable data\ across any discovered
        installations + native host configs, SSH keys, user settings) into
        backups\<id>\<timestamp>\data\ so it can be reused and merged on reinstall.
    #>
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [hashtable]$Installation = $null,
        [hashtable[]]$Installations = @(),
        [hashtable]$Config = $null,
        [switch]$DryRun
    )

    if (-not $Config) { $Config = Get-ManagerConfig }
    $Id         = $Toolchain.Id.ToLowerInvariant()
    $Stamp      = (Get-Date).ToString("yyyyMMdd-HHmmss")
    $BackupDir  = Join-Path $Config.ScriptRoot "backups\$Id\$Stamp"
    $BackupData = Join-Path $BackupDir "data"

    $AllInsts = [System.Collections.Generic.List[hashtable]]::new()
    if ($Installation) { $AllInsts.Add($Installation) }
    foreach ($Extra in @($Installations)) {
        if ($Extra -and -not $AllInsts.Contains($Extra)) { $AllInsts.Add($Extra) }
    }

    $SourceType = if ($AllInsts.Count -gt 0 -and $AllInsts[0].Type) { [string]$AllInsts[0].Type } else { "Host" }
    $SourceDir  = if ($AllInsts.Count -gt 0 -and $AllInsts[0].InstallDir) { [string]$AllInsts[0].InstallDir } else { "" }

    $SourcesToSave = [System.Collections.Generic.List[hashtable]]::new()
    $SeenDataDirs  = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

    # 1. Preserve portable data\ from ALL discovered installations (excluding volatile caches)
    foreach ($Inst in $AllInsts) {
        $Dir = if ($Inst.InstallDir) { [string]$Inst.InstallDir } else { "" }
        if ([string]::IsNullOrWhiteSpace($Dir)) { continue }
        $PortData = Join-Path $Dir "data"
        if ((Test-Path -LiteralPath $PortData -PathType Container) -and $SeenDataDirs.Add($PortData.TrimEnd('\'))) {
            $SourcesToSave.Add(@{ Source = $PortData; TargetRel = ""; Kind = "PortableData" })
        }
    }

    # 2. Check native host config locations (merged cleanly onto any portable data!)
    $HostRules = @(Get-HostConfigMigrationRules -ToolchainId $Id)
    foreach ($Rule in $HostRules) {
        if ($Rule.Kind -eq 'File' -and (Test-Path -LiteralPath $Rule.Source -PathType Leaf)) {
            $SourcesToSave.Add($Rule)
        } elseif ($Rule.Kind -eq 'Dir' -and (Test-Path -LiteralPath $Rule.Source -PathType Container)) {
            $SourcesToSave.Add($Rule)
        }
    }

    $PkgSet = [System.Collections.Generic.List[string]]::new()
    if ($AllInsts.Count -gt 0) {
        foreach ($Inst in $AllInsts) {
            $Dir = if ($Inst.InstallDir) { [string]$Inst.InstallDir } else { "" }
            foreach ($P in @(Export-InstalledToolchainPackages -Toolchain $Toolchain -SourceDir $Dir)) {
                if (-not $PkgSet.Contains($P)) { $PkgSet.Add($P) }
            }
        }
    } else {
        foreach ($P in @(Export-InstalledToolchainPackages -Toolchain $Toolchain -SourceDir "")) {
            if (-not $PkgSet.Contains($P)) { $PkgSet.Add($P) }
        }
    }
    $CapturedPkgs = $PkgSet.ToArray()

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
            $n = Copy-DirectoryFiltered -SourceDir $S.Source -DestDir $BackupData -MergeExisting
            $TotalFiles += $n
            if ($n -gt 0) { $SavedItems.Add("portable-data ($n files)") }
        } elseif ($S.Kind -eq 'Dir') {
            $Dest = Join-Path $BackupData $S.TargetRel
            $n = Copy-DirectoryFiltered -SourceDir $S.Source -DestDir $Dest -MergeExisting
            $TotalFiles += $n
            if ($n -gt 0) { $SavedItems.Add("$($S.TargetRel) ($n files)") }
        } elseif ($S.Kind -eq 'File') {
            $Dest = Join-Path $BackupData $S.TargetRel
            if (Merge-MigratedConfigFile -DestFile $Dest -SrcFile $S.Source) {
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

function Resolve-MigratedSiblingToolPath {
    param(
        [Parameter(Mandatory = $true)][string]$BrokenPath,
        [Parameter(Mandatory = $true)][string]$BaseToolsDir
    )

    $CleanBroken = $BrokenPath -replace '\\\\', '\'
    if ([string]::IsNullOrWhiteSpace($CleanBroken)) { return $null }
    if (Test-Path -LiteralPath $CleanBroken -PathType Leaf) { return $null }

    $Leaf = [System.IO.Path]::GetFileName($CleanBroken)
    if ([string]::IsNullOrWhiteSpace($Leaf)) { return $null }

    if (-not [string]::IsNullOrWhiteSpace($BaseToolsDir) -and (Test-Path -LiteralPath $BaseToolsDir -PathType Container)) {
        foreach ($SiblingDir in @(Get-ChildItem -LiteralPath $BaseToolsDir -Directory -ErrorAction SilentlyContinue)) {
            foreach ($CandRel in @($Leaf, "bin\$Leaf", "cmd\$Leaf", "Scripts\$Leaf")) {
                $CandPath = Join-Path $SiblingDir.FullName $CandRel
                if (Test-Path -LiteralPath $CandPath -PathType Leaf) { return $CandPath }
            }
        }
    }

    $CmdHit = Get-Command -Name $Leaf -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($CmdHit -and $CmdHit.Source -and (Test-Path -LiteralPath $CmdHit.Source -PathType Leaf)) {
        return $CmdHit.Source
    }
    return $null
}

function Set-MigratedToolchainRequiredFields {
    <#
    .SYNOPSIS
        Ensures required portable isolation keys/elements exist and point to the
        active portable data\ directory even when migrated from a host config that lacked them.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$ToolchainId,
        [Parameter(Mandatory = $true)][System.IO.FileInfo]$File,
        [Parameter(Mandatory = $true)][string]$Content,
        [Parameter(Mandatory = $true)][string]$NewDataDir
    )

    $Curr      = $Content
    $DataSlash = $NewDataDir -replace '\\', '/'

    $EnsureKeyValueLine = {
        param([string]$Text, [string]$Key, [string]$Value, [string]$Sep = '=')
        $EscKey = [regex]::Escape($Key)
        if ($Text -imatch "(?im)^(\s*$EscKey\s*$Sep\s*).*$") {
            return ([regex]::Replace($Text, "(?im)^(\s*$EscKey\s*$Sep\s*).*$", "`${1}$Value"))
        }
        $Nl = "`n"
        return ($Text.TrimEnd() + $Nl + "$Key$Sep$Value" + $Nl)
    }

    switch ($ToolchainId.ToLowerInvariant()) {
        { $_ -in @('git', 'git-busybox') } {
            if ($File.Name -ieq 'gitconfig') {
                $Temp = [System.IO.Path]::GetTempFileName()
                try {
                    [System.IO.File]::WriteAllText($Temp, $Curr, [System.Text.UTF8Encoding]::new($false))
                    $PatchFile = [System.IO.Path]::GetTempFileName()
                    @"
[core]
	excludesFile = $DataSlash/gitignore_global
	longpaths = true
[init]
	defaultBranch = main
"@ | Set-Content -LiteralPath $PatchFile -Encoding UTF8
                    $null = Merge-IniSectionsAndKeys -DestFile $Temp -SrcFile $PatchFile
                    $Curr = [System.IO.File]::ReadAllText($Temp, [System.Text.Encoding]::UTF8)
                    $Curr = [regex]::Replace($Curr, '(?im)^(\s*excludesFile\s*=\s*).*$', "`${1}$DataSlash/gitignore_global")
                    Remove-Item -LiteralPath $PatchFile -Force -ErrorAction SilentlyContinue
                } finally {
                    Remove-Item -LiteralPath $Temp -Force -ErrorAction SilentlyContinue
                }
            }
        }
        'python' {
            if ($File.Name -ieq 'pip.ini') {
                if ($Curr -imatch '(?im)^(\s*cache-dir\s*=\s*).*$') {
                    $Curr = [regex]::Replace($Curr, '(?im)^(\s*cache-dir\s*=\s*).*$', "`${1}$NewDataDir\pip-cache")
                } elseif ($Curr -imatch '(?im)^\[global\]') {
                    $Curr = [regex]::Replace($Curr, '(?im)(\[global\]\s*\r?\n)', "`$1cache-dir = $NewDataDir\pip-cache`n", 1)
                } else {
                    $Curr = "[global]`ncache-dir = $NewDataDir\pip-cache`n`n" + $Curr.TrimStart()
                }
            }
        }
        'nodejs' {
            if ($File.Name -ieq 'npmrc') {
                $Curr = & $EnsureKeyValueLine $Curr 'prefix' "$NewDataDir\npm-global" '='
                $Curr = & $EnsureKeyValueLine $Curr 'cache'  "$NewDataDir\npm-cache"  '='
            }
        }
        'dotnet' {
            if ($File.Name -ieq 'NuGet.Config') {
                if ($Curr -imatch '(?i)(<add\s+key="globalPackagesFolder"\s+value=")[^"]*(")') {
                    $Curr = [regex]::Replace($Curr, '(?i)(<add\s+key="globalPackagesFolder"\s+value=")[^"]*(")', "`${1}$NewDataDir\nuget\packages`${2}")
                } elseif ($Curr -imatch '(?is)<config\b') {
                    $Curr = [regex]::Replace($Curr, '(?i)(<config[^>]*>\s*)', "`$1`n    <add key=`"globalPackagesFolder`" value=`"$NewDataDir\nuget\packages`" />", 1)
                } elseif ($Curr -imatch '(?i)</configuration>') {
                    $Curr = [regex]::Replace($Curr, '(?i)(</configuration>)', "  <config>`n    <add key=`"globalPackagesFolder`" value=`"$NewDataDir\nuget\packages`" />`n  </config>`n`$1", 1)
                }
            }
        }
        'go' {
            if ($File.Name -ieq 'env') {
                $Curr = & $EnsureKeyValueLine $Curr 'GOPATH'         "$NewDataDir\gopath"     '='
                $Curr = & $EnsureKeyValueLine $Curr 'GOBIN'          "$NewDataDir\gopath\bin" '='
                $Curr = & $EnsureKeyValueLine $Curr 'GOMODCACHE'     "$NewDataDir\pkg\mod"    '='
                $Curr = & $EnsureKeyValueLine $Curr 'GOCACHE'        "$NewDataDir\go-build"   '='
                $Curr = & $EnsureKeyValueLine $Curr 'GOTMPDIR'       "$NewDataDir\tmp"        '='
                $Curr = & $EnsureKeyValueLine $Curr 'GOTELEMETRYDIR' "$NewDataDir\telemetry"  '='
            }
        }
        'maven' {
            if ($File.Name -ieq 'settings.xml' -and $Curr -imatch '(?is)<localRepository>[^<]*</localRepository>') {
                $Curr = [regex]::Replace($Curr, '(?is)<localRepository>[^<]*</localRepository>', "<localRepository>$NewDataDir\repository</localRepository>")
            }
        }
        'uv' {
            if ($File.Name -ieq 'uv.toml') {
                $Curr = & $EnsureKeyValueLine $Curr 'cache-dir' "`"$DataSlash/cache`"" ' = '
                $Curr = & $EnsureKeyValueLine $Curr 'python-install-directory' "`"$DataSlash/python`"" ' = '
            }
        }
        'mariadb' {
            if ($File.Name -ieq 'my.ini') {
                $Curr = & $EnsureKeyValueLine $Curr 'basedir' ($CleanNew -replace '\\', '/') '='
                $Curr = & $EnsureKeyValueLine $Curr 'datadir' "$DataSlash/datadir" '='
            }
        }
        'mongodb' {
            if ($File.Name -in @('mongod.cfg', 'mongod.conf')) {
                $Curr = [regex]::Replace($Curr, '(?im)^(\s*dbPath:\s*).*$', "`${1}$NewDataDir\db")
                $Curr = [regex]::Replace($Curr, '(?im)^(\s*path:\s*).*$', "`${1}$NewDataDir\log\mongod.log")
            }
        }
        'php' {
            if ($File.Name -ieq 'php.ini') {
                $ExtDir = Join-Path $CleanNew 'ext'
                if (Test-Path -LiteralPath $ExtDir -PathType Container) {
                    $Curr = & $EnsureKeyValueLine $Curr 'extension_dir' "`"$ExtDir`"" ' = '
                }
            }
        }
        { $_ -in @('terraform', 'opentofu') } {
            if ($File.Name -in @('terraform.rc', 'tofurc')) {
                if ($Curr -imatch '(?im)^(\s*plugin_cache_dir\s*=\s*).*$') {
                    $Curr = [regex]::Replace($Curr, '(?im)^(\s*plugin_cache_dir\s*=\s*).*$', "`${1}`"$DataSlash/plugin-cache`"")
                } else {
                    $Curr = $Curr.TrimEnd() + "`nplugin_cache_dir = `"$DataSlash/plugin-cache`"`n"
                }
            }
        }
    }

    return $Curr
}

function Update-MigratedConfigPaths {
    <#
    .SYNOPSIS
        Rewrites embedded old installation, host profile, and moved sibling executable
        paths inside restored text configuration files, and guarantees required portable
        isolation fields are populated across all toolchains.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$ToolchainId,
        [Parameter(Mandatory = $true)][string]$NewInstallDir,
        [string]$OldSourceDir = "",
        [object[]]$SourceMappings = @(),
        [string]$TargetDir = "",
        [switch]$StandardMode
    )

    $CleanNew   = $NewInstallDir.Trim().Trim('"').TrimEnd('\')
    $NewDataDir = Join-Path $CleanNew "data"
    $ScanRoot   = if (-not [string]::IsNullOrWhiteSpace($TargetDir)) { $TargetDir.Trim().Trim('"').TrimEnd('\') } else { $NewDataDir }
    if (-not (Test-Path -LiteralPath $ScanRoot -PathType Container)) { return 0 }

    $BaseToolsDir = Split-Path -Path $CleanNew -Parent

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
        $NewP = if ($StandardMode) { $OldP } elseif ([string]::IsNullOrWhiteSpace($Rel)) { $NewDataDir } else { Join-Path $NewDataDir $Rel }
        if (-not $OldP.Equals($NewP, [System.StringComparison]::OrdinalIgnoreCase)) {
            $Pairs.Add(@{ Old = $OldP; New = $NewP })
        }
    }

    if (-not $StandardMode) {
        foreach ($Rule in @(Get-HostConfigMigrationRules -ToolchainId $ToolchainId)) {
            $OldRule = ([string]$Rule.Source).Trim().Trim('"').TrimEnd('\')
            $Rel     = ([string]$Rule.TargetRel).Trim().TrimStart('\')
            $NewRule = if ([string]::IsNullOrWhiteSpace($Rel)) { $NewDataDir } else { Join-Path $NewDataDir $Rel }
            if (-not [string]::IsNullOrWhiteSpace($OldRule) -and -not $OldRule.Equals($NewRule, [System.StringComparison]::OrdinalIgnoreCase)) {
                $Pairs.Add(@{ Old = $OldRule; New = $NewRule })
            }
        }
    }

    $SortedPairs = @($Pairs | Sort-Object { $_.Old.Length } -Descending)

    # Strictly limit rewriting to known UTF-8 text config files (never touch binary files or private keys)
    $TextExts  = @('.ini', '.json', '.jsonc', '.toml', '.yml', '.yaml', '.xml', '.rc', '.conf', '.cfg', '.properties', '.lua', '.config')
    $TextNames = @('gitconfig', 'npmrc', 'env', 'config', 'tofurc', 'ripgreprc', 'php.ini', 'pip.ini', 'NuGet.Config', 'settings.xml', 'gradle.properties', 'gemrc', 'sqliterc', 'duckdbrc', 'fdignore', 'ignore', '.flutter', '.flutter_settings', 'composer.json', 'config.json', 'credentials.json', 'repositories.cfg', 'androidtool.cfg', 'pgpass.conf', 'pg_service.conf', 'my.ini')

    $UpdatedFiles = 0
    $Utf8NoBom    = [System.Text.UTF8Encoding]::new($false)

    $AllFiles = @(Get-ChildItem -LiteralPath $ScanRoot -Recurse -File -ErrorAction SilentlyContinue)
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

            if ($OldJson -ne $OldRaw) {
                $Curr = [regex]::Replace($Curr, [regex]::Escape($OldJson), { param($m) $NewJson }, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            }
            $Curr = [regex]::Replace($Curr, [regex]::Escape($OldRaw), { param($m) $NewRaw }, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            if ($OldSlash -ne $OldRaw) {
                $Curr = [regex]::Replace($Curr, [regex]::Escape($OldSlash), { param($m) $NewSlash }, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            }
        }

        # Repair broken Windows executable paths that point to moved/migrated sibling tools
        $Curr = [regex]::Replace($Curr, '([A-Za-z]:(?:\\\\|\\|/)[^''"\r\n<>|*?\s]+\.(?:exe|cmd|bat))', {
            param($m)
            $RawHit = $m.Value
            $Fixed  = Resolve-MigratedSiblingToolPath -BrokenPath $RawHit -BaseToolsDir $BaseToolsDir
            if ([string]::IsNullOrWhiteSpace($Fixed)) { return $RawHit }
            if ($RawHit.Contains('\\')) { return ($Fixed -replace '\\', '\\') }
            if ($RawHit.Contains('/'))  { return ($Fixed -replace '\\', '/') }
            return $Fixed
        }, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)

        # Also repair stale directory paths that moved into a matching sibling folder under $BaseToolsDir
        if (-not [string]::IsNullOrWhiteSpace($BaseToolsDir) -and (Test-Path -LiteralPath $BaseToolsDir -PathType Container)) {
            $SiblingFolders = @(Get-ChildItem -LiteralPath $BaseToolsDir -Directory -ErrorAction SilentlyContinue)
            if ($SiblingFolders.Count -gt 0) {
                $Curr = [regex]::Replace($Curr, '([A-Za-z]:(?:\\\\|\\|/)[^''"\r\n<>|*?\s]+)(?<!\.(?:exe|cmd|bat|dll|zip|msi))', {
                    param($m)
                    $RawHit = $m.Value
                    $Norm   = ($RawHit -replace '\\\\', '\' -replace '/', '\').TrimEnd('\')
                    if ([string]::IsNullOrWhiteSpace($Norm) -or (Test-Path -LiteralPath $Norm)) { return $RawHit }
                    $Leaf = [System.IO.Path]::GetFileName($Norm)
                    if ([string]::IsNullOrWhiteSpace($Leaf)) { return $RawHit }
                    $HitDir = $SiblingFolders | Where-Object { $_.Name -ieq $Leaf } | Select-Object -First 1
                    if (-not $HitDir) { return $RawHit }
                    $Fixed = $HitDir.FullName
                    if ($RawHit.Contains('\\')) { return ($Fixed -replace '\\', '\\') }
                    if ($RawHit.Contains('/'))  { return ($Fixed -replace '\\', '/') }
                    return $Fixed
                }, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            }
        }

        if (-not $StandardMode) {
            $Curr = Set-MigratedToolchainRequiredFields -ToolchainId $ToolchainId -File $F -Content $Curr -NewDataDir $NewDataDir
        }

        if ($Curr -ne $Orig) {
            [System.IO.File]::WriteAllText($F.FullName, $Curr, $Utf8NoBom)
            $UpdatedFiles++
            Write-Log "Updated migrated config '$($F.FullName)'." "DEBUG"
        }
    }

    if ($UpdatedFiles -gt 0) {
        Write-Log "Updated paths and required fields in $UpdatedFiles migrated config file(s) for '$ToolchainId'." "SUCCESS"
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
        $DstLabel = if ($IsStd) { "native host config location(s) (Standard mode)" } else { "'$TargetData' (merge missing fields & update paths)" }
        Write-Host "  [DRY-RUN] Restore saved config backup '$($Chosen.Stamp)' -> $DstLabel" -ForegroundColor Yellow
        return @{ Success = $true; DryRun = $true; FilesRestored = 0; RemappedFiles = 0; BackupDir = $Chosen.BackupDir }
    }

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

    if ($IsStd) {
        $Rules    = @(Get-HostConfigMigrationRules -ToolchainId $Toolchain.Id)
        $SeenRel  = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $Count    = 0
        $Remapped = 0
        foreach ($Rule in $Rules) {
            if ($SeenRel.Contains($Rule.TargetRel)) { continue }
            $SrcItem = Join-Path $Chosen.DataDir $Rule.TargetRel
            if ($Rule.Kind -eq 'Dir' -and (Test-Path -LiteralPath $SrcItem -PathType Container)) {
                $Count += Copy-DirectoryFiltered -SourceDir $SrcItem -DestDir $Rule.Source -ExcludeDirNames @() -MergeExisting
                $Remapped += Update-MigratedConfigPaths -ToolchainId $Toolchain.Id -NewInstallDir $InstallDir -OldSourceDir $OldSrcDir -SourceMappings $Mappings -TargetDir $Rule.Source -StandardMode
                if ($Rule.TargetRel -ieq 'ssh') { $null = Protect-PortableSshPrivateKeys -SshDir $Rule.Source }
                $null = $SeenRel.Add($Rule.TargetRel)
            } elseif ($Rule.Kind -eq 'File' -and (Test-Path -LiteralPath $SrcItem -PathType Leaf)) {
                $DstFile = if ($Toolchain.Id -ieq 'rust') { Join-Path $InstallDir $Rule.TargetRel } else { $Rule.Source }
                if (Merge-MigratedConfigFile -DestFile $DstFile -SrcFile $SrcItem) { $Count++ }
                $Remapped += Update-MigratedConfigPaths -ToolchainId $Toolchain.Id -NewInstallDir $InstallDir -OldSourceDir $OldSrcDir -SourceMappings $Mappings -TargetDir (Split-Path -Path $DstFile -Parent) -StandardMode
                $null = $SeenRel.Add($Rule.TargetRel)
            }
        }
        Write-Log "Restored $Count saved configuration file(s) from backup '$($Chosen.Stamp)' into Standard host config location(s) ($Remapped path updates)." "SUCCESS"
        return @{ Success = ($Count -gt 0); FilesRestored = $Count; RemappedFiles = $Remapped; BackupDir = $Chosen.BackupDir }
    }

    $Count = Copy-DirectoryFiltered -SourceDir $Chosen.DataDir -DestDir $TargetData -ExcludeDirNames @() -MergeExisting
    $Remapped = Update-MigratedConfigPaths -ToolchainId $Toolchain.Id -NewInstallDir $InstallDir -OldSourceDir $OldSrcDir -SourceMappings $Mappings
    if ($Toolchain.Id.ToLowerInvariant() -in @('git', 'git-busybox')) {
        $null = Protect-PortableSshPrivateKeys -SshDir (Join-Path $TargetData 'ssh')
    } elseif ($Toolchain.Id.ToLowerInvariant() -eq 'ollama') {
        $null = Protect-PortableSshPrivateKeys -SshDir $TargetData
    }
    Write-Log "Restored $Count saved configuration file(s) from backup '$($Chosen.Stamp)' into '$TargetData' ($Remapped config file(s) updated)." "SUCCESS"
    return @{ Success = ($Count -gt 0); FilesRestored = $Count; RemappedFiles = $Remapped; BackupDir = $Chosen.BackupDir }
}
