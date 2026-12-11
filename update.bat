@echo off
chcp 65001 >nul
setlocal EnableDelayedExpansion
rem ============================================================
rem  선누도 서버 자동 업데이트 (update.bat)
rem  - GitHub 의 main 을 받아와요. txAdmin 예약 재시작 1~2분 전에 돌려요.
rem  - 이 파일은 저장소 맨 위 폴더(README.md 가 있는 곳)에 있어야 해요.
rem  - main 브랜치일 때만 업데이트해요. 다른 브랜치면 건드리지 않아요.
rem  - 서버 PC 에서 고친 파일이 있으면 덮어쓰지 않고 멈춰요.
rem ============================================================

cd /d "%~dp0"
set "LOG=%~dp0update_log.txt"
call :log "========== 업데이트 시작 =========="

rem ---- git 찾기 (없으면 GitHub Desktop 안에 있는 git 을 써요) ----
set "GIT=git"
where git >nul 2>nul
if errorlevel 1 (
    set "GIT="
    for /d %%D in ("%LOCALAPPDATA%\GitHubDesktop\app-*") do (
        if exist "%%D\resources\app\git\cmd\git.exe" set "GIT=%%D\resources\app\git\cmd\git.exe"
    )
)
if not defined GIT (
    call :log "[실패] git 을 찾을 수 없어요. GitHub Desktop 이나 Git for Windows 를 설치해 주세요."
    exit /b 1
)

rem ---- main 브랜치인지 확인 ----
for /f "delims=" %%B in ('"!GIT!" rev-parse --abbrev-ref HEAD 2^>nul') do set "BRANCH=%%B"
if /i not "!BRANCH!"=="main" (
    call :log "[건너뜀] 지금 브랜치가 !BRANCH! 이에요. main 일 때만 업데이트해요."
    exit /b 0
)

rem ---- 서버 PC 에서 고친 파일이 있는지 확인 ----
set "DIRTY="
for /f "delims=" %%L in ('"!GIT!" status --porcelain --untracked-files=no 2^>nul') do set "DIRTY=1"
if defined DIRTY (
    call :log "[멈춤] 서버 PC 에서 고친 파일이 있어요. GitHub Desktop 에서 확인해 주세요. (Discard 하거나 커밋)"
    "!GIT!" status --short --untracked-files=no >> "%LOG%" 2>&1
    exit /b 1
)

rem ---- 받아오기 ----
for /f "delims=" %%H in ('"!GIT!" rev-parse --short HEAD') do set "BEFORE=%%H"
"!GIT!" fetch origin main >> "%LOG%" 2>&1
if errorlevel 1 (
    call :log "[실패] GitHub 에서 받아오지 못했어요. 인터넷 연결을 확인해 주세요."
    exit /b 1
)
"!GIT!" merge --ff-only origin/main >> "%LOG%" 2>&1
if errorlevel 1 (
    call :log "[실패] 합치지 못했어요. 서버 PC 에 main 에 없는 커밋이 있는지 확인해 주세요."
    exit /b 1
)
for /f "delims=" %%H in ('"!GIT!" rev-parse --short HEAD') do set "AFTER=%%H"

if "!BEFORE!"=="!AFTER!" (
    call :log "[완료] 이미 최신이에요. (!AFTER!)"
) else (
    call :log "[완료] !BEFORE! → !AFTER! 로 업데이트했어요. 바뀐 내용:"
    "!GIT!" log --format="   - %%h %%an: %%s" !BEFORE!..!AFTER! >> "%LOG%" 2>&1
)
exit /b 0

:log
echo [%date% %time:~0,8%] %~1
>> "%LOG%" echo [%date% %time:~0,8%] %~1
exit /b 0
