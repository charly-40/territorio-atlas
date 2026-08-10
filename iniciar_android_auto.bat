@echo off
"C:\Users\Charly\AppData\Local\Android\Sdk\platform-tools\adb.exe" forward tcp:5277 tcp:5277
start "" "C:\Users\Charly\AppData\Local\Android\Sdk\extras\google\auto\desktop-head-unit.exe"