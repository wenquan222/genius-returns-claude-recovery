@echo off
chcp 65001 >nul
title Claude Desktop Session Recovery - Preview
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0restore-claude-desktop-sessions.ps1"
echo.
pause
