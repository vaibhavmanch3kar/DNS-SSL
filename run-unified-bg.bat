@echo off
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Run-Unified-DNS-SSL.ps1" -Background
endlocal