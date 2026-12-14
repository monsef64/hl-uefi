@echo off
setlocal
cd /d "%~dp0" || exit /b 1
if defined VSCMD_ARG_TGT_ARCH if /i not "%VSCMD_ARG_TGT_ARCH%"=="x64" (
    echo The active Visual Studio target is not x64. Open a fresh CMD or PowerShell and run build.cmd again. 1>&2
    exit /b 1
)
if not "%CD: =%"=="%CD%" (
    echo EDK II requires a checkout path without spaces. 1>&2
    exit /b 1
)
if not defined VCToolsInstallDir (
    call :setup_msvc
    if errorlevel 1 goto missing_msvc
)
if not defined VCToolsInstallDir goto missing_msvc
for %%I in (cl.exe link.exe ml64.exe) do (
    if not exist "%VCToolsInstallDir%bin\Hostx64\x64\%%I" goto missing_msvc
)
cd /d "%~dp0" || exit /b 1

for %%I in (git.exe cmake.exe ninja.exe nasm.exe) do (
    if "%%~$PATH:I"=="" (
        echo Missing %%I on PATH. See "Build on Windows" in README.md, then open a new terminal. 1>&2
        exit /b 1
    )
)
rem Prefer the active Python, falling back to the launcher for a missing interpreter or Store alias.
set "PYTHON_COMMAND=python"
for %%I in (python.exe) do set "PYTHON_EXE=%%~$PATH:I"
if not defined PYTHON_EXE set "PYTHON_COMMAND=py -3"
if /i "%PYTHON_EXE%"=="%LOCALAPPDATA%\Microsoft\WindowsApps\python.exe" (
    for %%I in (py.exe) do if not "%%~$PATH:I"=="" set "PYTHON_COMMAND=py -3"
)
%PYTHON_COMMAND% -c "import sys; sys.exit(sys.version_info < (3, 10))" >nul 2>&1
if errorlevel 1 (
    echo Python 3.10 or newer is required. Check %PYTHON_COMMAND% --version and your PATH. 1>&2
    exit /b 1
)
%PYTHON_COMMAND% source\prepare.py || exit /b 1

for %%I in (nasm.exe) do set "NASM_PREFIX=%%~dp$PATH:I"
set "WORKSPACE=%CD%\edk2"
set "PACKAGES_PATH=%CD%\edk2-libc"
set "EDK_TOOLS_PATH=%WORKSPACE%\BaseTools"
set "EDK_TOOLS_BIN=%CD%\edk2-BaseTools-win32"
set "VS2022_PREFIX=%VCToolsInstallDir%"
cd /d "%WORKSPACE%" || exit /b 1
call edksetup.bat || exit /b 1
%PYTHON_COMMAND% BaseTools\Source\Python\build\build.py -p AppPkg/AppPkg.dsc -m AppPkg/Applications/Main/Main.inf -a X64 -b RELEASE -t VS2022 || exit /b 1
cd /d "%~dp0" || exit /b 1

cmake -S source/native -B fwgs-uefi -G Ninja -DCMAKE_BUILD_TYPE=Release || exit /b 1
cmake --build fwgs-uefi || exit /b 1
%PYTHON_COMMAND% source\native\link_native.py --msvc "%VCToolsInstallDir%bin\Hostx64\x64" || exit /b 1
exit /b 0

:setup_msvc
set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
if not exist "%VSWHERE%" exit /b 1
set "VSROOT="
for /f "usebackq delims=" %%I in (`"%VSWHERE%" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "VSROOT=%%I"
if not defined VSROOT exit /b 1
call "%VSROOT%\VC\Auxiliary\Build\vcvars64.bat"
exit /b %errorlevel%

:missing_msvc
echo Could not initialize the Visual Studio x64 C++ tools. 1>&2
echo In Visual Studio Installer, install or modify Build Tools and select "Desktop development with C++". 1>&2
echo See "Build on Windows" in README.md for downloads and setup. 1>&2
exit /b 1
