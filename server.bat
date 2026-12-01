@echo off
title OCS Browser - Local Dev Server
cls
echo =============================================================
echo   KHOI DONG OCS BROWSER LOCAL DEV SERVER
echo =============================================================
echo.

:: Kiem tra va tu dong mo cong 3000 tren Windows Firewall (neu chay bang quyen Admin)
netsh advfirewall firewall show rule name="OCS Browser Local Server (TCP 3000)" >nul 2>nul
if %errorlevel% neq 0 (
    netsh advfirewall firewall add rule name="OCS Browser Local Server (TCP 3000)" dir=in action=allow protocol=TCP localport=3000 profile=any >nul 2>nul
    if %errorlevel% equ 0 (
        echo [OK] Da mo cong 3000 tren Windows Firewall cho dien thoai ket noi!
    ) else (
        echo [CHU Y QUAN TRONG] Windows Firewall dang CHAN ket noi tu dien thoai vao cong 3000!
        echo  - Hay tat cua so nay, CHUOT PHAI vao file server.bat -^> chon "Run as administrator"
        echo  - Chi can mo quyen Admin 1 lan duy nhat de tu dong mo Firewall.
        echo.
    )
) else (
    echo [OK] Windows Firewall da mo san cong 3000.
)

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
