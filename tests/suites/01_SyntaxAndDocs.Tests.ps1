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

    It 'contains zero broken relative Markdown links across all repository docs' {
        $MdFiles = Get-ChildItem -Path $script:RepoRoot -Recurse -Filter '*.md' -File
        $Broken  = [System.Collections.Generic.List[string]]::new()
        foreach ($F in $MdFiles) {
            $Text = Get-Content -LiteralPath $F.FullName -Raw
            foreach ($M in [regex]::Matches($Text, '\[[^\]]+\]\(([^)#]+)\)')) {
                $Href = $M.Groups[1].Value.Trim()
                if ($Href -match '^(https?:|mailto:|#)') { continue }
                if (-not (Test-Path -LiteralPath (Join-Path $F.DirectoryName $Href))) {
                    $Broken.Add("$($F.Name) -> $Href")
                }
            }
        }
        $Broken.Count | Should -Be 0
    }
}
