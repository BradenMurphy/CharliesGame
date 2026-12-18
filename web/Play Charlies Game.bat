@echo off
title Charlie's Game - web server
cd /d "%~dp0"
where py >nul 2>nul
if %errorlevel%==0 (
    py -3 serve.py %*
) else (
    python serve.py %*
)
if errorlevel 1 pause
