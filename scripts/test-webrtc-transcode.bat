@echo off
REM Script test Origin-Edge cluster voi WebRTC transcode profile

echo ========================================
echo   Test WebRTC Transcode Profile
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

echo [2/7] Checking Origin has input stream...
curl -s -H "%AUTH_HEADER%" http://localhost:8081/v1/vhosts/default/apps/app/streams 2>nul | findstr "stream" >nul
if errorlevel 1 (
    echo [X] No stream on Origin
    echo.
    echo Push stream first:
    echo   scripts\push-stream.bat C:\Users\ADMIN\Downloads\video.mp4
    exit /b 1
)
echo [OK] Origin has input stream
echo.

echo [3/7] Checking input stream codec...
for /f "delims=" %%i in ('curl -s -H "%AUTH_HEADER%" http://localhost:8081/v1/vhosts/default/apps/app/streams/stream 2^>nul ^| jq -r ".response.input.tracks[] | select(.type==\\\"Audio\\\") | .audio.codec"') do set INPUT_CODEC=%%i

if "%INPUT_CODEC%"=="AAC" (
    echo [OK] Input stream uses AAC (RTMP compatible)
) else (
    echo [!] Input audio codec is %INPUT_CODEC%
)
echo.

echo [4/7] Checking transcoded WebRTC stream exists...
curl -s -H "%AUTH_HEADER%" http://localhost:8081/v1/vhosts/default/apps/app/streams 2>nul | findstr "stream_webrtc" >nul
if errorlevel 1 (
    echo [X] Transcoded stream_webrtc not found
    echo.
    echo Check Origin logs:
    echo   docker logs ome-origin --tail 50
    exit /b 1
)
echo [OK] Transcoded stream stream_webrtc exists
echo.

echo [5/7] Verifying transcoded stream has Opus audio...
for /f "delims=" %%i in ('curl -s -H "%AUTH_HEADER%" http://localhost:8081/v1/vhosts/default/apps/app/streams/stream_webrtc 2^>nul ^| jq -r ".response.output.tracks[] | select(.type==\\\"Audio\\\") | .audio.codec"') do set OUTPUT_CODEC=%%i

if "%OUTPUT_CODEC%"=="Opus" (
    echo [OK] Transcoded stream has Opus audio - WebRTC compatible!
) else (
    echo [X] Transcoded stream audio is %OUTPUT_CODEC% - NOT compatible
    exit /b 1
)
echo.

echo [6/7] Triggering Edge pull...
curl -s http://localhost:9080/app/stream_webrtc/llhls.m3u8 >nul 2>&1
timeout /t 5 >nul
echo [OK] Edge pull triggered
echo.

echo [7/7] Checking Edge has transcoded stream...
curl -s -H "%AUTH_HEADER%" http://localhost:9081/v1/vhosts/default/apps/app/streams 2>nul | findstr "stream_webrtc" >nul
if errorlevel 1 (
    echo [X] Edge does not have stream_webrtc
    echo.
    echo Check Edge logs:
    echo   docker logs ome-edge --tail 50
    exit /b 1
)
echo [OK] Edge has transcoded stream
echo.

echo ========================================
echo   WEBRTC TRANSCODE IS READY!
echo ========================================
echo.
echo Input Stream (AAC):
echo   Origin LLHLS:  http://localhost:8080/app/stream/llhls.m3u8
echo.
echo Transcoded Stream (Opus):
echo   Origin WebRTC: ws://localhost:3333/app/stream_webrtc
echo   Edge WebRTC:   ws://localhost:4333/app/stream_webrtc  ^<-- USE THIS
echo.
echo OvenPlayer Demo: https://demo.ovenplayer.com/
echo.
echo Sources JSON:
echo [
echo   {
echo     "type": "webrtc",
echo     "file": "ws://localhost:4333/app/stream_webrtc"
echo   }
echo ]
echo.
