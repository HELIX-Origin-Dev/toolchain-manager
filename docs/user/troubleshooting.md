# Troubleshooting

## GitHub API Rate Limit (HTTP 403)

Unauthenticated GitHub API calls are limited to 60 requests/hour per IP. If running bulk `--verify-zip` or `--update all`, set a read-only token in `GITHUB_TOKEN` or `GH_TOKEN` for your current shell session (never commit tokens).

## Non-ZIP / SFX Blocked Error

Portable Toolchain Manager intentionally blocks `.7z.exe` SFX archives and `.exe`/`.msi` installers. All 37 built-in toolchains resolve strictly to official pure `.zip` archives.

## Terminal Doesn't See New Tool After Install

Open a new terminal window so Windows picks up the broadcast `WM_SETTINGCHANGE` User `PATH` and environment updates.
