@echo off
REM =====================================================================
REM EngRank Bishkek - automatic daily backup (Windows)
REM Makes a dated backup file and deletes backups older than 7 days.
REM Schedule it with Windows Task Scheduler (e.g. every day at 23:00).
REM =====================================================================

set PGBIN=C:\Program Files\PostgreSQL\18\bin
set BACKUP_DIR=C:\engrank_backups
set PGPASSWORD=1234
set DB=engrank

if not exist "%BACKUP_DIR%" mkdir "%BACKUP_DIR%"

REM date in format YYYY-MM-DD
for /f %%i in ('powershell -NoProfile -Command "Get-Date -Format yyyy-MM-dd"') do set TODAY=%%i

echo Backing up %DB% ...
"%PGBIN%\pg_dump.exe" -U postgres -h localhost -F c -f "%BACKUP_DIR%\%DB%_%TODAY%.backup" %DB%

if %ERRORLEVEL% neq 0 (
    echo BACKUP FAILED
    exit /b 1
)
echo Backup saved: %BACKUP_DIR%\%DB%_%TODAY%.backup

REM keep only the last 7 days
forfiles /p "%BACKUP_DIR%" /m *.backup /d -7 /c "cmd /c del @path" 2>nul

echo Done.
