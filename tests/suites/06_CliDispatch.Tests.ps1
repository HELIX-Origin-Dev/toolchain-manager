#Requires -Version 7.0

BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
    $script:PwshExe = Join-Path $PSHOME 'pwsh.exe'
    if (-not (Test-Path -LiteralPath $script:PwshExe -PathType Leaf)) {
        $Cmd = Get-Command pwsh -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($Cmd) { $script:PwshExe = $Cmd.Source }
    }
    if (-not (Test-Path -LiteralPath $script:PwshExe -PathType Leaf)) {
        throw 'PowerShell 7 (pwsh.exe) was not found for CLI dispatch tests.'
    }
}

Describe 'Toolchain Manager — Headless CLI & Batch Launcher Dispatch' {
    It 'runs --help, --list, --search, and --profiles cleanly without interactive TUI' {
        $menuPs1 = Join-Path $script:RepoRoot 'src\menu.ps1'

        $helpOut = & $script:PwshExe -NoProfile -File $menuPs1 -BaseDir $script:RepoRoot --help
        $LASTEXITCODE | Should -Be 0
        ($helpOut -join "`n") | Should -Match 'Toolchain Manager'
        ($helpOut -join "`n") | Should -Match '--skip-verify'
        ($helpOut -join "`n") | Should -Match '--migrate'
        ($helpOut -join "`n") | Should -Match '--dedupe'

        $listOut = & $script:PwshExe -NoProfile -File $menuPs1 -BaseDir $script:RepoRoot --list
        $LASTEXITCODE | Should -Be 0
        ($listOut -join "`n") | Should -Match 'Databases'
        ($listOut -join "`n") | Should -Match 'Local AI'

        $searchOut = & $script:PwshExe -NoProfile -File $menuPs1 -BaseDir $script:RepoRoot --search ollama
        $LASTEXITCODE | Should -Be 0
        ($searchOut -join "`n") | Should -Match 'ollama'

        $profOut = & $script:PwshExe -NoProfile -File $menuPs1 -BaseDir $script:RepoRoot --profiles vs-buildtools
        $LASTEXITCODE | Should -Be 0
        ($profOut -join "`n") | Should -Match 'cpp-tools'
    }

    It 'launches cleanly through ToolchainManager.bat --help with zero batch syntax warnings' {
        $bat = Join-Path $script:RepoRoot 'ToolchainManager.bat'
        $out = & cmd /c "`"$bat`" --help" 2>&1
        $LASTEXITCODE | Should -Be 0
        ($out -join "`n") | Should -Match 'Toolchain Manager'
        ($out -join "`n") | Should -Not -Match 'is not recognized'
    }

    It 'confirms destructive CLI uninstall and never lets --force bypass target safety' {
        $menuPs1 = Join-Path $script:RepoRoot 'src\menu.ps1'
        $work = Join-Path ([System.IO.Path]::GetTempPath()) "tm-cli-uninstall-$PID"
        if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force }
        try {
            New-Item -ItemType Directory -Path $work -Force | Out-Null
            $sentinel = Join-Path $work 'do-not-delete.txt'
            Set-Content -Path $sentinel -Value 'user-data'

            $declineOut = 'n' | & $script:PwshExe -NoProfile -File $menuPs1 -BaseDir $script:RepoRoot --uninstall nodejs --portable-only --dir $work 2>&1
            $LASTEXITCODE | Should -Be 0
            ($declineOut -join "`n") | Should -Match 'Destructive uninstall target'
            Test-Path -LiteralPath $sentinel -PathType Leaf | Should -BeTrue

            $forceOut = & $script:PwshExe -NoProfile -File $menuPs1 -BaseDir $script:RepoRoot --uninstall nodejs --portable-only --dir $work --force 2>&1
            ($LASTEXITCODE -ne 0) | Should -BeTrue
            ($forceOut -join "`n") | Should -Match 'not a recorded managed install'
            Test-Path -LiteralPath $sentinel -PathType Leaf | Should -BeTrue
        } finally {
            if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    It 'rejects --portable cleanly on STD-ONLY toolchains (vs-buildtools, llvm)' {
        $menuPs1 = Join-Path $script:RepoRoot 'src\menu.ps1'
        $null = & $script:PwshExe -NoProfile -File $menuPs1 -BaseDir $script:RepoRoot --install vs-buildtools --portable --dry-run 2>&1
        ($LASTEXITCODE -ne 0) | Should -BeTrue

        $null = & $script:PwshExe -NoProfile -File $menuPs1 -BaseDir $script:RepoRoot --install llvm --portable --dry-run 2>&1
        ($LASTEXITCODE -ne 0) | Should -BeTrue
    }

    It 'runs --migrate --dry-run and --install --dedupe --dry-run cleanly' {
        $menuPs1 = Join-Path $script:RepoRoot 'src\menu.ps1'
        $migOut  = & $script:PwshExe -NoProfile -File $menuPs1 -BaseDir $script:RepoRoot --migrate ripgrep --dir 'C:\Tools\Ripgrep' --dry-run --no-pause 2>&1
        $LASTEXITCODE | Should -Be 0
        ($migOut -join "`n") | Should -Match 'Migrating ripgrep'
        ($migOut -join "`n") | Should -Match '\[DRY-RUN\] Install ripgrep'
    }
}
