# ==============================================================================
# Filesystem Utility: Package & Silent Installer Download, Verify, Extract & Delete
# ==============================================================================
# Supports official silent installers (.exe / .msi) and portable .zip archives.
# Verifies file headers (PKZIP / Windows PE / MSI) and SHA-256 / SHA-512 hashes,
# while blocking unsupported self-extracting .7z.exe stubs.

if (-not (Get-Command -Name Write-Log -ErrorAction SilentlyContinue)) {
    . "$(Split-Path -Path $PSScriptRoot -Parent)\event\logger.ps1"
}

function Test-IsSystemProtectedDirectory {
    param(
        [string]$Directory,
        [switch]$AllowProgramFilesChildren
    )

    if ([string]::IsNullOrWhiteSpace($Directory)) { return $true }
    $Clean = $Directory.Trim().Trim('"')
    if ($Clean -match '(^|[\\/])\.\.([\\/]|$)') { return $true }
    if (-not [System.IO.Path]::IsPathFullyQualified($Clean)) { return $true }

    try {
        $Full = [System.IO.Path]::GetFullPath($Clean).TrimEnd('\')
    } catch {
        return $true
    }

    # Drive roots and UNC locations are never valid recursive-deletion targets.
    if ($Full -match '^[A-Za-z]:$' -or $Full.StartsWith('\\')) { return $true }
    if ($Full -imatch '^[A-Za-z]:\\Users$') { return $true }

    # Protect the current profile and well-known user folders by their actual paths,
    # including systems where those folders were redirected away from %USERPROFILE%.
    $ExactPaths = [System.Collections.Generic.List[string]]::new()
    foreach ($EnvName in @('USERPROFILE', 'APPDATA', 'LOCALAPPDATA', 'TEMP', 'TMP', 'OneDrive')) {
        $EnvValue = [Environment]::GetEnvironmentVariable($EnvName)
        if (-not [string]::IsNullOrWhiteSpace($EnvValue)) { $ExactPaths.Add($EnvValue.Trim().Trim('"').TrimEnd('\')) }
    }
    foreach ($KnownFolder in @('Desktop', 'MyDocuments', 'MyPictures', 'MyMusic', 'MyVideos')) {
        try {
            $FolderEnum = [Enum]::Parse([Environment+SpecialFolder], $KnownFolder)
            $KnownPath = [Environment]::GetFolderPath($FolderEnum)
            if (-not [string]::IsNullOrWhiteSpace($KnownPath)) { $ExactPaths.Add($KnownPath.TrimEnd('\')) }
        } catch {}
    }
    foreach ($ExactPath in $ExactPaths) {
        if ($Full.Equals($ExactPath, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    }

    # Protect profile roots and common data folders for other local users too.
    if ($Full -imatch '^[A-Za-z]:\\Users\\[^\\]+(?:\\(?:Desktop|Documents|Downloads|Music|Pictures|Videos|OneDrive|AppData|AppData\\Local|AppData\\Roaming|AppData\\Local\\Temp))?$') {
        return $true
    }

    if ($Full -imatch '^[A-Za-z]:\\(Windows|ProgramData)(\\|$)') { return $true }
    if ($Full -imatch '^[A-Za-z]:\\Users\\[^\\]+\\AppData\\Local\\Microsoft\\WindowsApps(\\|$)') { return $true }

    if ($Full -imatch '^[A-Za-z]:\\(Program Files|Program Files \(x86\))(\\|$)') {
        $IsExactRoot = ($Full -imatch '^[A-Za-z]:\\(Program Files|Program Files \(x86\))$')
        return (-not $AllowProgramFilesChildren -or $IsExactRoot)
    }

    return $false
}

function Resolve-PtmSafeDirectoryPath {
    param(
        [string]$Directory,
        [switch]$AllowProgramFilesChildren
    )

    if ([string]::IsNullOrWhiteSpace($Directory)) {
        throw "Install directory must not be empty."
    }
    $Clean = $Directory.Trim().Trim('"')
    if ($Clean -match '(^|[\\/])\.\.([\\/]|$)') {
        throw "Install directory '$Directory' must not contain parent-directory ('..') segments."
    }
    if (-not [System.IO.Path]::IsPathFullyQualified($Clean)) {
        throw "Install directory '$Directory' must be an absolute, fully qualified path."
    }

    try {
        $Full = [System.IO.Path]::GetFullPath($Clean)
    } catch {
        throw "Install directory '$Directory' is invalid: $($_.Exception.Message)"
    }
    $Comparable = $Full.TrimEnd('\')
    $Root = [System.IO.Path]::GetPathRoot($Full)
    if (-not [string]::IsNullOrWhiteSpace($Root) -and $Comparable.Equals($Root.TrimEnd('\'), [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing drive or share root '$Full' as an install/delete target."
    }
    if (Test-IsSystemProtectedDirectory -Directory $Full -AllowProgramFilesChildren:$AllowProgramFilesChildren) {
        throw "Refusing protected directory '$Full' as an install/delete target."
    }

    return $Comparable
}

function Test-PortableZipUrl {
    param(
        [Parameter(Mandatory = $true)]
        [string]$AssetNameOrUrl
    )

    if ([string]::IsNullOrWhiteSpace($AssetNameOrUrl)) { return $false }

    $Clean = $AssetNameOrUrl.Trim()
    # Strip query string / fragment for extension inspection
    $PathPart = ($Clean -split '[?#]')[0]

    # Explicitly reject self-extracting archives and native installers
    if ($PathPart -imatch '\.(7z\.exe|exe|msi|msix|msixbundle|cab|dmg|pkg)$') {
        return $false
    }

    return ($PathPart -imatch '\.zip$')
}

function Assert-PortableZipAsset {
    param(
        [Parameter(Mandatory = $true)]
        [string]$AssetName,

        [string]$DownloadUrl = ""
    )

    if (-not (Test-PortableZipUrl -AssetNameOrUrl $AssetName)) {
        throw "Invalid .zip asset '$AssetName': expected a pure .zip archive."
    }
    if (-not [string]::IsNullOrWhiteSpace($DownloadUrl) -and ($DownloadUrl -imatch '\.7z\.exe(?:[?#]|$)')) {
        throw "Blocked SFX archive download URL '$DownloadUrl'. Self-extracting .7z.exe archives are not supported."
    }
}

function Test-FileIsWindowsInstaller {
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath
    )

    if (-not (Test-Path -LiteralPath $FilePath -PathType Leaf)) { return $false }
    $Buf = New-Object byte[] 4
    $Fs  = [System.IO.File]::OpenRead($FilePath)
    try {
        $Read = $Fs.Read($Buf, 0, 4)
        if ($Read -lt 4) { return $false }
        # Windows PE executable: MZ (0x4D 0x5A)
        $IsPe  = ($Buf[0] -eq 0x4D -and $Buf[1] -eq 0x5A)
        # Windows Installer MSI (OLE Compound File): D0 CF 11 E0
        $IsMsi = ($Buf[0] -eq 0xD0 -and $Buf[1] -eq 0xCF -and $Buf[2] -eq 0x11 -and $Buf[3] -eq 0xE0)
        return ($IsPe -or $IsMsi)
    } finally {
        $Fs.Dispose()
    }
}

function Assert-SilentInstallerAsset {
    param(
        [Parameter(Mandatory = $true)][string]$AssetName,
        [Parameter(Mandatory = $true)][string]$SilentArgs,
        [string]$DownloadUrl = ""
    )

    if ([string]::IsNullOrWhiteSpace($SilentArgs)) {
        throw "Blocked installer '$AssetName': SilentArgs is required so every installation runs silently."
    }
    if ($AssetName -imatch '\.7z\.exe$' -or $DownloadUrl -imatch '\.7z\.exe(?:[?#]|$)') {
        throw "Blocked SFX archive '$AssetName'. Self-extracting .7z.exe archives are not allowed."
    }
    if ($AssetName -inotmatch '\.(exe|msi)$') {
        throw "Unsupported silent installer asset '$AssetName' (expected official .exe or .msi with silent custom-directory flags)."
    }
}

function Assert-SilentPortableInstallerAsset {
    param(
        [Parameter(Mandatory = $true)][string]$AssetName,
        [Parameter(Mandatory = $true)][string]$SilentPortableArgs,
        [string]$DownloadUrl = ""
    )

    if ([string]::IsNullOrWhiteSpace($SilentPortableArgs)) {
        throw "Blocked portable-mode installer '$AssetName': SilentPortableArgs is required so installers always run silently."
    }
    if ($AssetName -imatch '\.7z\.exe$' -or $DownloadUrl -imatch '\.7z\.exe(?:[?#]|$)') {
        throw "Blocked SFX archive '$AssetName'. Self-extracting .7z.exe archives are not allowed."
    }
    if ($AssetName -inotmatch '\.exe$') {
        throw "Unsupported silent portable-mode installer asset '$AssetName' (expected official .exe with silent portable flags)."
    }
}

function Test-FileIsPkZip {
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath
    )

    if (-not (Test-Path -LiteralPath $FilePath -PathType Leaf)) { return $false }
    $Buf = New-Object byte[] 4
    $Fs  = [System.IO.File]::OpenRead($FilePath)
    try {
        $Read = $Fs.Read($Buf, 0, 4)
        if ($Read -lt 4) { return $false }
        # PK\x03\x04 (standard ZIP) or PK\x05\x06 (empty ZIP)
        return ($Buf[0] -eq 0x50 -and $Buf[1] -eq 0x4B -and (($Buf[2] -eq 0x03 -and $Buf[3] -eq 0x04) -or ($Buf[2] -eq 0x05 -and $Buf[3] -eq 0x06)))
    } finally {
        $Fs.Dispose()
    }
}

function Invoke-FileDownloadWithProgress {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Uri,

        [Parameter(Mandatory = $true)]
        [string]$OutFile,

        [string]$TaskLabel = "Downloading",

        [int]$TimeoutMinutes = 20,

        [switch]$AllowSilentPortableInstaller,

        [switch]$AllowSilentInstaller
    )

    $IsInstallerDownload = $AllowSilentPortableInstaller.IsPresent -or $AllowSilentInstaller.IsPresent

    if ($Uri -imatch '\.7z\.exe(?:[?#]|$)') {
        throw "Refusing to download SFX archive: '$Uri'."
    }
    if (-not $IsInstallerDownload -and ($Uri -imatch '\.(exe|msi)(?:[?#]|$)')) {
        throw "Expected a .zip archive URL, but received installer '$Uri' without -AllowSilentInstaller."
    }

    Write-Log "Initiating HTTP GET download: '$Uri' -> '$OutFile'" "DEBUG"

    $ParentDir = Split-Path -Path $OutFile -Parent
    if (-not [string]::IsNullOrWhiteSpace($ParentDir) -and -not (Test-Path -LiteralPath $ParentDir)) {
        New-Item -ItemType Directory -Path $ParentDir -Force | Out-Null
    }

    $PartFile = "$OutFile.part"
    if (Test-Path -LiteralPath $PartFile) {
        Remove-Item -LiteralPath $PartFile -Force -ErrorAction SilentlyContinue
    }

    $Handler = [System.Net.Http.HttpClientHandler]::new()
    $Handler.AllowAutoRedirect = $true
    $Handler.AutomaticDecompression = [System.Net.DecompressionMethods]::GZip -bor [System.Net.DecompressionMethods]::Deflate

    $Client = [System.Net.Http.HttpClient]::new($Handler)
    $Client.Timeout = [TimeSpan]::FromMinutes($TimeoutMinutes)
    $Client.DefaultRequestHeaders.UserAgent.ParseAdd("Toolchain-Manager-PS7/1.0")

    try {
        $Response = $Client.GetAsync($Uri, [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
        Write-Log "HTTP status: $([int]$Response.StatusCode) $($Response.ReasonPhrase)" "DEBUG"
        $Response.EnsureSuccessStatusCode() | Out-Null

        $FinalUri    = $Response.RequestMessage.RequestUri.AbsoluteUri
        $TotalBytes  = if ($Response.Content.Headers.ContentLength) { [long]$Response.Content.Headers.ContentLength } else { 0L }
        $TotalMB     = [Math]::Round($TotalBytes / 1MB, 1)

        if ($FinalUri -imatch '\.7z\.exe(?:[?#]|$)') {
            throw "Redirected URL '$FinalUri' points to an unsupported .7z.exe SFX archive."
        }
        if (-not $IsInstallerDownload -and ($FinalUri -imatch '\.(exe|msi)(?:[?#]|$)')) {
            throw "Redirected URL '$FinalUri' points to an installer, but a .zip archive was expected."
        }

        $InStream   = $Response.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
        $OutStream  = [System.IO.File]::Create($PartFile)
        $Buffer     = New-Object byte[] 65536
        $Downloaded = 0L
        $Sw         = [System.Diagnostics.Stopwatch]::StartNew()

        try {
            while (($Read = $InStream.Read($Buffer, 0, $Buffer.Length)) -gt 0) {
                $OutStream.Write($Buffer, 0, $Read)
                $Downloaded += $Read

                $DownMB  = [Math]::Round($Downloaded / 1MB, 1)
                $Sec     = [Math]::Max(0.1, $Sw.Elapsed.TotalSeconds)
                $SpeedMB = [Math]::Round(($Downloaded / 1MB) / $Sec, 1)

                if ($TotalBytes -gt 0) {
                    $Pct = [Math]::Min(100, [Math]::Floor(($Downloaded / $TotalBytes) * 100))
                    Show-WgetProgress -Task $TaskLabel -Percent $Pct -Stats ("{0,5:N1}/{1:N1}MB {2,4:N1}MB/s" -f $DownMB, $TotalMB, $SpeedMB)
                } else {
                    Show-WgetProgress -Task $TaskLabel -Percent 50 -Stats ("{0,5:N1}MB {1,4:N1}MB/s" -f $DownMB, $SpeedMB)
                }
            }
        }
        finally {
            $OutStream.Dispose()
            $InStream.Dispose()
        }

        $Sw.Stop()
        if ($Downloaded -le 0) {
            throw "Downloaded file is empty (0 bytes) from '$FinalUri'."
        }

        if ($IsInstallerDownload) {
            if (-not (Test-FileIsWindowsInstaller -FilePath $PartFile)) {
                throw "Downloaded installer from '$FinalUri' failed Windows PE/MSI header verification."
            }
        } elseif (-not (Test-FileIsPkZip -FilePath $PartFile)) {
            throw "Downloaded file from '$FinalUri' failed PKZIP magic-byte verification (not a genuine .zip archive)."
        }

        if (Test-Path -LiteralPath $OutFile) {
            Remove-Item -LiteralPath $OutFile -Force
        }
        [System.IO.File]::Move($PartFile, $OutFile)

        $FinalMB  = [Math]::Round($Downloaded / 1MB, 1)
        $AvgSpeed = [Math]::Round($FinalMB / [Math]::Max(0.1, $Sw.Elapsed.TotalSeconds), 1)
        Show-WgetProgress -Task $TaskLabel -Percent 100 -Stats ("{0:N1}MB ({1:N1}MB/s)" -f $FinalMB, $AvgSpeed) -Complete
        $KindTag = if ($IsInstallerDownload) { "verified installer" } else { "verified PKZIP" }
        Write-Log "Download completed ($KindTag): $Downloaded bytes ($FinalMB MB) in $([Math]::Round($Sw.Elapsed.TotalSeconds, 2))s" "SUCCESS"

        return @{
            Path         = $OutFile
            FinalUri     = $FinalUri
            BytesWritten = $Downloaded
            ElapsedSec   = [Math]::Round($Sw.Elapsed.TotalSeconds, 2)
        }
    }
    catch {
        Clear-ProgressLine
        if (Test-Path -LiteralPath $PartFile) {
            Remove-Item -LiteralPath $PartFile -Force -ErrorAction SilentlyContinue
        }
        throw
    }
    finally {
        $Client.Dispose()
        $Handler.Dispose()
    }
}

function Get-PtmChecksumAlgorithmName {
    param(
        [string]$ExpectedHash = "",
        [string]$Algorithm = ""
    )

    if (-not [string]::IsNullOrWhiteSpace($Algorithm)) {
        $Norm = $Algorithm.Trim().ToUpperInvariant() -replace '_', '-'
        switch ($Norm) {
            { $_ -in @("SHA256", "SHA-256") }  { return "SHA256" }
            { $_ -in @("SHA512", "SHA-512") }  { return "SHA512" }
            { $_ -in @("SHA3-256", "SHA3256") } { return "SHA3-256" }
            default {
                throw "Unsupported checksum algorithm '$Algorithm'. Expected SHA256, SHA512, or SHA3-256."
            }
        }
    }

    $Clean = ([string]$ExpectedHash).Trim().ToLowerInvariant()
    if ($Clean -match '^sha3[-_]?256:(.+)$') { return "SHA3-256" }
    if ($Clean -match '^sha256:(.+)$')      { return "SHA256" }
    if ($Clean -match '^sha512:(.+)$')      { return "SHA512" }
    if ([string]::IsNullOrWhiteSpace($Clean)) { return "" }

    switch ($Clean.Length) {
        64  { return "SHA256" }
        128 { return "SHA512" }
        default {
            throw "Unsupported checksum length ($($Clean.Length) hex chars). Expected SHA-256 (64), SHA3-256 (64), or SHA-512 (128)."
        }
    }
}

function Get-FileHashHex {
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath,

        [ValidateSet("SHA256", "SHA512", "SHA3-256")]
        [string]$Algorithm = "SHA256"
    )

    if (-not (Test-Path -LiteralPath $FilePath -PathType Leaf)) {
        throw "Cannot compute ${Algorithm}: file not found at '$FilePath'."
    }

    $Hasher = switch ($Algorithm) {
        "SHA512" {
            [System.Security.Cryptography.SHA512]::Create()
        }
        "SHA3-256" {
            $Sha3Type = [type]::GetType('System.Security.Cryptography.SHA3_256, System.Security.Cryptography', $false)
            if (-not $Sha3Type) {
                throw "SHA3-256 is not available in this .NET runtime."
            }
            if (-not $Sha3Type::IsSupported) {
                throw "SHA3-256 is not supported on this OS/platform."
            }
            $Sha3Type::Create()
        }
        default {
            [System.Security.Cryptography.SHA256]::Create()
        }
    }

    $Stream = [System.IO.File]::OpenRead($FilePath)
    try {
        $HashBytes = $Hasher.ComputeHash($Stream)
        return ([System.BitConverter]::ToString($HashBytes) -replace '-', '').ToLowerInvariant()
    }
    finally {
        $Stream.Dispose()
        $Hasher.Dispose()
    }
}

function Get-FileSha256 {
    param([Parameter(Mandatory = $true)][string]$FilePath)
    return (Get-FileHashHex -FilePath $FilePath -Algorithm "SHA256")
}

function Get-FileSha512 {
    param([Parameter(Mandatory = $true)][string]$FilePath)
    return (Get-FileHashHex -FilePath $FilePath -Algorithm "SHA512")
}

function Get-FileSha3_256 {
    param([Parameter(Mandatory = $true)][string]$FilePath)
    return (Get-FileHashHex -FilePath $FilePath -Algorithm "SHA3-256")
}

function Test-FileChecksum {
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath,

        [Parameter(Mandatory = $true)]
        [string]$ExpectedHash,

        [string]$Algorithm = ""
    )

    $RawExpected = $ExpectedHash.Trim().ToLowerInvariant()
    $Alg         = Get-PtmChecksumAlgorithmName -ExpectedHash $RawExpected -Algorithm $Algorithm
    $Expected    = $RawExpected -replace '^(?:sha3[-_]?256|sha256|sha512):', ''
    $Expected    = $Expected.Trim()

    $Actual = Get-FileHashHex -FilePath $FilePath -Algorithm $Alg
    Write-Log "$Alg check | Expected='$Expected' | Actual='$Actual'" "DEBUG"

    if ($Actual -eq $Expected) {
        Write-Log "$Alg checksum verified ($($Actual.Substring(0, 16))...)." "SUCCESS"
        return $true
    }

    Write-Log "$Alg checksum MISMATCH! Expected '$Expected', got '$Actual'." "ERROR"
    return $false
}

function Expand-ZipWithProgress {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ZipPath,

        [Parameter(Mandatory = $true)]
        [string]$DestinationPath,

        [switch]$PreserveData,

        [switch]$StripSingleTopDir,

        [string]$TaskLabel = "Extracting"
    )

    if (-not (Test-FileIsPkZip -FilePath $ZipPath)) {
        throw "Archive '$ZipPath' is not a valid PKZIP file."
    }

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    Write-Log "Opening ZIP archive '$ZipPath' -> '$DestinationPath' (PreserveData=$($PreserveData.IsPresent), StripSingleTopDir=$($StripSingleTopDir.IsPresent))" "DEBUG"

    if (-not (Test-Path -LiteralPath $DestinationPath)) {
        New-Item -ItemType Directory -Path $DestinationPath -Force | Out-Null
    }

    $Sw      = [System.Diagnostics.Stopwatch]::StartNew()
    $Archive = [System.IO.Compression.ZipFile]::OpenRead($ZipPath)

    try {
        $Entries        = $Archive.Entries
        $Total          = [Math]::Max(1, $Entries.Count)
        $Current        = 0
        $ExtractedFiles = 0
        $SkippedCount   = 0

        $DestFull   = [System.IO.Path]::GetFullPath($DestinationPath).TrimEnd('\', '/')
        $DestPrefix = $DestFull + [System.IO.Path]::DirectorySeparatorChar

        $StripPrefix = ""
        if ($StripSingleTopDir -and $Entries.Count -gt 0) {
            $TopRoots  = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            $AllNested = $true
            foreach ($E in $Entries) {
                $Norm = ($E.FullName -replace '\\', '/').TrimStart('/')
                if ([string]::IsNullOrWhiteSpace($Norm)) { continue }
                $SlashIdx = $Norm.IndexOf('/')
                if ($SlashIdx -le 0) {
                    $AllNested = $false
                    break
                }
                [void]$TopRoots.Add($Norm.Substring(0, $SlashIdx))
                if ($TopRoots.Count -gt 1) {
                    $AllNested = $false
                    break
                }
            }
            if ($AllNested -and $TopRoots.Count -eq 1) {
                $StripPrefix = (@($TopRoots)[0]) + "/"
                Write-Log "Auto-stripping single archive root folder '$StripPrefix'." "DEBUG"
            }
        }

        foreach ($Entry in $Entries) {
            $Current++
            $Pct = [Math]::Floor(($Current / $Total) * 100)
            Show-WgetProgress -Task $TaskLabel -Percent $Pct -Stats "$Current/$Total entries"

            $NormEntry = ($Entry.FullName -replace '\\', '/').TrimStart('/')
            if (-not [string]::IsNullOrWhiteSpace($StripPrefix) -and $NormEntry.StartsWith($StripPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
                $NormEntry = $NormEntry.Substring($StripPrefix.Length)
            }
            if ([string]::IsNullOrWhiteSpace($NormEntry)) { continue }

            if ($PreserveData -and ($NormEntry -match '^data(/|$)' -or $NormEntry -ieq 'toolchain-portable.json')) {
                $SkippedCount++
                continue
            }

            $RelativeName = $NormEntry -replace '/', '\'
            $TargetPath   = [System.IO.Path]::GetFullPath((Join-Path $DestFull $RelativeName))

            # Zip Slip protection with strict directory-boundary check
            if (-not $TargetPath.StartsWith($DestPrefix, [System.StringComparison]::OrdinalIgnoreCase) -and
                -not $TargetPath.Equals($DestFull, [System.StringComparison]::OrdinalIgnoreCase)) {
                $SkippedCount++
                Write-Log "Blocked unsafe archive entry outside destination: '$($Entry.FullName)'" "WARN"
                continue
            }

            if ($Entry.FullName.EndsWith("/") -or $Entry.FullName.EndsWith("\") -or [string]::IsNullOrEmpty($Entry.Name)) {
                if (-not [System.IO.Directory]::Exists($TargetPath)) {
                    [void][System.IO.Directory]::CreateDirectory($TargetPath)
                }
            } else {
                $ParentDir = [System.IO.Path]::GetDirectoryName($TargetPath)
                if (-not [string]::IsNullOrWhiteSpace($ParentDir) -and -not [System.IO.Directory]::Exists($ParentDir)) {
                    [void][System.IO.Directory]::CreateDirectory($ParentDir)
                }
                [System.IO.Compression.ZipFileExtensions]::ExtractToFile($Entry, $TargetPath, $true)
                $ExtractedFiles++
            }
        }

        $Sw.Stop()
        Show-WgetProgress -Task $TaskLabel -Percent 100 -Stats "$ExtractedFiles files extracted" -Complete
        Write-Log "Extraction completed: $ExtractedFiles files extracted, $SkippedCount skipped, in $([Math]::Round($Sw.Elapsed.TotalSeconds, 2))s." "SUCCESS"

        return @{
            TotalEntries   = $Entries.Count
            ExtractedFiles = $ExtractedFiles
            SkippedCount   = $SkippedCount
            ElapsedSec     = [Math]::Round($Sw.Elapsed.TotalSeconds, 2)
        }
    }
    finally {
        $Archive.Dispose()
    }
}

function Remove-FolderWithProgress {
    param(
        [Parameter(Mandatory = $true)]
        [string]$FolderPath,

        [string]$TaskLabel = "Deleting Files",
        [switch]$AllowProgramFilesChildren
    )

    $FolderPath = Resolve-PtmSafeDirectoryPath -Directory $FolderPath -AllowProgramFilesChildren:$AllowProgramFilesChildren
    if (-not [System.IO.Directory]::Exists($FolderPath)) {
        return $true
    }

    $Sw = [System.Diagnostics.Stopwatch]::StartNew()
    Show-WgetProgress -Task $TaskLabel -Percent 5 -Stats "Indexing..."

    $Files = [System.Collections.Generic.List[string]]::new()
    $Dirs  = [System.Collections.Generic.List[string]]::new()

    try {
        foreach ($F in [System.IO.Directory]::EnumerateFiles($FolderPath, "*", [System.IO.SearchOption]::AllDirectories)) { $Files.Add($F) }
        foreach ($D in [System.IO.Directory]::EnumerateDirectories($FolderPath, "*", [System.IO.SearchOption]::AllDirectories)) { $Dirs.Add($D) }
    } catch {
        Get-ChildItem -LiteralPath $FolderPath -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object {
            if ($_.PSIsContainer) { $Dirs.Add($_.FullName) } else { $Files.Add($_.FullName) }
        }
    }

    $TotalItems = [Math]::Max(1, $Files.Count + $Dirs.Count)
    $Processed  = 0

    foreach ($FilePath in $Files) {
        $Processed++
        if ($Processed % 40 -eq 0 -or $Processed -eq $Files.Count) {
            $Pct = 5 + [Math]::Floor(($Processed / $TotalItems) * 85)
            Show-WgetProgress -Task $TaskLabel -Percent $Pct -Stats "$Processed/$TotalItems items"
        }
        try { [System.IO.File]::Delete($FilePath) }
        catch [System.UnauthorizedAccessException] {
            try {
                [System.IO.File]::SetAttributes($FilePath, [System.IO.FileAttributes]::Normal)
                [System.IO.File]::Delete($FilePath)
            } catch {}
        }
        catch {}
    }

    foreach ($DirPath in ($Dirs | Sort-Object -Property Length -Descending)) {
        $Processed++
        if ($Processed % 25 -eq 0 -or $Processed -eq $TotalItems) {
            $Pct = 5 + [Math]::Floor(($Processed / $TotalItems) * 90)
            Show-WgetProgress -Task $TaskLabel -Percent $Pct -Stats "$Processed/$TotalItems items"
        }
        try { [System.IO.Directory]::Delete($DirPath, $false) }
        catch {
            try {
                [System.IO.File]::SetAttributes($DirPath, [System.IO.FileAttributes]::Directory)
                [System.IO.Directory]::Delete($DirPath, $true)
            } catch {}
        }
    }

    try {
        if ([System.IO.Directory]::Exists($FolderPath)) { [System.IO.Directory]::Delete($FolderPath, $true) }
    } catch {
        cmd /c "rd /s /q `"$FolderPath`"" 2>$null
    }

    $Sw.Stop()
    Show-WgetProgress -Task $TaskLabel -Percent 100 -Stats "$TotalItems items ($([Math]::Round($Sw.Elapsed.TotalSeconds, 1))s)" -Complete
    return (-not [System.IO.Directory]::Exists($FolderPath))
}

function Clear-ToolchainRuntimePayload {
    param(
        [Parameter(Mandatory = $true)]
        [string]$InstallDir,

        [string[]]$PreserveNames = @("data", "toolchain-portable.json"),
        [switch]$AllowProgramFilesChildren
    )

    $CleanDir = Resolve-PtmSafeDirectoryPath -Directory $InstallDir -AllowProgramFilesChildren:$AllowProgramFilesChildren
    if (-not [System.IO.Directory]::Exists($CleanDir)) { return $true }

    $PreserveSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($P in @("data", "toolchain-portable.json")) { [void]$PreserveSet.Add($P) }
    foreach ($P in $PreserveNames) {
        if (-not [string]::IsNullOrWhiteSpace($P)) { [void]$PreserveSet.Add($P.Trim()) }
    }

    Write-Log "Cleaning previous runtime payload in '$CleanDir' (preserving: $($PreserveSet -join ', '))..." "INFO"
    $AllOk = $true

    Get-ChildItem -LiteralPath $CleanDir -Force -ErrorAction SilentlyContinue | ForEach-Object {
        if ($PreserveSet.Contains($_.Name)) { return }
        if ($_.PSIsContainer) {
            $Ok = Remove-FolderWithProgress -FolderPath $_.FullName -TaskLabel "Cleaning $($_.Name)" -AllowProgramFilesChildren:$AllowProgramFilesChildren
            if (-not $Ok) { $AllOk = $false }
        } else {
            try {
                [System.IO.File]::SetAttributes($_.FullName, [System.IO.FileAttributes]::Normal)
                [System.IO.File]::Delete($_.FullName)
            } catch {
                Write-Log "Could not delete '$($_.FullName)': $_" "WARN"
                $AllOk = $false
            }
        }
    }

    return $AllOk
}

function Stop-ProcessesInDir {
    param(
        [Parameter(Mandatory = $true)]
        [string]$InstallDir
    )

    $DirPrefix = $InstallDir.Trim().Trim('"').TrimEnd('\') + "\"
    $Stopped   = 0

    $Matching = @(Get-Process -ErrorAction SilentlyContinue | Where-Object {
        try { $_.Path -and $_.Path.StartsWith($DirPrefix, [System.StringComparison]::OrdinalIgnoreCase) }
        catch { $false }
    })

    if ($Matching.Count -gt 0) {
        Write-Log "Stopping $($Matching.Count) running process(es) inside '$InstallDir'..." "WARN"
        foreach ($Proc in $Matching) {
            try {
                Stop-Process -Id $Proc.Id -Force -ErrorAction Stop
                $Stopped++
            } catch {}
        }
        Start-Sleep -Milliseconds 1000
    }

    return $Stopped
}
