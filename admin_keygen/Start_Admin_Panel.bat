@echo off
cd /d "%~dp0\.."
start "" http://127.0.0.1:8787
node admin_keygen\admin_panel.mjs
pause
