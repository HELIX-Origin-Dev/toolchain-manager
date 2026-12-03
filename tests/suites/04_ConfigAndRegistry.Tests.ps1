#Requires -Version 7.0

BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
    . (Join-Path $script:RepoRoot 'tests\helpers\TestHarness.ps1')
    foreach ($m in (Get-TmCoreModulePaths -RepoRoot $script:RepoRoot)) { . $m }
}

Describe 'Toolchain Manager — Modular Config, Prompt-Ready Defaults & Official Registry' {
    It 'loads prompt-ready blank user defaults in config\manager.ini and auto-detects OS arch' {
        $cfg = Get-ManagerConfig -ScriptRoot $script:RepoRoot
        $cfg.IniFound           | Should -BeTrue
        $cfg.IniPath            | Should -Match 'config\\manager\.ini$'
        $cfg.BaseInstallDir     | Should -Be ''
        $cfg.DefaultInstallMode | Should -Be ''
        $cfg.DefaultArch        | Should -Be ''
        (Get-DetectedSystemArch) | Should -BeIn @('x64', 'arm64', 'x86')
        (Get-FallbackBaseInstallDir) | Should -Not -BeNullOrEmpty

        $vsProfs = Get-ToolchainProfilesCatalog -ToolchainId 'vscode' -ScriptRoot $script:RepoRoot
        $vsProfs.Contains('privacy') | Should -BeTrue
        $vsProfs.Contains('no-ai')   | Should -BeTrue

        $bundles = Get-BundleProfilesCatalog -ScriptRoot $script:RepoRoot
        $bundles.Count | Should -BeGreaterOrEqual 4
    }

    It 'enforces personal-always-wins precedence and respects Portable vs Standard config target paths' {
        $work = Join-Path ([System.IO.Path]::GetTempPath()) "tm-cfg-$PID"
        if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force }
        $oldAppData = $env:APPDATA
        try {
            New-Item -ItemType Directory -Path (Join-Path $work 'config\toolchains'), (Join-Path $work 'profiles\vscode'), (Join-Path $work 'port\data'), (Join-Path $work 'std'), (Join-Path $work 'appdata') -Force | Out-Null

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
            # Portable mode writes inside <InstallDir>\data\
            $appliedPort = Invoke-ApplyToolchainConfiguration -Toolchain $tc -InstallDir (Join-Path $work 'port') -ResolvedConfig $resolved -InstallMode 'portable'
            $appliedPort | Should -Contain 'settings.json'
            $json = Get-Content -Path (Join-Path $work 'port\data\user-data\User\settings.json') -Raw | ConvertFrom-Json -AsHashtable
            $json['editor.fontSize'] | Should -Be 16

            # Standard mode writes to %APPDATA%\Code\User\settings.json and NEVER creates <InstallDir>\data\
            $env:APPDATA = Join-Path $work 'appdata'
            $appliedStd = Invoke-ApplyToolchainConfiguration -Toolchain $tc -InstallDir (Join-Path $work 'std') -ResolvedConfig $resolved -InstallMode 'standard'
            $appliedStd | Should -Contain 'settings.json'
            Test-Path -LiteralPath (Join-Path $work 'std\data') | Should -BeFalse
            Test-Path -LiteralPath (Join-Path $work 'appdata\Code\User\settings.json') -PathType Leaf | Should -BeTrue
        } finally {
            $env:APPDATA = $oldAppData
            if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    It 'strips unquoted inline comments from INI values while preserving quoted hashes' {
        $work = Join-Path ([System.IO.Path]::GetTempPath()) "tm-ini-$PID"
        if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force }
        try {
            New-Item -ItemType Directory -Path (Join-Path $work 'config'), (Join-Path $work 'profiles\vscode') -Force | Out-Null

            @"
BaseInstallDir = "D:\Tools\Toolchains"  # inline note
DefaultInstallMode = portable  # inline note
LogRetentionDays = 45  # inline note
"@ | Set-Content -Path (Join-Path $work 'config\manager.ini') -Encoding UTF8

            $cfg = Get-ManagerConfig -ScriptRoot $work
            $cfg.BaseInstallDir     | Should -Be 'D:\Tools\Toolchains'
            $cfg.DefaultInstallMode | Should -Be 'portable'
            $cfg.LogRetentionDays   | Should -Be 45

            @"
[Profile]
Name = "Privacy # 1"  # inline note
[Settings]
telemetry.telemetryLevel = "off # kept inside quotes"
editor.fontSize = 14  # inline
"@ | Set-Content -Path (Join-Path $work 'profiles\vscode\sample.ini') -Encoding UTF8

            $parsed = Import-StructuredIniFile -Path (Join-Path $work 'profiles\vscode\sample.ini')
            $parsed.Name | Should -Be 'Privacy # 1'
            $parsed.Sections['Settings']['telemetry.telemetryLevel'] | Should -Be 'off # kept inside quotes'
            $parsed.Sections['Settings']['editor.fontSize'] | Should -Be '14'
        } finally {
            if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    It 'never invents synthetic registry keys and enforces exact directory boundaries' {
        $regSrc = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'src\utility\registry.ps1') -Raw
        $regSrc | Should -Not -Match 'PortableToolchains'

        Test-RegistryValueMatchesDir -Value '"D:\Tools\Go\bin\go.exe"' -InstallDir 'D:\Tools\Go' | Should -BeTrue
        Test-RegistryValueMatchesDir -Value '"D:\Tools\Go-1.26\bin\go.exe"' -InstallDir 'D:\Tools\Go' | Should -BeFalse
    }
}
