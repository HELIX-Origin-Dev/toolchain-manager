#Requires -Version 7.0
# TmTest-Tag: Live

BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
    . (Join-Path $script:RepoRoot 'tests\helpers\TestHarness.ps1')
    foreach ($m in (Get-TmCoreModulePaths -RepoRoot $script:RepoRoot)) { . $m }
}

Describe 'Toolchain Manager — Live Upstream Endpoints (Opt-In Network Suite)' -Tag 'Live' {
    It 'resolves live Standard silent installer and Portable endpoints across representative toolchains' {
        foreach ($id in @('vs-buildtools', 'vscode', 'python', 'nodejs', 'llvm', 'postgresql', 'mariadb', 'mongodb', 'sqlite', 'ollama', 'llamacpp', 'flutter', 'ffmpeg')) {
            $tc = Find-PtmToolchain -Id $id
            $m  = Get-ToolchainSupportedModes -Toolchain $tc
            if ($m.HasOfficialInstaller) {
                $rel = Resolve-ToolchainPackage -Toolchain $tc -Arch 'x64' -InstallMode 'standard'
                $rel.DownloadUrl | Should -Match '^https://'
                $rel.SilentArgs  | Should -Not -BeNullOrEmpty
                if ($id -in @('vs-buildtools', 'vscode', 'nodejs', 'llvm', 'postgresql', 'mariadb', 'mongodb', 'ollama')) {
                    $rel.ExpectedHash | Should -Match '^[0-9a-f]{64}$'
                }
                if ($id -eq 'postgresql') {
                    $rel.SilentArgs | Should -Match '\{pg_super_password\}'
                    $rel.SilentArgs | Should -Not -Match '--superpassword\s+postgres\b'
                }
            }
            if ($m.HasPortablePackage) {
                $rel = Resolve-ToolchainPackage -Toolchain $tc -Arch 'x64' -InstallMode 'portable'
                $rel.DownloadUrl | Should -Match '^https://'
                if ($id -in @('vscode', 'nodejs', 'postgresql', 'mariadb', 'mongodb', 'sqlite', 'ollama', 'llamacpp', 'flutter', 'ffmpeg')) {
                    $rel.ExpectedHash | Should -Match '^[0-9a-f]{64}$'
                }
                if ($id -eq 'sqlite') {
                    $rel.ExpectedHashAlgorithm | Should -Be 'SHA3-256'
                }
            }
        }

        $ol = Find-PtmToolchain -Id 'ollama'
        $olStdArm = Resolve-ToolchainPackage -Toolchain $ol -Arch 'arm64' -InstallMode 'standard'
        $olStdArm.AssetName | Should -Be 'OllamaSetup.exe'
        { Resolve-ToolchainPackage -Toolchain $ol -Arch 'x86' -InstallMode 'standard' } | Should -Throw '*not supported*'
        $olPortArm = Resolve-ToolchainPackage -Toolchain $ol -Arch 'arm64' -InstallMode 'portable'
        $olPortArm.Arch | Should -Be 'arm64'
        $olPortArm.AssetName | Should -Match 'arm64\.zip$'
    }
}
