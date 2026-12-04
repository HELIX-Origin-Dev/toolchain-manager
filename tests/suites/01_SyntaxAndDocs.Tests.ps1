#Requires -Version 7.0

BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
}

Describe 'Toolchain Manager — Syntax, Launcher & Documentation Integrity' {
    It 'passes PowerShell 7 AST syntax validation across all src\ and tests\ scripts' {
        $Files = Get-ChildItem -Path (Join-Path $script:RepoRoot 'src'), (Join-Path $script:RepoRoot 'tests') -Filter '*.ps1' -Recurse -File
        $Files.Count | Should -BeGreaterOrEqual 20
        foreach ($F in $Files) {
            $Tokens = $null; $Errors = $null
            $null = [System.Management.Automation.Language.Parser]::ParseFile($F.FullName, [ref]$Tokens, [ref]$Errors)
            $Errors.Count | Should -Be 0
        }
    }

    It 'verifies ToolchainManager.bat, README.txt, and #Requires -Version 7.0 on src\menu.ps1' {
        Test-Path -LiteralPath (Join-Path $script:RepoRoot 'ToolchainManager.bat') -PathType Leaf | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $script:RepoRoot 'PortableToolchainManager.bat') -PathType Leaf | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $script:RepoRoot 'README.txt') -PathType Leaf | Should -BeTrue

        $First = (Get-Content -LiteralPath (Join-Path $script:RepoRoot 'src\menu.ps1') -TotalCount 1).Trim()
        $First | Should -Be '#Requires -Version 7.0'
    }

    It 'keeps docs/CNAME aligned with the book.toml canonical site URL' {
        $bookToml = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'book.toml') -Raw
        $cname    = [regex]::Match($bookToml, '(?m)^\s*cname\s*=\s*"([^"]+)"').Groups[1].Value
        $siteUrl  = [regex]::Match($bookToml, '(?m)^\s*site-url\s*=\s*"([^"]+)"').Groups[1].Value
        $cnameFile = (Get-Content -LiteralPath (Join-Path $script:RepoRoot 'docs\CNAME') -Raw).Trim()

        $cname    | Should -Not -BeNullOrEmpty
        $siteUrl  | Should -Not -BeNullOrEmpty
        ([uri]$siteUrl).Host | Should -Be $cname
        $cnameFile | Should -Be $cname
    }

    It 'contains zero broken relative Markdown links or heading anchors across all repository docs' {
        $GetHeadingSlugs = {
            param([string]$MarkdownText)
            $Slugs = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            $Counts = @{}
            $InFence = $false
            foreach ($Line in ($MarkdownText -split "`r?`n")) {
                if ($Line -match '^\s*(```|~~~)') { $InFence = -not $InFence; continue }
                if ($InFence) { continue }
                if ($Line -match '^\s{0,3}#{1,6}\s+(.+?)\s*#*\s*$') {
                    $Raw = $Matches[1] -replace '`', ''
                    $Raw = [regex]::Replace($Raw, '\[([^\]]+)\]\([^)]+\)', '$1')
                    $Raw = $Raw -replace '<[^>]+>', ''
                    $Slug = ($Raw.ToLowerInvariant() -replace '[^a-z0-9\s-]', '' -replace '\s', '-')
                    if ([string]::IsNullOrWhiteSpace($Slug)) { continue }
                    if ($Counts.ContainsKey($Slug)) {
                        $Counts[$Slug]++
                        $null = $Slugs.Add("$Slug-$($Counts[$Slug])")
                    } else {
                        $Counts[$Slug] = 0
                        $null = $Slugs.Add($Slug)
                    }
                }
            }
            return $Slugs
        }

        $MdFiles   = Get-ChildItem -Path $script:RepoRoot -Recurse -Filter '*.md' -File
        $SlugCache = @{}
        foreach ($F in $MdFiles) {
            $SlugCache[$F.FullName] = & $GetHeadingSlugs (Get-Content -LiteralPath $F.FullName -Raw)
        }

        $Broken = [System.Collections.Generic.List[string]]::new()
        foreach ($F in $MdFiles) {
            $Text = Get-Content -LiteralPath $F.FullName -Raw
            foreach ($M in [regex]::Matches($Text, '\[[^\]]+\]\(([^)]+)\)')) {
                $Href = $M.Groups[1].Value.Trim()
                if ($Href -match '^(https?:|mailto:)') { continue }

                $Parts    = $Href -split '#', 2
                $HrefPath = $Parts[0].Trim()
                $Anchor   = if ($Parts.Count -gt 1) { $Parts[1].Trim() } else { '' }

                $TargetFile = if ([string]::IsNullOrWhiteSpace($HrefPath)) {
                    $F.FullName
                } else {
                    $Resolved = Join-Path $F.DirectoryName $HrefPath
                    if (-not (Test-Path -LiteralPath $Resolved)) {
                        $Broken.Add("$($F.Name) -> $Href")
                        continue
                    }
                    (Resolve-Path -LiteralPath $Resolved).Path
                }

                if (-not [string]::IsNullOrWhiteSpace($Anchor) -and $SlugCache.ContainsKey($TargetFile)) {
                    if (-not $SlugCache[$TargetFile].Contains($Anchor)) {
                        $Broken.Add("$($F.Name) -> $Href (missing #$Anchor)")
                    }
                }
            }
        }
        $Broken.Count | Should -Be 0
    }

    It 'keeps CLI flags and README mode badges aligned with Show-CliHelp and Get-ToolchainSupportedModes' {
        foreach ($M in @(
            'src\event\logger.ps1',
            'src\utility\filesystem.ps1',
            'src\core\config.ps1',
            'src\core\resolvers.ps1',
            'src\core\catalog.ps1',
            'src\core\lifecycle.ps1'
        )) {
            . (Join-Path $script:RepoRoot $M)
        }

        $MenuRaw   = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'src\menu.ps1') -Raw
        $HelpBlock = [regex]::Match($MenuRaw, '(?s)function Show-CliHelp\s*\{.*?"@\s*\|').Value
        $ReadmeTxt = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'README.txt') -Raw
        $ReadmeMd  = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'README.md') -Raw
        $CliDoc    = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'docs\user\cli-reference.md') -Raw

        foreach ($CoreFlag in @('--list', '--search', '--status', '--install', '--migrate', '--update', '--configure', '--profiles', '--uninstall', '--verify-pkg', '--verify-zip', '--export', '--mode', '--standard', '--portable', '--dedupe', '--skip-verify', '--force', '--dry-run', '--save-config', '--restore-config', '--reinstall-packages')) {
            $HelpBlock | Should -Match ([regex]::Escape($CoreFlag))
            $CliDoc    | Should -Match ([regex]::Escape($CoreFlag))
        }
        foreach ($QuickFlag in @('--list', '--search', '--verify-pkg', '--verify-zip', '--install', '--migrate', '--portable', '--skip-verify', '--update', '--profiles', '--status', '--uninstall')) {
            $ReadmeTxt | Should -Match ([regex]::Escape($QuickFlag))
            $ReadmeMd  | Should -Match ([regex]::Escape($QuickFlag))
        }

        foreach ($M in [regex]::Matches($ReadmeMd, '`([a-z0-9-]+)`(?:\s*\([^)]+\))?\s*\*\((Std|Port|Std\+Port)\)\*')) {
            $Id    = $M.Groups[1].Value
            $Badge = $M.Groups[2].Value
            $Tc    = Find-PtmToolchain -Id $Id -ToolchainsDir (Join-Path $script:RepoRoot 'src\toolchains')
            $Tc | Should -Not -BeNullOrEmpty
            $Label = (Get-ToolchainSupportedModes -Toolchain $Tc).Label
            $Exp   = switch ($Label) { 'STD-ONLY' { 'Std' } 'PORTABLE' { 'Port' } 'STD+PORT' { 'Std+Port' } default { $Label } }
            $Badge | Should -Be $Exp
        }
    }

    It 'declares the live-suite directive consistently with the Pester Live tag' {
        $SuiteFiles = Get-ChildItem -Path (Join-Path $script:RepoRoot 'tests\suites') -Filter '*.Tests.ps1' -File
        foreach ($F in $SuiteFiles) {
            $Raw = Get-Content -LiteralPath $F.FullName -Raw
            $HasTag       = ($Raw -match "-Tag\s+'Live'")
            $HasDirective = ($Raw -match '(?m)^\s*#\s*TmTest-Tag:\s*Live\s*$')
            $HasTag | Should -Be $HasDirective
        }
    }
}
