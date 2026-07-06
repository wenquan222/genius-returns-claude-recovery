@echo off
chcp 65001 >nul
title Claude Desktop Session Recovery - Apply
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0restore-claude-desktop-sessions.ps1" -Apply
echo.
pause
