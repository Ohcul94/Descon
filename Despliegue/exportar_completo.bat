@echo off
chcp 65001 >nul
cd /d "%~dp0.."

set "GODOT_BIN=E:\PROGRAMAS\Godot\Godot_v4.7.2-stable_win64_console.exe"
if not exist "%GODOT_BIN%" (
    echo [ERROR] No se encontro Godot en: %GODOT_BIN%
    pause
    exit /b 1
)

echo ============================================================
echo   EXPORTADOR COMPLETO DE DESCON (WINDOWS + ANDROID + PATCH)
echo ============================================================
echo.

echo [1/4] Cerrando Descon.exe si esta abierto y limpiando Ejecutable\...
taskkill /f /im Descon.exe >nul 2>&1
if not exist "Ejecutable" mkdir "Ejecutable"
del /q "Ejecutable\*" >nul 2>&1

echo [2/4] Exportando Windows Desktop (Release) en Ejecutable\...
"%GODOT_BIN%" --headless --path descon --export-release "Descon" "%CD%\Ejecutable\Descon.exe"
if %errorlevel% neq 0 (
    echo [ERROR] Fallo la exportacion de Windows.
    pause
    exit /b %errorlevel%
)
if exist "Ejecutable\Descon.console.exe" del /q "Ejecutable\Descon.console.exe" >nul 2>&1

echo.
echo [3/4] Limpiando y exportando Android (Debug con debug.keystore) en Ejecutable Android\...
if not exist "Ejecutable Android" mkdir "Ejecutable Android"
del /q "Ejecutable Android\*" >nul 2>&1
"%GODOT_BIN%" --headless --path descon --export-debug "Descon V2" "%CD%\Ejecutable Android\Descon.apk"
if %errorlevel% neq 0 (
    echo [ERROR] Fallo la exportacion de Android.
    pause
    exit /b %errorlevel%
)
if exist "Ejecutable Android\Descon.apk.idsig" del /q "Ejecutable Android\Descon.apk.idsig" >nul 2>&1

echo.
echo [4/4] Sincronizando parches incrementales (Actualizacion_Windows/Android.pck)...
node Server/tools/package_updates.js
if %errorlevel% neq 0 (
    echo [ERROR] Fallo la generacion de parches.
    pause
    exit /b %errorlevel%
)

echo.
echo ============================================================
echo   EXPORTACION COMPLETA FINALIZADA CON EXITO
echo ============================================================
echo Archivos listos para subir a Drive en Ejecutable\:
dir /b "Ejecutable"
echo.
echo Archivos listos para subir a Drive en Ejecutable Android\:
dir /b "Ejecutable Android"
echo.
pause
