#Requires -Version 7.0

BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
    . (Join-Path $script:RepoRoot 'tests\helpers\TestHarness.ps1')
    foreach ($m in (Get-TmCoreModulePaths -RepoRoot $script:RepoRoot)) { . $m }
}

Describe 'Toolchain Manager — Catalog, Modes & Visual Studio Workloads' {
    It 'loads all 8 built-in categories with 51 toolchains and unique IDs' {
        $catalog = Get-PtmCatalog
        $catalog.Count | Should -BeGreaterOrEqual 8

        $all = Get-PtmAllToolchains
        $all.Count | Should -BeGreaterOrEqual 51

        $ids = @($all | ForEach-Object { $_.Id })
        ($ids | Select-Object -Unique).Count | Should -Be $ids.Count

        # CI gate: every real built-in/custom pack must satisfy strict validation.
        (Get-PtmCatalog -Strict).Count | Should -BeGreaterOrEqual 8
    }

    It 'validates every toolchain defines required schema fields, resolver(s), personal config INI, profile, and UninstallMatch' {
        foreach ($tc in (Get-PtmAllToolchains)) {
            $tc.Id         | Should -Not -BeNullOrEmpty
            $tc.Name       | Should -Not -BeNullOrEmpty
            $tc.FolderName | Should -Not -BeNullOrEmpty
            $tc.CheckExe   | Should -Not -BeNullOrEmpty
            $tc.BinSubDirs | Should -Not -BeNullOrEmpty

            $hasStd  = ($tc.ContainsKey('ResolveInstaller') -and $tc.ResolveInstaller -is [scriptblock])
            $hasPort = ($tc.ContainsKey('Resolve') -and $tc.Resolve -is [scriptblock])
            ($hasStd -or $hasPort) | Should -BeTrue

            Test-Path -LiteralPath (Get-ToolchainConfigPath -ToolchainId $tc.Id -ScriptRoot $script:RepoRoot) -PathType Leaf | Should -BeTrue
            (Get-ToolchainProfilesCatalog -ToolchainId $tc.Id -ScriptRoot $script:RepoRoot).Count | Should -BeGreaterOrEqual 1
            $tc.ContainsKey('UninstallMatch') | Should -BeTrue
            $tc.UninstallMatch.DisplayNames.Count | Should -BeGreaterOrEqual 1
        }
    }

    It 'resolves effective install modes accurately for STD+PORT, STD-ONLY, and PORTABLE toolchains' {
        $cfg = Get-ManagerConfig -ScriptRoot $script:RepoRoot

        $vsc = Find-PtmToolchain -Id 'vscode'
        (Get-ToolchainSupportedModes -Toolchain $vsc).Label | Should -Be 'STD+PORT'
        (Resolve-EffectiveInstallMode -Toolchain $vsc -Config $cfg).EffectiveMode | Should -Be 'standard'
        (Resolve-EffectiveInstallMode -Toolchain $vsc -RequestedMode 'portable' -Config $cfg).EffectiveMode | Should -Be 'portable'

        $vsbt = Find-PtmToolchain -Id 'vs-buildtools'
        (Get-ToolchainSupportedModes -Toolchain $vsbt).Label | Should -Be 'STD-ONLY'
        (Resolve-EffectiveInstallMode -Toolchain $vsbt -RequestedMode 'standard' -Config $cfg).EffectiveMode | Should -Be 'standard'
        { Resolve-EffectiveInstallMode -Toolchain $vsbt -RequestedMode 'portable' -Config $cfg -StrictRequested } | Should -Throw '*does not support Portable mode*'

        $llvm = Find-PtmToolchain -Id 'llvm'
        (Get-ToolchainSupportedModes -Toolchain $llvm).Label | Should -Be 'STD-ONLY'
        { Resolve-EffectiveInstallMode -Toolchain $llvm -RequestedMode 'portable' -Config $cfg -StrictRequested } | Should -Throw '*does not support Portable mode*'

        $rg = Find-PtmToolchain -Id 'ripgrep'
        (Get-ToolchainSupportedModes -Toolchain $rg).Label | Should -Be 'PORTABLE'
        $rgMode = Resolve-EffectiveInstallMode -Toolchain $rg -RequestedMode 'standard' -Config $cfg
        $rgMode.EffectiveMode | Should -Be 'portable'
        $rgMode.FallbackReason | Should -Match 'Portable mode'
    }

    It 'builds Visual Studio --add workload flags from modular [Workloads] INI profiles' {
        $resolved = Resolve-ToolchainConfiguration -ToolchainId 'vs-buildtools' -Preset 'cpp-tools' -ScriptRoot $script:RepoRoot
        $ws = Build-VisualStudioWorkloadArgs -BaseSilentArgs '--installPath "{install_dir}" --quiet --wait' -ResolvedConfig $resolved
        $ws.Workloads | Should -Contain 'Microsoft.VisualStudio.Workload.VCTools'
        $ws.Args | Should -Match '--add Microsoft\.VisualStudio\.Workload\.VCTools'
        $ws.Args | Should -Match '--includeRecommended'
    }

    It 'supports lookup by ID, alias, and live search across all categories' {
        (Find-PtmToolchain -Id 'go').Name | Should -Be 'Go (Golang)'
        (Find-PtmToolchain -Id 'golang').Id | Should -Be 'go'
        (Find-PtmToolchain -Id 'rg').Id | Should -Be 'ripgrep'
        (Find-PtmToolchain -Id 'msvc').Id | Should -Be 'vs-buildtools'
        (Find-PtmToolchain -Id 'visualstudio').Id | Should -Be 'vs-community'
        (Find-PtmToolchain -Id 'clang').Id | Should -Be 'llvm'
        (Find-PtmToolchain -Id 'postgres').Id | Should -Be 'postgresql'
        (Find-PtmToolchain -Id 'llm').Id | Should -Be 'ollama'
        (Search-PtmCatalog -Query 'git').Count | Should -BeGreaterOrEqual 3
    }

    It 'rejects duplicate category/toolchain IDs and fails invalid packs in strict mode' {
        $root = Join-Path ([System.IO.Path]::GetTempPath()) "tm-cat-$PID"
        if (Test-Path $root) { Remove-Item -Path $root -Recurse -Force }
        try {
            New-Item -ItemType Directory -Path (Join-Path $root 'custom') -Force | Out-Null

            @'
return @{
    CategoryId = 'cat-one'
    Name = 'Category One'
    Toolchains = @(
        @{ Id = 'tool-one'; Name = 'Tool One'; FolderName = 'ToolOne'; CheckExe = 'one.exe'; BinSubDirs = @('.'); UninstallMatch = @{ DisplayNames = @('One') }; Resolve = { param($Version, $Arch) } }
    )
}
'@ | Set-Content -Path (Join-Path $root '01_one.ps1') -Encoding UTF8

            $ok = Get-PtmCatalog -ToolchainsDir $root
            $ok.Count | Should -Be 1
            $ok[0].Toolchains[0].CategoryId | Should -Be 'cat-one'

            @'
return @{
    CategoryId = 'cat-one'
    Name = 'Category Duplicate'
    Toolchains = @()
}
'@ | Set-Content -Path (Join-Path $root '02_dup_category.ps1') -Encoding UTF8
            { Get-PtmCatalog -ToolchainsDir $root } | Should -Throw '*Duplicate category id*'
            Remove-Item -LiteralPath (Join-Path $root '02_dup_category.ps1') -Force

            @'
return @{
    CategoryId = 'cat-two'
    Name = 'Category Two'
    Toolchains = @(
        @{ Id = 'tool-one'; Name = 'Tool One Dup'; FolderName = 'ToolOneDup'; CheckExe = 'one.exe'; BinSubDirs = @('.'); UninstallMatch = @{ DisplayNames = @('One') }; Resolve = { param($Version, $Arch) } }
    )
}
'@ | Set-Content -Path (Join-Path $root '02_dup_tool.ps1') -Encoding UTF8
            { Get-PtmCatalog -ToolchainsDir $root } | Should -Throw '*Duplicate toolchain id*'
            Remove-Item -LiteralPath (Join-Path $root '02_dup_tool.ps1') -Force

            Set-Content -LiteralPath (Join-Path $root '03_bad.ps1') -Value 'return 42' -Encoding UTF8
            $lenient = Get-PtmCatalog -ToolchainsDir $root -WarningAction SilentlyContinue
            $lenient.Count | Should -Be 1
            { Get-PtmCatalog -ToolchainsDir $root -Strict } | Should -Throw '*Invalid toolchain module*'
        } finally {
            if (Test-Path $root) { Remove-Item -Path $root -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    It 'enforces PostgreSQL secret token expansion/redaction, fail-closed missing hashes, and strict arch guards' {
        $prevPg = [Environment]::GetEnvironmentVariable('PTM_POSTGRES_SUPERUSER_PASSWORD', 'Process')
        try {
            [Environment]::SetEnvironmentVariable('PTM_POSTGRES_SUPERUSER_PASSWORD', $null, 'Process')
            { Expand-PtmInstallSecretArgs -SilentArgs '--superpassword "{pg_super_password}"' } | Should -Throw '*PTM_POSTGRES_SUPERUSER_PASSWORD*'

            $redactedRaw = ConvertTo-PtmRedactedSilentArgs -SilentArgs '--mode unattended --superpassword "{pg_super_password}"'
            $redactedRaw | Should -Match '<REDACTED:PTM_POSTGRES_SUPERUSER_PASSWORD>'
            $redactedRaw | Should -Not -Match 'postgres\b'

            [Environment]::SetEnvironmentVariable('PTM_POSTGRES_SUPERUSER_PASSWORD', 'unit-test-secret-pw', 'Process')
            $expanded = Expand-PtmInstallSecretArgs -SilentArgs '--mode unattended --superpassword "{pg_super_password}"'
            $expanded | Should -Match 'unit-test-secret-pw'
            $redactedExpanded = ConvertTo-PtmRedactedSilentArgs -SilentArgs $expanded
            $redactedExpanded | Should -Not -Match 'unit-test-secret-pw'
            $redactedExpanded | Should -Match '<REDACTED:PTM_POSTGRES_SUPERUSER_PASSWORD>'
        } finally {
            [Environment]::SetEnvironmentVariable('PTM_POSTGRES_SUPERUSER_PASSWORD', $prevPg, 'Process')
        }

        # Fail-closed checksum test (local download shadow, no upstream hash -> must reject unless -SkipVerify)
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $work = Join-Path ([System.IO.Path]::GetTempPath()) "tm-chk-failclosed-$PID"
        if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force }
        try {
            $srcDir = Join-Path $work 'src'
            $zip    = Join-Path $work 'unsigned-tool-1.0.0.zip'
            $dstDir = Join-Path $work 'install\UnsignedTool'
            New-Item -ItemType Directory -Path $srcDir -Force | Out-Null
            Set-Content -Path (Join-Path $srcDir 'unsigned.exe') -Value 'stub'
            [System.IO.Compression.ZipFile]::CreateFromDirectory($srcDir, $zip)

            $script:TmTestMockZipPath = $zip
            function Invoke-FileDownloadWithProgress {
                param([string]$Uri, [string]$OutFile, [string]$TaskLabel = "", [int]$TimeoutMinutes = 20, [switch]$AllowSilentPortableInstaller, [switch]$AllowSilentInstaller)
                Copy-Item -LiteralPath $script:TmTestMockZipPath -Destination $OutFile -Force
            }

            $unsignedTc = @{
                Id                = 'unsigned-tool'
                Name              = 'Unsigned Test Tool'
                FolderName        = 'UnsignedTool'
                CheckExe          = 'unsigned.exe'
                BinSubDirs        = @('.')
                StripSingleTopDir = $false
                Resolve           = {
                    param($Version, $Arch)
                    New-ZipReleaseResult -Version '1.0.0' -AssetName 'unsigned-tool-1.0.0.zip' -DownloadUrl 'https://example.invalid/unsigned-tool-1.0.0.zip' -ExpectedHash '' -Arch $Arch
                }
            }
            $cfgStrict = Get-ManagerConfig -ScriptRoot $script:RepoRoot
            $cfgStrict.BaseInstallDir     = (Join-Path $work 'install')
            $cfgStrict.VerifyChecksum     = 'true'
            $cfgStrict.AutoAddPath        = 'false'
            $cfgStrict.AutoAddRegistry    = 'false'
            $cfgStrict.AutoSetPortableEnv = 'false'
            $cfgStrict.AutoAddContextMenu = 'false'
            $cfgStrict.DefaultInstallMode = 'portable'
            $cfgStrict.DefaultArch        = 'x64'

            { Install-PortableToolchain -Toolchain $unsignedTc -Config $cfgStrict -TargetDir $dstDir -InstallMode 'portable' } | Should -Throw '*Checksum verification is required*'

            $ok = Install-PortableToolchain -Toolchain $unsignedTc -Config $cfgStrict -TargetDir $dstDir -InstallMode 'portable' -SkipVerify
            $ok.Success | Should -BeTrue
            Test-Path -LiteralPath (Join-Path $dstDir 'unsigned.exe') -PathType Leaf | Should -BeTrue
        } finally {
            $script:TmTestMockZipPath = $null
            if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force -ErrorAction SilentlyContinue }
        }

        # Strict arch guards must reject unsupported arm64 requests offline before any network fallback
        { Resolve-FlutterZipRelease -Arch 'arm64' }   | Should -Throw '*x64 only*'
        { Resolve-FfmpegZipRelease -Arch 'arm64' }    | Should -Throw '*x64 only*'
        { Resolve-PostgreSqlRelease -Arch 'arm64' }   | Should -Throw '*x64 only*'
        { Resolve-MariaDbRelease -Arch 'arm64' }      | Should -Throw '*x64 only*'
        { Resolve-MongoDbRelease -Arch 'arm64' }      | Should -Throw '*x64 only*'
        { Resolve-SqliteZipRelease -Arch 'arm64' }    | Should -Throw '*x64 only*'
        { Resolve-GitHubZipRelease -Repo 'oven-sh/bun' -AssetPatterns @{ x64 = '^bun-windows-x64\.zip$' } -Arch 'arm64' } | Should -Throw '*not supported*'
        { Resolve-GitHubInstallerRelease -Repo 'BurntSushi/ripgrep' -AssetPatterns @{ x64 = '^rg\.exe$' } -SilentArgs '/S' -Arch 'arm64' } | Should -Throw '*not supported*'
    }
}
