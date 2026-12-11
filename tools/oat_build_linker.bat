@echo off
call "C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars32.bat" >nul 2>nul || exit /b 1
cd /d "%~dp0build"
msbuild src\LinkerCli\LinkerCli.vcxproj /p:Configuration=Release /p:Platform=Win32 /p:SolutionDir=%~dp0build\ /m:4 /v:m /nologo || exit /b 1
msbuild src\UnlinkerCli\UnlinkerCli.vcxproj /p:Configuration=Release /p:Platform=Win32 /p:SolutionDir=%~dp0build\ /m:4 /v:m /nologo
