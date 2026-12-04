@echo off
rem Starts a Stormbound Isles game night. Double-click it, or run:  play.bat -Internet
rem Details and options are at the top of tools\play.ps1.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\play.ps1" %*
if errorlevel 1 pause
