# Security Policy

## Supported Versions

Security fixes apply to the active `main` branch and latest published release.

## Reporting a Vulnerability

**Do not open a public GitHub issue for a security vulnerability.**

Please report vulnerabilities privately via **Security → Advisories → Report a vulnerability** on GitHub, or consult [SUPPORT.md](SUPPORT.md).

## Safeguards

- **Strict Portable `.zip` Only:** Refuses `.7z.exe` SFX executables, `.exe` installers, and `.msi` packages at URL resolution and verifies PKZIP magic bytes (`50 4B 03 04`) before extraction.
- **Checksum Verification:** Verifies official SHA-256 / SHA-512 hashes before extraction whenever published upstream.
- **Zip Slip & Boundary Protection:** Enforces strict canonical path containment on extraction and exact directory-boundary matching on `HKCU` registry and User `PATH` cleanup.
