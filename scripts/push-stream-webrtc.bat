@echo off
REM Script push stream với Opus audio cho WebRTC

echo ========================================
echo   Push Stream cho WebRTC (với Opus)
echo ========================================
echo.

if "%~1"=="" (
    echo Loi: Thieu file video!
    echo.
    echo Cach dung: push-stream-webrtc.bat video.mp4
    echo.
    exit /b 1
)

if not exist "%~1" (
    echo Loi: File khong ton tai: %~1
    exit /b 1
)

echo File: %~1
echo Stream URL: rtmp://localhost:1935/app/stream
echo.
echo Press Ctrl+C de dung stream
echo.

REM Push stream với libopus audio (WebRTC compatible)
ffmpeg -re -stream_loop -1 -i "%~1" ^
       -c:v libx264 -preset veryfast -tune zerolatency ^
       -c:a libopus -b:a 128k -ar 48000 ^
       -f flv rtmp://localhost:1935/app/stream

echo.
echo Stream da dung.
