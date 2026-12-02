# ==============================================================================
# Official Portable ZIP-Only Release & Checksum Resolvers
# ==============================================================================
# Every resolver enforces pure .zip archives via Assert-PortableZipAsset.
# SFX (.7z.exe) archives and native installers (.exe / .msi) are strictly blocked.

$SrcRoot = Split-Path -Path $PSScriptRoot -Parent
if (-not (Get-Command -Name Write-Log -ErrorAction SilentlyContinue)) {
    . "$SrcRoot\event\logger.ps1"
}
if (-not (Get-Command -Name Assert-PortableZipAsset -ErrorAction SilentlyContinue)) {
    . "$SrcRoot\utility\filesystem.ps1"
}

function Get-PtmHttpHeaders {
    param([switch]$GitHubApi)

    $Headers = @{ "User-Agent" = "Portable-Toolchain-Manager-PS7/1.0" }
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
        # Format 2: Markdown table "filename.zip | <hash>" (Git for Windows)
        if ($T -match '^\|?\s*([A-Za-z0-9._-]+\.zip)\s*\|\s*([0-9a-fA-F]{64})\s*\|?$') {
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

function New-ZipReleaseResult {
    param(
        [Parameter(Mandatory = $true)][string]$Version,
        [Parameter(Mandatory = $true)][string]$AssetName,
        [Parameter(Mandatory = $true)][string]$DownloadUrl,
        [string]$ExpectedHash = "",
        [string]$Arch = "x64",
        [string]$Date = "",
        [long]$SizeBytes = 0
    )

    Assert-PortableZipAsset -AssetName $AssetName -DownloadUrl $DownloadUrl
    return @{
        Version      = $Version.TrimStart('v', 'V')
        AssetName    = $AssetName
        DownloadUrl  = $DownloadUrl
        ExpectedHash = $ExpectedHash.Trim().ToLowerInvariant()
        Arch         = $Arch
        Date         = $Date
        SizeBytes    = $SizeBytes
        ArchiveType  = "zip"
    }
}

function Resolve-GitHubZipRelease {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Repo,

        [Parameter(Mandatory = $true)]
        [hashtable]$AssetPatterns,

        [string]$ChecksumAssetPattern = "",

        [switch]$ParseBodySha256Table,

        [string]$Version = "",

        [string]$Arch = "x64"
    )

    $NormArch = Get-NormalizedArch -Arch $Arch
    $Pattern  = if ($AssetPatterns.ContainsKey($NormArch)) { $AssetPatterns[$NormArch] } else { $AssetPatterns["x64"] }
    if ([string]::IsNullOrWhiteSpace($Pattern)) {
        throw "Architecture '$NormArch' is not configured for GitHub repo '$Repo'."
    }

    $Headers = Get-PtmHttpHeaders -GitHubApi
    $Rel     = $null

    if ([string]::IsNullOrWhiteSpace($Version) -or $Version -ieq "latest" -or $Version -ieq "stable") {
        $Releases = ConvertTo-ApiArray (Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases?per_page=15" -Headers $Headers -TimeoutSec 30 -ErrorAction Stop)
        foreach ($Candidate in $Releases) {
            if ($Candidate.draft -or $Candidate.prerelease) { continue }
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

    $Data = Invoke-RestMethod -Uri "https://storage.googleapis.com/flutter_infra_release/releases/releases_windows.json" -Headers (Get-PtmHttpHeaders) -TimeoutSec 30 -ErrorAction Stop
    $Rel  = if ([string]::IsNullOrWhiteSpace($Version) -or $Version -in @("latest", "stable")) {
        $Hash = $Data.current_release.stable
        $Data.releases | Where-Object { $_.hash -eq $Hash } | Select-Object -First 1
    } elseif ($Version -ieq "beta") {
        $Hash = $Data.current_release.beta
        $Data.releases | Where-Object { $_.hash -eq $Hash } | Select-Object -First 1
    } else {
        $Data.releases | Where-Object { $_.version -eq $Version.Trim().TrimStart('v') } | Select-Object -First 1
    }

    if (-not $Rel) { throw "Could not find Flutter Windows .zip release for '$Version'." }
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
