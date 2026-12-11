@echo off
cd /d "%~dp0"
echo POEEUNE: checking for updates...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0app\update.ps1"
start "" powershell -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%~dp0app\POEEUNE.ps1"
