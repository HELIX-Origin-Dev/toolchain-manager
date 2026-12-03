# Release Packaging

`.github\workflows\release.yml` packages a strict runtime allowlist into `toolchain-manager-<tag>.zip` + `.sha256`:

- `README.txt`
- `ToolchainManager.bat`
- `config\` (`manager.ini` + `toolchains\*.ini`)
- `profiles\` (`<id>\*.ini` + `_bundles\*.ini`)
- `src\`

Repository Markdown (`*.md`), `docs\`, `tests\`, `.github\`, `backups\`, `logs\`, and `plan.txt` are audited and excluded from release archives.
