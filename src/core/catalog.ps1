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
        [string]$ToolchainsDir = (Join-Path $SrcRoot 'toolchains')
    )

    $categories = [System.Collections.Generic.List[hashtable]]::new()

    foreach ($ScanDir in @($ToolchainsDir, (Join-Path $ToolchainsDir 'custom'))) {
        if (-not (Test-Path -LiteralPath $ScanDir -PathType Container)) { continue }

        $files = Get-ChildItem -LiteralPath $ScanDir -Filter '*.ps1' -File -ErrorAction SilentlyContinue |
            Where-Object { -not $_.Name.StartsWith('_') -and -not $_.Name.EndsWith('.disabled.ps1') } |
            Sort-Object Name

        foreach ($file in $files) {
            try {
                $cat = & $file.FullName
                if ($cat -is [hashtable] -and $cat.ContainsKey('CategoryId') -and $cat.ContainsKey('Name') -and $cat.ContainsKey('Toolchains')) {
                    if (-not $cat.ContainsKey('MenuKey') -or [string]::IsNullOrWhiteSpace([string]$cat.MenuKey)) {
                        $cat.MenuKey = [string]($categories.Count + 1)
                    }
                    if (-not $cat.ContainsKey('Optional')) {
                        $cat.Optional = ($ScanDir -like '*\custom')
                    }
                    for ($i = 0; $i -lt $cat.Toolchains.Count; $i++) {
                        $tc = $cat.Toolchains[$i]
                        $tc.CategoryId   = $cat.CategoryId
                        $tc.CategoryName = $cat.Name
                        if (-not $tc.ContainsKey('MenuKey') -or [string]::IsNullOrWhiteSpace([string]$tc.MenuKey)) {
                            $tc.MenuKey = [string]($i + 1)
                        }
                    }
                    $categories.Add($cat)
                }
            } catch {
                Write-Warning "Skipped invalid toolchain module '$($file.Name)': $($_.Exception.Message)"
            }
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
