@echo off
REM Script test cuoi cung - Origin transcode, Edge relay

echo ========================================
echo   Test Origin-Edge WebRTC (Final)
echo ========================================
echo.

set AUTH_HEADER=Authorization: Basic b21lLXRlc3QtdG9rZW4=

echo [1/7] Checking containers...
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

echo [2/7] Checking Origin has stream...
curl -s -H "%AUTH_HEADER%" http://localhost:8081/v1/vhosts/default/apps/app/streams 2>nul | findstr "stream" >nul
if errorlevel 1 (
    echo [X] No stream on Origin
    echo.
    echo Push stream with AAC audio:
    echo   scripts\push-stream.bat C:\Users\ADMIN\Downloads\video.mp4
    echo.
    echo Or ffmpeg command:
    echo   ffmpeg -re -stream_loop -1 -i video.mp4 -c:v libx264 -preset veryfast -c:a aac -b:a 128k -f flv rtmp://localhost:1935/app/stream
    exit /b 1
)
echo [OK] Origin has stream
echo.

echo [3/7] Testing Origin WebRTC (should auto-transcode to Opus)...
echo.
timeout /t 3 >nul

curl -s -H "%AUTH_HEADER%" http://localhost:8081/v1/vhosts/default/apps/app/streams/stream 2>nul > %TEMP%\origin_stream.json

type %TEMP%\origin_stream.json | jq -r ".response.output" | findstr "null" >nul
if errorlevel 1 (
    echo [OK] Origin has output stream
) else (
    echo [!] Origin output is null - waiting for WebRTC request to trigger transcode
)
echo.

echo [4/7] Triggering Edge pull from Origin (AAC via OVT)...
curl -s http://localhost:9080/app/stream/llhls.m3u8 >nul 2>&1
timeout /t 5 >nul
echo [OK] Triggered
echo.

echo [5/7] Checking Edge has stream...
curl -s -H "%AUTH_HEADER%" http://localhost:9081/v1/vhosts/default/apps/app/streams 2>nul | findstr "stream" >nul
if errorlevel 1 (
    echo [X] Edge does not have stream
    echo.
    echo Check Edge logs:
    echo   docker logs ome-edge --tail 50
    exit /b 1
)
echo [OK] Edge has stream (pulled from Origin)
echo.

echo [6/7] Checking OVT connection...
docker logs ome-origin --tail 50 2>&1 | findstr /I "ovt" | findstr /I "connected\|session" >nul
if errorlevel 1 (
    echo [!] No recent OVT logs (may be old connection)
) else (
    echo [OK] OVT connection active
)
echo.

echo [7/7] Summary...
echo.
echo ========================================
echo   ORIGIN-EDGE CLUSTER IS READY!
echo ========================================
echo.
echo Architecture:
echo   ffmpeg (AAC) --RTMP-^> Origin --OVT(AAC)--^> Edge --serve--^> Viewers
echo                             ^|
echo                        WebRTC Publisher
echo                     (auto-transcode Opus)
echo.
echo Test URLs:
echo.
echo [Origin WebRTC - Opus]
echo   URL: ws://localhost:3333/app/stream
echo   Note: Origin auto-transcodes AAC to Opus for WebRTC
echo.
echo [Edge WebRTC - AAC relay]
echo   URL: ws://localhost:4333/app/stream
echo   Note: Edge relays AAC from Origin
echo   WARNING: May not work! AAC not compatible with WebRTC
echo.
echo [Edge LLHLS - AAC]
echo   URL: http://localhost:9080/app/stream/llhls.m3u8
echo   Note: LLHLS supports AAC, works fine
echo.
echo RECOMMENDATION: Play from Origin WebRTC (Opus):
echo   ws://localhost:3333/app/stream
echo.
echo OvenPlayer: https://demo.ovenplayer.com/
echo Sources JSON:
echo [
echo   {
echo     "type": "webrtc",
echo     "file": "ws://localhost:3333/app/stream"
echo   }
echo ]
echo.
