@echo off
REM Script test Origin-Edge cluster hoàn chỉnh

echo ========================================
echo   Test Origin-Edge Cluster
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
    echo   scripts\push-stream-webrtc.bat C:\Users\ADMIN\Downloads\video.mp4
    exit /b 1
)
echo [OK] Origin has stream
echo.

echo [3/6] Checking audio codec...
for /f "delims=" %%i in ('curl -s -H "%AUTH_HEADER%" http://localhost:8081/v1/vhosts/default/apps/app/streams/stream 2^>nul ^| jq -r ".response.input.tracks[] | select(.type==\"Audio\") | .audio.codec"') do set CODEC=%%i

if "%CODEC%"=="Opus" (
    echo [OK] Audio is Opus - WebRTC compatible!
) else (
    echo [X] Audio is %CODEC% - NOT compatible with WebRTC
    echo.
    echo WebRTC requires Opus. Push with:
    echo   scripts\push-stream-webrtc.bat video.mp4
    exit /b 1
)
echo.

echo [4/6] Triggering Edge pull...
curl -s http://localhost:9080/app/stream/llhls.m3u8 >nul 2>&1
timeout /t 5 >nul
echo [OK] Triggered
echo.

echo [5/6] Checking Edge has stream...
curl -s -H "%AUTH_HEADER%" http://localhost:9081/v1/vhosts/default/apps/app/streams 2>nul | findstr "stream" >nul
if errorlevel 1 (
    echo [X] Edge does not have stream
    echo.
    echo Check logs:
    echo   docker logs ome-edge --tail 50
    exit /b 1
)
echo [OK] Edge has stream
echo.

echo [6/6] Checking OVT connection...
docker logs ome-origin --tail 50 2>&1 | findstr "OvtProvider is connected" >nul
if errorlevel 1 (
    echo [!] No recent OVT connection (may be old)
) else (
    echo [OK] OVT connection active
)
echo.

echo ========================================
echo   ORIGIN-EDGE CLUSTER IS READY!
echo ========================================
echo.
echo Origin WebRTC:  ws://localhost:3333/app/stream
echo Edge WebRTC:    ws://localhost:4333/app/stream  ^<-- TEST THIS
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
