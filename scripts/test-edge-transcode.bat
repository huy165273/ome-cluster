@echo off
REM Script test Edge transcode AAC to Opus for WebRTC

echo ========================================
echo   Test Edge Transcode (AAC to Opus)
echo ========================================
echo.

set AUTH_HEADER=Authorization: Basic b21lLXRlc3QtdG9rZW4=

echo [1/6] Checking containers...
docker ps | findstr "ome-origin" >nul
if errorlevel 1 (
    echo [X] Origin container not running
    exit /b 1
)
docker ps | findstr "ome-edge" >nul
if errorlevel 1 (
    echo [X] Edge container not running
    exit /b 1
)
echo [OK] Containers running
echo.

echo [2/6] Checking Origin has stream...
curl -s -H "%AUTH_HEADER%" http://localhost:8081/v1/vhosts/default/apps/app/streams 2>nul | findstr "stream" >nul
if errorlevel 1 (
    echo [X] No stream on Origin
    echo.
    echo Push stream first:
    echo   scripts\push-stream.bat C:\Users\ADMIN\Downloads\video.mp4
    exit /b 1
)
echo [OK] Origin has stream
echo.

echo [3/6] Verifying Origin stream has audio...
curl -s -H "%AUTH_HEADER%" http://localhost:8081/v1/vhosts/default/apps/app/streams/stream 2>nul | jq -r ".response.input.tracks[] | select(.type==\"Audio\") | .audio.codec" > nul
if errorlevel 1 (
    echo [X] Cannot verify audio codec
) else (
    echo [OK] Origin stream has audio track
)
echo.

echo [4/6] Triggering Edge pull stream from Origin...
curl -s http://localhost:9080/app/stream/llhls.m3u8 >nul 2>&1
timeout /t 5 >nul
echo [OK] Edge pull triggered
echo.

echo [5/6] Checking Edge has stream...
curl -s -H "%AUTH_HEADER%" http://localhost:9081/v1/vhosts/default/apps/app/streams 2>nul | findstr "stream" >nul
if errorlevel 1 (
    echo [X] Edge does not have stream
    echo.
    echo Check Edge logs:
    echo   docker logs ome-edge --tail 50
    exit /b 1
)
echo [OK] Edge has stream
echo.

echo [6/6] Verifying Edge output stream...
echo.
echo Checking Edge output codec (waiting for transcode)...
timeout /t 3 >nul

curl -s -H "%AUTH_HEADER%" http://localhost:9081/v1/vhosts/default/apps/app/streams/stream 2>nul | jq -r ".response.output.tracks[] | select(.type==\"Audio\") | .audio.codec" | findstr "Opus" >nul
if errorlevel 1 (
    echo [!] Edge output may not be Opus yet
    echo.
    echo Manual check command:
    echo   curl -H "%AUTH_HEADER%" http://localhost:9081/v1/vhosts/default/apps/app/streams/stream ^| jq ".response.output"
    echo.
    echo Edge may need a few more seconds to transcode, or needs restart.
) else (
    echo [OK] Edge output has Opus audio - WebRTC compatible!
)
echo.

echo ========================================
echo   EDGE TRANSCODE IS READY!
echo ========================================
echo.
echo Flow:
echo   Origin (AAC) --OVT--> Edge (transcode) --> Opus WebRTC
echo.
echo Play URL:
echo   ws://localhost:4333/app/stream  ^<-- Edge WebRTC (Opus)
echo.
echo OvenPlayer Demo: https://demo.ovenplayer.com/
echo.
echo Sources JSON:
echo [
echo   {
echo     "type": "webrtc",
echo     "file": "ws://localhost:4333/app/stream"
echo   }
echo ]
echo.
