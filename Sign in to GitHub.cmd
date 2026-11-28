@echo off
setlocal enabledelayedexpansion
title GoGoBetter - Sign in to GitHub and push
cd /d "%~dp0"

rem ---- portable tools (git + gh) -------------------------------------------
set "TOOLS=%~dp0_work\tools"
set "GH=%TOOLS%\gh\bin\gh.exe"
set "GITDIR=%TOOLS%\mingit"
set "PATH=%GITDIR%\cmd;%GITDIR%\ucrt64\bin;%GITDIR%\usr\bin;%PATH%"

if not exist "%GH%" (
    echo.
    echo   gh.exe is missing at: %GH%
    echo   Re-download the portable gh or use the manual commands in README.md
    pause
    exit /b 1
)
if not exist "%GITDIR%\cmd\git.exe" (
    echo.
    echo   Portable git is missing at: %GITDIR%\cmd\git.exe
    pause
    exit /b 1
)

echo Using git:  & git --version
echo Using gh:   & "%GH%" --version
echo.

rem ---- step 1: authenticate (skipped when already signed in) ----------------
"%GH%" auth status >nul 2>&1
if not errorlevel 1 (
    echo ==========================================================
    echo   Already signed in:
    "%GH%" auth status
    echo ==========================================================
    goto authdone
)

echo ==========================================================
echo   Step 1 of 3 - sign in to GitHub
echo ==========================================================
echo.
echo   A browser window opens at github.com/login/device.
echo   Paste the one-time code shown below, then click Authorize.
echo.
"%GH%" auth login --hostname github.com --git-protocol https --web
if errorlevel 1 goto failed

:authdone
echo.
echo ==========================================================
echo   Step 2 of 3 - teach git to use that login
echo ==========================================================
"%GH%" auth setup-git
if errorlevel 1 (
    echo   setup-git failed; continuing anyway - gh can still push.
)

echo.
echo ==========================================================
echo   Step 3 of 3 - create the private repo and push
echo ==========================================================
echo.
"%GH%" repo create GoGoBetter --private --source . --remote origin --push
if errorlevel 1 (
    echo.
    echo   Repo creation reported a problem - trying a plain push instead.
    git remote get-url origin >nul 2>&1
    if not errorlevel 1 (
        git push -u origin main
    ) else (
        echo   No origin remote. Create the repo on github.com, then run:
        echo     git remote add origin ^<repo url^>
        echo     git push -u origin main
    )
)

echo.
echo ==========================================================
echo   Done. Open the repo on GitHub and click "Actions":
echo   the iOS workflow runs swift test plus an unsigned xcodebuild.
echo ==========================================================
echo.
pause
exit /b 0

:failed
echo.
echo   Sign-in did not complete. Nothing was changed. Re-run and finish
echo   the browser step.
echo.
pause
exit /b 1
