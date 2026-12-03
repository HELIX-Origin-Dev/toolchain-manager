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

where pwsh >nul 2>&1
if errorlevel 1 (
    echo [ERROR] PowerShell 7 ^(pwsh.exe^) was not found in PATH.
    if "%~1"=="" pause
    exit /b 1
)

pwsh -NoProfile -ExecutionPolicy Bypass -File "%TESTS_DIR%\Run-Tests.ps1" %*
set "EXIT_CODE=%errorlevel%"
endlocal & exit /b %EXIT_CODE%
