# Contributing

1. Every built-in toolchain MUST use an official pure portable `.zip` archive — no `.7z.exe` SFX archives or `.exe`/`.msi` installers.
2. Keep operations strictly zero-Admin (`HKCU` and user-scoped paths only) with reversible cleanup.
3. Run PowerShell 7 syntax validation, `PSScriptAnalyzer` (0 Error findings), the Pester 5 test suite (`tests\PortableToolchainManager.Tests.ps1`), and relative Markdown link checks before opening a PR.
4. Never commit tokens, personal emails, logs, or machine-specific paths.
