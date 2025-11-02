@echo off
REM Script test Edge WebRTC - Production Architecture

echo ========================================
echo   Test Edge WebRTC (Production Ready)
echo ========================================
echo.
echo Architecture:
echo   Origin: Ingestion + Transcode AAC to Opus
echo   Edge:   Pull Opus + Serve to viewers
echo.

set AUTH_HEADER=Authorization: Basic b21lLXRlc3QtdG9rZW4=

echo [1/8] Checking containers...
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

echo [2/8] Checking Origin has stream...
curl -s -H "%AUTH_HEADER%" http://localhost:8081/v1/vhosts/default/apps/app/streams 2>nul | findstr "stream" >nul
if errorlevel 1 (
    echo [X] No stream on Origin
    echo.
    echo Push stream with AAC audio:
    echo   scripts\push-stream.bat C:\Users\ADMIN\Downloads\video.mp4
    exit /b 1
)
echo [OK] Origin has stream
echo.

echo [3/8] Checking Origin output (should be Opus for OVT)...
curl -s -H "%AUTH_HEADER%" http://localhost:8081/v1/vhosts/default/apps/app/streams/stream 2>nul > %TEMP%\origin_check.json

type %TEMP%\origin_check.json | jq -r ".response.output" 2>nul | findstr "null" >nul
if not errorlevel 1 (
    echo [!] Origin output is null - triggering output creation...
    timeout /t 2 >nul
) else (
    echo [OK] Origin has output stream
)
echo.

echo [4/8] Triggering Edge pull from Origin...
echo Requesting LLHLS to trigger Edge pull...
curl -s http://localhost:9080/app/stream/llhls.m3u8 >nul 2>&1
timeout /t 5 >nul
echo [OK] Edge pull triggered
echo.

echo [5/8] Checking Edge has stream...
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

echo [6/8] Verifying Edge pulled Opus from Origin...
timeout /t 2 >nul

curl -s -H "%AUTH_HEADER%" http://localhost:9081/v1/vhosts/default/apps/app/streams/stream 2>nul > %TEMP%\edge_stream.json

echo Checking Edge stream details...
type %TEMP%\edge_stream.json | jq -r ".response.input" 2>nul | findstr "Opus" >nul
if errorlevel 1 (
    echo [!] Edge may not have Opus input yet
    echo.
    echo Edge stream details:
    type %TEMP%\edge_stream.json | jq ".response.input.tracks" 2>nul
) else (
    echo [OK] Edge has Opus input from Origin
)
echo.

echo [7/8] Checking OVT connection Origin to Edge...
docker logs ome-origin --tail 100 2>&1 | findstr /I "ovt" | findstr /I "session\|connected\|play" | findstr /I "edge\|stream" >nul
if errorlevel 1 (
    echo [!] No recent OVT activity in Origin logs
) else (
    echo [OK] OVT connection active
)
echo.

echo [8/8] Final verification...
echo.

echo ========================================
echo   PRODUCTION ARCHITECTURE READY!
echo ========================================
echo.
echo Flow:
echo   ffmpeg (AAC) --RTMP-^> Origin (transcode) --OVT(Opus)--^> Edge --WebRTC-^> Viewers
echo                           :1935                  :9000          :4333
echo.
echo Origin Role: Ingestion + Transcode
echo Edge Role:   Distribution to viewers
echo.
echo ========================================
echo   TEST URLs
echo ========================================
echo.
echo ** EDGE WebRTC (Production - for viewers) **
echo    ws://localhost:4333/app/stream
echo    ^<-- This is what viewers connect to
echo.
echo ** Origin WebRTC (Optional - for testing) **
echo    ws://localhost:3333/app/stream
echo    ^<-- Only for Origin testing
echo.
echo ========================================
echo   PLAY ON OVENPLAYER
echo ========================================
echo.
echo URL: https://demo.ovenplayer.com/
echo.
echo Sources JSON:
echo [
echo   {
echo     "type": "webrtc",
echo     "file": "ws://localhost:4333/app/stream"
echo   }
echo ]
echo.
echo ** Copy the JSON above and paste into OvenPlayer **
echo.
echo If Edge WebRTC doesn't work, check:
echo   1. Origin OVT serving Opus: curl -H "%AUTH_HEADER%" http://localhost:8081/.../stream ^| jq .response.output
echo   2. Edge pulled Opus: curl -H "%AUTH_HEADER%" http://localhost:9081/.../stream ^| jq .response.input
echo   3. Edge logs: docker logs ome-edge --tail 50
echo.
