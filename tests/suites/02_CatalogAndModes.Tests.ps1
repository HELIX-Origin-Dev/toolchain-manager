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
}
