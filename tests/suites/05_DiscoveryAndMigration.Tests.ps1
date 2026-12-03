#Requires -Version 7.0

BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
    . (Join-Path $script:RepoRoot 'tests\helpers\TestHarness.ps1')
    foreach ($m in (Get-TmCoreModulePaths -RepoRoot $script:RepoRoot)) { . $m }
}

Describe 'Toolchain Manager — Universal Discovery, Uninstall Verification & Migration' {
    It 'normalizes MSI /I, Inno Setup, and Visual Studio Installer uninstall command lines cleanly' {
        $msi = Split-UninstallCommandLine -CommandLine 'MsiExec.exe /I{12345678-1234-1234-1234-1234567890AB}' -IsMsi $true
        $msi.Kind      | Should -Be 'MSI'
        $msi.FilePath  | Should -Be 'msiexec.exe'
        $msi.Arguments | Should -Be '/x {12345678-1234-1234-1234-1234567890AB} /qn /norestart'

        $inno = Split-UninstallCommandLine -CommandLine '"C:\Program Files\Git\unins000.exe"'
        $inno.Kind      | Should -Be 'EXE'
        $inno.FilePath  | Should -Be 'C:\Program Files\Git\unins000.exe'
        $inno.Arguments | Should -Match '/VERYSILENT'

        $vs = Split-UninstallCommandLine -CommandLine '"C:\Program Files (x86)\Microsoft Visual Studio\Installer\setup.exe" modify --installPath "D:\Tools\VisualStudio"'
        $vs.Kind      | Should -Be 'EXE'
        $vs.Arguments | Should -Match 'uninstall'
        $vs.Arguments | Should -Match '--quiet'
    }

    It 'matches real Windows Uninstall entries accurately and excludes false positives' {
        $vscode = Find-PtmToolchain -Id 'vscode'
        $git    = Find-PtmToolchain -Id 'git'
        $python = Find-PtmToolchain -Id 'python'

        Test-UninstallEntryMatchesToolchain -Toolchain $vscode -Entry @{ DisplayName = 'Microsoft Visual Studio Code (User)'; Publisher = 'Microsoft' } | Should -BeTrue
        Test-UninstallEntryMatchesToolchain -Toolchain $vscode -Entry @{ DisplayName = 'Microsoft Visual Studio Code Insiders'; Publisher = 'Microsoft' } | Should -BeFalse
        Test-UninstallEntryMatchesToolchain -Toolchain $git    -Entry @{ DisplayName = 'Git version 2.47.0'; Publisher = 'The Git Development Community' } | Should -BeTrue
        Test-UninstallEntryMatchesToolchain -Toolchain $git    -Entry @{ DisplayName = 'GitHub Desktop'; Publisher = 'GitHub' } | Should -BeFalse
        Test-UninstallEntryMatchesToolchain -Toolchain $python -Entry @{ DisplayName = 'Python 3.12.7 (64-bit)'; Publisher = 'Python Software Foundation' } | Should -BeTrue
        Test-UninstallEntryMatchesToolchain -Toolchain $python -Entry @{ DisplayName = 'Python Launcher'; Publisher = 'Python Software Foundation' } | Should -BeFalse
    }

    It 'protects system directories from blind folder deletion' {
        Test-IsSystemProtectedDirectory -Directory 'C:\Windows\System32' | Should -BeTrue
        Test-IsSystemProtectedDirectory -Directory 'C:\Program Files\Git' | Should -BeTrue
        Test-IsSystemProtectedDirectory -Directory 'C:\' | Should -BeTrue
        Test-IsSystemProtectedDirectory -Directory 'D:\Tools\Git' | Should -BeFalse
    }

    It 'avoids double-listing Standard-mode custom-dir installs that already have an ARP entry and supports StandardCheckExe' {
        $work = Join-Path ([System.IO.Path]::GetTempPath()) "tm-disc-$PID"
        if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force }
        try {
            $stdDir = Join-Path $work 'VSCode'
            New-Item -ItemType Directory -Path $stdDir -Force | Out-Null
            Set-Content -Path (Join-Path $stdDir 'Code.exe') -Value 'stub'
            @{ id = 'vscode'; name = 'Visual Studio Code'; version = '1.149.0'; installMode = 'standard'; archiveType = 'standard-installer' } |
                ConvertTo-Json | Set-Content -Path (Join-Path $stdDir 'toolchain-portable.json') -Encoding UTF8

            $vsc = Find-PtmToolchain -Id 'vscode'
            $fakeArp = @(@{
                RegistryKey = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\VSCode_is1'; KeyName = 'VSCode_is1'; Scope = 'User'
                DisplayName = 'Microsoft Visual Studio Code (User)'; DisplayVersion = '1.149.0'; Publisher = 'Microsoft'
                InstallLocation = $stdDir; QuietUninstallString = ''; UninstallString = "`"$stdDir\unins000.exe`""; IsMsi = $false
            })
            $cfg   = Get-ManagerConfig -ScriptRoot $script:RepoRoot
            $found = @(Find-AllToolchainInstallations -Toolchain $vsc -Config $cfg -TargetDir $stdDir -PreloadedUninstallEntries $fakeArp)
            $atDir = @($found | Where-Object { $_.InstallDir -ieq $stdDir })
            $atDir.Count | Should -Be 1
            $atDir[0].Type | Should -Be 'WindowsInstaller'

            # StandardCheckExe discovery for Rust
            $rustDir = Join-Path $work 'Rust'
            New-Item -ItemType Directory -Path (Join-Path $rustDir 'cargo\bin') -Force | Out-Null
            Set-Content -Path (Join-Path $rustDir 'cargo\bin\rustc.exe') -Value 'stub'
            @{ id = 'rust'; name = 'Rust'; version = '1.29.3'; installMode = 'standard'; archiveType = 'standard-installer' } |
                ConvertTo-Json | Set-Content -Path (Join-Path $rustDir 'toolchain-portable.json') -Encoding UTF8
            $rust = Find-PtmToolchain -Id 'rust'
            $rustHits = @(Find-AllToolchainInstallations -Toolchain $rust -Config $cfg -TargetDir $rustDir -PreloadedUninstallEntries @())
            $rustHits.Count | Should -BeGreaterOrEqual 1
            $rustHits[0].DisplayName | Should -Match 'Managed Standard'
        } finally {
            if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    It 'excludes node_modules/venvs during config backup, remaps embedded paths on restore, and verifies install/uninstall' {
        $work = Join-Path ([System.IO.Path]::GetTempPath()) "tm-mig-$PID"
        if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force }
        try {
            $oldDir = Join-Path $work 'old\Git'
            $newDir = Join-Path $work 'new\Git'
            $mgrDir = Join-Path $work 'mgr'
            New-Item -ItemType Directory -Path (Join-Path $oldDir 'data\ssh'), (Join-Path $oldDir 'data\node_modules\hugepkg'), (Join-Path $oldDir 'data\venvs\env1'), (Join-Path $newDir 'cmd'), (Join-Path $newDir 'data'), $mgrDir -Force | Out-Null

            $oldSlash = $oldDir -replace '\\', '/'
            "[core]`n`texcludesFile = $oldSlash/data/gitignore_global`n" | Set-Content -Path (Join-Path $oldDir 'data\gitconfig') -Encoding UTF8
            "IdentityFile $oldDir\data\ssh\id_ed25519`n" | Set-Content -Path (Join-Path $oldDir 'data\ssh\config') -Encoding UTF8
            "skip" | Set-Content -Path (Join-Path $oldDir 'data\node_modules\hugepkg\index.js') -Encoding UTF8
            "skip" | Set-Content -Path (Join-Path $oldDir 'data\venvs\env1\pyvenv.cfg') -Encoding UTF8

            $cfg = @{ ScriptRoot = $mgrDir }
            $git = Find-PtmToolchain -Id 'git'
            $bk  = Backup-ToolchainConfiguration -Toolchain $git -Installation @{ Type = 'Portable'; InstallDir = $oldDir } -Config $cfg
            $bk.Success | Should -BeTrue
            Test-Path (Join-Path $bk.BackupDir 'data\node_modules') | Should -BeFalse
            Test-Path (Join-Path $bk.BackupDir 'data\venvs')        | Should -BeFalse

            $res = Restore-ToolchainConfigurationBackup -Toolchain $git -InstallDir $newDir -Config $cfg -InstallMode 'portable'
            $res.Success | Should -BeTrue
            $res.RemappedFiles | Should -BeGreaterOrEqual 2

            $newSlash = $newDir -replace '\\', '/'
            (Get-Content -Path (Join-Path $newDir 'data\gitconfig') -Raw) | Should -Match ([regex]::Escape("$newSlash/data/gitignore_global"))
            (Get-Content -Path (Join-Path $newDir 'data\ssh\config') -Raw) | Should -Match ([regex]::Escape("$newDir\data\ssh\id_ed25519"))

            Set-Content -Path (Join-Path $newDir 'cmd\git.exe') -Value 'stub'
            (Test-ToolchainInstallVerification -Toolchain $git -InstallDir $newDir -InstallMode 'portable').FilesOk | Should -BeTrue
            Remove-Item -Path (Join-Path $newDir 'cmd\git.exe') -Force
            (Test-ToolchainUninstallVerification -Toolchain $git -InstallDir $newDir).FilesClean | Should -BeTrue
        } finally {
            if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    It 'exposes Node.js optional companion build tools metadata' {
        $node = Find-PtmToolchain -Id 'nodejs'
        $node.OptionalToolchains | Should -Contain 'python'
        $node.OptionalToolchains | Should -Contain 'mingw'
    }
}
