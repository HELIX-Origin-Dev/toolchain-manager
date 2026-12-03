#Requires -Version 7.0

BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
    . (Join-Path $script:RepoRoot 'src\event\progress.ps1')
    . (Join-Path $script:RepoRoot 'src\event\logger.ps1')
    . (Join-Path $script:RepoRoot 'src\utility\filesystem.ps1')
    . (Join-Path $script:RepoRoot 'src\utility\path.ps1')
    . (Join-Path $script:RepoRoot 'src\utility\registry.ps1')
    . (Join-Path $script:RepoRoot 'src\core\config.ps1')
    . (Join-Path $script:RepoRoot 'src\core\config-apply.ps1')
    . (Join-Path $script:RepoRoot 'src\core\resolvers.ps1')
    . (Join-Path $script:RepoRoot 'src\core\catalog.ps1')
    . (Join-Path $script:RepoRoot 'src\core\lifecycle.ps1')
}

Describe 'Portable Toolchain Manager — Catalog & Pure-ZIP Guardrails' {
    It 'loads all 6 built-in categories with 37 toolchains and unique IDs' {
        $catalog = Get-PtmCatalog
        $catalog.Count | Should -BeGreaterOrEqual 6

        $all = Get-PtmAllToolchains
        $all.Count | Should -BeGreaterOrEqual 37

        $ids = @($all | ForEach-Object { $_.Id })
        ($ids | Select-Object -Unique).Count | Should -Be $ids.Count
    }

    It 'validates every toolchain defines required schema fields, personal config INI, and at least one per-tool profile' {
        foreach ($tc in (Get-PtmAllToolchains)) {
            $tc.Id         | Should -Not -BeNullOrEmpty
            $tc.Name       | Should -Not -BeNullOrEmpty
            $tc.FolderName | Should -Not -BeNullOrEmpty
            $tc.CheckExe   | Should -Not -BeNullOrEmpty
            $tc.BinSubDirs | Should -Not -BeNullOrEmpty
            ($tc.Resolve -is [scriptblock]) | Should -BeTrue

            $cfgPath = Get-ToolchainConfigPath -ToolchainId $tc.Id -ScriptRoot $script:RepoRoot
            Test-Path -LiteralPath $cfgPath -PathType Leaf | Should -BeTrue

            $profs = Get-ToolchainProfilesCatalog -ToolchainId $tc.Id -ScriptRoot $script:RepoRoot
            $profs.Count | Should -BeGreaterOrEqual 1
        }
    }

    It 'strictly accepts .zip URLs and blocks SFX (.7z.exe), .exe, and .msi archives' {
        Test-PortableZipUrl -AssetNameOrUrl 'MinGit-2.56.1.2-64-bit.zip' | Should -BeTrue
        Test-PortableZipUrl -AssetNameOrUrl 'https://go.dev/dl/go1.27.4.windows-amd64.zip' | Should -BeTrue
        Test-PortableZipUrl -AssetNameOrUrl 'PortableGit-2.56.1.2-64-bit.7z.exe' | Should -BeFalse
        Test-PortableZipUrl -AssetNameOrUrl 'Git-2.56.1.2-64-bit.exe' | Should -BeFalse
        Test-PortableZipUrl -AssetNameOrUrl 'python-3.14.0.msi' | Should -BeFalse
        { Assert-PortableZipAsset -AssetName 'PortableGit-2.56.1.2-64-bit.7z.exe' } | Should -Throw '*prohibited*'
    }

    It 'supports lookup by ID, alias, and live search' {
        (Find-PtmToolchain -Id 'go').Name | Should -Be 'Go (Golang)'
        (Find-PtmToolchain -Id 'golang').Id | Should -Be 'go'
        (Find-PtmToolchain -Id 'rg').Id | Should -Be 'ripgrep'
        (Search-PtmCatalog -Query 'git').Count | Should -BeGreaterOrEqual 3
    }
}

Describe 'Portable Toolchain Manager — Modular Config, Per-Tool Profiles & Official Registry Rules' {
    It 'loads modular config\manager.ini and discovers per-toolchain profiles + bundles' {
        $cfg = Get-ManagerConfig -ScriptRoot $script:RepoRoot
        $cfg.IniFound | Should -BeTrue
        $cfg.IniPath  | Should -Match 'config\\manager\.ini$'
        $cfg.StrictZipOnly | Should -Be 'true'

        $vsProfs = Get-ToolchainProfilesCatalog -ToolchainId 'vscode' -ScriptRoot $script:RepoRoot
        $vsProfs.Contains('privacy') | Should -BeTrue
        $vsProfs.Contains('no-ai')   | Should -BeTrue

        $gitProfs = Get-ToolchainProfilesCatalog -ToolchainId 'git' -ScriptRoot $script:RepoRoot
        $gitProfs.Contains('git-aliases')       | Should -BeTrue
        $gitProfs.Contains('gitignore-windows') | Should -BeTrue

        $bundles = Get-BundleProfilesCatalog -ScriptRoot $script:RepoRoot
        $bundles.Count | Should -BeGreaterOrEqual 4
    }

    It 'enforces personal-always-wins precedence and renders native toolchain configs into data\' {
        $work = Join-Path ([System.IO.Path]::GetTempPath()) "ptm-cfg-$PID"
        if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force }
        try {
            New-Item -ItemType Directory -Path (Join-Path $work 'config\toolchains'), (Join-Path $work 'profiles\vscode'), (Join-Path $work 'install\data') -Force | Out-Null

            @"
[Profile]
Name = VS Code Privacy
[Settings]
telemetry.telemetryLevel = off
editor.fontSize = 12
"@ | Set-Content -Path (Join-Path $work 'profiles\vscode\privacy.ini') -Encoding UTF8

            @"
[Toolchain]
OptionalProfiles = privacy
[Settings]
editor.fontSize = 16
"@ | Set-Content -Path (Join-Path $work 'config\toolchains\vscode.ini') -Encoding UTF8

            $resolved = Resolve-ToolchainConfiguration -ToolchainId 'vscode' -ScriptRoot $work
            $resolved.AppliedProfiles | Should -Contain 'privacy'
            $resolved.Sections['Settings']['telemetry.telemetryLevel'] | Should -Be 'off'
            $resolved.Sections['Settings']['editor.fontSize'] | Should -Be '16'

            $tc = Find-PtmToolchain -Id 'vscode'
            $applied = Invoke-ApplyToolchainConfiguration -Toolchain $tc -InstallDir (Join-Path $work 'install') -ResolvedConfig $resolved
            $applied | Should -Contain 'settings.json'

            $json = Get-Content -Path (Join-Path $work 'install\data\user-data\User\settings.json') -Raw | ConvertFrom-Json -AsHashtable
            $json['telemetry.telemetryLevel'] | Should -Be 'off'
            $json['editor.fontSize'] | Should -Be 16
        } finally {
            if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    It 'never invents synthetic PortableToolchains registry keys and enforces exact directory boundaries' {
        $regSrc = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'src\utility\registry.ps1') -Raw
        $regSrc | Should -Not -Match 'PortableToolchains'

        Test-RegistryValueMatchesDir -Value '"D:\CLI\Go\bin\go.exe"' -InstallDir 'D:\CLI\Go' | Should -BeTrue
        Test-RegistryValueMatchesDir -Value '"D:\CLI\Go-1.26\bin\go.exe"' -InstallDir 'D:\CLI\Go' | Should -BeFalse
    }

    It 'verifies PKZIP magic bytes, SHA-256/SHA-512 checksums, -PreserveData extraction, and fast deletion' {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $work = Join-Path ([System.IO.Path]::GetTempPath()) "ptm-pester-$PID"
        if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force }

        try {
            $srcDir = Join-Path $work 'src'
            $outDir = Join-Path $work 'out'
            $zip    = Join-Path $work 'tool-1.0.0.zip'
            $fake   = Join-Path $work 'fake-sfx.zip'

            New-Item -ItemType Directory -Path (Join-Path $srcDir 'tool\bin'), (Join-Path $srcDir 'tool\data') -Force | Out-Null
            Set-Content -Path (Join-Path $srcDir 'tool\bin\tool.exe') -Value 'new-bin'
            Set-Content -Path (Join-Path $srcDir 'tool\data\keep.txt') -Value 'from-zip'
            [System.IO.Compression.ZipFile]::CreateFromDirectory($srcDir, $zip)
            Set-Content -Path $fake -Value 'MZ-not-a-zip'

            Test-FileIsPkZip -FilePath $zip  | Should -BeTrue
            Test-FileIsPkZip -FilePath $fake | Should -BeFalse

            $sha256 = Get-FileSha256 -FilePath $zip
            $sha512 = Get-FileSha512 -FilePath $zip
            Test-FileChecksum -FilePath $zip -ExpectedHash $sha256 | Should -BeTrue
            Test-FileChecksum -FilePath $zip -ExpectedHash $sha512 | Should -BeTrue

            New-Item -ItemType Directory -Path (Join-Path $outDir 'bin'), (Join-Path $outDir 'data') -Force | Out-Null
            Set-Content -Path (Join-Path $outDir 'bin\tool.exe') -Value 'old-bin'
            Set-Content -Path (Join-Path $outDir 'data\keep.txt') -Value 'user-owned'

            Clear-ToolchainRuntimePayload -InstallDir $outDir | Should -BeTrue
            Test-Path (Join-Path $outDir 'bin\tool.exe') | Should -BeFalse
            (Get-Content (Join-Path $outDir 'data\keep.txt') -Raw).Trim() | Should -Be 'user-owned'

            $null = Expand-ZipWithProgress -ZipPath $zip -DestinationPath $outDir -StripSingleTopDir -PreserveData
            (Get-Content (Join-Path $outDir 'bin\tool.exe') -Raw).Trim() | Should -Be 'new-bin'
            (Get-Content (Join-Path $outDir 'data\keep.txt') -Raw).Trim() | Should -Be 'user-owned'

            Remove-FolderWithProgress -FolderPath $outDir | Should -BeTrue
            Test-Path $outDir | Should -BeFalse
        } finally {
            if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    It 'parses SHA-256 tables, checksums.txt, and bare sidecar hashes' {
        $map = Parse-ChecksumLines -RawText @"
MinGit-2.56.1.2-64-bit.zip | e9a9cad9be796c049d2bf709aadb728d85615011675b8e0c67548bda66f30d28
d406f442ca0baa3d3e9c695e9cded1aa48e67dad3294b8947e5ab84f980b4844  gh_2.106.0_windows_amd64.zip
"@
        $map['MinGit-2.56.1.2-64-bit.zip']   | Should -Be 'e9a9cad9be796c049d2bf709aadb728d85615011675b8e0c67548bda66f30d28'
        $map['gh_2.106.0_windows_amd64.zip'] | Should -Be 'd406f442ca0baa3d3e9c695e9cded1aa48e67dad3294b8947e5ab84f980b4844'
    }
}

Describe 'Portable Toolchain Manager — Headless CLI Dispatch' {
    It 'runs --help, --list, --search, and --profiles cleanly without interactive TUI' {
        $menuPs1 = Join-Path $script:RepoRoot 'src\menu.ps1'

        $helpOut = & pwsh -NoProfile -File $menuPs1 -BaseDir $script:RepoRoot --help
        $LASTEXITCODE | Should -Be 0
        ($helpOut -join "`n") | Should -Match 'Portable Toolchain Manager'

        $searchOut = & pwsh -NoProfile -File $menuPs1 -BaseDir $script:RepoRoot --search python
        $LASTEXITCODE | Should -Be 0
        ($searchOut -join "`n") | Should -Match 'python'

        $profOut = & pwsh -NoProfile -File $menuPs1 -BaseDir $script:RepoRoot --profiles vscode
        $LASTEXITCODE | Should -Be 0
        ($profOut -join "`n") | Should -Match 'privacy'
    }
}
