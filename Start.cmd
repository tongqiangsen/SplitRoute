@echo off
setlocal
title SplitRoute 2.0.0-beta.1
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0Setup.ps1"
echo.
pause
