@echo off
title OCS Browser - Local Dev Server
cls
echo =============================================================
echo   KHOI DONG OCS BROWSER LOCAL DEV SERVER
echo =============================================================
echo.
cd /d "%~dp0\preview-web"
where node >nul 2>nul
if %errorlevel% neq 0 (
    echo [LOI] Khong tim thay Node.js tren may tinh!
    echo Vui long cai dat Node.js tai https://nodejs.org de su dung tinh nang nay.
    pause
    exit /b
)

echo Dang khoi chay server tai cong 3000...
node server.js
pause
