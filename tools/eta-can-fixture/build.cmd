@echo off
setlocal
cd /d "%~dp0"
"%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /platform:x64 /optimize+ /out:EtaCanFixture.exe EtaCanFixture.cs
if errorlevel 1 exit /b 1
echo Copy the vendor's x64 ControlCAN.dll next to EtaCanFixture.exe.
