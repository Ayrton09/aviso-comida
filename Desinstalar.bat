@echo off
title Desinstalar Aviso Comida
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "Desinstalar.ps1"
