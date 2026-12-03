@echo off
setlocal
REM ============================================================================
REM Toolchain Manager - Unified Windows PowerShell 7.x TUI and CLI
REM
REM Usage:
REM   ToolchainManager.bat
REM       Launch the interactive PowerShell 7 TUI menu (search with /, mode with M).
REM   ToolchainManager.bat --list
REM       List all categories, toolchains, and supported modes.
REM   ToolchainManager.bat --search <query>
REM       Search toolchains by name, ID, category, or tag.
REM   ToolchainManager.bat --install <id> [--dir <path>] [--portable] [--dry-run]
REM       Install silently to your chosen directory (Standard default; --portable optional).
REM   ToolchainManager.bat --update <id|all> [--dry-run]
REM       Update existing installations (preserves portable data\ directories).
REM   ToolchainManager.bat --uninstall <id> [--save-config] [--dry-run]
REM       Discover and uninstall ANY existing installation on Windows.
REM   ToolchainManager.bat --help
REM       Show full CLI help and examples.
REM ============================================================================

set "BASE_DIR=%~dp0"
if "%BASE_DIR:~-1%"=="\" set "BASE_DIR=%BASE_DIR:~0,-1%"

REM Ensure UTF-8 codepage and clean terminal tab title
chcp 65001 >nul 2>&1
title Toolchain Manager

set "PWSH_EXE=%ProgramFiles%\PowerShell\7\pwsh.exe"
if not exist "%PWSH_EXE%" set "PWSH_EXE="
if not defined PWSH_EXE (
    for /f "delims=" %%I in ('where pwsh 2^>nul') do (
        if not defined PWSH_EXE if exist "%%I" set "PWSH_EXE=%%I"
    )
)
if not defined PWSH_EXE (
    echo [ERROR] PowerShell 7 ^(pwsh.exe^) was not found.
    echo Toolchain Manager requires PowerShell 7.0+ ^(Windows PowerShell 5.1 is not supported^).
    echo Install PowerShell 7 via: winget install Microsoft.PowerShell
    if "%~1"=="" pause
    exit /b 1
)

"%PWSH_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%BASE_DIR%\src\menu.ps1" -BaseDir "%BASE_DIR%" %*
set "EXIT_CODE=%errorlevel%"
if "%~1"=="" if not "%EXIT_CODE%"=="0" (
    echo.
    echo [ERROR] Toolchain Manager exited with code %EXIT_CODE%.
    pause
)
endlocal & exit /b %EXIT_CODE%
