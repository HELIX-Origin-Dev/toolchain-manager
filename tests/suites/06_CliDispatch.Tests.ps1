#Requires -Version 7.0

BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
}

Describe 'Toolchain Manager — Headless CLI & Batch Launcher Dispatch' {
    It 'runs --help, --list, --search, and --profiles cleanly without interactive TUI' {
        $menuPs1 = Join-Path $script:RepoRoot 'src\menu.ps1'

        $helpOut = & pwsh -NoProfile -File $menuPs1 -BaseDir $script:RepoRoot --help
        $LASTEXITCODE | Should -Be 0
        ($helpOut -join "`n") | Should -Match 'Toolchain Manager'

        $listOut = & pwsh -NoProfile -File $menuPs1 -BaseDir $script:RepoRoot --list
        $LASTEXITCODE | Should -Be 0
        ($listOut -join "`n") | Should -Match 'Databases'
        ($listOut -join "`n") | Should -Match 'Local AI'

        $searchOut = & pwsh -NoProfile -File $menuPs1 -BaseDir $script:RepoRoot --search ollama
        $LASTEXITCODE | Should -Be 0
        ($searchOut -join "`n") | Should -Match 'ollama'

        $profOut = & pwsh -NoProfile -File $menuPs1 -BaseDir $script:RepoRoot --profiles vs-buildtools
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

    It 'rejects --portable cleanly on STD-ONLY toolchains (vs-buildtools, llvm)' {
        $menuPs1 = Join-Path $script:RepoRoot 'src\menu.ps1'
        $null = & pwsh -NoProfile -File $menuPs1 -BaseDir $script:RepoRoot --install vs-buildtools --portable --dry-run 2>&1
        ($LASTEXITCODE -ne 0) | Should -BeTrue

        $null = & pwsh -NoProfile -File $menuPs1 -BaseDir $script:RepoRoot --install llvm --portable --dry-run 2>&1
        ($LASTEXITCODE -ne 0) | Should -BeTrue
    }
}
