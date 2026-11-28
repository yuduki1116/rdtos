@echo off
setlocal

rem Resolve this Windows folder to its WSL path, then run the Linux builder.
for /f "usebackq delims=" %%D in (`wsl.exe -- wslpath -a "%~dp0" 2^>nul`) do set "WSL_PROJECT_DIR=%%D"

if not defined WSL_PROJECT_DIR (
    echo Could not locate WSL or convert this folder to a WSL path.
    echo Install or start an Ubuntu WSL distribution, then try again.
    exit /b 1
)

wsl.exe --cd "%WSL_PROJECT_DIR%" --exec bash ./scripts/build-wsl.sh
set "BUILD_RESULT=%ERRORLEVEL%"
if not "%BUILD_RESULT%"=="0" (
    echo.
    echo Build failed with exit code %BUILD_RESULT%.
)
exit /b %BUILD_RESULT%
