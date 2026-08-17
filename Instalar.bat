@echo off
title Instalar Aviso Comida
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "Instalar.ps1"
