@echo off
setlocal
REM ============================================================================
REM Portable Toolchain Manager — Unified Windows PowerShell 7.x TUI & CLI
REM
REM Usage:
REM   PortableToolchainManager.bat
REM       Launch the interactive PowerShell 7 TUI menu (supports '/' live search).
REM   PortableToolchainManager.bat --list
REM       List all categories and pure-ZIP portable toolchains.
REM   PortableToolchainManager.bat --search <query>
REM       Search toolchains by name, ID, category, or tag.
REM   PortableToolchainManager.bat --install <id> [--version <v>] [--dry-run]
REM       Download, SHA-256/512 verify, and install a portable .zip toolchain.
REM   PortableToolchainManager.bat --update <id|all> [--dry-run]
REM       In-place update preserving portable data\ directories.
REM   PortableToolchainManager.bat --help
REM       Show full CLI help and examples.
REM ============================================================================

set "BASE_DIR=%~dp0"
if "%BASE_DIR:~-1%"=="\" set "BASE_DIR=%BASE_DIR:~0,-1%"

REM Ensure UTF-8 codepage and clean terminal tab title
chcp 65001 >nul 2>&1
title Portable Toolchain Manager

where pwsh >nul 2>&1
if errorlevel 1 (
    echo [ERROR] PowerShell 7 ^(pwsh.exe^) was not found in PATH.
    echo This manager requires PowerShell 7.0+ ^(Windows PowerShell 5.1 is not supported^).
    echo Install PowerShell 7 via: winget install Microsoft.PowerShell
    if "%~1"=="" pause
    exit /b 1
)

pwsh -NoProfile -ExecutionPolicy Bypass -File "%BASE_DIR%\src\menu.ps1" -BaseDir "%BASE_DIR%" %*
set "EXIT_CODE=%errorlevel%"
if "%~1"=="" if not "%EXIT_CODE%"=="0" (
    echo.
    echo [ERROR] Portable Toolchain Manager exited with code %EXIT_CODE%.
    pause
)
endlocal & exit /b %EXIT_CODE%
