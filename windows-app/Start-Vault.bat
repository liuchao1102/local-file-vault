@echo off
setlocal
set "BASE=%~dp0"
if exist "%BASE%Start-Vault.vbs" (
  wscript.exe //nologo "%BASE%Start-Vault.vbs"
  exit /b 0
)
echo Start-Vault.vbs not found. Please run: node server.js
pause
