# ==============================================================================
# Native Per-Toolchain Configuration Applicator
# ==============================================================================
# Translates each toolchain's modular INI sections (merged from profiles\<id>\*.ini
# + config\toolchains\<id>.ini) into its real native config files inside <InstallDir>\data\.

$SrcRoot = Split-Path -Path $PSScriptRoot -Parent
if (-not (Get-Command -Name Write-Log -ErrorAction SilentlyContinue))         { . "$SrcRoot\event\logger.ps1" }
if (-not (Get-Command -Name Set-ToolchainEnvMap -ErrorAction SilentlyContinue)) { . "$SrcRoot\utility\path.ps1" }
if (-not (Get-Command -Name Expand-PtmTokens -ErrorAction SilentlyContinue))  { . "$PSScriptRoot\config.ps1" }

function Convert-IniScalarToJsonValue {
    param([string]$Raw)

    $T = $Raw.Trim()
    if ($T -ieq "true")  { return $true }
    if ($T -ieq "false") { return $false }
    if ($T -ieq "null")  { return $null }
    $IntVal = 0L
    if ([long]::TryParse($T, [ref]$IntVal)) { return $IntVal }
    $DblVal = 0.0
    if ($T -match '^-?\d+\.\d+$' -and [double]::TryParse($T, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$DblVal)) { return $DblVal }
    if (($T.StartsWith('[') -and $T.EndsWith(']')) -or ($T.StartsWith('{') -and $T.EndsWith('}'))) {
        try { return ($T | ConvertFrom-Json -AsHashtable -ErrorAction Stop) } catch {}
    }
    return $T
}

function Write-Utf8NoBomText {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Content
    )

    $Parent = Split-Path -Path $Path -Parent
    if (-not [string]::IsNullOrWhiteSpace($Parent) -and -not (Test-Path -LiteralPath $Parent -PathType Container)) {
        New-Item -ItemType Directory -Path $Parent -Force | Out-Null
    }
    $Utf8 = [System.Text.UTF8Encoding]::new($false)
    [System.IO.File]::WriteAllText($Path, $Content, $Utf8)
}

function Merge-JsonSettingsFile {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][System.Collections.IDictionary]$Values,
        [Parameter(Mandatory = $true)][string]$InstallDir
    )

    if ($Values.Count -eq 0) { return $false }
    $Obj = [ordered]@{}
    if (Test-Path -LiteralPath $Path -PathType Leaf) {
        try {
            $Existing = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -ErrorAction Stop
            if ($Existing -is [System.Collections.IDictionary]) {
                foreach ($K in $Existing.Keys) { $Obj[$K] = $Existing[$K] }
            }
        } catch {
            Write-Log "Could not parse existing JSON at '$Path'; recreating cleanly." "WARN"
        }
    }

    foreach ($K in $Values.Keys) {
        $Expanded = Expand-PtmTokens -Value ([string]$Values[$K]) -InstallDir $InstallDir
        $Obj[$K]  = Convert-IniScalarToJsonValue -Raw $Expanded
    }

    Write-Utf8NoBomText -Path $Path -Content (($Obj | ConvertTo-Json -Depth 10) + [Environment]::NewLine)
    return $true
}

function Merge-KeyValueFile {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][System.Collections.IDictionary]$Values,
        [Parameter(Mandatory = $true)][string]$InstallDir,
        [string]$Delimiter = "=",
        [string]$Header = "",
        [string]$SectionHeader = ""
    )

    if ($Values.Count -eq 0) { return $false }
    $Map = [ordered]@{}

    if (Test-Path -LiteralPath $Path -PathType Leaf) {
        foreach ($Line in (Get-Content -LiteralPath $Path -Encoding UTF8)) {
            $T = $Line.Trim()
            if ([string]::IsNullOrWhiteSpace($T) -or $T.StartsWith("#") -or $T.StartsWith(";") -or $T -match '^\[') { continue }
            $Idx = $T.IndexOf($Delimiter.Trim())
            if ($Idx -gt 0) {
                $K = $T.Substring(0, $Idx).Trim()
                $V = $T.Substring($Idx + $Delimiter.Trim().Length).Trim()
                $Map[$K] = $V
            }
        }
    }

    foreach ($K in $Values.Keys) {
        $Map[$K] = Expand-PtmTokens -Value ([string]$Values[$K]) -InstallDir $InstallDir
    }

    $Lines = [System.Collections.Generic.List[string]]::new()
    if (-not [string]::IsNullOrWhiteSpace($Header))        { $Lines.Add($Header) }
    if (-not [string]::IsNullOrWhiteSpace($SectionHeader)) { $Lines.Add($SectionHeader) }
    foreach ($K in $Map.Keys) { $Lines.Add("$K$Delimiter$($Map[$K])") }

    Write-Utf8NoBomText -Path $Path -Content (($Lines -join [Environment]::NewLine) + [Environment]::NewLine)
    return $true
}

function Merge-LineListFile {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][System.Collections.Generic.List[string]]$Items,
        [Parameter(Mandatory = $true)][string]$InstallDir,
        [string]$Header = ""
    )

    if ($Items.Count -eq 0) { return $false }
    $Lines = [System.Collections.Generic.List[string]]::new()
    if (Test-Path -LiteralPath $Path -PathType Leaf) {
        foreach ($L in (Get-Content -LiteralPath $Path -Encoding UTF8)) {
            $Lines.Add($L)
        }
    } elseif (-not [string]::IsNullOrWhiteSpace($Header)) {
        $Lines.Add($Header)
    }

    foreach ($Raw in $Items) {
        $Exp = Expand-PtmTokens -Value $Raw -InstallDir $InstallDir
        if (-not $Lines.Contains($Exp)) { $Lines.Add($Exp) }
    }

    Write-Utf8NoBomText -Path $Path -Content (($Lines -join [Environment]::NewLine) + [Environment]::NewLine)
    return $true
}

function Apply-GitConfigSection {
    param(
        [Parameter(Mandatory = $true)][string]$GitConfigPath,
        [Parameter(Mandatory = $true)][System.Collections.IDictionary]$Values,
        [Parameter(Mandatory = $true)][string]$InstallDir
    )

    if ($Values.Count -eq 0) { return $false }
    $GitExe = Join-Path $InstallDir "cmd\git.exe"

    if (Test-Path -LiteralPath $GitExe -PathType Leaf) {
        $Parent = Split-Path -Path $GitConfigPath -Parent
        if (-not (Test-Path -LiteralPath $Parent -PathType Container)) { New-Item -ItemType Directory -Path $Parent -Force | Out-Null }
        foreach ($K in $Values.Keys) {
            $Exp = Expand-PtmTokens -Value ([string]$Values[$K]) -InstallDir $InstallDir
            & $GitExe config --file $GitConfigPath $K $Exp 2>$null
        }
        return $true
    }

    # Pure PowerShell INI fallback if git.exe is not extracted yet
    $Grouped = [ordered]@{}
    foreach ($K in $Values.Keys) {
        $Exp = Expand-PtmTokens -Value ([string]$Values[$K]) -InstallDir $InstallDir
        $Dot = $K.IndexOf('.')
        if ($Dot -gt 0) {
            $Sec = $K.Substring(0, $Dot)
            $Sub = $K.Substring($Dot + 1)
            if (-not $Grouped.Contains($Sec)) { $Grouped[$Sec] = [ordered]@{} }
            $Grouped[$Sec][$Sub] = $Exp
        }
    }
    $Out = [System.Collections.Generic.List[string]]::new()
    foreach ($Sec in $Grouped.Keys) {
        $Out.Add("[$Sec]")
        foreach ($Sub in $Grouped[$Sec].Keys) {
            $Out.Add("`t$Sub = $($Grouped[$Sec][$Sub])")
        }
    }
    Write-Utf8NoBomText -Path $GitConfigPath -Content (($Out -join [Environment]::NewLine) + [Environment]::NewLine)
    return $true
}

function Apply-NuGetConfigSection {
    param(
        [Parameter(Mandatory = $true)][string]$NuGetConfigPath,
        [Parameter(Mandatory = $true)][System.Collections.IDictionary]$Values,
        [Parameter(Mandatory = $true)][string]$InstallDir
    )

    if ($Values.Count -eq 0) { return $false }
    $Entries = [System.Collections.Generic.List[string]]::new()
    foreach ($K in $Values.Keys) {
        $V = [System.Security.SecurityElement]::Escape((Expand-PtmTokens -Value ([string]$Values[$K]) -InstallDir $InstallDir))
        $EscK = [System.Security.SecurityElement]::Escape([string]$K)
        $Entries.Add("    <add key=`"$EscK`" value=`"$V`" />")
    }
    $Xml = @"
<?xml version="1.0" encoding="utf-8"?>
<configuration>
  <config>
$($Entries -join [Environment]::NewLine)
  </config>
</configuration>
"@
    Write-Utf8NoBomText -Path $NuGetConfigPath -Content ($Xml + [Environment]::NewLine)
    return $true
}

function Invoke-ApplyToolchainConfiguration {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Toolchain,
        [Parameter(Mandatory = $true)][string]$InstallDir,
        [Parameter(Mandatory = $true)][hashtable]$ResolvedConfig,
        [string]$InstallMode = "portable",
        [switch]$DryRun
    )

    $IsStd   = ($InstallMode -ieq "standard")
    $DataDir = Join-Path $InstallDir "data"
    $HomeDir = $env:USERPROFILE
    $AppData = $env:APPDATA
    $Local   = $env:LOCALAPPDATA
    $Applied = [System.Collections.Generic.List[string]]::new()

    if ($DryRun) {
        $ProfStr = if ($ResolvedConfig.AppliedProfiles.Count -gt 0) { $ResolvedConfig.AppliedProfiles -join ', ' } else { '<none>' }
        Write-Host "    Config File  : $($ResolvedConfig.PersonalConfigPath) (Found=$($ResolvedConfig.PersonalFound))" -ForegroundColor DarkGray
        Write-Host "    Profiles     : $ProfStr" -ForegroundColor DarkGray
        if ($ResolvedConfig.Sections.Count -gt 0) {
            Write-Host "    Native Secs  : $($ResolvedConfig.Sections.Keys -join ', ')" -ForegroundColor DarkGray
        }
        if ($ResolvedConfig.Env.Count -gt 0) {
            Write-Host "    Custom Env   : $($ResolvedConfig.Env.Keys -join ', ')" -ForegroundColor DarkGray
        }
        return ,$Applied
    }

    # 1. Apply custom [Env] overrides from per-toolchain profiles + config\toolchains\<id>.ini
    if ($ResolvedConfig.Env.Count -gt 0) {
        $ExpEnv = [ordered]@{}
        foreach ($EK in $ResolvedConfig.Env.Keys) {
            $ExpEnv[$EK] = Expand-PtmTokens -Value ([string]$ResolvedConfig.Env[$EK]) -InstallDir $InstallDir
        }
        $null = Set-ToolchainEnvMap -EnvMap $ExpEnv
        $Applied.Add("Env($($ExpEnv.Count))")
    }

    # 2. Apply native per-toolchain config files (portable data\ vs Standard host paths)
    $Secs  = $ResolvedConfig.Sections
    $Lists = $ResolvedConfig.Lists
    $TcId  = $Toolchain.Id.ToLowerInvariant()

    # VS Code / VS Code Insiders / VSCodium (NEVER create <InstallDir>\data\ in Standard mode!)
    if ($Secs.Contains('Settings') -and $Secs['Settings'].Count -gt 0) {
        $Path = if ($IsStd) {
            switch ($TcId) {
                'vscode-insiders' { Join-Path $AppData "Code - Insiders\User\settings.json" }
                'vscodium'        { Join-Path $AppData "VSCodium\User\settings.json" }
                default           { Join-Path $AppData "Code\User\settings.json" }
            }
        } else {
            Join-Path $DataDir "user-data\User\settings.json"
        }
        if (Merge-JsonSettingsFile -Path $Path -Values $Secs['Settings'] -InstallDir $InstallDir) { $Applied.Add("settings.json") }
    }

    # Python pip.ini
    if ($Secs.Contains('Pip') -and $Secs['Pip'].Count -gt 0) {
        $Path = if ($IsStd) { Join-Path $AppData "pip\pip.ini" } else { Join-Path $DataDir "pip.ini" }
        if (Merge-KeyValueFile -Path $Path -Values $Secs['Pip'] -InstallDir $InstallDir -Delimiter " = " -SectionHeader "[global]") { $Applied.Add("pip.ini") }
    }

    # Node.js npmrc
    if ($Secs.Contains('Npm') -and $Secs['Npm'].Count -gt 0) {
        $Path = if ($IsStd) { Join-Path $HomeDir ".npmrc" } else { Join-Path $DataDir "npmrc" }
        if (Merge-KeyValueFile -Path $Path -Values $Secs['Npm'] -InstallDir $InstallDir -Delimiter "=") { $Applied.Add("npmrc") }
    }

    # .NET NuGet.Config
    if ($Secs.Contains('NuGet') -and $Secs['NuGet'].Count -gt 0) {
        $Path = if ($IsStd) { Join-Path $AppData "NuGet\NuGet.Config" } else { Join-Path $DataDir "nuget\NuGet.Config" }
        if (Apply-NuGetConfigSection -NuGetConfigPath $Path -Values $Secs['NuGet'] -InstallDir $InstallDir) { $Applied.Add("NuGet.Config") }
    }

    # Go env
    if ($Secs.Contains('GoEnv') -and $Secs['GoEnv'].Count -gt 0) {
        $Path = if ($IsStd) { Join-Path $AppData "go\env" } else { Join-Path $DataDir "env" }
        if (Merge-KeyValueFile -Path $Path -Values $Secs['GoEnv'] -InstallDir $InstallDir -Delimiter "=") { $Applied.Add("go\env") }
    }

    # Git / Git BusyBox
    if ($Secs.Contains('GitConfig') -and $Secs['GitConfig'].Count -gt 0) {
        $Path = if ($IsStd) { Join-Path $HomeDir ".gitconfig" } else { Join-Path $DataDir "gitconfig" }
        if (Apply-GitConfigSection -GitConfigPath $Path -Values $Secs['GitConfig'] -InstallDir $InstallDir) { $Applied.Add("gitconfig") }
    }
    if ($Lists.Contains('GitIgnore') -and $Lists['GitIgnore'].Count -gt 0) {
        $Path = if ($IsStd) { Join-Path $HomeDir ".gitignore_global" } else { Join-Path $DataDir "gitignore_global" }
        if (Merge-LineListFile -Path $Path -Items $Lists['GitIgnore'] -InstallDir $InstallDir -Header "# Global Git Ignore") { $Applied.Add("gitignore_global") }
    }

    # GitHub CLI (gh)
    if ($Secs.Contains('GhConfig') -and $Secs['GhConfig'].Count -gt 0) {
        $Path = if ($IsStd) { Join-Path $AppData "GitHub CLI\config.yml" } else { Join-Path $DataDir "config\config.yml" }
        if (Merge-KeyValueFile -Path $Path -Values $Secs['GhConfig'] -InstallDir $InstallDir -Delimiter ": ") { $Applied.Add("gh\config.yml") }
    }

    # PHP php.ini
    if ($Secs.Contains('PhpIni') -and $Secs['PhpIni'].Count -gt 0) {
        $Path = Join-Path $DataDir "php.ini"
        if (Merge-KeyValueFile -Path $Path -Values $Secs['PhpIni'] -InstallDir $InstallDir -Delimiter " = " -SectionHeader "[PHP]") { $Applied.Add("php.ini") }
    }

    # Bun bunfig.toml
    if ($Secs.Contains('Bunfig') -and $Secs['Bunfig'].Count -gt 0) {
        $Path = Join-Path $DataDir "bunfig.toml"
        if (Merge-KeyValueFile -Path $Path -Values $Secs['Bunfig'] -InstallDir $InstallDir -Delimiter " = ") { $Applied.Add("bunfig.toml") }
    }

    # uv uv.toml
    if ($Secs.Contains('UvToml') -and $Secs['UvToml'].Count -gt 0) {
        $Path = Join-Path $DataDir "uv.toml"
        if (Merge-KeyValueFile -Path $Path -Values $Secs['UvToml'] -InstallDir $InstallDir -Delimiter " = ") { $Applied.Add("uv.toml") }
    }

    # Gradle gradle.properties
    if ($Secs.Contains('GradleProperties') -and $Secs['GradleProperties'].Count -gt 0) {
        $Path = Join-Path $DataDir "gradle-user-home\gradle.properties"
        if (Merge-KeyValueFile -Path $Path -Values $Secs['GradleProperties'] -InstallDir $InstallDir -Delimiter "=") { $Applied.Add("gradle.properties") }
    }

    # Terraform / OpenTofu RC files
    if ($Secs.Contains('TerraformRc') -and $Secs['TerraformRc'].Count -gt 0) {
        $Path = Join-Path $DataDir "terraform.rc"
        if (Merge-KeyValueFile -Path $Path -Values $Secs['TerraformRc'] -InstallDir $InstallDir -Delimiter " = ") { $Applied.Add("terraform.rc") }
    }
    if ($Secs.Contains('TofuRc') -and $Secs['TofuRc'].Count -gt 0) {
        $Path = Join-Path $DataDir "tofurc"
        if (Merge-KeyValueFile -Path $Path -Values $Secs['TofuRc'] -InstallDir $InstallDir -Delimiter " = ") { $Applied.Add("tofurc") }
    }

    # CLI tool native config files
    if ($Lists.Contains('RipgrepRc') -and $Lists['RipgrepRc'].Count -gt 0) {
        $Path = Join-Path $DataDir "ripgreprc"
        if (Merge-LineListFile -Path $Path -Items $Lists['RipgrepRc'] -InstallDir $InstallDir) { $Applied.Add("ripgreprc") }
    }
    if ($Lists.Contains('FdIgnore') -and $Lists['FdIgnore'].Count -gt 0) {
        $Path = Join-Path $DataDir "fdignore"
        if (Merge-LineListFile -Path $Path -Items $Lists['FdIgnore'] -InstallDir $InstallDir) { $Applied.Add("fdignore") }
    }
    if ($Lists.Contains('BatConfig') -and $Lists['BatConfig'].Count -gt 0) {
        $Path = if ($IsStd) { Join-Path $AppData "bat\config" } else { Join-Path $DataDir "config\config" }
        if (Merge-LineListFile -Path $Path -Items $Lists['BatConfig'] -InstallDir $InstallDir) { $Applied.Add("bat\config") }
    }
    if ($Lists.Contains('StarshipToml') -and $Lists['StarshipToml'].Count -gt 0) {
        $Path = if ($IsStd) { Join-Path $HomeDir ".config\starship.toml" } else { Join-Path $DataDir "config\starship.toml" }
        if (Merge-LineListFile -Path $Path -Items $Lists['StarshipToml'] -InstallDir $InstallDir) { $Applied.Add("starship.toml") }
    }
    if ($Lists.Contains('LazygitYml') -and $Lists['LazygitYml'].Count -gt 0) {
        $Path = if ($IsStd) { Join-Path $Local "lazygit\config.yml" } else { Join-Path $DataDir "config\config.yml" }
        if (Merge-LineListFile -Path $Path -Items $Lists['LazygitYml'] -InstallDir $InstallDir) { $Applied.Add("lazygit\config.yml") }
    }
    if ($Lists.Contains('InitLua') -and $Lists['InitLua'].Count -gt 0) {
        $Path = if ($IsStd) { Join-Path $Local "nvim\init.lua" } else { Join-Path $DataDir "config\nvim\init.lua" }
        if (Merge-LineListFile -Path $Path -Items $Lists['InitLua'] -InstallDir $InstallDir) { $Applied.Add("nvim\init.lua") }
    }
    if ($Lists.Contains('CargoConfig') -and $Lists['CargoConfig'].Count -gt 0) {
        $Path = if ($IsStd) { Join-Path $InstallDir "cargo\config.toml" } else { Join-Path $DataDir "cargo\config.toml" }
        if (Merge-LineListFile -Path $Path -Items $Lists['CargoConfig'] -InstallDir $InstallDir) { $Applied.Add("cargo\config.toml") }
    }

    if ($Applied.Count -gt 0) {
        Write-Log "Applied modular configuration [$InstallMode] for '$($Toolchain.Id)': $($Applied -join ', ')." "SUCCESS"
    }
    return ,$Applied
}
