# Security Policy

## Supported Versions

Security fixes apply to the active `main` branch and latest published release.

## Reporting a Vulnerability

**Do not open a public GitHub issue for a security vulnerability.**

Please report vulnerabilities privately via **Security → Advisories → Report a vulnerability** on GitHub, or consult [SUPPORT.md](SUPPORT.md).

## Safeguards

- **Header & Asset Verification:** Verifies Windows PE (`MZ`) / MSI OLE headers for official silent installers (`Standard` mode) and PKZIP magic bytes (`50 4B 03 04`) for portable `.zip` archives (`Portable` mode), while strictly blocking `.7z.exe` SFX stubs and non-silent installers.
- **Checksum Verification:** Verifies official SHA-256 / SHA-512 hashes before installation or extraction whenever published upstream.
- **Zip Slip & Boundary Protection:** Enforces strict canonical path containment on extraction, system-directory protection during external uninstall, and exact directory-boundary matching on `HKCU` registry, User `PATH`, and User environment cleanup.
