# ==============================================================================
# Category 8: Local AI & LLM Runtimes (Silent Custom-Dir Installers + Portable)
# ==============================================================================

return @{
    MenuKey     = '8'
    CategoryId  = 'ai-llm'
    Name        = 'Local AI & LLM Runtimes'
    Description = 'Ollama, llama.cpp, whisper.cpp'
    Toolchains  = @(
        @{
            Id                = 'ollama'
            Aliases           = @('llm')
            Name              = 'Ollama'
            Summary           = 'Run local LLMs (official Inno Setup silent installer + optional Portable ZIP + SHA-256)'
            FolderName        = 'Ollama'
            CheckExe          = 'ollama.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('ollama.exe')
            DataSubDirs       = @('models')
            PortableEnv       = [ordered]@{
                OLLAMA_MODELS = '{data_dir}\models'
            }
            StripSingleTopDir = $false
            Tags              = @('ai', 'llm', 'ollama', 'inference', 'local-ai')
            UninstallMatch    = @{
                DisplayNames = @('^Ollama\b')
                WingetIds    = @('Ollama.Ollama')
                ScoopNames   = @('ollama')
                ChocoNames   = @('ollama')
            }
            ResolveInstaller  = {
                param([string]$Version, [string]$Arch)
                # Upstream ollama/ollama/app/ollama.iss builds one universal x64+arm64 Windows setup EXE
                # (`ArchitecturesAllowed=x64compatible arm64`); Portable mode uses separate amd64/arm64 ZIPs.
                Resolve-GitHubInstallerRelease -Repo 'ollama/ollama' -Version $Version -Arch $Arch `
                    -SilentArgs '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /DIR="{install_dir}"' `
                    -RequiresAdmin $false -AssetPatterns @{
                        x64   = '^OllamaSetup\.exe$'
                        arm64 = '^OllamaSetup\.exe$'
                    }
            }
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'ollama/ollama' -Version $Version -Arch $Arch -AssetPatterns @{
                    x64   = '^ollama-windows-amd64\.zip$'
                    arm64 = '^ollama-windows-arm64\.zip$'
                }
            }
        },
        @{
            Id                = 'llamacpp'
            Aliases           = @('llama', 'llama-cpp')
            Name              = 'llama.cpp'
            Summary           = 'Official ggml-org llama.cpp inference engine & server (Windows CPU ZIP + SHA-256)'
            FolderName        = 'llama.cpp'
            CheckExe          = 'llama-cli.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('llama-cli.exe', 'llama-server.exe')
            DataSubDirs       = @('models')
            StripSingleTopDir = $true
            Tags              = @('ai', 'llm', 'gguf', 'llamacpp', 'inference', 'local-ai')
            UninstallMatch    = @{
                DisplayNames = @('^llama\.cpp\b')
                WingetIds    = @('ggml.llamacpp')
                ScoopNames   = @('llama.cpp', 'llamacpp')
                ChocoNames   = @()
            }
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'ggml-org/llama.cpp' -Version $Version -Arch $Arch -IncludePrerelease -AssetPatterns @{
                    x64   = '^llama-b\d+-bin-win-cpu-x64\.zip$'
                    arm64 = '^llama-b\d+-bin-win-cpu-arm64\.zip$'
                }
            }
        },
        @{
            Id                = 'whispercpp'
            Aliases           = @('whisper', 'whisper-cpp')
            Name              = 'whisper.cpp'
            Summary           = 'Official ggml-org local speech-to-text inference engine (Windows ZIP + SHA-256)'
            FolderName        = 'whisper.cpp'
            CheckExe          = 'whisper-cli.exe'
            BinSubDirs        = @('.')
            AppPathExes       = @('whisper-cli.exe')
            DataSubDirs       = @('models')
            StripSingleTopDir = $true
            Tags              = @('ai', 'speech', 'stt', 'whisper', 'audio', 'local-ai')
            UninstallMatch    = @{
                DisplayNames = @('^whisper\.cpp\b')
                WingetIds    = @()
                ScoopNames   = @('whisper.cpp', 'whispercpp')
                ChocoNames   = @()
            }
            Resolve           = {
                param([string]$Version, [string]$Arch)
                Resolve-GitHubZipRelease -Repo 'ggml-org/whisper.cpp' -Version $Version -Arch $Arch -IncludePrerelease -AssetPatterns @{
                    x64   = '^whisper-bin-x64\.zip$'
                    arm64 = '^whisper-bin-win-cpu-arm64\.zip$'
                }
            }
        }
    )
}
