@echo off
setlocal EnableExtensions
chcp 65001 >nul

rem ============================================================
rem  FoxNest 一键注入脚本
rem
rem  用法:
rem    inject.cmd             注入脚本同目录下的 Firefox
rem    inject.cmd <目录>      注入指定目录下的 Firefox
rem    inject.cmd /u [目录]   卸载, 恢复 mozglue.dll 备份
rem
rem  依赖(与本脚本同目录, 或其下 Tools 子目录):
rem    setdll32.exe / setdll64.exe   导入表注入工具
rem    FoxNest.dll                   32/64 位同名, 存放于
rem                                  x86\ 与 x64\ 子目录(或 Release32\ / Release64\),
rem                                  脚本自动按 Firefox 架构选择
rem ============================================================

set "BASE=%~dp0"
set "FFDIR=%~dp0"
set "ACTION=install"

if /i "%~1"=="/u" (
    set "ACTION=uninstall"
    if not "%~2"=="" set "FFDIR=%~f2"
) else if not "%~1"=="" (
    set "FFDIR=%~f1"
)

if not "%FFDIR:~-1%"=="\" set "FFDIR=%FFDIR%\"
set "FOXDIR=%FFDIR:~0,-1%"

echo ============================================================
if /i "%ACTION%"=="install" (
    echo  FoxNest inject -^> %FFDIR%
) else (
    echo  FoxNest uninstall -^> %FFDIR%
)
echo ============================================================

if not exist "%FFDIR%firefox.exe" (
    echo [ERROR] not found: "%FFDIR%firefox.exe"
    goto :fail
)
if not exist "%FFDIR%mozglue.dll" (
    echo [ERROR] not found: "%FFDIR%mozglue.dll"
    goto :fail
)

tasklist /FI "IMAGENAME eq firefox.exe" 2>nul | find /I "firefox.exe" >nul
if not errorlevel 1 (
    echo [ERROR] Firefox is running, please close it first.
    goto :fail
)

rem --- 读取 firefox.exe 的 PE 头, 判断架构 ---
set "MACHINE="
for /f "usebackq delims=" %%A in (`powershell -NoProfile -Command "$b=[IO.File]::ReadAllBytes((Join-Path $env:FOXDIR 'firefox.exe')); $o=[BitConverter]::ToInt32($b,0x3C); [BitConverter]::ToUInt16($b,$o+4).ToString('X4')"`) do set "MACHINE=%%A"

if "%MACHINE%"=="014C" (
    set "BITS=32"
    set "TOOL=setdll32.exe"
    set "ARCHDIR=x86"
) else if "%MACHINE%"=="8664" (
    set "BITS=64"
    set "TOOL=setdll64.exe"
    set "ARCHDIR=x64"
) else (
    echo [ERROR] unknown PE machine type: "%MACHINE%"
    goto :fail
)
echo [INFO] Firefox arch: %BITS%-bit (PE machine %MACHINE%)

rem --- 查找注入工具 ---
set "TOOLPATH="
if exist "%BASE%%TOOL%" set "TOOLPATH=%BASE%%TOOL%"
if not defined TOOLPATH if exist "%BASE%Tools\%TOOL%" set "TOOLPATH=%BASE%Tools\%TOOL%"
if not defined TOOLPATH (
    echo [ERROR] %TOOL% not found.
    echo         Place setdll32.exe / setdll64.exe beside this script,
    echo         or under the Tools subdirectory.
    goto :fail
)

if /i "%ACTION%"=="uninstall" goto :uninstall

rem --- 查找对应架构的 FoxNest.dll (32/64 同名, 按目录区分) ---
set "DLLSRC="
if exist "%BASE%x%BITS%\FoxNest.dll" set "DLLSRC=%BASE%x%BITS%\FoxNest.dll"
if not defined DLLSRC if exist "%BASE%Release%BITS%\FoxNest.dll" set "DLLSRC=%BASE%Release%BITS%\FoxNest.dll"
if not defined DLLSRC if exist "%BASE%FoxNest.dll" set "DLLSRC=%BASE%FoxNest.dll"
if not defined DLLSRC (
    echo [ERROR] FoxNest.dll for %BITS%-bit not found.
    echo         Expected one of: x%BITS%\FoxNest.dll, Release%BITS%\FoxNest.dll,
    echo         or FoxNest.dll beside this script.
    goto :fail
)

rem --- 备份并注入 ---
if not exist "%FFDIR%mozglue.dll.bak" copy /y "%FFDIR%mozglue.dll" "%FFDIR%mozglue.dll.bak" >nul
copy /y "%DLLSRC%" "%FFDIR%FoxNest.dll" >nul
pushd "%FFDIR%"
"%TOOLPATH%" /d:FoxNest.dll mozglue.dll
if errorlevel 1 (
    popd
    echo [ERROR] setdll injection failed.
    goto :fail
)
popd

rem --- 首次使用时生成 FoxNest.ini ---
if not exist "%FFDIR%FoxNest.ini" (
    if exist "%BASE%FoxNest(example).ini" (
        copy /y "%BASE%FoxNest(example).ini" "%FFDIR%FoxNest.ini" >nul
        echo [INFO] created FoxNest.ini from template
    ) else (
        call :write_default_ini "%FFDIR%FoxNest.ini"
        echo [INFO] created default FoxNest.ini
    )
)

echo [OK] FoxNest.dll injected into mozglue.dll successfully.
echo      Backup saved as mozglue.dll.bak
echo      Uninstall: inject.cmd /u
exit /b 0

:uninstall
if not exist "%FFDIR%mozglue.dll.bak" (
    echo [ERROR] no backup found: "%FFDIR%mozglue.dll.bak"
    goto :fail
)
copy /y "%FFDIR%mozglue.dll.bak" "%FFDIR%mozglue.dll" >nul
del /f /q "%FFDIR%mozglue.dll.bak" >nul
if exist "%FFDIR%FoxNest.dll" del /f /q "%FFDIR%FoxNest.dll" >nul
echo [OK] FoxNest removed, mozglue.dll restored.
exit /b 0

:write_default_ini
(
echo [General]
echo Portable=1
echo PortableDataPath=../Profiles
echo Bosskey=0
echo.
echo [Env]
echo TmpDataPath=
echo.
echo [attach]
echo Hotkey=
) > "%~1"
exit /b 0

:fail
echo.
echo [FAIL] operation aborted, nothing has changed.
exit /b 1
