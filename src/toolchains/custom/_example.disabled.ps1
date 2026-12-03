# ==============================================================================
# Example Drop-In Custom Toolchain Pack (Disabled by default)
# ==============================================================================
# Rename to remove the leading '_' and '.disabled' suffix (e.g. 99_my_tools.ps1)
# to automatically appear in the interactive TUI and CLI catalog.
# IMPORTANT: Every toolchain MUST support silent installation + custom InstallDir.
#   - Define ResolveInstaller for Standard mode (official silent .exe/.msi).
#   - Define Resolve for Portable mode (official pure .zip or silent portable .exe).

return @{
    CategoryId  = 'custom-pack'
    Name        = 'Custom Toolchains'
    Description = 'User-supplied drop-in silent custom-dir & portable toolchains'
    Optional    = $true
    Toolchains  = @(
        @{
            Id                = 'example-tool'
            Aliases           = @()
            Name              = 'Example CLI Tool'
            Summary           = 'Template entry showing the declarative dual-mode schema'
            FolderName        = 'ExampleTool'
            CheckExe          = 'example.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('example.exe')
            DataSubDirs       = @('config')
            PortableEnv       = [ordered]@{
                EXAMPLE_HOME = '{data_dir}'
            }
            StripSingleTopDir = $true
            Tags              = @('custom', 'example')
            UninstallMatch    = @{ DisplayNames = @('^Example CLI Tool\b'); WingetIds = @(); ScoopNames = @(); ChocoNames = @() }
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'owner/repo' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64 = '^example-.*-windows-amd64\.zip$'
                }
            }
        }
    )
}
