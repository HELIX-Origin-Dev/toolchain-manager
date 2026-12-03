# Troubleshooting

## GitHub API Rate Limit (HTTP 403)

Unauthenticated GitHub API calls are limited to 60 requests/hour per IP. If running bulk `--verify-pkg`, `--verify-zip`, or `--update all`, set a read-only token in `GITHUB_TOKEN` or `GH_TOKEN` for your current shell session (never commit tokens).

## Blocked SFX `.7z.exe` or Non-Silent Installer Error

Toolchain Manager allows official silent `.exe` / `.msi` installers in Standard mode and pure `.zip` / silent portable-mode installers in Portable mode, while strictly blocking unsupported `.7z.exe` self-extracting stubs and interactive installers that lack silent custom-directory flags.

## Portable Mode Not Supported on a Toolchain

Some toolchains (such as Visual Studio Community and Visual Studio Build Tools) do not ship a portable `.zip` distribution upstream and expose Standard silent custom-directory installation (`--mode standard`) only.

## UAC Prompt During Machine-Scoped Installer or Uninstall

Per-user installers (VS Code User Setup, VSCodium, Python, Rust) and all Portable `.zip` installs require zero Administrator privileges. Machine-scoped official MSI/EXE installers (such as Visual Studio, Node.js, Go, Temurin JDK, CMake, Git, GitHub CLI) automatically request Windows UAC elevation only when required.

## Terminal Doesn't See New Tool After Install

Open a new terminal window so Windows picks up the broadcast `WM_SETTINGCHANGE` User `PATH` and environment updates.
