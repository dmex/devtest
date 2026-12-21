@echo off
setlocal enabledelayedexpansion
cd /d "%~dp0\.."

REM -----------------------------------------------------------------------------
REM Script: build_zdriver_dvl.cmd
REM Description: Runs the WHCP CodeQL query suite over the kernel driver and
REM              generates the Driver Verification Log (DVL) required by the HLK
REM              Static Tools Logo test.
REM Usage:       build_zdriver_dvl.cmd [x64] [arm64] [nopause]
REM              With no architecture argument only x64 is analyzed.
REM Output:      build\output\dvl\<arch>\SystemInformer.DVL.XML and the SARIF.
REM              Copy the DVL to %%SystemDrive%%\DVL on the HLK test machine.
REM Environment:
REM   CODEQL_PATH      - Optional path to codeql.exe (default: codeql on PATH).
REM   CodeQlDriverPack - Optional windows-drivers pack (default: 1.10.0, the
REM                      Windows 11 26H1 WHCP pin).
REM   CodeQlCppPack    - Optional cpp-queries pack (default: 0.0.5).
REM   CodeQlSuite      - Optional suite (default: mustrun.qls; a DVL without
REM                      must-run results fails the Static Tools Logo test).
REM -----------------------------------------------------------------------------

REM Initialize script state, tool discovery values, and argument-controlled modes.
set "ExitCode=0"
set "IsCI=false"
set "SuppressPause=false"
set "VSINSTALLPATH="
set "VCVARS_ARCH=amd64"
set "DVL_PLATFORMS="
set "CODEQL=codeql"
set "DriverSolution=KSystemInformer\KSystemInformer.sln"
set "DvlOutputDir=%CD%\build\output\dvl"
set "DvlDatabaseDir=%CD%\build\output\dvl\db"
if defined CODEQL_PATH set "CODEQL=%CODEQL_PATH%"
if not defined CodeQlDriverPack set "CodeQlDriverPack=microsoft/windows-drivers@1.10.0"
if not defined CodeQlCppPack set "CodeQlCppPack=microsoft/cpp-queries@0.0.5"
if not defined CodeQlSuite set "CodeQlSuite=windows-driver-suites/mustrun.qls"

REM Parse environment and command-line options before running the analysis.
call :DetectCi
call :ParseArgs %*
if not defined DVL_PLATFORMS set "DVL_PLATFORMS=x64"

call :Main
if errorlevel 1 set "ExitCode=%errorlevel%"

:end
REM Pause only for interactive, non-CI, non-nested invocations before returning.
if /i "%SuppressPause%"=="false" if /i "%IsCI%"=="false" call :PauseIfInteractive
endlocal & exit /b %ExitCode%

REM -----------------------------------------------------------------------------
REM Function: Main
REM Description: Validates prerequisites and generates a DVL per platform.
REM -----------------------------------------------------------------------------
:Main
call :CheckCodeQl
if errorlevel 1 exit /b %errorlevel%

call :FindVisualStudio
if errorlevel 1 exit /b %errorlevel%

echo [.] Downloading CodeQL packs: %CodeQlDriverPack% %CodeQlCppPack%
"%CODEQL%" pack download %CodeQlDriverPack% %CodeQlCppPack%
if errorlevel 1 (
    echo [-] Failed to download CodeQL packs.
    exit /b 1
)

for %%P in (%DVL_PLATFORMS%) do (
    call :GenerateDvl "%%~P"
    if errorlevel 1 exit /b !errorlevel!
)

echo [+] DVL Complete! %DvlOutputDir%
exit /b 0

REM -----------------------------------------------------------------------------
REM Function: GenerateDvl
REM Description: Builds the driver under CodeQL, analyzes the database, and runs
REM              the WDK dvl target for one platform.
REM Parameters:
REM   %~1 - Solution platform (x64, ARM64).
REM -----------------------------------------------------------------------------
:GenerateDvl
setlocal enabledelayedexpansion
set "DvlPlatform=%~1"
set "DvlDatabase=%DvlDatabaseDir%\%DvlPlatform%"
set "DvlPlatformDir=%DvlOutputDir%\%DvlPlatform%"
set "DvlSarif=%CD%\KSystemInformer\SystemInformer.sarif"

call :ResolveVcVarsArch %DvlPlatform%
call :SetupVcVars "%VCVARS_ARCH%"
if errorlevel 1 exit /b %errorlevel%

REM The dvl target reads every *.sarif next to the project, remove stale results.
call :DeleteProjectResults

call :CleanupPath "%DvlDatabase%"
call :CleanupPath "%DvlPlatformDir%"
call :EnsureDirectory "%DvlDatabaseDir%"
if errorlevel 1 exit /b %errorlevel%
call :EnsureDirectory "%DvlPlatformDir%"
if errorlevel 1 exit /b %errorlevel%

echo [.] Creating CodeQL database: Release^|%DvlPlatform%
"%CODEQL%" database create "%DvlDatabase%" --language=cpp --source-root="%CD%" --overwrite --command="msbuild -nodeReuse:false -m -t:Rebuild -p:Configuration=Release -p:Platform=%DvlPlatform% -p:UseClStructuredOutput=false %DriverSolution%"
if errorlevel 1 (
    echo [-] Failed to create the CodeQL database for %DvlPlatform%.
    exit /b 1
)

echo [.] Analyzing: %CodeQlDriverPack%:%CodeQlSuite%
"%CODEQL%" database analyze "%DvlDatabase%" "%CodeQlDriverPack%:%CodeQlSuite%" --format=sarifv2.1.0 --output="%DvlSarif%" -j 0
if errorlevel 1 (
    echo [-] Failed to analyze the CodeQL database for %DvlPlatform%.
    exit /b 1
)

REM dvl.exe treats the current directory as the driver project directory.
echo [.] Generating DVL: Release^|%DvlPlatform%
pushd KSystemInformer
msbuild -nologo -t:dvl -p:Configuration=Release -p:Platform=%DvlPlatform% KSystemInformer.vcxproj
set "DvlStatus=!errorlevel!"
popd
if not "%DvlStatus%"=="0" (
    echo [-] Failed to generate the DVL for %DvlPlatform%.
    exit /b 1
)

set "DvlFound=false"
for %%F in ("KSystemInformer\*.DVL.XML") do (
    copy /y "%%~fF" "%DvlPlatformDir%\" >nul
    if errorlevel 1 (
        echo [-] Failed to copy the DVL to %DvlPlatformDir%.
        exit /b 1
    )
    set "DvlFound=true"
)
copy /y "%DvlSarif%" "%DvlPlatformDir%\" >nul
if errorlevel 1 (
    echo [-] Failed to copy the SARIF to %DvlPlatformDir%.
    exit /b 1
)
call :DeleteProjectResults

if /i not "%DvlFound%"=="true" (
    echo [-] The dvl target did not produce a DVL for %DvlPlatform%.
    exit /b 1
)

echo [+] DVL: %DvlPlatformDir%
exit /b 0

REM -----------------------------------------------------------------------------
REM Function: DeleteProjectResults
REM Description: Removes SARIF and DVL files from the driver project directory.
REM -----------------------------------------------------------------------------
:DeleteProjectResults
if exist "KSystemInformer\*.sarif" del /q "KSystemInformer\*.sarif"
if exist "KSystemInformer\*.DVL.XML" del /q "KSystemInformer\*.DVL.XML"
exit /b 0

REM -----------------------------------------------------------------------------
REM Function: ParseArgs
REM Description: Parses optional platform and mode arguments.
REM Parameters:
REM   %* - Optional tokens such as x64, arm64, or nopause.
REM -----------------------------------------------------------------------------
:ParseArgs
if "%~1"=="" exit /b 0
if /i "%~1"=="x64" set "DVL_PLATFORMS=%DVL_PLATFORMS% x64"
if /i "%~1"=="arm64" set "DVL_PLATFORMS=%DVL_PLATFORMS% ARM64"
if /i "%~1"=="nopause" set "SuppressPause=true"
shift
goto parseArgs

REM -----------------------------------------------------------------------------
REM Function: CheckCodeQl
REM Description: Ensures the CodeQL CLI is available.
REM -----------------------------------------------------------------------------
:CheckCodeQl
"%CODEQL%" version >nul 2>&1
if not errorlevel 1 exit /b 0
echo [-] CodeQL CLI not found. Install it or set CODEQL_PATH to codeql.exe.
exit /b 1

REM -----------------------------------------------------------------------------
REM Function: FindVisualStudio
REM Description: Locates a Visual Studio or SDK installation with MSBuild.
REM -----------------------------------------------------------------------------
:FindVisualStudio
set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
if not exist "%VSWHERE%" set "VSWHERE=%ProgramFiles%\Microsoft Visual Studio\Installer\vswhere.exe"
if exist "%VSWHERE%" (
    for /f "usebackq tokens=*" %%A in (`call "%VSWHERE%" -latest -prerelease -products * -requires Microsoft.Component.MSBuild -property installationPath`) do (
        set "VSINSTALLPATH=%%A"
    )
)
if not defined VSINSTALLPATH if defined VSINSTALLDIR set "VSINSTALLPATH=%VSINSTALLDIR%"
if not defined VSINSTALLPATH if defined VCINSTALLDIR for %%I in ("%VCINSTALLDIR%\..\..") do set "VSINSTALLPATH=%%~fI"
if not defined VSINSTALLPATH if defined WindowsSdkDir set "VSINSTALLPATH=%WindowsSdkDir%"
if defined VSINSTALLPATH exit /b 0
echo [-] Visual Studio not found
exit /b 1

REM -----------------------------------------------------------------------------
REM Function: ResolveVcVarsArch
REM Description: Resolves the vcvarsall argument for the requested target, using
REM              the native host toolset (amd64 or arm64) when it is installed.
REM Parameters:
REM   %~1 - Target architecture (x64, arm64).
REM Sets:
REM   VCVARS_HOST - Host toolset selected for vcvarsall (amd64 or arm64).
REM   VCVARS_ARCH - vcvarsall architecture argument (e.g. amd64, arm64_x64).
REM -----------------------------------------------------------------------------
:ResolveVcVarsArch
set "VCVARS_HOST=amd64"
set "VCVARS_TARGET=%~1"
if /i "%VCVARS_TARGET%"=="amd64" set "VCVARS_TARGET=x64"
REM PROCESSOR_ARCHITEW6432 reports the real machine arch when the shell is emulated.
set "VCVARS_MACHINE=%PROCESSOR_ARCHITECTURE%"
if defined PROCESSOR_ARCHITEW6432 set "VCVARS_MACHINE=%PROCESSOR_ARCHITEW6432%"
if /i "%VCVARS_MACHINE%"=="ARM64" (
    REM Only select the ARM64-hosted toolset when Visual Studio has it installed.
    for /d %%D in ("%VSINSTALLPATH%\VC\Tools\MSVC\*") do (
        if exist "%%~D\bin\Hostarm64\" set "VCVARS_HOST=arm64"
    )
)
if /i "%VCVARS_HOST%"=="arm64" (
    if /i "%VCVARS_TARGET%"=="arm64" (set "VCVARS_ARCH=arm64") else (set "VCVARS_ARCH=arm64_%VCVARS_TARGET%")
) else (
    if /i "%VCVARS_TARGET%"=="x64" (set "VCVARS_ARCH=amd64") else (set "VCVARS_ARCH=amd64_%VCVARS_TARGET%")
)
exit /b 0

REM -----------------------------------------------------------------------------
REM Function: SetupVcVars
REM Description: Initializes the Visual C++ build environment for the requested arch.
REM Parameters:
REM   %~1 - vcvarsall architecture argument.
REM -----------------------------------------------------------------------------
:SetupVcVars
if /i "%EnterpriseWDK%"=="true" (
    REM EWDK has already configured INCLUDE/LIB/PATH via LaunchBuildEnv.cmd.
    exit /b 0
)
if exist "%VSINSTALLPATH%\VC\Auxiliary\Build\vcvarsall.bat" (
    call "%VSINSTALLPATH%\VC\Auxiliary\Build\vcvarsall.bat" %~1 >nul
    exit /b !errorlevel!
)
echo [-] Failed to set up build environment
exit /b 1

REM -----------------------------------------------------------------------------
REM Function: EnsureDirectory
REM Description: Creates a directory if it does not already exist.
REM Parameters:
REM   %~1 - Directory path to create.
REM -----------------------------------------------------------------------------
:EnsureDirectory
if not exist "%~1" mkdir "%~1"
exit /b %errorlevel%

REM -----------------------------------------------------------------------------
REM Function: CleanupPath
REM Description: Removes a directory tree if it exists.
REM Parameters:
REM   %~1 - Directory path to remove.
REM -----------------------------------------------------------------------------
:CleanupPath
if exist "%~1" rmdir /Q /S "%~1"
exit /b 0

REM -----------------------------------------------------------------------------
REM Function: DetectCi
REM Description: Detects whether the script is running under CI.
REM -----------------------------------------------------------------------------
:DetectCi
if /i "%GITHUB_ACTIONS%"=="true" set "IsCI=true"
if /i "%TF_BUILD%"=="true" set "IsCI=true"
if /i "%GITLAB_CI%"=="true" set "IsCI=true"
exit /b 0

REM -----------------------------------------------------------------------------
REM Function: PauseIfInteractive
REM Description: Pauses only when stdin is attached to an interactive console.
REM -----------------------------------------------------------------------------
:PauseIfInteractive
set "STDIN_REDIRECTED=False"
for /f %%i in ('powershell -NoProfile -Command "[Console]::IsInputRedirected"') do set "STDIN_REDIRECTED=%%i"
if /i not "%STDIN_REDIRECTED%"=="True" pause
exit /b 0
