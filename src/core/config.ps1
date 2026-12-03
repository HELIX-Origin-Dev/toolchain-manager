# ==============================================================================
# Modular INI Configuration Engine (config\manager.ini, config\toolchains\<id>.ini,
# and per-toolchain opt-in profiles\<id>\*.ini)
# ==============================================================================

if (-not (Get-Command -Name Write-Log -ErrorAction SilentlyContinue)) {
    . "$(Split-Path -Path $PSScriptRoot -Parent)\event\logger.ps1"
}

$script:PtmListSections = @(
    'Extensions', 'Packages', 'Tools', 'Modules', 'Toolchains', 'Workloads',
    'GitIgnore', 'FdIgnore', 'RipgrepRc', 'BatConfig',
    'InitLua', 'StarshipToml', 'LazygitYml', 'CargoConfig'
)

function Resolve-ConfigBool {
    param([string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) { return $null }
    $Clean = $Value.Trim().ToLowerInvariant()
    if ($Clean -in @("true", "1", "yes", "y", "on"))  { return $true }
    if ($Clean -in @("false", "0", "no", "n", "off")) { return $false }
    return $null
}

function Split-ListItems {
    param([string]$RawList)

    $Items = [System.Collections.Generic.List[string]]::new()
    if ([string]::IsNullOrWhiteSpace($RawList)) { return ,$Items }

    foreach ($Token in ($RawList -split '[,;]')) {
        $Clean = $Token.Trim().Trim('"').Trim("'")
        if (-not [string]::IsNullOrWhiteSpace($Clean) -and $Clean -notin @("none", "off")) {
            $Items.Add($Clean)
        }
    }
    return ,$Items
}

function Remove-PtmIniInlineComment {
    param([string]$Value)

    if ([string]::IsNullOrEmpty($Value)) { return $Value }

    $InSingle = $false
    $InDouble = $false
    for ($i = 0; $i -lt $Value.Length; $i++) {
        $Ch = $Value[$i]
        if ($Ch -eq "'" -and -not $InDouble) { $InSingle = -not $InSingle; continue }
        if ($Ch -eq '"' -and -not $InSingle) { $InDouble = -not $InDouble; continue }
        if ($Ch -eq '#' -and -not $InSingle -and -not $InDouble) {
            # Only treat '#' as a comment marker at line start or after whitespace.
            if ($i -eq 0 -or [char]::IsWhiteSpace($Value[$i - 1])) {
                return $Value.Substring(0, $i).TrimEnd()
            }
        }
    }
    return $Value
}

function Get-DefaultScriptRoot {
    return (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent)
}

function Import-StructuredIniFile {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $Key = [System.IO.Path]::GetFileNameWithoutExtension($Path).ToLowerInvariant()
    $Result = @{
        Key         = $Key
        Name        = [System.IO.Path]::GetFileNameWithoutExtension($Path)
        Description = ""
        Path        = $Path
        Exists      = (Test-Path -LiteralPath $Path -PathType Leaf)
        Toolchain   = [ordered]@{
            InstallDir           = ""
            InstallMode          = ""
            Arch                 = ""
            Version              = ""
            AutoAddPath          = ""
            AutoAddRegistry      = ""
            AutoSetPortableEnv   = ""
            AutoAddContextMenu   = ""
            InstallOptionalTools = ""
            OptionalProfiles     = [System.Collections.Generic.List[string]]::new()
        }
        Sections    = [ordered]@{}
        Lists       = [ordered]@{}
        Env         = [ordered]@{}
    }

    if (-not $Result.Exists) { return $Result }

    $CurrentSection = "Profile"
    Get-Content -LiteralPath $Path -Encoding UTF8 | ForEach-Object {
        $RawLine = $_
        $Trim    = $RawLine.Trim()
        if ([string]::IsNullOrWhiteSpace($Trim) -or $Trim.StartsWith("#") -or $Trim.StartsWith(";")) { return }

        if ($Trim -match '^\[([^\]]+)\]$') {
            $CurrentSection = $Matches[1].Trim()
            return
        }

        # List-oriented sections (preserve raw lines or items without requiring '=')
        if ($CurrentSection -in $script:PtmListSections) {
            if (-not $Result.Lists.Contains($CurrentSection)) {
                $Result.Lists[$CurrentSection] = [System.Collections.Generic.List[string]]::new()
            }
            if ($CurrentSection -in @('InitLua', 'StarshipToml', 'LazygitYml', 'RipgrepRc', 'BatConfig', 'GitIgnore', 'FdIgnore', 'CargoConfig')) {
                if (-not $Result.Lists[$CurrentSection].Contains($Trim)) {
                    $Result.Lists[$CurrentSection].Add($Trim)
                }
            } else {
                foreach ($Part in ($Trim -split '[,;]+')) {
                    $Item = $Part.Trim().Trim('"').Trim("'")
                    if (-not [string]::IsNullOrWhiteSpace($Item) -and -not $Result.Lists[$CurrentSection].Contains($Item)) {
                        $Result.Lists[$CurrentSection].Add($Item)
                    }
                }
            }
            return
        }

        $EqIdx = $Trim.IndexOf("=")
        if ($EqIdx -le 0) { return }
        $K = $Trim.Substring(0, $EqIdx).Trim()
        $V = Remove-PtmIniInlineComment -Value $Trim.Substring($EqIdx + 1).Trim()
        # Strip matching surrounding double quotes unless value is JSON-structured
        if ($V.Length -ge 2 -and $V.StartsWith('"') -and $V.EndsWith('"')) {
            $V = $V.Substring(1, $V.Length - 2)
        }

        if ($CurrentSection -ieq "Profile") {
            if ($K -ieq "Name")        { $Result.Name = $V }
            if ($K -ieq "Description") { $Result.Description = $V }
            return
        }

        if ($CurrentSection -ieq "Toolchain") {
            if ($K -ieq "OptionalProfiles") {
                foreach ($P in (Split-ListItems -RawList $V)) {
                    if (-not $Result.Toolchain.OptionalProfiles.Contains($P)) {
                        $Result.Toolchain.OptionalProfiles.Add($P)
                    }
                }
            } elseif ($Result.Toolchain.Contains($K)) {
                $Result.Toolchain[$K] = $V
            }
            return
        }

        if ($CurrentSection -ieq "Env") {
            $Result.Env[$K] = $V
            return
        }

        if (-not $Result.Sections.Contains($CurrentSection)) {
            $Result.Sections[$CurrentSection] = [ordered]@{}
        }
        $Result.Sections[$CurrentSection][$K] = $V
    }

    return $Result
}

function Get-DetectedSystemArch {
    try {
        switch ([System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString().ToLowerInvariant()) {
            "arm64" { return "arm64" }
            "x86"   { return "x86" }
            default { return "x64" }
        }
    } catch {
        if ($env:PROCESSOR_ARCHITECTURE -ieq "ARM64") { return "arm64" }
        if ($env:PROCESSOR_ARCHITECTURE -ieq "x86")   { return "x86" }
        return "x64"
    }
}

function Get-FallbackBaseInstallDir {
    if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        return (Join-Path $env:LOCALAPPDATA "Toolchains")
    }
    return (Join-Path $env:USERPROFILE "Toolchains")
}

function Get-ManagerConfig {
    param([string]$ScriptRoot = "")

    if ([string]::IsNullOrWhiteSpace($ScriptRoot)) {
        $ScriptRoot = Get-DefaultScriptRoot
    } else {
        $ScriptRoot = $ScriptRoot.Trim().Trim('"').TrimEnd('\')
    }

    $PrimaryIni = Join-Path $ScriptRoot "config\manager.ini"
    $LegacyIni  = Join-Path $ScriptRoot "config.ini"
    $IniPath    = if (Test-Path -LiteralPath $PrimaryIni -PathType Leaf) { $PrimaryIni } else { $LegacyIni }

    $Cfg = @{
        ScriptRoot            = $ScriptRoot
        ConfigDir             = (Join-Path $ScriptRoot "config")
        ToolchainsCfgDir      = (Join-Path $ScriptRoot "config\toolchains")
        ProfilesDir           = (Join-Path $ScriptRoot "profiles")
        IniPath               = $IniPath
        IniFound              = $false
        DefaultInstallMode    = ""
        BaseInstallDir        = ""
        DefaultArch           = ""
        VerifyChecksum        = "true"
        AllowSilentInstallers = "true"
        StrictZipOnly         = "false"
        AutoAddPath           = "true"
        AutoAddRegistry       = "true"
        AutoSetPortableEnv    = "true"
        AutoAddContextMenu    = "false"
        LogRetentionDays      = 30
        LogFilePrefix         = "session"
    }

    if (-not (Test-Path -LiteralPath $IniPath -PathType Leaf)) {
        return $Cfg
    }

    $Cfg.IniFound = $true
    Get-Content -LiteralPath $IniPath -Encoding UTF8 | ForEach-Object {
        $Trim = $_.Trim()
        if ([string]::IsNullOrWhiteSpace($Trim) -or $Trim.StartsWith("#") -or $Trim.StartsWith(";") -or $Trim -match '^\[') { return }

        $EqIdx = $Trim.IndexOf("=")
        if ($EqIdx -le 0) { return }
        $K = $Trim.Substring(0, $EqIdx).Trim()
        $V = Remove-PtmIniInlineComment -Value $Trim.Substring($EqIdx + 1).Trim()
        $V = $V.Trim().Trim('"')

        $Protected = @("ScriptRoot", "ConfigDir", "ToolchainsCfgDir", "ProfilesDir", "IniPath", "IniFound")
        if ($Cfg.ContainsKey($K) -and $K -notin $Protected) {
            if ($K -eq "LogRetentionDays") {
                $Num = 30
                if ([int]::TryParse($V, [ref]$Num) -and $Num -gt 0) { $Cfg[$K] = $Num }
            } else {
                $Cfg[$K] = $V
            }
        }
    }

    return $Cfg
}

function Get-ToolchainConfigPath {
    param(
        [Parameter(Mandatory = $true)][string]$ToolchainId,
        [string]$ScriptRoot = ""
    )

    if ([string]::IsNullOrWhiteSpace($ScriptRoot)) { $ScriptRoot = Get-DefaultScriptRoot }
    return (Join-Path $ScriptRoot "config\toolchains\$($ToolchainId.ToLowerInvariant()).ini")
}

function Get-ToolchainProfilesCatalog {
    param(
        [Parameter(Mandatory = $true)][string]$ToolchainId,
        [string]$ScriptRoot = ""
    )

    if ([string]::IsNullOrWhiteSpace($ScriptRoot)) { $ScriptRoot = Get-DefaultScriptRoot }

    $Catalog = [ordered]@{}
    $Dir     = Join-Path $ScriptRoot "profiles\$($ToolchainId.ToLowerInvariant())"
    if (-not (Test-Path -LiteralPath $Dir -PathType Container)) { return $Catalog }

    Get-ChildItem -LiteralPath $Dir -Filter "*.ini" -File -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object {
        $Parsed = Import-StructuredIniFile -Path $_.FullName
        $Catalog[$Parsed.Key] = $Parsed
    }
    return $Catalog
}

function Get-BundleProfilesCatalog {
    param([string]$ScriptRoot = "")

    if ([string]::IsNullOrWhiteSpace($ScriptRoot)) { $ScriptRoot = Get-DefaultScriptRoot }
    $Catalog = [ordered]@{}
    $Dir     = Join-Path $ScriptRoot "profiles\_bundles"
    if (-not (Test-Path -LiteralPath $Dir -PathType Container)) { return $Catalog }

    Get-ChildItem -LiteralPath $Dir -Filter "*.ini" -File -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object {
        $Parsed = Import-StructuredIniFile -Path $_.FullName
        $Catalog[$Parsed.Key] = $Parsed
    }
    return $Catalog
}

function Resolve-ToolchainConfiguration {
    <#
    .SYNOPSIS
        Merges per-toolchain opt-in profiles (profiles\<id>\<preset>.ini) with
        personal overrides (config\toolchains\<id>.ini). Personal ALWAYS wins.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$ToolchainId,
        [string]$Preset = "",
        [string]$ScriptRoot = ""
    )

    if ([string]::IsNullOrWhiteSpace($ScriptRoot)) { $ScriptRoot = Get-DefaultScriptRoot }

    $Id           = $ToolchainId.ToLowerInvariant()
    $PersonalPath = Get-ToolchainConfigPath -ToolchainId $Id -ScriptRoot $ScriptRoot
    $Personal     = Import-StructuredIniFile -Path $PersonalPath
    $Catalog      = Get-ToolchainProfilesCatalog -ToolchainId $Id -ScriptRoot $ScriptRoot

    # Ordered list of profiles: config\toolchains\<id>.ini OptionalProfiles first, then CLI --preset
    $WantedProfiles = [System.Collections.Generic.List[string]]::new()
    foreach ($P in $Personal.Toolchain.OptionalProfiles) {
        $K = $P.ToLowerInvariant() -replace '\.ini$', ''
        if (-not $WantedProfiles.Contains($K)) { $WantedProfiles.Add($K) }
    }
    foreach ($P in (Split-ListItems -RawList $Preset)) {
        $K = $P.ToLowerInvariant() -replace '\.ini$', ''
        if (-not $WantedProfiles.Contains($K)) { $WantedProfiles.Add($K) }
    }

    $Merged = @{
        ToolchainId        = $Id
        PersonalConfigPath = $PersonalPath
        PersonalFound      = $Personal.Exists
        AvailableProfiles  = $Catalog
        AppliedProfiles    = [System.Collections.Generic.List[string]]::new()
        Overrides          = $Personal.Toolchain
        Sections           = [ordered]@{}
        Lists              = [ordered]@{}
        Env                = [ordered]@{}
    }

    $MergeLayer = {
        param([hashtable]$Layer)
        foreach ($SecName in $Layer.Sections.Keys) {
            if (-not $Merged.Sections.Contains($SecName)) { $Merged.Sections[$SecName] = [ordered]@{} }
            foreach ($K in $Layer.Sections[$SecName].Keys) {
                $Merged.Sections[$SecName][$K] = $Layer.Sections[$SecName][$K]
            }
        }
        foreach ($ListName in $Layer.Lists.Keys) {
            if (-not $Merged.Lists.Contains($ListName)) {
                $Merged.Lists[$ListName] = [System.Collections.Generic.List[string]]::new()
            }
            foreach ($Item in $Layer.Lists[$ListName]) {
                if (-not $Merged.Lists[$ListName].Contains($Item)) {
                    $Merged.Lists[$ListName].Add($Item)
                }
            }
        }
        foreach ($EK in $Layer.Env.Keys) {
            $Merged.Env[$EK] = $Layer.Env[$EK]
        }
    }

    # 1. Apply opt-in profiles in order
    foreach ($ProfKey in $WantedProfiles) {
        if ($Catalog.Contains($ProfKey)) {
            & $MergeLayer -Layer $Catalog[$ProfKey]
            $Merged.AppliedProfiles.Add($ProfKey)
        } else {
            Write-Log "Profile '$ProfKey' not found under 'profiles\$Id\' (skipping)." "WARN"
        }
    }

    # 2. Overlay personal config\toolchains\<id>.ini LAST so personal overrides ALWAYS win
    if ($Personal.Exists) {
        & $MergeLayer -Layer $Personal
    }

    return $Merged
}

function Expand-PtmTokens {
    param(
        [Parameter(Mandatory = $true)][string]$Value,
        [Parameter(Mandatory = $true)][string]$InstallDir
    )

    $CleanDir = $InstallDir.Trim().Trim('"').TrimEnd('\')
    $DataDir  = Join-Path $CleanDir "data"

    return ($Value `
        -replace '\{install_dir\}', $CleanDir `
        -replace '\{data_dir\}', $DataDir `
        -replace '\{data_dir_slash\}', ($DataDir -replace '\\', '/'))
}
