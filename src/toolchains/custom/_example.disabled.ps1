# ==============================================================================
# Example Drop-In Custom Portable Toolchain Pack (Disabled by default)
# ==============================================================================
# Rename to remove the leading '_' and '.disabled' suffix (e.g. 99_my_tools.ps1)
# to automatically appear in the interactive TUI and CLI catalog.
# IMPORTANT: Every resolver MUST return a pure portable .zip archive!

return @{
    CategoryId  = 'custom-pack'
    Name        = 'Custom Toolchains'
    Description = 'User-supplied drop-in portable .zip toolchains'
    Optional    = $true
    Toolchains  = @(
        @{
            Id                = 'example-tool'
            Aliases           = @()
            Name              = 'Example Portable CLI'
            Summary           = 'Template entry showing the declarative portable .zip schema'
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
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'owner/repo' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64 = '^example-.*-windows-amd64\.zip$'
                }
            }
        }
    )
}
