@echo off
setlocal EnableExtensions EnableDelayedExpansion
chcp 65001 >nul

rem ============================================================
rem  FoxNest 一键注入脚本
rem
rem  用法:
rem    inject.cmd                     自动查找 Firefox 并注入
rem    inject.cmd 目录或firefox.exe   注入指定 Firefox
rem    inject.cmd /u [目录]           卸载, 恢复 mozglue.dll 备份
rem
rem  脚本会自动识别 Firefox 版本、架构(32/64 位), 并选择对应
rem  的 FoxNest.dll。支持官方 Firefox 与 Firefox ESR(版本 132 及以上)。
rem
rem  依赖: FoxNest.dll, FoxNest(example).ini, setdll32/64.exe
rem  将它们按 x64\ / x86\ 和 Tools\ 的目录结构放在脚本旁边。
rem ============================================================

set "BASE=%~dp0"
set "ACTION=install"
set "MIN_MAJOR=132"
set "FFEXE="
set "FFDIR="

if "%~1"=="" goto :detect
if /i "%~1"=="/?" goto :usage
if /i "%~1"=="/h" goto :usage
if /i "%~1"=="/u" goto :arg_uninstall
call :set_target "%~1"
if not defined FFDIR (
    echo [ERROR] Invalid target: "%~1"
    goto :fail
)
goto :have_target

:arg_uninstall
set "ACTION=uninstall"
if "%~2"=="" goto :detect
call :set_target "%~2"
if not defined FFDIR (
    echo [ERROR] Invalid target: "%~2"
    goto :fail
)
goto :have_target

:detect
if exist "%BASE%firefox.exe" set "FFEXE=%BASE%firefox.exe"
if not defined FFEXE if exist "%BASE%..\firefox.exe" set "FFEXE=%BASE%..\firefox.exe"
if not defined FFEXE if exist "%BASE%..\Firefox\firefox.exe" set "FFEXE=%BASE%..\Firefox\firefox.exe"
if not defined FFEXE if exist "%BASE%Firefox\firefox.exe" set "FFEXE=%BASE%Firefox\firefox.exe"
if defined FFEXE goto :from_exe
call :detect_from_registry
if defined FFEXE goto :from_exe
call :detect_default_dirs
if defined FFEXE goto :from_exe
echo [ERROR] Firefox installation was not found.
echo         Run: inject.cmd "C:\Program Files\Mozilla Firefox"
goto :fail

:set_target
if /i "%~nx1"=="firefox.exe" (
    for %%I in ("%~f1") do set "FFDIR=%%~dpI"
    set "FFEXE=%~f1"
    exit /b 0
)
set "FFDIR=%~f1"
if not "!FFDIR:~-1!"=="\" set "FFDIR=!FFDIR!\"
exit /b 0

:from_exe
for %%I in ("!FFEXE!") do set "FFDIR=%%~dpI"

:have_target
set "FFEXE=!FFDIR!firefox.exe"
if not exist "!FFEXE!" (
    echo [ERROR] Firefox executable not found: "!FFEXE!"
    goto :fail
)
if not exist "!FFDIR!mozglue.dll" (
    echo [ERROR] mozglue.dll not found in: "!FFDIR!"
    goto :fail
)

echo ============================================================
if /i "!ACTION!"=="install" (
    echo  FoxNest inject -^> !FFDIR!
) else (
    echo  FoxNest uninstall -^> !FFDIR!
)
echo ============================================================

tasklist /FI "IMAGENAME eq firefox.exe" 2>nul | find /I "firefox.exe" >nul
if not errorlevel 1 (
    echo [ERROR] Firefox is running, please close all Firefox windows first.
    goto :fail
)

if /i "!ACTION!"=="uninstall" goto :do_uninstall

rem --- 判断 Firefox 版本与发行渠道 ---
set "PE_FILE=!FFEXE!"
for /f "usebackq delims=" %%V in (`powershell -NoProfile -Command "(Get-Item -LiteralPath $env:PE_FILE).VersionInfo.ProductName"`) do set "PRODUCT_NAME=%%V"
for /f "usebackq delims=" %%V in (`powershell -NoProfile -Command "(Get-Item -LiteralPath $env:PE_FILE).VersionInfo.ProductVersion"`) do set "PRODUCT_VERSION=%%V"
for /f "usebackq delims=" %%V in (`powershell -NoProfile -Command "(Get-Item -LiteralPath $env:PE_FILE).VersionInfo.FileVersion"`) do set "FILE_VERSION=%%V"
if not defined PRODUCT_NAME (
    echo [ERROR] Unable to read Firefox version information.
    goto :fail
)
if /i not "!PRODUCT_NAME!"=="Firefox" (
    echo [ERROR] Unsupported product: "!PRODUCT_NAME!".
    echo         FoxNest only supports official Firefox / Firefox ESR.
    goto :fail
)
if not defined PRODUCT_VERSION set "PRODUCT_VERSION=!FILE_VERSION!"
set "MAJOR="
for /f "tokens=1 delims=." %%V in ("!PRODUCT_VERSION!") do set "MAJOR=%%V"
if not defined MAJOR (
    echo [ERROR] Unable to determine Firefox version.
    goto :fail
)
if !MAJOR! LSS %MIN_MAJOR% (
    echo [ERROR] Firefox !PRODUCT_VERSION! is older than the minimum supported version %MIN_MAJOR%.
    goto :fail
)
set "CHANNEL="
for /f "usebackq delims=" %%V in (`powershell -NoProfile -Command "$d=Split-Path -Parent $env:PE_FILE; $c=Join-Path $d 'defaults\pref\channel-prefs.js'; if ((Test-Path -LiteralPath $c) -and ((Get-Content -Raw -LiteralPath $c) -match 'app\.update\.channel.*esr')) { 'ESR' } else { 'Release' }"`) do set "CHANNEL=%%V"
if not defined CHANNEL set "CHANNEL=Release"

rem --- 判断 Firefox 架构 ---
call :get_pe_machine "!FFEXE!"
set "FF_MACHINE=!PE_MACHINE!"
if /i "!FF_MACHINE!"=="AA64" goto :arch_arm64
set "BITS="
if /i "!FF_MACHINE!"=="014C" set "BITS=32"
if /i "!FF_MACHINE!"=="8664" set "BITS=64"
if not defined BITS goto :arch_unknown
set "ARCH=x64"
set "TOOL=setdll64.exe"
if "!BITS!"=="32" set "ARCH=x86"
if "!BITS!"=="32" set "TOOL=setdll32.exe"

echo [INFO] Detected Firefox !PRODUCT_VERSION! (!CHANNEL!, !BITS!-bit).

rem --- 查找对应架构的 FoxNest.dll ---
set "DLLSRC="
if exist "%BASE%!ARCH!\FoxNest.dll" set "DLLSRC=%BASE%!ARCH!\FoxNest.dll"
if not defined DLLSRC if exist "%BASE%Release!BITS!\FoxNest.dll" set "DLLSRC=%BASE%Release!BITS!\FoxNest.dll"
if not defined DLLSRC if exist "%BASE%FoxNest.dll" set "DLLSRC=%BASE%FoxNest.dll"
if not defined DLLSRC (
    echo [ERROR] FoxNest.dll for !ARCH! was not found.
    echo         Expected: %BASE%!ARCH!\FoxNest.dll
    goto :fail
)

call :get_pe_machine "!DLLSRC!"
if /i not "!PE_MACHINE!"=="!FF_MACHINE!" (
    echo [ERROR] FoxNest.dll architecture does not match Firefox.
    echo         Firefox: !FF_MACHINE!  FoxNest.dll: !PE_MACHINE!
    goto :fail
)

rem --- 查找 setdll ---
set "TOOLPATH="
if exist "%BASE%Tools\!TOOL!" set "TOOLPATH=%BASE%Tools\!TOOL!"
if not defined TOOLPATH if exist "%BASE%!TOOL!" set "TOOLPATH=%BASE%!TOOL!"
if not defined TOOLPATH (
    echo [ERROR] !TOOL! not found.
    echo         Place it beside this script or under the Tools folder.
    goto :fail
)

rem --- 恢复原始 mozglue 后重新注入, 使重复运行与升级都是幂等的 ---
if not exist "!FFDIR!mozglue.dll.bak" (
    copy /y "!FFDIR!mozglue.dll" "!FFDIR!mozglue.dll.bak" >nul
    if errorlevel 1 (
        echo [ERROR] Could not create mozglue.dll.bak. Run as administrator?
        goto :fail
    )
) else (
    copy /y "!FFDIR!mozglue.dll.bak" "!FFDIR!mozglue.dll" >nul
    if errorlevel 1 (
        echo [ERROR] Could not restore mozglue.dll from backup.
        goto :fail
    )
)

copy /y "!DLLSRC!" "!FFDIR!FoxNest.dll" >nul
if errorlevel 1 (
    echo [ERROR] Could not copy FoxNest.dll. Run as administrator?
    goto :fail
)

pushd "!FFDIR!" >nul
if errorlevel 1 (
    echo [ERROR] Could not enter Firefox directory.
    goto :fail
)
"!TOOLPATH!" /d:FoxNest.dll mozglue.dll
set "INJECT_ERR=!errorlevel!"
popd
if not "!INJECT_ERR!"=="0" (
    copy /y "!FFDIR!mozglue.dll.bak" "!FFDIR!mozglue.dll" >nul
    echo [ERROR] setdll injection failed; mozglue.dll was restored.
    goto :fail
)

rem --- 首次使用时生成 FoxNest.ini ---
if not exist "!FFDIR!FoxNest.ini" (
    if exist "%BASE%FoxNest(example).ini" (
        copy /y "%BASE%FoxNest(example).ini" "!FFDIR!FoxNest.ini" >nul
        echo [INFO] Created FoxNest.ini from template.
    ) else (
        call :write_default_ini "!FFDIR!FoxNest.ini"
        echo [INFO] Created default FoxNest.ini.
    )
)

echo [OK] FoxNest.dll injected successfully.
echo      Firefox : !PRODUCT_VERSION! (!CHANNEL!, !BITS!-bit)
echo      Install : !FFDIR!
echo      Backup  : !FFDIR!mozglue.dll.bak
echo      Uninstall: inject.cmd /u
set "EXIT_CODE=0"
goto :finish

:do_uninstall
if not exist "!FFDIR!mozglue.dll.bak" (
    echo [ERROR] Backup not found: "!FFDIR!mozglue.dll.bak"
    goto :fail
)
copy /y "!FFDIR!mozglue.dll.bak" "!FFDIR!mozglue.dll" >nul
if errorlevel 1 (
    echo [ERROR] Could not restore mozglue.dll. Run as administrator?
    goto :fail
)
del /f /q "!FFDIR!mozglue.dll.bak" >nul
if exist "!FFDIR!FoxNest.dll" del /f /q "!FFDIR!FoxNest.dll" >nul
echo [OK] FoxNest removed, mozglue.dll restored.
set "EXIT_CODE=0"
goto :finish

:detect_from_registry
call :try_reg_root "HKLM\SOFTWARE\Mozilla\Mozilla Firefox"
if defined FFEXE exit /b 0
call :try_reg_root "HKLM\SOFTWARE\WOW6432Node\Mozilla\Mozilla Firefox"
if defined FFEXE exit /b 0
call :try_reg_root "HKCU\SOFTWARE\Mozilla\Mozilla Firefox"
exit /b 0

:try_reg_root
set "REG_ROOT=%~1"
set "REG_VER="
for /f "usebackq tokens=2,*" %%A in (`reg query "!REG_ROOT!" /v CurrentVersion 2^>nul ^| findstr /i /C:"CurrentVersion"`) do set "REG_VER=%%B"
if not defined REG_VER exit /b 1
set "REG_MAIN=!REG_ROOT!\!REG_VER!\Main"
set "REG_EXE="
for /f "usebackq tokens=2,*" %%A in (`reg query "!REG_MAIN!" /v PathToExe 2^>nul ^| findstr /i /C:"PathToExe"`) do set "REG_EXE=%%~B"
if not defined REG_EXE (
    for /f "usebackq tokens=2,*" %%A in (`reg query "!REG_MAIN!" /v "Install Directory" 2^>nul ^| findstr /i /C:"Install Directory"`) do set "REG_EXE=%%~B\firefox.exe"
)
if defined REG_EXE if exist "!REG_EXE!" set "FFEXE=!REG_EXE!"
exit /b 0

:detect_default_dirs
set "PF=%ProgramFiles%"
set "PF86=%ProgramFiles(x86)%"
if defined PF if exist "!PF!\Mozilla Firefox\firefox.exe" set "FFEXE=!PF!\Mozilla Firefox\firefox.exe"
if not defined FFEXE if defined PF86 if exist "!PF86!\Mozilla Firefox\firefox.exe" set "FFEXE=!PF86!\Mozilla Firefox\firefox.exe"
if not defined FFEXE if defined LOCALAPPDATA if exist "!LOCALAPPDATA!\Mozilla Firefox\firefox.exe" set "FFEXE=!LOCALAPPDATA!\Mozilla Firefox\firefox.exe"
exit /b 0

:get_pe_machine
set "PE_FILE=%~1"
set "PE_MACHINE="
for /f "usebackq delims=" %%M in (`powershell -NoProfile -Command "$b=[IO.File]::ReadAllBytes($env:PE_FILE); $o=[BitConverter]::ToInt32($b,0x3C); [BitConverter]::ToUInt16($b,$o+4).ToString('X4')"`) do set "PE_MACHINE=%%M"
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

:arch_arm64
echo [ERROR] ARM64 Firefox is not supported by FoxNest.
goto :fail

:arch_unknown
echo [ERROR] Unknown Firefox PE machine type: "!FF_MACHINE!"
goto :fail

:usage
echo Usage:
echo   inject.cmd                      Auto-detect Firefox and inject FoxNest
echo   inject.cmd ^<directory^>          Inject the specified Firefox directory
echo   inject.cmd ^<firefox.exe^>        Inject the specified Firefox executable
echo   inject.cmd /u [directory]       Uninstall and restore mozglue.dll
echo.
echo Supported: official Firefox / Firefox ESR, versions ^>= %MIN_MAJOR%.
echo Requires : FoxNest.dll for x64/x86, setdll32/64.exe, FoxNest(example).ini
exit /b 0

:fail
echo.
echo [FAIL] Operation aborted.
set "EXIT_CODE=1"

:finish
if not defined FOXNEST_NO_PAUSE (
    echo.
    pause
)
exit /b %EXIT_CODE%
