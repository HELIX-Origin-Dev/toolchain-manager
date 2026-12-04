@echo off
setlocal
REM ============================================================================
REM Toolchain Manager - Modular Test Suite Runner (Interactive TUI and CLI)
REM
REM Usage:
REM   tests\RunTests.bat                    Open interactive PowerShell 7 Test TUI
REM   tests\RunTests.bat --all              Run all offline/unit test suites
REM   tests\RunTests.bat --suite catalog    Run specific suite(s) by name/number
REM   tests\RunTests.bat --all --live       Run all suites including live endpoints
REM   tests\RunTests.bat --list             List all auto-discovered test suites
REM   tests\RunTests.bat --help             Show CLI help and examples
REM ============================================================================

set "TESTS_DIR=%~dp0"
if "%TESTS_DIR:~-1%"=="\" set "TESTS_DIR=%TESTS_DIR:~0,-1%"

chcp 65001 >nul 2>&1
title Toolchain Manager Test Suite

set "PWSH_EXE=%ProgramFiles%\PowerShell\7\pwsh.exe"
if not exist "%PWSH_EXE%" set "PWSH_EXE="
if not defined PWSH_EXE (
    for /f "delims=" %%I in ('where pwsh 2^>nul') do (
        if not defined PWSH_EXE if exist "%%I" set "PWSH_EXE=%%I"
    )
)
if not defined PWSH_EXE (
    echo [ERROR] PowerShell 7 ^(pwsh.exe^) was not found.
    if "%~1"=="" pause
    exit /b 1
)

"%PWSH_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%TESTS_DIR%\Run-Tests.ps1" %*
set "EXIT_CODE=%errorlevel%"
endlocal & exit /b %EXIT_CODE%
