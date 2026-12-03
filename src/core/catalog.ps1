# ==============================================================================
# Single-Source-of-Truth Pluggable Toolchain Catalog
# ==============================================================================
# Auto-discovers built-in category packs under src\toolchains\*.ps1 and user
# drop-in packs under src\toolchains\custom\*.ps1 (ignoring _*.ps1 & *.disabled.ps1).

$SrcRoot = Split-Path -Path $PSScriptRoot -Parent
if (-not (Get-Command -Name Resolve-GitHubZipRelease -ErrorAction SilentlyContinue)) {
    . "$PSScriptRoot\resolvers.ps1"
}

function Get-PtmCatalog {
    [CmdletBinding()]
    param(
        [string]$ToolchainsDir = (Join-Path $SrcRoot 'toolchains'),
        [switch]$Strict
    )

    $categories    = [System.Collections.Generic.List[hashtable]]::new()
    $seenCategory  = @{}
    $seenToolchain = @{}

    foreach ($ScanDir in @($ToolchainsDir, (Join-Path $ToolchainsDir 'custom'))) {
        if (-not (Test-Path -LiteralPath $ScanDir -PathType Container)) { continue }

        $files = Get-ChildItem -LiteralPath $ScanDir -Filter '*.ps1' -File -ErrorAction SilentlyContinue |
            Where-Object { -not $_.Name.StartsWith('_') -and -not $_.Name.EndsWith('.disabled.ps1') } |
            Sort-Object Name

        foreach ($file in $files) {
            try {
                $cat = & $file.FullName
            } catch {
                if ($Strict) { throw "Failed to load toolchain module '$($file.Name)': $($_.Exception.Message)" }
                Write-Warning "Skipped invalid toolchain module '$($file.Name)': $($_.Exception.Message)"
                continue
            }

            $validShape = ($cat -is [hashtable] -and $cat.ContainsKey('CategoryId') -and $cat.ContainsKey('Name') -and $cat.ContainsKey('Toolchains'))
            if (-not $validShape) {
                if ($Strict) { throw "Invalid toolchain module '$($file.Name)': expected a hashtable with CategoryId, Name, and Toolchains." }
                Write-Warning "Skipped invalid toolchain module '$($file.Name)': missing required CategoryId/Name/Toolchains."
                continue
            }

            $categoryId = [string]$cat.CategoryId
            if ([string]::IsNullOrWhiteSpace($categoryId)) {
                if ($Strict) { throw "Invalid toolchain module '$($file.Name)': CategoryId must not be empty." }
                Write-Warning "Skipped invalid toolchain module '$($file.Name)': CategoryId must not be empty."
                continue
            }

            # Deterministic duplicate policy: built-ins load first, then custom\; IDs are
            # never silently merged or overridden. Reusing a built-in CategoryId or
            # toolchain Id (including from a custom pack) is a hard error.
            if ($seenCategory.ContainsKey($categoryId)) {
                throw "Duplicate category id '$categoryId' in '$($file.Name)' (already declared by '$($seenCategory[$categoryId])')."
            }
            $seenCategory[$categoryId] = $file.Name

            $toolchains = @($cat.Toolchains)
            if (@($toolchains | Where-Object { -not ($_ -is [hashtable]) }).Count -gt 0) {
                if ($Strict) { throw "Invalid toolchain module '$($file.Name)': every entry in Toolchains must be a hashtable." }
                Write-Warning "Skipped invalid toolchain module '$($file.Name)': every entry in Toolchains must be a hashtable."
                continue
            }

            if (-not $cat.ContainsKey('MenuKey') -or [string]::IsNullOrWhiteSpace([string]$cat.MenuKey)) {
                $cat.MenuKey = [string]($categories.Count + 1)
            }
            if (-not $cat.ContainsKey('Optional')) {
                $cat.Optional = ($ScanDir -like '*\custom')
            }

            for ($i = 0; $i -lt $toolchains.Count; $i++) {
                $tc = $toolchains[$i]
                $toolchainId = [string]$tc['Id']
                if ([string]::IsNullOrWhiteSpace($toolchainId)) {
                    if ($Strict) { throw "Invalid toolchain #$($i + 1) in category '$categoryId' ('$($file.Name)'): Id must not be empty." }
                    Write-Warning "Invalid toolchain #$($i + 1) in category '$categoryId' ('$($file.Name)'): Id must not be empty."
                } elseif ($seenToolchain.ContainsKey($toolchainId)) {
                    throw "Duplicate toolchain id '$toolchainId' in '$($file.Name)' (already declared by '$($seenToolchain[$toolchainId])')."
                } else {
                    $seenToolchain[$toolchainId] = $file.Name
                }

                $tc.CategoryId   = $cat.CategoryId
                $tc.CategoryName = $cat.Name
                if (-not $tc.ContainsKey('MenuKey') -or [string]::IsNullOrWhiteSpace([string]$tc.MenuKey)) {
                    $tc.MenuKey = [string]($i + 1)
                }
            }
            $categories.Add($cat)
        }
    }

    return ,$categories.ToArray()
}

function Get-PtmAllToolchains {
    param([string]$ToolchainsDir = (Join-Path $SrcRoot 'toolchains'))

    $all = [System.Collections.Generic.List[hashtable]]::new()
    foreach ($cat in (Get-PtmCatalog -ToolchainsDir $ToolchainsDir)) {
        foreach ($tc in $cat.Toolchains) { $all.Add($tc) }
    }
    return ,$all.ToArray()
}

function Find-PtmToolchain {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Id,

        [string]$ToolchainsDir = (Join-Path $SrcRoot 'toolchains')
    )

    $needle = $Id.Trim().ToLowerInvariant()
    foreach ($tc in (Get-PtmAllToolchains -ToolchainsDir $ToolchainsDir)) {
        if ($tc.Id -ieq $needle) { return $tc }
        if ($tc.ContainsKey('Aliases') -and $tc.Aliases) {
            foreach ($a in $tc.Aliases) {
                if ($a -ieq $needle) { return $tc }
            }
        }
    }
    return $null
}

function Search-PtmCatalog {
    param(
        [string]$Query = '',

        [string]$ToolchainsDir = (Join-Path $SrcRoot 'toolchains')
    )

    $q       = $Query.Trim().ToLowerInvariant()
    $matches = [System.Collections.Generic.List[hashtable]]::new()

    foreach ($cat in (Get-PtmCatalog -ToolchainsDir $ToolchainsDir)) {
        foreach ($tc in $cat.Toolchains) {
            $tagStr = if ($tc.ContainsKey('Tags') -and $tc.Tags) { ($tc.Tags -join ' ') } else { '' }
            $hay    = ("$($tc.Id) $($tc.Name) $($tc.Summary) $($cat.Name) $tagStr").ToLowerInvariant()
            if ([string]::IsNullOrWhiteSpace($q) -or $hay.Contains($q)) {
                $matches.Add(@{
                    CategoryId   = $cat.CategoryId
                    CategoryName = $cat.Name
                    Toolchain    = $tc
                })
            }
        }
    }

    return ,$matches.ToArray()
}
