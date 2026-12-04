#Requires -Version 7.0

BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
    . (Join-Path $script:RepoRoot 'tests\helpers\TestHarness.ps1')
    foreach ($m in (Get-TmCoreModulePaths -RepoRoot $script:RepoRoot)) { . $m }
}

Describe 'Toolchain Manager — Asset Guardrails, Headers, Checksums & Extraction' {
    It 'validates portable .zip assets and silent native installers while blocking SFX .7z.exe and non-silent installers' {
        Test-PortableZipUrl -AssetNameOrUrl 'MinGit-2.56.1.2-64-bit.zip' | Should -BeTrue
        Test-PortableZipUrl -AssetNameOrUrl 'https://go.dev/dl/go1.27.4.windows-amd64.zip' | Should -BeTrue
        Test-PortableZipUrl -AssetNameOrUrl 'PortableGit-2.56.1.2-64-bit.7z.exe' | Should -BeFalse
        Test-PortableZipUrl -AssetNameOrUrl 'Git-2.56.1.2-64-bit.exe' | Should -BeFalse
        Test-PortableZipUrl -AssetNameOrUrl 'python-3.14.0.msi' | Should -BeFalse
        { Assert-PortableZipAsset -AssetName 'PortableGit-2.56.1.2-64-bit.7z.exe' } | Should -Throw '*zip*'

        { Assert-SilentInstallerAsset -AssetName 'VSCodeUserSetup-x64.exe' -SilentArgs '/VERYSILENT /DIR="{install_dir}"' } | Should -Not -Throw
        { Assert-SilentInstallerAsset -AssetName 'node-v24.0.0-x64.msi' -SilentArgs '/i "{installer}" /qn INSTALLDIR="{install_dir}"' } | Should -Not -Throw
        { Assert-SilentInstallerAsset -AssetName 'VSCodeUserSetup-x64.exe' -SilentArgs '' } | Should -Throw '*SilentArgs*'
        { Assert-SilentInstallerAsset -AssetName 'PortableGit.7z.exe' -SilentArgs '-y' } | Should -Throw '*SFX*'

        { Assert-SilentPortableInstallerAsset -AssetName 'rustup-init.exe' -SilentPortableArgs '' } | Should -Throw '*SilentPortableArgs*'
        { Assert-SilentPortableInstallerAsset -AssetName 'PortableGit.7z.exe' -SilentPortableArgs '-y' } | Should -Throw '*SFX*'
        { Assert-SilentPortableInstallerAsset -AssetName 'rustup-init.exe' -SilentPortableArgs '-y --no-modify-path' } | Should -Not -Throw
    }

    It 'verifies PKZIP, Windows PE, MSI headers, SHA-256/SHA-512 checksums, -PreserveData extraction, and fast deletion' {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $work = Join-Path ([System.IO.Path]::GetTempPath()) "tm-files-$PID"
        if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force }

        try {
            $srcDir = Join-Path $work 'src'
            $outDir = Join-Path $work 'out'
            $zip    = Join-Path $work 'tool-1.0.0.zip'
            $peFile = Join-Path $work 'setup.exe'
            $msiFile = Join-Path $work 'setup.msi'
            $txtFile = Join-Path $work 'readme.txt'

            New-Item -ItemType Directory -Path (Join-Path $srcDir 'tool\bin'), (Join-Path $srcDir 'tool\data') -Force | Out-Null
            Set-Content -Path (Join-Path $srcDir 'tool\bin\tool.exe') -Value 'new-bin'
            Set-Content -Path (Join-Path $srcDir 'tool\data\keep.txt') -Value 'from-zip'
            [System.IO.Compression.ZipFile]::CreateFromDirectory($srcDir, $zip)

            [System.IO.File]::WriteAllBytes($peFile,  [byte[]]@(0x4D, 0x5A, 0x90, 0x00))
            [System.IO.File]::WriteAllBytes($msiFile, [byte[]]@(0xD0, 0xCF, 0x11, 0xE0))
            [System.IO.File]::WriteAllBytes($txtFile, [byte[]]@(0x48, 0x45, 0x4C, 0x4C))

            Test-FileIsPkZip -FilePath $zip | Should -BeTrue
            Test-FileIsPkZip -FilePath $peFile | Should -BeFalse
            Test-FileIsWindowsInstaller -FilePath $peFile | Should -BeTrue
            Test-FileIsWindowsInstaller -FilePath $msiFile | Should -BeTrue
            Test-FileIsWindowsInstaller -FilePath $txtFile | Should -BeFalse

            $sha256   = Get-FileSha256 -FilePath $zip
            $sha512   = Get-FileSha512 -FilePath $zip
            $sha3_256 = Get-FileSha3_256 -FilePath $zip
            Test-FileChecksum -FilePath $zip -ExpectedHash $sha256 | Should -BeTrue
            Test-FileChecksum -FilePath $zip -ExpectedHash $sha512 | Should -BeTrue
            Test-FileChecksum -FilePath $zip -ExpectedHash $sha3_256 -Algorithm 'SHA3-256' | Should -BeTrue
            Test-FileChecksum -FilePath $zip -ExpectedHash ("sha3-256:$sha3_256") | Should -BeTrue
            Test-FileChecksum -FilePath $zip -ExpectedHash ('0' * 64) -Algorithm 'SHA3-256' | Should -BeFalse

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

    It 'parses SHA-256 Markdown tables (ZIP + EXE), checksums.txt, and bare sidecar hashes' {
        $map = Parse-ChecksumLines -RawText @"
MinGit-2.56.1.2-64-bit.zip | e9a9cad9be796c049d2bf709aadb728d85615011675b8e0c67548bda66f30d28
Git-2.56.1.2-64-bit.exe | 111122223333444455556666777788889999aaaabbbbccccddddeeeeffff0000
d406f442ca0baa3d3e9c695e9cded1aa48e67dad3294b8947e5ab84f980b4844  gh_2.106.0_windows_amd64.zip
"@
        $map['MinGit-2.56.1.2-64-bit.zip']   | Should -Be 'e9a9cad9be796c049d2bf709aadb728d85615011675b8e0c67548bda66f30d28'
        $map['Git-2.56.1.2-64-bit.exe']      | Should -Be '111122223333444455556666777788889999aaaabbbbccccddddeeeeffff0000'
        $map['gh_2.106.0_windows_amd64.zip'] | Should -Be 'd406f442ca0baa3d3e9c695e9cded1aa48e67dad3294b8947e5ab84f980b4844'
    }
}
