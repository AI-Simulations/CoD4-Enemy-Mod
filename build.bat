@echo off
rem build.bat [test]: release d3d9.dll in build, or the test variant in build\test
call "C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars32.bat" >nul 2>nul || exit /b 1
cd /d "%~dp0"
set OUT=build
set DEF=
if "%1"=="test" (set OUT=build\test) & if "%1"=="test" set DEF=/DCOD4MOD_TEST
if not exist %OUT% mkdir %OUT%
set MH=ref\minhook
cl /nologo /W3 /O2 /MT /EHsc /std:c++20 /LD %DEF% /Fo:%OUT%\ /I %MH%\include src\mod.cpp src\menu.cpp src\loadscreen.cpp src\testhooks.cpp src\record.cpp %MH%\src\buffer.c %MH%\src\hook.c %MH%\src\trampoline.c %MH%\src\hde\hde32.c /Fe:%OUT%\d3d9.dll /Fm:%OUT%\d3d9.map /link /DEF:src\d3d9.def user32.lib ole32.lib
