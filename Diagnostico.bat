@echo off
title Diagnostico Aviso Comida
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "Diagnostico.ps1"
