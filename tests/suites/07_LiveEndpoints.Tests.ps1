#Requires -Version 7.0

BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
    . (Join-Path $script:RepoRoot 'tests\helpers\TestHarness.ps1')
    foreach ($m in (Get-TmCoreModulePaths -RepoRoot $script:RepoRoot)) { . $m }
}

Describe 'Toolchain Manager — Live Upstream Endpoints (Opt-In Network Suite)' -Tag 'Live' {
    It 'resolves live Standard silent installer and Portable endpoints across representative toolchains' {
        foreach ($id in @('vs-buildtools', 'vscode', 'python', 'nodejs', 'llvm', 'postgresql', 'mariadb', 'ollama', 'llamacpp')) {
            $tc = Find-PtmToolchain -Id $id
            $m  = Get-ToolchainSupportedModes -Toolchain $tc
            if ($m.HasOfficialInstaller) {
                $rel = Resolve-ToolchainPackage -Toolchain $tc -Arch 'x64' -InstallMode 'standard'
                $rel.DownloadUrl | Should -Match '^https://'
                $rel.SilentArgs  | Should -Not -BeNullOrEmpty
            }
            if ($m.HasPortablePackage) {
                $rel = Resolve-ToolchainPackage -Toolchain $tc -Arch 'x64' -InstallMode 'portable'
                $rel.DownloadUrl | Should -Match '^https://'
            }
        }
    }
}
