@echo off
rem Copy to sync.cmd (ignored by git) and adjust both paths.
rem ENV_FILE: a file with BATTLENET_CLIENT_ID and BATTLENET_CLIENT_SECRET (Raidy's .env.local works).
set ENV_FILE=C:\_dev\workspace\Raidy\.env.local
set GUILDY_SV=C:\Spiele\World of Warcraft\_forever_\WTF\Account\YOUR_ACCOUNT\SavedVariables\Guildy.lua
set GUILDY_SV_RETAIL=C:\Spiele\World of Warcraft\_retail_\WTF\Account\YOUR_ACCOUNT\SavedVariables\Guildy.lua
if exist "%GUILDY_SV%" node --env-file="%ENV_FILE%" "%~dp0sync.mjs" --sv "%GUILDY_SV%" %*
if exist "%GUILDY_SV_RETAIL%" node --env-file="%ENV_FILE%" "%~dp0sync.mjs" --sv "%GUILDY_SV_RETAIL%" %*
pause
