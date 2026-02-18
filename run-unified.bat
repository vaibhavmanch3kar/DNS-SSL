@echo off
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Unified-DNS-SSL.ps1" -InputFile "%~dp0sample_targets.txt" -DefaultPort 443
endlocal