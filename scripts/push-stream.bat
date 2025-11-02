@echo off
REM Script push stream voi AAC - Origin se tu dong transcode sang Opus

if "%~1"=="" (
    echo Usage: push-stream.bat video_file
    echo Example: push-stream.bat C:\Users\ADMIN\Downloads\video.mp4
    exit /b 1
)

if not exist "%~1" (
    echo Error: File not found: %~1
    exit /b 1
)

echo ========================================
echo   Push Stream to Origin (AAC Audio)
echo ========================================
echo.
echo Input: %~1
echo Origin will auto-transcode AAC to Opus
echo.
echo Streams created:
echo   - stream         (AAC, for LLHLS)
echo   - stream_webrtc  (Opus, for WebRTC)
echo.
echo Press Ctrl+C to stop...
echo.

ffmpeg -re -stream_loop -1 -i "%~1" ^
       -c:v libx264 -preset veryfast -tune zerolatency ^
       -c:a aac -b:a 128k ^
       -f flv rtmp://localhost:1935/app/stream
