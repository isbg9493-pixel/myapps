@echo off
title IP · 컴퓨터 이름 맞추기
set "SELF=%~f0"
set "PS1=%~dp0ip-name.ps1"
if exist "%PS1%" goto :found
echo.
echo  [안내] ip-name.ps1 파일을 찾지 못했습니다.
echo  압축을 먼저 풀고, 두 파일을 같은 폴더에 둔 채로 다시 실행해 주세요.
echo.
pause
exit /b 1

:found
if "%~1"=="elevated" goto :run
fltmc >nul 2>&1
if not errorlevel 1 goto :run
echo.
echo  관리자 권한이 필요합니다. 확인 창이 뜨면 [예]를 눌러 주세요.
powershell -NoProfile -Command "Start-Process -FilePath $env:SELF -ArgumentList 'elevated' -Verb RunAs"
if errorlevel 1 pause
exit /b

:run
powershell -NoProfile -ExecutionPolicy Bypass -File "%PS1%"
if errorlevel 1 pause
