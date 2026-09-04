@echo off
setlocal enabledelayedexpansion

:: ============================================
::  UNIVERSAL GIT DEPLOY HANDLER
::  To reuse for another project: copy this file into that
::  project's folder and edit only the CONFIG block below.
:: ============================================

:: ---- CONFIG (edit per project) ----
set "BRANCH=main"
set "REMOTE_HOST=username@IpAddress"
set "REMOTE_PORT=21098"
set "REMOTE_PASS=PASSWORD_HERE"
set "REMOTE_DIR=public_html"
set "REMOTE_GIT_URL=git@github.com:username/repositry.git"


:: local only like .env its own copy and pushes/pulls never touch them. Space-separated list.
set "LOCAL_ONLY_FILES=.env config.php"
:: ------------------------------------------

set "PLINK_BASE=plink %REMOTE_HOST% -P %REMOTE_PORT% -pw %REMOTE_PASS%"

:menu
if not defined UPDATE_CHECKED (
    set "UPDATE_CHECKED=1"
    call :check_updates
)
echo ============================================
echo   Git Deploy Handler
echo   Remote: %REMOTE_HOST%   Folder: %REMOTE_DIR%   Branch: %BRANCH%
echo ============================================
echo   1. Deploy           (commit + push + remote pull/clone)
echo   2. Push only         (commit + push, no remote touch)
echo   3. Local git status
echo   4. Remote git status / last commits
echo   5. Remote pull only  (no local commit/push)
echo   6. Exit
echo ============================================
set "choice="
set /p choice="Choose an option: "
if "%choice%"=="1" goto :deploy
if "%choice%"=="2" goto :push_only
if "%choice%"=="3" goto :status_local
if "%choice%"=="4" goto :status_remote
if "%choice%"=="5" goto :pull_remote_only
if "%choice%"=="6" exit /b 0
echo Invalid choice.
echo.
goto :menu

:deploy
call :commit_and_push
if errorlevel 1 goto :fail
call :resolve_remote_path
if errorlevel 1 goto :fail
call :remote_sync
if errorlevel 1 goto :fail
goto :done

:push_only
call :commit_and_push
if errorlevel 1 goto :fail
goto :done

:pull_remote_only
call :resolve_remote_path
if errorlevel 1 goto :fail
call :remote_sync
if errorlevel 1 goto :fail
goto :done

:status_local
echo.
git status
echo.
pause
goto :menu

:status_remote
call :resolve_remote_path
if errorlevel 1 goto :fail
echo.
echo y| %PLINK_BASE% "cd !FULL_PATH! && git status && echo && git log --oneline -5"
echo.
pause
goto :menu

:: ---------------------------------------------
:: Subroutines below - no need to edit these
:: ---------------------------------------------

:check_updates
git rev-parse --is-inside-work-tree >nul 2>&1
if errorlevel 1 exit /b 0

echo Checking origin/%BRANCH% for updates...
git fetch origin %BRANCH% >nul 2>&1
if errorlevel 1 (
    echo Could not reach origin, skipping update check.
    echo.
    exit /b 0
)

set "BEHIND="
for /f %%i in ('git rev-list HEAD..origin/%BRANCH% --count 2^>nul') do set "BEHIND=%%i"
if not defined BEHIND set "BEHIND=0"

if "!BEHIND!"=="0" (
    echo Local copy is up to date.
    echo.
) else (
    echo.
    echo ============================================
    echo   WARNING: Your local copy is !BEHIND! commit^(s^) behind origin/%BRANCH%.
    echo   Someone else may have pushed changes since you last pulled.
    echo ============================================
    set "PULLCHOICE="
    set /p PULLCHOICE="Pull latest changes now before continuing? (Y/N): "
    if /i "!PULLCHOICE!"=="Y" (
        git pull origin %BRANCH%
        if errorlevel 1 (
            echo Pull failed - you may have local changes conflicting. Resolve manually before deploying.
        ) else (
            echo Local copy updated.
        )
    ) else (
        echo Continuing with your old local copy - deploying now may overwrite others' changes.
    )
    echo.
)
exit /b 0

:commit_and_push
echo Creating local .gitignore...
(
echo # Ignore this deploy script
echo %~nx0
echo.
echo # Ignore environment-specific files ^(edit LOCAL_ONLY_FILES in CONFIG^)
for %%f in (%LOCAL_ONLY_FILES%) do echo %%f
echo .env.*
echo *.env
echo.
echo # Ignore this gitignore file so it stays local
echo .gitignore
) > .gitignore

git rm --cached "%~nx0" >nul 2>&1
git rm --cached .gitignore >nul 2>&1
for %%f in (%LOCAL_ONLY_FILES%) do git rm --cached "%%f" >nul 2>&1

set "msg="
set /p msg="Enter commit message: "
if "%msg%"=="" (
    echo Commit message cannot be empty.
    exit /b 1
)

git add .
if errorlevel 1 exit /b 1

git diff --cached --quiet
if %errorlevel%==0 (
    echo No changes to commit.
) else (
    git commit -m "%msg%"
    if errorlevel 1 exit /b 1
)

echo Pushing to %BRANCH%...
git push origin %BRANCH%
if errorlevel 1 (
    echo Push failed.
    exit /b 1
)
exit /b 0

:resolve_remote_path
echo Detecting remote home directory...
set "REMOTE_HOME="
for /f "delims=" %%i in ('echo y^| %PLINK_BASE% "echo $HOME" 2^>nul') do set "REMOTE_HOME=%%i"

if "!REMOTE_HOME!"=="" (
    echo Failed to detect remote home directory. Check host/port/password.
    exit /b 1
)

set "FULL_PATH=!REMOTE_HOME!/%REMOTE_DIR%"
echo Remote path: !FULL_PATH!
exit /b 0

:remote_sync
echo Checking remote folder...
set "GIT_STATUS="
for /f "delims=" %%i in ('echo y^| %PLINK_BASE% "test -d !FULL_PATH!/.git && echo EXISTS || echo EMPTY" 2^>nul') do set "GIT_STATUS=%%i"

if "!GIT_STATUS!"=="EMPTY" (
    echo First-time deployment detected!
    set "CLONE_URL=%REMOTE_GIT_URL%"
    if "!CLONE_URL!"=="" set /p CLONE_URL="Enter Git Clone URL: "
    if "!CLONE_URL!"=="" (
        echo Git URL cannot be empty.
        exit /b 1
    )
    echo Cloning repository on remote server...
    echo y| %PLINK_BASE% "mkdir -p !FULL_PATH! && cd !FULL_PATH! && git init -q && git remote add origin !CLONE_URL! && git fetch origin %BRANCH% && git checkout -f -B %BRANCH% origin/%BRANCH%"
    if errorlevel 1 (
        echo Remote clone failed.
        exit /b 1
    )
) else if "!GIT_STATUS!"=="EXISTS" (
    echo Pulling latest on remote...
    echo y| %PLINK_BASE% "cd !FULL_PATH! && git pull origin %BRANCH%"
    if errorlevel 1 (
        echo Remote pull failed.
        exit /b 1
    )
) else (
    echo Could not determine remote directory status.
    exit /b 1
)
exit /b 0

:done
echo.
echo Done!
pause
exit /b 0

:fail
echo.
echo Aborted due to an error.
pause
exit /b 1
