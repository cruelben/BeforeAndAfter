@echo off
cd /d "%~dp0"

rem ------------------------------------------------------------
rem Launcher unico: apre la finestra di stato-sistema.
rem Se non ci sono i privilegi di amministratore, chiede di
rem elevarli (serve per una fotografia completa).
rem ------------------------------------------------------------

fltmc >nul 2>&1
if errorlevel 1 (
    echo Richiesta privilegi di amministratore...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs" >nul 2>&1
    exit /b 0
)

start "" powershell -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "%~dp0interfaccia.ps1"
exit /b 0
