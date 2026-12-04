# ==============================================================================
# Official Silent Installer & Portable Archive Release & Checksum Resolvers
# ==============================================================================
# Supports both official silent installers (.exe / .msi with custom directory
# flags) for Standard mode and pure .zip / portable-mode installers for
# optional Portable mode. Self-extracting .7z.exe stubs remain blocked.

$SrcRoot = Split-Path -Path $PSScriptRoot -Parent
if (-not (Get-Command -Name Write-Log -ErrorAction SilentlyContinue)) {
    . "$SrcRoot\event\logger.ps1"
}
if (-not (Get-Command -Name Assert-PortableZipAsset -ErrorAction SilentlyContinue)) {
    . "$SrcRoot\utility\filesystem.ps1"
}

function Get-PtmHttpHeaders {
    param([switch]$GitHubApi)

    $Headers = @{ "User-Agent" = "Toolchain-Manager-PS7/1.0" }
    if ($GitHubApi) {
        $Headers["Accept"] = "application/vnd.github+json"
        if (-not [string]::IsNullOrWhiteSpace($env:GITHUB_TOKEN)) {
            $Headers["Authorization"] = "Bearer $env:GITHUB_TOKEN"
        } elseif (-not [string]::IsNullOrWhiteSpace($env:GH_TOKEN)) {
            $Headers["Authorization"] = "Bearer $env:GH_TOKEN"
        }
    }
    return $Headers
}

function ConvertTo-ApiArray {
    param($Value)

    $List = [System.Collections.Generic.List[object]]::new()
    if ($null -eq $Value) { return ,$List.ToArray() }
    if ($Value -is [System.Collections.IEnumerable] -and -not ($Value -is [string]) -and -not ($Value -is [System.Collections.IDictionary])) {
        foreach ($Item in $Value) {
            if ($Item -is [System.Array]) {
                foreach ($Sub in $Item) { $List.Add($Sub) }
            } else {
                $List.Add($Item)
            }
        }
    } else {
        $List.Add($Value)
    }
    return ,$List.ToArray()
}

function Get-NormalizedArch {
    param([string]$Arch = "x64")

    if ([string]::IsNullOrWhiteSpace($Arch)) { return "x64" }
    switch ($Arch.Trim().ToLowerInvariant()) {
        "arm64"   { return "arm64" }
        "aarch64" { return "arm64" }
        "x86"     { return "x86" }
        "386"     { return "x86" }
        "32"      { return "x86" }
        default   { return "x64" }
    }
}

function Parse-ChecksumLines {
    param([string]$RawText)

    $Map = @{}
    if ([string]::IsNullOrWhiteSpace($RawText)) { return $Map }
    foreach ($Line in ($RawText -split '\r?\n')) {
        $T = $Line.Trim()
        if ([string]::IsNullOrWhiteSpace($T)) { continue }

        # Format 1: "<hash>  <filename>" or "<hash> *<filename>"
        if ($T -match '^([0-9a-fA-F]{64}|[0-9a-fA-F]{128})\s+\*?(\S+)$') {
            $Map[(Split-Path -Path $Matches[2] -Leaf)] = $Matches[1].ToLowerInvariant()
            continue
        }
        # Format 2: Markdown table "filename.(zip|exe|msi) | <hash>" (Git for Windows)
        if ($T -match '^\|?\s*([A-Za-z0-9._-]+\.(?:zip|exe|msi))\s*\|\s*([0-9a-fA-F]{64})\s*\|?$') {
            $Map[$Matches[1].Trim()] = $Matches[2].ToLowerInvariant()
            continue
        }
        # Format 3: Single bare hash file (e.g. .sha256 sidecar)
        if ($T -match '^([0-9a-fA-F]{64}|[0-9a-fA-F]{128})$') {
            $Map["__single__"] = $Matches[1].ToLowerInvariant()
        }
    }
    return $Map
}

function Get-OptionalSidecarChecksum {
    param(
        [Parameter(Mandatory = $true)][string]$ChecksumUrl,
        [string]$AssetName = ""
    )

    try {
        $Raw = [string](Invoke-WebRequest -Uri $ChecksumUrl -Headers (Get-PtmHttpHeaders) -TimeoutSec 20 -ErrorAction Stop).Content
        $Map = Parse-ChecksumLines -RawText $Raw
        if (-not [string]::IsNullOrWhiteSpace($AssetName) -and $Map.ContainsKey($AssetName)) {
            return $Map[$AssetName]
        }
        if ($Map.ContainsKey("__single__")) {
            return $Map["__single__"]
        }
        if ($Map.Count -eq 1) {
            foreach ($V in $Map.Values) { return [string]$V }
        }
    } catch {
        Write-Log "Could not retrieve optional checksum sidecar '$ChecksumUrl': $_" "DEBUG"
    }
    return ""
}

function New-ZipReleaseResult {
    param(
        [Parameter(Mandatory = $true)][string]$Version,
        [Parameter(Mandatory = $true)][string]$AssetName,
        [Parameter(Mandatory = $true)][string]$DownloadUrl,
        [string]$ExpectedHash = "",
        [string]$ExpectedHashAlgorithm = "",
        [string]$Arch = "x64",
        [string]$Date = "",
        [long]$SizeBytes = 0
    )

    Assert-PortableZipAsset -AssetName $AssetName -DownloadUrl $DownloadUrl
    $CleanHash = $ExpectedHash.Trim().ToLowerInvariant()
    $AlgName   = if (-not [string]::IsNullOrWhiteSpace($CleanHash)) {
        Get-PtmChecksumAlgorithmName -ExpectedHash $CleanHash -Algorithm $ExpectedHashAlgorithm
    } else { "" }

    return @{
        Version               = $Version.TrimStart('v', 'V')
        AssetName             = $AssetName
        DownloadUrl           = $DownloadUrl
        ExpectedHash          = $CleanHash
        ExpectedHashAlgorithm = $AlgName
        Arch                  = $Arch
        Date                  = $Date
        SizeBytes             = $SizeBytes
        ArchiveType           = "zip"
    }
}

function New-PortableInstallerReleaseResult {
    param(
        [Parameter(Mandatory = $true)][string]$Version,
        [Parameter(Mandatory = $true)][string]$AssetName,
        [Parameter(Mandatory = $true)][string]$DownloadUrl,
        [Parameter(Mandatory = $true)][string]$SilentPortableArgs,
        [Parameter(Mandatory = $true)][string]$ExpectedHash,
        [string]$ExpectedHashAlgorithm = "",
        [string]$Arch = "x64",
        [hashtable]$InstallEnv = @{},
        [string]$Date = "",
        [long]$SizeBytes = 0
    )

    Assert-SilentPortableInstallerAsset -AssetName $AssetName -SilentPortableArgs $SilentPortableArgs -DownloadUrl $DownloadUrl
    $CleanHash = $ExpectedHash.Trim().ToLowerInvariant()
    $AlgName   = if (-not [string]::IsNullOrWhiteSpace($CleanHash)) {
        Get-PtmChecksumAlgorithmName -ExpectedHash $CleanHash -Algorithm $ExpectedHashAlgorithm
    } else { "" }

    return @{
        Version               = $Version.TrimStart('v', 'V')
        AssetName             = $AssetName
        DownloadUrl           = $DownloadUrl
        ExpectedHash          = $CleanHash
        ExpectedHashAlgorithm = $AlgName
        Arch                  = $Arch
        Date                  = $Date
        SizeBytes             = $SizeBytes
        ArchiveType           = "portable-installer"
        SilentPortableArgs    = $SilentPortableArgs
        InstallEnv            = $InstallEnv
    }
}

function New-SilentInstallerReleaseResult {
    param(
        [Parameter(Mandatory = $true)][string]$Version,
        [Parameter(Mandatory = $true)][string]$AssetName,
        [Parameter(Mandatory = $true)][string]$DownloadUrl,
        [Parameter(Mandatory = $true)][string]$SilentArgs,
        [string]$InstallerKind = "",
        [string]$ExpectedHash = "",
        [string]$ExpectedHashAlgorithm = "",
        [string]$Arch = "x64",
        [bool]$RequiresAdmin = $false,
        [hashtable]$InstallEnv = @{},
        [bool]$SupportsWorkloads = $false,
        [string]$Date = "",
        [long]$SizeBytes = 0
    )

    Assert-SilentInstallerAsset -AssetName $AssetName -SilentArgs $SilentArgs -DownloadUrl $DownloadUrl
    $Kind = if (-not [string]::IsNullOrWhiteSpace($InstallerKind)) {
        $InstallerKind.Trim().ToUpperInvariant()
    } elseif ($AssetName -imatch '\.msi$') {
        "MSI"
    } else {
        "EXE"
    }
    $CleanHash = $ExpectedHash.Trim().ToLowerInvariant()
    $AlgName   = if (-not [string]::IsNullOrWhiteSpace($CleanHash)) {
        Get-PtmChecksumAlgorithmName -ExpectedHash $CleanHash -Algorithm $ExpectedHashAlgorithm
    } else { "" }

    return @{
        Version               = $Version.TrimStart('v', 'V')
        AssetName             = $AssetName
        DownloadUrl           = $DownloadUrl
        ExpectedHash          = $CleanHash
        ExpectedHashAlgorithm = $AlgName
        Arch                  = $Arch
        Date                  = $Date
        SizeBytes             = $SizeBytes
        ArchiveType           = "standard-installer"
        InstallerKind         = $Kind
        SilentArgs            = $SilentArgs
        RequiresAdmin         = $RequiresAdmin
        InstallEnv            = $InstallEnv
        SupportsWorkloads     = $SupportsWorkloads
    }
}

function Resolve-VisualStudioRelease {
    param(
        [ValidateSet("Community", "BuildTools")]
        [string]$Product = "Community",
        [string]$Version = "",
        [string]$Arch = "x64"
    )

    $NormArch = Get-NormalizedArch -Arch $Arch
    $ChannelUri = "https://aka.ms/vs/17/release/channel"
    $Ch = Invoke-RestMethod -Uri $ChannelUri -Headers (Get-PtmHttpHeaders) -TimeoutSec 30 -ErrorAction Stop
    if (-not $Ch -or -not $Ch.channelItems) {
        throw "Could not retrieve official Visual Studio release channel metadata from '$ChannelUri'."
    }

    $Boot = $Ch.channelItems | Where-Object { $_.type -eq 'Bootstrapper' -and $_.payloads -and $_.payloads.Count -gt 0 } | Select-Object -First 1
    if (-not $Boot) {
        throw "Visual Studio release channel did not expose a Bootstrapper payload."
    }

    $Payload = $Boot.payloads[0]
    $VerStr  = if ($Ch.info -and $Ch.info.productDisplayVersion) { [string]$Ch.info.productDisplayVersion } else { "17" }
    $Asset   = if ($Payload.fileName) { [string]$Payload.fileName } else { "vs_Setup.exe" }
    $Url     = [string]$Payload.url
    $Hash    = if ($Payload.sha256) { [string]$Payload.sha256 } else { "" }
    $Size    = if ($Payload.size) { [long]$Payload.size } else { 0L }

    $ProdId  = "Microsoft.VisualStudio.Product.$Product"
    $Silent  = "--productId $ProdId --channelId VisualStudio.17.Release --installPath `"{install_dir}`" --cachePath `"{data_dir}\cache`" --sharedPath `"{data_dir}\shared`" --quiet --wait --norestart --nocache"

    return (New-SilentInstallerReleaseResult `
        -Version $VerStr `
        -AssetName $Asset `
        -DownloadUrl $Url `
        -SilentArgs $Silent `
        -InstallerKind "EXE" `
        -ExpectedHash $Hash `
        -Arch $NormArch `
        -RequiresAdmin $true `
        -SupportsWorkloads $true `
        -SizeBytes $Size)
}

function Resolve-VsCodeInstallerRelease {
    param([string]$Channel = "stable", [string]$Arch = "x64")

    $NormArch = Get-NormalizedArch -Arch $Arch
    $Plat     = if ($NormArch -eq "arm64") { "win32-arm64-user" } else { "win32-x64-user" }
    $Ch       = if ($Channel -ieq "insiders") { "insider" } else { "stable" }
    $Data     = Invoke-RestMethod -Uri "https://update.code.visualstudio.com/api/update/$Plat/$Ch/latest" -Headers (Get-PtmHttpHeaders) -TimeoutSec 30 -ErrorAction Stop
    $Asset    = Split-Path -Path ([Uri]$Data.url).AbsolutePath -Leaf

    return (New-SilentInstallerReleaseResult `
        -Version ([string]$Data.name) `
        -AssetName $Asset `
        -DownloadUrl ([string]$Data.url) `
        -SilentArgs '/VERYSILENT /NORESTART /MERGETASKS=!runcode,addtopath /DIR="{install_dir}"' `
        -InstallerKind "EXE" `
        -ExpectedHash ([string]$Data.sha256hash) `
        -Arch $NormArch `
        -RequiresAdmin $false)
}

function Resolve-PythonInstallerRelease {
    param([string]$Version = "", [string]$Arch = "x64")

    $NormArch = Get-NormalizedArch -Arch $Arch
    $Suffix   = switch ($NormArch) { "arm64" { "-arm64" } "x86" { "-32" } default { "-64" } }
    $ExeArch  = switch ($NormArch) { "arm64" { "arm64" }  "x86" { "win32" } default { "amd64" } }
    $Data     = Invoke-RestMethod -Uri "https://www.python.org/ftp/python/index-windows.json" -Headers (Get-PtmHttpHeaders) -TimeoutSec 30 -ErrorAction Stop

    $Candidates = @($Data.versions | Where-Object {
        $_.company -eq "PythonCore" -and
        ([string]$_.tag).EndsWith($Suffix) -and
        ([string]$_.tag) -notmatch 't-'
    })

    $Match = if ([string]::IsNullOrWhiteSpace($Version) -or $Version -in @("latest", "stable")) {
        $Candidates | Where-Object { ([string]$_.'sort-version') -notmatch '(a|b|rc)' } | Select-Object -First 1
    } else {
        $V = $Version.Trim().TrimStart('v')
        $Candidates | Where-Object { ([string]$_.'sort-version') -eq $V -or ([string]$_.'sort-version').StartsWith("$V.") } | Select-Object -First 1
    }

    if (-not $Match) { throw "Could not resolve official Python installer for arch '$NormArch' (version='$Version')." }
    $VerStr    = [string]$Match.'sort-version'
    $AssetName = "python-$VerStr-$ExeArch.exe"
    $Url       = "https://www.python.org/ftp/python/$VerStr/$AssetName"
    $Hash      = ""
    try {
        $Spdx = Invoke-RestMethod -Uri "$Url.spdx.json" -Headers (Get-PtmHttpHeaders) -TimeoutSec 20 -ErrorAction Stop
        if ($Spdx -and $Spdx.packages) {
            foreach ($Pkg in @($Spdx.packages)) {
                $LocMatch = ($Pkg.downloadLocation -ieq $Url) -or ($Pkg.name -ieq 'CPython')
                if (-not $LocMatch -or -not $Pkg.checksums) { continue }
                $ShaEntry = @($Pkg.checksums) | Where-Object { $_.algorithm -ieq 'SHA256' -and $_.checksumValue } | Select-Object -First 1
                if ($ShaEntry) {
                    $Hash = ([string]$ShaEntry.checksumValue).Trim().ToLowerInvariant()
                    break
                }
            }
        }
    } catch {}

    return (New-SilentInstallerReleaseResult `
        -Version $VerStr `
        -AssetName $AssetName `
        -DownloadUrl $Url `
        -SilentArgs '/quiet InstallAllUsers=0 PrependPath=1 Include_pip=1 Include_test=0 TargetDir="{install_dir}"' `
        -InstallerKind "EXE" `
        -ExpectedHash $Hash `
        -ExpectedHashAlgorithm $(if ($Hash) { "SHA256" } else { "" }) `
        -Arch $NormArch `
        -RequiresAdmin $false)
}

function Resolve-NodeInstallerRelease {
    param([string]$Version = "", [string]$Arch = "x64")

    $NormArch = Get-NormalizedArch -Arch $Arch
    $FileTag  = if ($NormArch -eq "arm64") { "win-arm64-msi" } else { "win-x64-msi" }
    $MsiArch  = if ($NormArch -eq "arm64") { "arm64" } else { "x64" }
    $Index    = ConvertTo-ApiArray (Invoke-RestMethod -Uri "https://nodejs.org/dist/index.json" -Headers (Get-PtmHttpHeaders) -TimeoutSec 30 -ErrorAction Stop)

    $Entry = if ([string]::IsNullOrWhiteSpace($Version) -or $Version -in @("latest", "lts")) {
        $Index | Where-Object { $_.lts -ne $false -and $_.files -contains $FileTag } | Select-Object -First 1
    } elseif ($Version -ieq "current") {
        $Index | Where-Object { $_.files -contains $FileTag } | Select-Object -First 1
    } else {
        $V = "v" + $Version.Trim().TrimStart('v', 'V')
        $Index | Where-Object { ($_.version -ieq $V -or $_.version.StartsWith("$V.")) -and $_.files -contains $FileTag } | Select-Object -First 1
    }

    if (-not $Entry) { throw "Could not resolve official Node.js MSI installer for '$Version' ($NormArch)." }
    $AssetName = "node-$($Entry.version)-$MsiArch.msi"
    $Url       = "https://nodejs.org/dist/$($Entry.version)/$AssetName"
    $ShaText   = Invoke-RestMethod -Uri "https://nodejs.org/dist/$($Entry.version)/SHASUMS256.txt" -Headers (Get-PtmHttpHeaders) -TimeoutSec 25 -ErrorAction Stop
    $Map       = Parse-ChecksumLines -RawText ([string]$ShaText)
    $Hash      = if ($Map.ContainsKey($AssetName)) { $Map[$AssetName] } else { "" }

    return (New-SilentInstallerReleaseResult `
        -Version ([string]$Entry.version) `
        -AssetName $AssetName `
        -DownloadUrl $Url `
        -SilentArgs '/i "{installer}" /qn /norestart INSTALLDIR="{install_dir}"' `
        -InstallerKind "MSI" `
        -ExpectedHash $Hash `
        -Arch $NormArch `
        -RequiresAdmin $true `
        -Date ([string]$Entry.date))
}

function Resolve-GoInstallerRelease {
    param([string]$Version = "", [string]$Arch = "x64")

    $NormArch = Get-NormalizedArch -Arch $Arch
    $GoArch   = switch ($NormArch) { "arm64" { "arm64" } "x86" { "386" } default { "amd64" } }
    $Index    = ConvertTo-ApiArray (Invoke-RestMethod -Uri "https://go.dev/dl/?mode=json&include=all" -Headers (Get-PtmHttpHeaders) -TimeoutSec 30 -ErrorAction Stop)

    $Want = $Version.Trim().ToLowerInvariant() -replace '^(go|v)', ''
    foreach ($Entry in $Index) {
        $Clean = (([string]$Entry.version) -replace '^go', '').ToLowerInvariant()
        $Ok    = if ([string]::IsNullOrWhiteSpace($Want) -or $Want -in @("latest", "stable")) { [bool]$Entry.stable }
                 elseif ($Want -match '^\d+\.\d+$') { [bool]$Entry.stable -and ($Clean -eq $Want -or $Clean.StartsWith("$Want.")) }
                 else { $Clean -eq $Want }
        if (-not $Ok) { continue }

        $File = $Entry.files | Where-Object { $_.os -ieq "windows" -and $_.kind -ieq "installer" -and $_.arch -ieq $GoArch -and $_.filename -imatch '\.msi$' } | Select-Object -First 1
        if ($File) {
            return (New-SilentInstallerReleaseResult `
                -Version $Clean `
                -AssetName ([string]$File.filename) `
                -DownloadUrl "https://go.dev/dl/$($File.filename)" `
                -SilentArgs '/i "{installer}" /qn /norestart INSTALLDIR="{install_dir}"' `
                -InstallerKind "MSI" `
                -ExpectedHash ([string]$File.sha256) `
                -Arch $NormArch `
                -RequiresAdmin $true `
                -SizeBytes ([long]$File.size))
        }
    }
    throw "Could not resolve official Go Windows $GoArch MSI installer for '$Version'."
}

function Resolve-AdoptiumJavaInstallerRelease {
    param([string]$Version = "21", [string]$Arch = "x64")

    $NormArch = Get-NormalizedArch -Arch $Arch
    $AdArch   = if ($NormArch -eq "arm64") { "aarch64" } else { "x64" }
    $Feature  = if ($Version -match '^(\d+)') { $Matches[1] } else { "21" }
    $Url      = "https://api.adoptium.net/v3/assets/latest/$Feature/hotspot?architecture=$AdArch&image_type=jdk&os=windows&vendor=eclipse"
    $Data     = ConvertTo-ApiArray (Invoke-RestMethod -Uri $Url -Headers (Get-PtmHttpHeaders) -TimeoutSec 30 -ErrorAction Stop)
    $Hit      = $Data | Where-Object { $_.binary.installer -and $_.binary.installer.name -imatch '\.msi$' } | Select-Object -First 1
    if (-not $Hit) { throw "Could not find Eclipse Temurin JDK $Feature Windows $AdArch MSI installer." }

    $Inst = $Hit.binary.installer
    return (New-SilentInstallerReleaseResult `
        -Version ([string]$Hit.version.semver) `
        -AssetName ([string]$Inst.name) `
        -DownloadUrl ([string]$Inst.link) `
        -SilentArgs '/i "{installer}" /qn /norestart INSTALLDIR="{install_dir}" ADDLOCAL=FeatureMain,FeatureEnvironment,FeatureJarFileRunWith,FeatureJavaHome' `
        -InstallerKind "MSI" `
        -ExpectedHash ([string]$Inst.checksum) `
        -Arch $NormArch `
        -RequiresAdmin $true `
        -SizeBytes ([long]$Inst.size))
}

function Resolve-RustupStandardRelease {
    param([string]$Version = "", [string]$Arch = "x64")

    $Port = Resolve-RustupPortableRelease -Version $Version -Arch $Arch
    return (New-SilentInstallerReleaseResult `
        -Version $Port.Version `
        -AssetName $Port.AssetName `
        -DownloadUrl $Port.DownloadUrl `
        -SilentArgs $Port.SilentPortableArgs `
        -InstallerKind "EXE" `
        -ExpectedHash $Port.ExpectedHash `
        -Arch $Port.Arch `
        -RequiresAdmin $false `
        -InstallEnv @{
            RUSTUP_HOME = "{install_dir}\rustup"
            CARGO_HOME  = "{install_dir}\cargo"
        })
}

function Resolve-GitHubInstallerRelease {
    param(
        [Parameter(Mandatory = $true)][string]$Repo,
        [Parameter(Mandatory = $true)][hashtable]$AssetPatterns,
        [Parameter(Mandatory = $true)][string]$SilentArgs,
        [bool]$RequiresAdmin = $false,
        [string]$ChecksumAssetPattern = "",
        [switch]$ParseBodySha256Table,
        [string]$Version = "",
        [string]$Arch = "x64"
    )

    $NormArch = Get-NormalizedArch -Arch $Arch
    $Pattern  = if ($AssetPatterns.ContainsKey($NormArch)) {
        $AssetPatterns[$NormArch]
    } elseif ($AssetPatterns.ContainsKey("any")) {
        $AssetPatterns["any"]
    } else {
        $Avail = (@($AssetPatterns.Keys) | Sort-Object) -join ", "
        throw "Architecture '$NormArch' is not supported for GitHub installer repo '$Repo' (supported: $Avail)."
    }
    if ([string]::IsNullOrWhiteSpace($Pattern)) {
        throw "Architecture '$NormArch' is not configured for GitHub installer repo '$Repo'."
    }

    $Headers = Get-PtmHttpHeaders -GitHubApi
    $Rel     = $null
    $IsValidInstaller = {
        param($Name)
        ([string]$Name) -match $Pattern -and ([string]$Name) -imatch '\.(exe|msi)$' -and ([string]$Name) -inotmatch '\.7z\.exe$'
    }

    if ([string]::IsNullOrWhiteSpace($Version) -or $Version -ieq "latest" -or $Version -ieq "stable") {
        $Releases = ConvertTo-ApiArray (Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases?per_page=15" -Headers $Headers -TimeoutSec 30 -ErrorAction Stop)
        foreach ($Candidate in $Releases) {
            if ($Candidate.draft -or $Candidate.prerelease) { continue }
            $Hit = $Candidate.assets | Where-Object { & $IsValidInstaller $_.name } | Select-Object -First 1
            if ($Hit) { $Rel = $Candidate; break }
        }
    } else {
        $Releases  = ConvertTo-ApiArray (Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases?per_page=25" -Headers $Headers -TimeoutSec 30 -ErrorAction Stop)
        $CleanWant = $Version.Trim().TrimStart('v', 'V')
        foreach ($Candidate in $Releases) {
            if ($Candidate.draft) { continue }
            $TagClean = ([string]$Candidate.tag_name).TrimStart('v', 'V')
            if ($TagClean -ieq $CleanWant -or $TagClean.StartsWith("$CleanWant.", [System.StringComparison]::OrdinalIgnoreCase)) {
                $Hit = $Candidate.assets | Where-Object { & $IsValidInstaller $_.name } | Select-Object -First 1
                if ($Hit) { $Rel = $Candidate; break }
            }
        }
    }

    if (-not $Rel) {
        throw "Could not find an official silent installer matching '$Pattern' in '$Repo'."
    }

    $Asset = $Rel.assets | Where-Object { & $IsValidInstaller $_.name } | Select-Object -First 1
    if (-not $Asset) {
        throw "Release $($Rel.tag_name) in '$Repo' had no matching installer asset."
    }

    $Hash = ""
    if ($ParseBodySha256Table -and $Rel.body) {
        $Map = Parse-ChecksumLines -RawText ([string]$Rel.body)
        if ($Map.ContainsKey($Asset.name)) { $Hash = $Map[$Asset.name] }
    }

    if ([string]::IsNullOrWhiteSpace($Hash)) {
        $Sidecar = $Rel.assets | Where-Object { $_.name -ieq "$($Asset.name).sha256" -or $_.name -ieq "$($Asset.name).sha256sum" } | Select-Object -First 1
        $ChkAsset = if ($Sidecar) {
            $Sidecar
        } elseif (-not [string]::IsNullOrWhiteSpace($ChecksumAssetPattern)) {
            $Rel.assets | Where-Object { $_.name -match $ChecksumAssetPattern } | Select-Object -First 1
        } else {
            $Rel.assets | Where-Object { $_.name -imatch '(checksums|sha256sums|hashes\.sha256|shasum\.txt|SHA-256\.txt)' } | Select-Object -First 1
        }

        if ($ChkAsset) {
            try {
                $Raw = Invoke-RestMethod -Uri $ChkAsset.browser_download_url -Headers (Get-PtmHttpHeaders) -TimeoutSec 25 -ErrorAction Stop
                $Map = Parse-ChecksumLines -RawText ([string]$Raw)
                if ($Map.ContainsKey($Asset.name)) { $Hash = $Map[$Asset.name] }
                elseif ($Map.ContainsKey("__single__")) { $Hash = $Map["__single__"] }
            } catch {
                Write-Log "Could not read checksum asset '$($ChkAsset.name)': $_" "DEBUG"
            }
        }
    }

    if ([string]::IsNullOrWhiteSpace($Hash) -and $Asset.PSObject.Properties['digest'] -and -not [string]::IsNullOrWhiteSpace([string]$Asset.digest)) {
        $RawD = ([string]$Asset.digest).Trim().ToLowerInvariant()
        if ($RawD.StartsWith("sha256:")) { $Hash = $RawD.Substring(7).Trim() }
        elseif ($RawD -match '^[0-9a-f]{64}$') { $Hash = $RawD }
    }

    $VerStr = ([string]$Rel.tag_name) -replace '^[a-zA-Z_-]+', ''
    if ([string]::IsNullOrWhiteSpace($VerStr)) { $VerStr = [string]$Rel.tag_name }
    $PubDate = if ($Rel.published_at) { ([string]$Rel.published_at).Substring(0, 10) } else { "" }

    return (New-SilentInstallerReleaseResult `
        -Version $VerStr `
        -AssetName ([string]$Asset.name) `
        -DownloadUrl ([string]$Asset.browser_download_url) `
        -SilentArgs $SilentArgs `
        -ExpectedHash $Hash `
        -Arch $NormArch `
        -RequiresAdmin $RequiresAdmin `
        -Date $PubDate `
        -SizeBytes ([long]$Asset.size))
}

function Resolve-RustupPortableRelease {
    param([string]$Version = "", [string]$Arch = "x64")

    $NormArch = Get-NormalizedArch -Arch $Arch
    $Triple   = switch ($NormArch) {
        "arm64" { "aarch64-pc-windows-msvc" }
        "x86"   { "i686-pc-windows-msvc" }
        default { "x86_64-pc-windows-msvc" }
    }

    $MetaToml = [string](Invoke-RestMethod -Uri "https://static.rust-lang.org/rustup/release-stable.toml" -Headers (Get-PtmHttpHeaders) -TimeoutSec 25 -ErrorAction Stop)
    $RustupVer = if ($MetaToml -match "(?m)^version\s*=\s*'([^']+)'") { $Matches[1] } else { "stable" }

    $Url     = "https://static.rust-lang.org/rustup/dist/$Triple/rustup-init.exe"
    $ShaRaw  = ([string](Invoke-RestMethod -Uri "$Url.sha256" -Headers (Get-PtmHttpHeaders) -TimeoutSec 25 -ErrorAction Stop)).Trim()
    $Hash    = if ($ShaRaw -match '([0-9a-fA-F]{64})') { $Matches[1] } else { "" }
    if ([string]::IsNullOrWhiteSpace($Hash)) {
        throw "Could not retrieve official SHA-256 checksum for rustup-init.exe ($Triple)."
    }

    $ToolchainChannel = if ([string]::IsNullOrWhiteSpace($Version) -or $Version -ieq "latest") { "stable" } else { $Version.Trim() }
    $SilentArgs = "-y --no-modify-path --default-toolchain $ToolchainChannel --profile default"

    return (New-PortableInstallerReleaseResult `
        -Version $RustupVer `
        -AssetName "rustup-init.exe" `
        -DownloadUrl $Url `
        -SilentPortableArgs $SilentArgs `
        -ExpectedHash $Hash `
        -Arch $NormArch `
        -InstallEnv @{
            RUSTUP_HOME = "{data_dir}\rustup"
            CARGO_HOME  = "{data_dir}\cargo"
        })
}

function Resolve-GitHubZipRelease {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Repo,

        [Parameter(Mandatory = $true)]
        [hashtable]$AssetPatterns,

        [string]$ChecksumAssetPattern = "",

        [switch]$ParseBodySha256Table,

        [switch]$IncludePrerelease,

        [string]$Version = "",

        [string]$Arch = "x64"
    )

    $NormArch = Get-NormalizedArch -Arch $Arch
    $Pattern  = if ($AssetPatterns.ContainsKey($NormArch)) {
        $AssetPatterns[$NormArch]
    } elseif ($AssetPatterns.ContainsKey("any")) {
        $AssetPatterns["any"]
    } else {
        $Avail = (@($AssetPatterns.Keys) | Sort-Object) -join ", "
        throw "Architecture '$NormArch' is not supported for GitHub repo '$Repo' (supported: $Avail)."
    }
    if ([string]::IsNullOrWhiteSpace($Pattern)) {
        throw "Architecture '$NormArch' is not configured for GitHub repo '$Repo'."
    }

    $Headers = Get-PtmHttpHeaders -GitHubApi
    $Rel     = $null

    if ([string]::IsNullOrWhiteSpace($Version) -or $Version -ieq "latest" -or $Version -ieq "stable") {
        $Releases = ConvertTo-ApiArray (Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases?per_page=15" -Headers $Headers -TimeoutSec 30 -ErrorAction Stop)
        foreach ($Candidate in $Releases) {
            if ($Candidate.draft -or ((-not $IncludePrerelease) -and $Candidate.prerelease)) { continue }
            $Hit = $Candidate.assets | Where-Object { $_.name -match $Pattern -and (Test-PortableZipUrl -AssetNameOrUrl $_.name) } | Select-Object -First 1
            if ($Hit) { $Rel = $Candidate; break }
        }
    } else {
        $Releases = ConvertTo-ApiArray (Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases?per_page=25" -Headers $Headers -TimeoutSec 30 -ErrorAction Stop)
        $CleanWant = $Version.Trim().TrimStart('v', 'V')
        foreach ($Candidate in $Releases) {
            if ($Candidate.draft) { continue }
            $TagClean = ([string]$Candidate.tag_name).TrimStart('v', 'V')
            if ($TagClean -ieq $CleanWant -or $TagClean.StartsWith("$CleanWant.", [System.StringComparison]::OrdinalIgnoreCase)) {
                $Hit = $Candidate.assets | Where-Object { $_.name -match $Pattern -and (Test-PortableZipUrl -AssetNameOrUrl $_.name) } | Select-Object -First 1
                if ($Hit) { $Rel = $Candidate; break }
            }
        }
    }

    if (-not $Rel) {
        throw "Could not find a portable .zip release matching '$Pattern' in '$Repo'."
    }

    $Asset = $Rel.assets | Where-Object { $_.name -match $Pattern -and (Test-PortableZipUrl -AssetNameOrUrl $_.name) } | Select-Object -First 1
    if (-not $Asset) {
        throw "Release $($Rel.tag_name) in '$Repo' had no matching portable .zip asset."
    }

    $Hash = ""
    # 1. Body SHA-256 table (e.g. Git for Windows)
    if ($ParseBodySha256Table -and $Rel.body) {
        $Map = Parse-ChecksumLines -RawText ([string]$Rel.body)
        if ($Map.ContainsKey($Asset.name)) { $Hash = $Map[$Asset.name] }
    }

    # 2. Dedicated checksum asset (checksums.txt, SHA256SUMS, hashes.sha256, or <asset>.sha256)
    if ([string]::IsNullOrWhiteSpace($Hash)) {
        $Sidecar = $Rel.assets | Where-Object { $_.name -ieq "$($Asset.name).sha256" -or $_.name -ieq "$($Asset.name).sha256sum" } | Select-Object -First 1
        $ChkAsset = if ($Sidecar) {
            $Sidecar
        } elseif (-not [string]::IsNullOrWhiteSpace($ChecksumAssetPattern)) {
            $Rel.assets | Where-Object { $_.name -match $ChecksumAssetPattern } | Select-Object -First 1
        } else {
            $Rel.assets | Where-Object { $_.name -imatch '(checksums|sha256sums|hashes\.sha256|shasum\.txt|SHA-256\.txt)' } | Select-Object -First 1
        }

        if ($ChkAsset) {
            try {
                $Raw = Invoke-RestMethod -Uri $ChkAsset.browser_download_url -Headers (Get-PtmHttpHeaders) -TimeoutSec 25 -ErrorAction Stop
                $Map = Parse-ChecksumLines -RawText ([string]$Raw)
                if ($Map.ContainsKey($Asset.name)) { $Hash = $Map[$Asset.name] }
                elseif ($Map.ContainsKey("__single__")) { $Hash = $Map["__single__"] }
            } catch {
                Write-Log "Could not read checksum asset '$($ChkAsset.name)': $_" "DEBUG"
            }
        }
    }

    # 3. GitHub API native asset.digest fallback ("sha256:<hex>")
    if ([string]::IsNullOrWhiteSpace($Hash) -and $Asset.PSObject.Properties['digest'] -and -not [string]::IsNullOrWhiteSpace([string]$Asset.digest)) {
        $RawD = ([string]$Asset.digest).Trim().ToLowerInvariant()
        if ($RawD.StartsWith("sha256:")) { $Hash = $RawD.Substring(7).Trim() }
        elseif ($RawD -match '^[0-9a-f]{64}$') { $Hash = $RawD }
    }

    $VerStr = ([string]$Rel.tag_name) -replace '^[a-zA-Z_-]+', ''
    if ([string]::IsNullOrWhiteSpace($VerStr)) { $VerStr = [string]$Rel.tag_name }
    $PubDate = if ($Rel.published_at) { ([string]$Rel.published_at).Substring(0, 10) } else { "" }

    return (New-ZipReleaseResult -Version $VerStr -AssetName ([string]$Asset.name) -DownloadUrl ([string]$Asset.browser_download_url) -ExpectedHash $Hash -Arch $NormArch -Date $PubDate -SizeBytes ([long]$Asset.size))
}

function Resolve-VsCodeZipRelease {
    param([string]$Channel = "stable", [string]$Arch = "x64")

    $NormArch = Get-NormalizedArch -Arch $Arch
    $Plat     = if ($NormArch -eq "arm64") { "win32-arm64-archive" } else { "win32-x64-archive" }
    $Ch       = if ($Channel -ieq "insiders") { "insider" } else { "stable" }
    $Data     = Invoke-RestMethod -Uri "https://update.code.visualstudio.com/api/update/$Plat/$Ch/latest" -Headers (Get-PtmHttpHeaders) -TimeoutSec 30 -ErrorAction Stop
    $Asset    = Split-Path -Path ([Uri]$Data.url).AbsolutePath -Leaf

    return (New-ZipReleaseResult -Version ([string]$Data.name) -AssetName $Asset -DownloadUrl ([string]$Data.url) -ExpectedHash ([string]$Data.sha256hash) -Arch $NormArch)
}

function Resolve-PythonZipRelease {
    param([string]$Version = "", [string]$Arch = "x64")

    $NormArch = Get-NormalizedArch -Arch $Arch
    $Suffix   = switch ($NormArch) { "arm64" { "-arm64" } "x86" { "-32" } default { "-64" } }
    $Data     = Invoke-RestMethod -Uri "https://www.python.org/ftp/python/index-windows.json" -Headers (Get-PtmHttpHeaders) -TimeoutSec 30 -ErrorAction Stop

    $Candidates = @($Data.versions | Where-Object {
        $_.company -eq "PythonCore" -and
        $_.url -imatch '\.zip$' -and
        ([string]$_.tag).EndsWith($Suffix) -and
        ([string]$_.tag) -notmatch 't-'
    })

    $Match = if ([string]::IsNullOrWhiteSpace($Version) -or $Version -in @("latest", "stable")) {
        $Candidates | Where-Object { ([string]$_.'sort-version') -notmatch '(a|b|rc)' } | Select-Object -First 1
    } else {
        $V = $Version.Trim().TrimStart('v')
        $Candidates | Where-Object { ([string]$_.'sort-version') -eq $V -or ([string]$_.'sort-version').StartsWith("$V.") } | Select-Object -First 1
    }

    if (-not $Match) { throw "Could not resolve portable Python .zip for arch '$NormArch' (version='$Version')." }
    $Asset = Split-Path -Path ([Uri]$Match.url).AbsolutePath -Leaf
    return (New-ZipReleaseResult -Version ([string]$Match.'sort-version') -AssetName $Asset -DownloadUrl ([string]$Match.url) -ExpectedHash ([string]$Match.hash.sha256) -Arch $NormArch)
}

function Resolve-NodeZipRelease {
    param([string]$Version = "", [string]$Arch = "x64")

    $NormArch = Get-NormalizedArch -Arch $Arch
    $FileTag  = if ($NormArch -eq "arm64") { "win-arm64-zip" } else { "win-x64-zip" }
    $ZipArch  = if ($NormArch -eq "arm64") { "arm64" } else { "x64" }
    $Index    = ConvertTo-ApiArray (Invoke-RestMethod -Uri "https://nodejs.org/dist/index.json" -Headers (Get-PtmHttpHeaders) -TimeoutSec 30 -ErrorAction Stop)

    $Entry = if ([string]::IsNullOrWhiteSpace($Version) -or $Version -in @("latest", "lts")) {
        $Index | Where-Object { $_.lts -ne $false -and $_.files -contains $FileTag } | Select-Object -First 1
    } elseif ($Version -ieq "current") {
        $Index | Where-Object { $_.files -contains $FileTag } | Select-Object -First 1
    } else {
        $V = "v" + $Version.Trim().TrimStart('v', 'V')
        $Index | Where-Object { ($_.version -ieq $V -or $_.version.StartsWith("$V.")) -and $_.files -contains $FileTag } | Select-Object -First 1
    }

    if (-not $Entry) { throw "Could not resolve Node.js portable .zip for '$Version' ($NormArch)." }
    $AssetName = "node-$($Entry.version)-win-$ZipArch.zip"
    $Url       = "https://nodejs.org/dist/$($Entry.version)/$AssetName"
    $ShaText   = Invoke-RestMethod -Uri "https://nodejs.org/dist/$($Entry.version)/SHASUMS256.txt" -Headers (Get-PtmHttpHeaders) -TimeoutSec 25 -ErrorAction Stop
    $Map       = Parse-ChecksumLines -RawText ([string]$ShaText)
    $Hash      = if ($Map.ContainsKey($AssetName)) { $Map[$AssetName] } else { "" }

    return (New-ZipReleaseResult -Version ([string]$Entry.version) -AssetName $AssetName -DownloadUrl $Url -ExpectedHash $Hash -Arch $NormArch -Date ([string]$Entry.date))
}

function Resolve-DotNetZipRelease {
    param([string]$Version = "", [string]$Arch = "x64")

    $NormArch = if ((Get-NormalizedArch -Arch $Arch) -eq "arm64") { "arm64" } else { "x64" }
    $Index    = (Invoke-RestMethod -Uri "https://builds.dotnet.microsoft.com/dotnet/release-metadata/releases-index.json" -Headers (Get-PtmHttpHeaders) -TimeoutSec 30 -ErrorAction Stop).'releases-index'

    $ChMeta = if ([string]::IsNullOrWhiteSpace($Version) -or $Version -in @("latest", "lts")) {
        $Index | Where-Object { $_.'release-type' -ieq "lts" -and $_.'support-phase' -in @("active", "maintenance") } | Select-Object -First 1
    } elseif ($Version -ieq "sts") {
        $Index | Where-Object { $_.'support-phase' -in @("active", "maintenance") } | Select-Object -First 1
    } elseif ($Version -match '^(\d+\.\d+)') {
        $Index | Where-Object { $_.'channel-version' -eq $Matches[1] } | Select-Object -First 1
    } else {
        $Index | Where-Object { $_.'release-type' -ieq "lts" } | Select-Object -First 1
    }

    if (-not $ChMeta) { throw "Could not find .NET channel matching '$Version'." }
    $Payload = Invoke-RestMethod -Uri ([string]$ChMeta.'releases.json') -Headers (Get-PtmHttpHeaders) -TimeoutSec 30 -ErrorAction Stop

    foreach ($Rel in @($Payload.releases)) {
        $Sdk = $Rel.sdk
        if (-not $Sdk -or -not $Sdk.files) { continue }
        $File = $Sdk.files | Where-Object { $_.rid -ieq "win-$NormArch" -and $_.name -imatch '\.zip$' -and $_.name -inotmatch '(internal|symbols)' } | Select-Object -First 1
        if ($File) {
            return (New-ZipReleaseResult -Version ([string]$Sdk.version) -AssetName ([string]$File.name) -DownloadUrl ([string]$File.url) -ExpectedHash ([string]$File.hash) -Arch $NormArch -Date ([string]$Rel.'release-date'))
        }
    }
    throw "Could not find .NET SDK Windows $NormArch .zip."
}

function Resolve-GoZipRelease {
    param([string]$Version = "", [string]$Arch = "x64")

    $NormArch = Get-NormalizedArch -Arch $Arch
    $GoArch   = switch ($NormArch) { "arm64" { "arm64" } "x86" { "386" } default { "amd64" } }
    $Index    = ConvertTo-ApiArray (Invoke-RestMethod -Uri "https://go.dev/dl/?mode=json&include=all" -Headers (Get-PtmHttpHeaders) -TimeoutSec 30 -ErrorAction Stop)

    $Want = $Version.Trim().ToLowerInvariant() -replace '^(go|v)', ''
    foreach ($Entry in $Index) {
        $Clean = (([string]$Entry.version) -replace '^go', '').ToLowerInvariant()
        $Ok    = if ([string]::IsNullOrWhiteSpace($Want) -or $Want -in @("latest", "stable")) { [bool]$Entry.stable }
                 elseif ($Want -match '^\d+\.\d+$') { [bool]$Entry.stable -and ($Clean -eq $Want -or $Clean.StartsWith("$Want.")) }
                 else { $Clean -eq $Want }
        if (-not $Ok) { continue }

        $File = $Entry.files | Where-Object { $_.os -ieq "windows" -and $_.kind -ieq "archive" -and $_.arch -ieq $GoArch -and $_.filename -imatch '\.zip$' } | Select-Object -First 1
        if ($File) {
            return (New-ZipReleaseResult -Version $Clean -AssetName ([string]$File.filename) -DownloadUrl "https://go.dev/dl/$($File.filename)" -ExpectedHash ([string]$File.sha256) -Arch $NormArch -SizeBytes ([long]$File.size))
        }
    }
    throw "Could not resolve Go Windows $GoArch .zip for '$Version'."
}

function Resolve-AdoptiumJavaZipRelease {
    param([string]$Version = "21", [string]$Arch = "x64")

    $NormArch = Get-NormalizedArch -Arch $Arch
    $AdArch   = if ($NormArch -eq "arm64") { "aarch64" } else { "x64" }
    $Feature  = if ($Version -match '^(\d+)') { $Matches[1] } else { "21" }
    $Url      = "https://api.adoptium.net/v3/assets/latest/$Feature/hotspot?architecture=$AdArch&image_type=jdk&os=windows&vendor=eclipse"
    $Data     = ConvertTo-ApiArray (Invoke-RestMethod -Uri $Url -Headers (Get-PtmHttpHeaders) -TimeoutSec 30 -ErrorAction Stop)
    $Hit      = $Data | Where-Object { $_.binary.package.name -imatch '\.zip$' } | Select-Object -First 1
    if (-not $Hit) { throw "Could not find Eclipse Temurin JDK $Feature Windows $AdArch .zip." }

    $Pkg = $Hit.binary.package
    return (New-ZipReleaseResult -Version ([string]$Hit.version.semver) -AssetName ([string]$Pkg.name) -DownloadUrl ([string]$Pkg.link) -ExpectedHash ([string]$Pkg.checksum) -Arch $NormArch -SizeBytes ([long]$Pkg.size))
}

function Resolve-ZigZipRelease {
    param([string]$Version = "", [string]$Arch = "x64")

    $NormArch = Get-NormalizedArch -Arch $Arch
    $ZigKey   = if ($NormArch -eq "arm64") { "aarch64-windows" } else { "x86_64-windows" }
    $Data     = Invoke-RestMethod -Uri "https://ziglang.org/download/index.json" -Headers (Get-PtmHttpHeaders) -TimeoutSec 30 -ErrorAction Stop

    $Key = if ([string]::IsNullOrWhiteSpace($Version) -or $Version -in @("latest", "stable")) {
        $Data.PSObject.Properties.Name | Where-Object { $_ -ne "master" } | Select-Object -First 1
    } else {
        $Version.Trim().TrimStart('v')
    }

    $Rel = $Data.$Key
    if (-not $Rel -or -not $Rel.$ZigKey) { throw "Could not find Zig '$Key' ($ZigKey) .zip." }
    $Build = $Rel.$ZigKey
    $Asset = Split-Path -Path ([Uri]$Build.tarball).AbsolutePath -Leaf
    return (New-ZipReleaseResult -Version $Key -AssetName $Asset -DownloadUrl ([string]$Build.tarball) -ExpectedHash ([string]$Build.shasum) -Arch $NormArch -SizeBytes ([long]$Build.size))
}

function Resolve-PhpZipRelease {
    param([string]$Version = "", [string]$Arch = "x64")

    $NormArch = Get-NormalizedArch -Arch $Arch
    $PhpArch  = if ($NormArch -eq "x86") { "x86" } else { "x64" }
    $Data     = Invoke-RestMethod -Uri "https://windows.php.net/downloads/releases/releases.json" -Headers (Get-PtmHttpHeaders) -TimeoutSec 30 -ErrorAction Stop

    $Keys   = @($Data.PSObject.Properties.Name | Sort-Object -Descending)
    $Target = if ([string]::IsNullOrWhiteSpace($Version) -or $Version -in @("latest", "stable")) {
        $Keys[0]
    } else {
        $Keys | Where-Object { $_ -eq $Version -or $Data.$_.version -eq $Version } | Select-Object -First 1
    }

    if (-not $Target) { throw "Could not find PHP release matching '$Version'." }
    $Rel    = $Data.$Target
    $NtsKey = $Rel.PSObject.Properties.Name | Where-Object { $_ -match "^nts-.*-$PhpArch$" } | Select-Object -First 1
    if (-not $NtsKey) { throw "Could not find PHP NTS $PhpArch .zip for $($Rel.version)." }

    $ZipObj = $Rel.$NtsKey.zip
    $Asset  = [string]$ZipObj.path
    return (New-ZipReleaseResult -Version ([string]$Rel.version) -AssetName $Asset -DownloadUrl "https://windows.php.net/downloads/releases/$Asset" -ExpectedHash ([string]$ZipObj.sha256) -Arch $NormArch)
}

function Resolve-FlutterZipRelease {
    param([string]$Version = "", [string]$Arch = "x64")

    $NormArch = Get-NormalizedArch -Arch $Arch
    if ($NormArch -ne "x64") {
        throw "Official Flutter Windows SDK .zip is published for x64 only; architecture '$NormArch' is not supported by upstream."
    }

    $Data = Invoke-RestMethod -Uri "https://storage.googleapis.com/flutter_infra_release/releases/releases_windows.json" -Headers (Get-PtmHttpHeaders) -TimeoutSec 30 -ErrorAction Stop
    $Rel  = if ([string]::IsNullOrWhiteSpace($Version) -or $Version -in @("latest", "stable")) {
        $Hash = $Data.current_release.stable
        $Data.releases | Where-Object { $_.hash -eq $Hash -and (-not $_.dart_sdk_arch -or $_.dart_sdk_arch -ieq "x64") } | Select-Object -First 1
    } elseif ($Version -ieq "beta") {
        $Hash = $Data.current_release.beta
        $Data.releases | Where-Object { $_.hash -eq $Hash -and (-not $_.dart_sdk_arch -or $_.dart_sdk_arch -ieq "x64") } | Select-Object -First 1
    } else {
        $Data.releases | Where-Object { $_.version -eq $Version.Trim().TrimStart('v') -and (-not $_.dart_sdk_arch -or $_.dart_sdk_arch -ieq "x64") } | Select-Object -First 1
    }

    if (-not $Rel) { throw "Could not find Flutter Windows x64 .zip release for '$Version'." }
    $Url   = "$($Data.base_url.TrimEnd('/'))/$($Rel.archive.TrimStart('/'))"
    $Asset = Split-Path -Path $Rel.archive -Leaf
    return (New-ZipReleaseResult -Version ([string]$Rel.version) -AssetName $Asset -DownloadUrl $Url -ExpectedHash ([string]$Rel.sha256) -Arch "x64")
}

function Resolve-GradleZipRelease {
    param([string]$Version = "", [string]$Arch = "x64")

    $Entry = if ([string]::IsNullOrWhiteSpace($Version) -or $Version -in @("latest", "stable")) {
        Invoke-RestMethod -Uri "https://services.gradle.org/versions/current" -Headers (Get-PtmHttpHeaders) -TimeoutSec 30 -ErrorAction Stop
    } else {
        $All = ConvertTo-ApiArray (Invoke-RestMethod -Uri "https://services.gradle.org/versions/all" -Headers (Get-PtmHttpHeaders) -TimeoutSec 30 -ErrorAction Stop)
        $All | Where-Object { $_.version -eq $Version.Trim().TrimStart('v') } | Select-Object -First 1
    }

    if (-not $Entry) { throw "Could not find Gradle .zip release for '$Version'." }
    $Hash  = (Invoke-RestMethod -Uri ([string]$Entry.checksumUrl) -Headers (Get-PtmHttpHeaders) -TimeoutSec 20 -ErrorAction Stop).Trim()
    $Asset = Split-Path -Path ([Uri]$Entry.downloadUrl).AbsolutePath -Leaf
    return (New-ZipReleaseResult -Version ([string]$Entry.version) -AssetName $Asset -DownloadUrl ([string]$Entry.downloadUrl) -ExpectedHash $Hash -Arch "any")
}

function Resolve-MavenZipRelease {
    param([string]$Version = "", [string]$Arch = "x64")

    $Ver = $Version.Trim().TrimStart('v')
    if ([string]::IsNullOrWhiteSpace($Ver) -or $Ver -in @("latest", "stable")) {
        $Html = [string](Invoke-RestMethod -Uri "https://downloads.apache.org/maven/maven-3/" -Headers (Get-PtmHttpHeaders) -TimeoutSec 25 -ErrorAction Stop)
        $Vers = @([regex]::Matches($Html, 'href="(3\.\d+\.\d+)/"') | ForEach-Object { $_.Groups[1].Value } | Sort-Object { [version]$_ } -Descending)
        if ($Vers.Count -eq 0) { throw "Could not discover latest Apache Maven 3.x version." }
        $Ver = $Vers[0]
    }

    $Major = ($Ver -split '\.')[0]
    $Asset = "apache-maven-$Ver-bin.zip"
    $Url   = "https://downloads.apache.org/maven/maven-$Major/$Ver/binaries/$Asset"
    $Hash  = ""
    try {
        $Raw = [string](Invoke-RestMethod -Uri "$Url.sha512" -Headers (Get-PtmHttpHeaders) -TimeoutSec 20 -ErrorAction Stop)
        if ($Raw -match '([0-9a-fA-F]{128})') { $Hash = $Matches[1] }
    } catch {}

    return (New-ZipReleaseResult -Version $Ver -AssetName $Asset -DownloadUrl $Url -ExpectedHash $Hash -Arch "any")
}

function Resolve-TerraformZipRelease {
    param([string]$Version = "", [string]$Arch = "x64")

    $NormArch = Get-NormalizedArch -Arch $Arch
    $TfArch   = switch ($NormArch) { "arm64" { "arm64" } "x86" { "386" } default { "amd64" } }
    $Ver      = $Version.Trim().TrimStart('v')
    if ([string]::IsNullOrWhiteSpace($Ver) -or $Ver -in @("latest", "stable")) {
        $Ck  = Invoke-RestMethod -Uri "https://checkpoint-api.hashicorp.com/v1/check/terraform" -Headers (Get-PtmHttpHeaders) -TimeoutSec 25 -ErrorAction Stop
        $Ver = [string]$Ck.current_version
    }

    $Asset = "terraform_${Ver}_windows_${TfArch}.zip"
    $Base  = "https://releases.hashicorp.com/terraform/$Ver"
    $Map   = Parse-ChecksumLines -RawText ([string](Invoke-RestMethod -Uri "$Base/terraform_${Ver}_SHA256SUMS" -Headers (Get-PtmHttpHeaders) -TimeoutSec 25 -ErrorAction Stop))
    $Hash  = if ($Map.ContainsKey($Asset)) { $Map[$Asset] } else { "" }

    return (New-ZipReleaseResult -Version $Ver -AssetName $Asset -DownloadUrl "$Base/$Asset" -ExpectedHash $Hash -Arch $NormArch)
}

function Resolve-HelmZipRelease {
    param([string]$Version = "", [string]$Arch = "x64")

    $NormArch = Get-NormalizedArch -Arch $Arch
    $HelmArch = if ($NormArch -eq "arm64") { "arm64" } else { "amd64" }
    $Tag      = $Version.Trim()
    if ([string]::IsNullOrWhiteSpace($Tag) -or $Tag -in @("latest", "stable")) {
        $Rel = Invoke-RestMethod -Uri "https://api.github.com/repos/helm/helm/releases/latest" -Headers (Get-PtmHttpHeaders -GitHubApi) -TimeoutSec 25 -ErrorAction Stop
        $Tag = [string]$Rel.tag_name
    } elseif (-not $Tag.StartsWith("v")) {
        $Tag = "v$Tag"
    }

    $Asset = "helm-$Tag-windows-$HelmArch.zip"
    $Url   = "https://get.helm.sh/$Asset"
    $Hash  = ""
    try {
        $Raw = [string](Invoke-RestMethod -Uri "$Url.sha256sum" -Headers (Get-PtmHttpHeaders) -TimeoutSec 20 -ErrorAction Stop)
        if ($Raw -match '([0-9a-fA-F]{64})') { $Hash = $Matches[1] }
    } catch {}

    return (New-ZipReleaseResult -Version $Tag.TrimStart('v') -AssetName $Asset -DownloadUrl $Url -ExpectedHash $Hash -Arch $NormArch)
}

function Resolve-FfmpegZipRelease {
    param([string]$Variant = "essentials", [string]$Arch = "x64")

    $NormArch = Get-NormalizedArch -Arch $Arch
    if ($NormArch -ne "x64") {
        throw "Official gyan.dev FFmpeg builds are published for Windows x64 only; architecture '$NormArch' is not supported by upstream."
    }

    $Ver   = ([string](Invoke-RestMethod -Uri "https://www.gyan.dev/ffmpeg/builds/release-version" -Headers (Get-PtmHttpHeaders) -TimeoutSec 20 -ErrorAction Stop)).Trim()
    $Kind  = if ($Variant -ieq "full") { "full" } else { "essentials" }
    $Asset = "ffmpeg-release-$Kind.zip"
    $Url   = "https://www.gyan.dev/ffmpeg/builds/$Asset"
    $Hash  = ""
    try {
        $Raw = ([string](Invoke-RestMethod -Uri "$Url.sha256" -Headers (Get-PtmHttpHeaders) -TimeoutSec 20 -ErrorAction Stop)).Trim()
        if ($Raw -match '([0-9a-fA-F]{64})') { $Hash = $Matches[1] }
    } catch {}

    return (New-ZipReleaseResult -Version $Ver -AssetName $Asset -DownloadUrl $Url -ExpectedHash $Hash -Arch "x64")
}

function Resolve-MariaDbRelease {
    param(
        [ValidateSet("msi", "zip")]
        [string]$Kind = "msi",
        [string]$Version = "",
        [string]$Arch = "x64"
    )

    $NormArch = Get-NormalizedArch -Arch $Arch
    if ($NormArch -ne "x64") {
        throw "Official MariaDB Windows packages are published for x64 only; architecture '$NormArch' is not supported."
    }

    $Headers = Get-PtmHttpHeaders
    $Index   = Invoke-RestMethod -Uri "https://downloads.mariadb.org/rest-api/mariadb/" -Headers $Headers -TimeoutSec 25 -ErrorAction Stop
    $Majors  = ConvertTo-ApiArray $Index.major_releases
    $Major   = if ([string]::IsNullOrWhiteSpace($Version) -or $Version -in @("latest", "stable")) {
        $Majors | Where-Object { $_.release_status -ieq "Stable" } | Select-Object -First 1
    } else {
        $CleanV = $Version.Trim().TrimStart('v')
        $Majors | Where-Object { ([string]$_.release_id) -eq $CleanV -or $CleanV.StartsWith("$([string]$_.release_id).") } | Select-Object -First 1
    }
    if (-not $Major) { throw "Could not find MariaDB release series matching '$Version'." }

    $RelData  = Invoke-RestMethod -Uri "https://downloads.mariadb.org/rest-api/mariadb/$($Major.release_id)/" -Headers $Headers -TimeoutSec 25 -ErrorAction Stop
    $VerKeys  = @($RelData.releases.PSObject.Properties.Name)
    $VerKey   = if (-not [string]::IsNullOrWhiteSpace($Version) -and ($VerKeys -contains $Version.Trim())) { $Version.Trim() } else { $VerKeys[0] }
    $Files    = ConvertTo-ApiArray $RelData.releases.$VerKey.files

    $ExtPat = if ($Kind -eq "msi") { '^mariadb-[0-9.]+-winx64\.msi$' } else { '^mariadb-[0-9.]+-winx64\.zip$' }
    $Hit    = $Files | Where-Object { $_.os -ieq "Windows" -and $_.file_name -imatch $ExtPat } | Select-Object -First 1
    if (-not $Hit) { throw "Could not find MariaDB Windows $Kind package for v$VerKey." }

    $Hash = if ($Hit.checksum -and $Hit.checksum.sha256sum) { [string]$Hit.checksum.sha256sum } else { "" }
    $Url  = ([string]$Hit.file_download_url) -replace '^http://', 'https://'
    $Name = [string]$Hit.file_name

    if ($Kind -eq "msi") {
        return (New-SilentInstallerReleaseResult `
            -Version $VerKey `
            -AssetName $Name `
            -DownloadUrl $Url `
            -SilentArgs '/i "{installer}" /qn /norestart INSTALLDIR="{install_dir}"' `
            -InstallerKind "MSI" `
            -ExpectedHash $Hash `
            -Arch "x64" `
            -RequiresAdmin $true)
    }
    return (New-ZipReleaseResult -Version $VerKey -AssetName $Name -DownloadUrl $Url -ExpectedHash $Hash -Arch "x64")
}

function Resolve-MongoDbRelease {
    param(
        [ValidateSet("msi", "zip")]
        [string]$Kind = "msi",
        [string]$Version = "",
        [string]$Arch = "x64"
    )

    $NormArch = Get-NormalizedArch -Arch $Arch
    if ($NormArch -ne "x64") {
        throw "Official MongoDB Community Windows packages are published for x64 only; architecture '$NormArch' is not supported."
    }

    $Data = Invoke-RestMethod -Uri "https://downloads.mongodb.org/current.json" -Headers (Get-PtmHttpHeaders) -TimeoutSec 25 -ErrorAction Stop
    $Vers = ConvertTo-ApiArray $Data.versions
    $Rel  = if ([string]::IsNullOrWhiteSpace($Version) -or $Version -in @("latest", "stable")) {
        $Vers | Where-Object { $_.production_release -eq $true } | Select-Object -First 1
    } else {
        $V = $Version.Trim().TrimStart('v')
        $Vers | Where-Object { $_.version -eq $V -or ([string]$_.version).StartsWith("$V.") } | Select-Object -First 1
    }
    if (-not $Rel) { throw "Could not find MongoDB Community release matching '$Version'." }

    $Dl = (ConvertTo-ApiArray $Rel.downloads) | Where-Object { $_.target -ieq "windows" -and $_.edition -ieq "base" } | Select-Object -First 1
    if (-not $Dl) { throw "Could not find MongoDB Windows x64 download for v$($Rel.version)." }

    if ($Kind -eq "msi") {
        $Url  = [string]$Dl.msi
        $Name = Split-Path -Path ([Uri]$Url).AbsolutePath -Leaf
        $Hash = Get-OptionalSidecarChecksum -ChecksumUrl "$Url.sha256" -AssetName $Name
        return (New-SilentInstallerReleaseResult `
            -Version ([string]$Rel.version) `
            -AssetName $Name `
            -DownloadUrl $Url `
            -SilentArgs '/i "{installer}" /qn /norestart INSTALLLOCATION="{install_dir}\" SHOULD_INSTALL_COMPASS="0"' `
            -InstallerKind "MSI" `
            -ExpectedHash $Hash `
            -ExpectedHashAlgorithm $(if ($Hash) { "SHA256" } else { "" }) `
            -Arch "x64" `
            -RequiresAdmin $true)
    }

    $Url  = [string]$Dl.archive.url
    $Name = Split-Path -Path ([Uri]$Url).AbsolutePath -Leaf
    $Hash = if ($Dl.archive.sha256) { [string]$Dl.archive.sha256 } else { "" }
    return (New-ZipReleaseResult -Version ([string]$Rel.version) -AssetName $Name -DownloadUrl $Url -ExpectedHash $Hash -Arch "x64")
}

function Resolve-PostgreSqlRelease {
    param(
        [ValidateSet("exe", "zip")]
        [string]$Kind = "exe",
        [string]$Version = "",
        [string]$Arch = "x64"
    )

    $NormArch = Get-NormalizedArch -Arch $Arch
    if ($NormArch -ne "x64") {
        throw "Official EDB PostgreSQL Windows packages are published for x64 only; architecture '$NormArch' is not supported."
    }

    $Html = (Invoke-WebRequest -Uri "https://www.enterprisedb.com/download-postgresql-binaries" -Headers (Get-PtmHttpHeaders) -TimeoutSec 25 -ErrorAction Stop).Content
    $AllMatches = @([regex]::Matches($Html, 'postgresql-([0-9.]+-\d+)-windows-x64-binaries\.zip'))
    if ($AllMatches.Count -eq 0) { throw "Could not discover official PostgreSQL EDB Windows releases." }

    $ChosenVer = ""
    if ([string]::IsNullOrWhiteSpace($Version) -or $Version -in @("latest", "stable")) {
        $ChosenVer = $AllMatches[0].Groups[1].Value
    } else {
        $V = $Version.Trim().TrimStart('v')
        foreach ($M in $AllMatches) {
            $Cand = $M.Groups[1].Value
            if ($Cand -eq $V -or $Cand.StartsWith("$V.") -or $Cand.StartsWith("$V-")) { $ChosenVer = $Cand; break }
        }
    }
    if ([string]::IsNullOrWhiteSpace($ChosenVer)) { throw "Could not find PostgreSQL Windows release matching '$Version'." }

    $CleanVer = ($ChosenVer -split '-')[0]
    if ($Kind -eq "exe") {
        $Name = "postgresql-$ChosenVer-windows-x64.exe"
        $Url  = "https://get.enterprisedb.com/postgresql/$Name"
        $Hash = Get-OptionalSidecarChecksum -ChecksumUrl "$Url.sha256" -AssetName $Name
        return (New-SilentInstallerReleaseResult `
            -Version $CleanVer `
            -AssetName $Name `
            -DownloadUrl $Url `
            -SilentArgs '--mode unattended --unattendedmodeui none --prefix "{install_dir}" --datadir "{install_dir}\data" --superpassword "{pg_super_password}"' `
            -InstallerKind "EXE" `
            -ExpectedHash $Hash `
            -ExpectedHashAlgorithm $(if ($Hash) { "SHA256" } else { "" }) `
            -Arch "x64" `
            -RequiresAdmin $true)
    }

    $Name = "postgresql-$ChosenVer-windows-x64-binaries.zip"
    $Url  = "https://get.enterprisedb.com/postgresql/$Name"
    $Hash = Get-OptionalSidecarChecksum -ChecksumUrl "$Url.sha256" -AssetName $Name
    return (New-ZipReleaseResult -Version $CleanVer -AssetName $Name -DownloadUrl $Url -ExpectedHash $Hash -ExpectedHashAlgorithm $(if ($Hash) { "SHA256" } else { "" }) -Arch "x64")
}

function Resolve-SqliteZipRelease {
    param([string]$Version = "", [string]$Arch = "x64")

    $NormArch = Get-NormalizedArch -Arch $Arch
    if ($NormArch -ne "x64") {
        throw "Official SQLite CLI tools .zip is published for Windows x64 only; architecture '$NormArch' is not supported."
    }

    $Html = (Invoke-WebRequest -Uri "https://www.sqlite.org/download.html" -Headers (Get-PtmHttpHeaders) -TimeoutSec 25 -ErrorAction Stop).Content
    $CsvMatch = [regex]::Match($Html, '(?m)^PRODUCT,([^,]+),(\d{4}/sqlite-tools-win-x64-\d+\.zip),(\d+),([0-9a-fA-F]{64})\r?$')
    if ($CsvMatch.Success) {
        $VerStr  = $CsvMatch.Groups[1].Value.Trim()
        $RelPath = $CsvMatch.Groups[2].Value.Trim()
        $Size    = [long]$CsvMatch.Groups[3].Value
        $Sha3    = $CsvMatch.Groups[4].Value.Trim().ToLowerInvariant()
        $Asset   = Split-Path -Path $RelPath -Leaf
        return (New-ZipReleaseResult -Version $VerStr -AssetName $Asset -DownloadUrl "https://www.sqlite.org/$RelPath" -ExpectedHash $Sha3 -ExpectedHashAlgorithm "SHA3-256" -Arch "x64" -SizeBytes $Size)
    }

    $M = [regex]::Match($Html, '(\d{4}/sqlite-tools-win-x64-(\d+)\.zip)')
    if (-not $M.Success) { throw "Could not discover official SQLite Windows x64 tools .zip from sqlite.org." }

    $RelPath = $M.Groups[1].Value
    $Num     = $M.Groups[2].Value
    $Asset   = Split-Path -Path $RelPath -Leaf
    $VerStr  = if ($Num.Length -eq 7) {
        "$([int]$Num.Substring(0,1)).$([int]$Num.Substring(1,2)).$([int]$Num.Substring(3,2))"
    } else { $Num }

    return (New-ZipReleaseResult -Version $VerStr -AssetName $Asset -DownloadUrl "https://www.sqlite.org/$RelPath" -ExpectedHash "" -Arch "x64")
}

function Resolve-AndroidCmdLineZipRelease {
    param([string]$Version = "", [string]$Arch = "x64")

    $NormArch = Get-NormalizedArch -Arch $Arch
    if ($NormArch -notin @("x64", "arm64")) {
        throw "Official Android SDK Command-Line Tools .zip is not supported on architecture '$NormArch'."
    }

    $Xml = (Invoke-WebRequest -Uri "https://dl.google.com/android/repository/repository2-3.xml" -Headers (Get-PtmHttpHeaders) -TimeoutSec 25 -ErrorAction Stop).Content
    $MatchesAll = @([regex]::Matches($Xml, 'commandlinetools-win-(\d+)_latest\.zip'))
    if ($MatchesAll.Count -eq 0) { throw "Could not discover Android SDK Command-Line Tools .zip from dl.google.com." }

    $Latest = $MatchesAll | Sort-Object { [long]$_.Groups[1].Value } -Descending | Select-Object -First 1
    $Asset  = $Latest.Value
    $Build  = $Latest.Groups[1].Value
    return (New-ZipReleaseResult -Version $Build -AssetName $Asset -DownloadUrl "https://dl.google.com/android/repository/$Asset" -ExpectedHash "" -Arch $NormArch)
}
