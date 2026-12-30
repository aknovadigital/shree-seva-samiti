@echo off
cd /d "%~dp0"
where node >nul 2>nul || (echo Please install Node.js 22 LTS from https://nodejs.org and run this again. & pause & exit /b 1)
if not exist node_modules call npm install || (pause & exit /b 1)
start "" cmd /c "timeout /t 12 >nul & start http://localhost:8787/admin & start http://localhost:8787"
call npm start
pause
