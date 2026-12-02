# Release Packaging

`.github\workflows\release.yml` packages a strict runtime allowlist into `portable-toolchain-manager-<tag>.zip` + `.sha256`:

- `README.txt`
- `PortableToolchainManager.bat`
- `config\` (`manager.ini` + `toolchains\*.ini`)
- `profiles\` (`<id>\*.ini` + `_bundles\*.ini`)
- `src\`

Repository Markdown (`*.md`), `docs\`, `tests\`, `.github\`, `logs\`, and `plan.txt` are audited and excluded from release archives.
