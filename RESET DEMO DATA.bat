@echo off
cd /d "%~dp0"
where node >nul 2>nul || (echo Please install Node.js 22 LTS from https://nodejs.org and run this again. & pause & exit /b 1)
if not exist node_modules call npm install || (pause & exit /b 1)
echo Close the START window first. & pause
call npm run demo:reset
pause
