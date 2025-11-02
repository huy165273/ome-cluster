@echo off
REM Script verify WebRTC setup

echo ========================================
echo   Verify WebRTC Configuration
echo ========================================
echo.

echo [1/4] Checking stream exists...
curl -s -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:8081/v1/vhosts/default/apps/app/streams 2>nul | findstr /C:"stream" >nul
if errorlevel 1 (
    echo [X] No stream found on Origin
    echo.
    echo Push stream first:
    echo   scripts\push-stream-webrtc.bat video.mp4
    exit /b 1
) else (
    echo [OK] Stream exists on Origin
)
echo.

echo [2/4] Checking audio codec...
for /f "delims=" %%i in ('curl -s -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:8081/v1/vhosts/default/apps/app/streams/stream 2^>nul ^| jq -r ".response.input.tracks[] | select(.type==\"Audio\") | .audio.codec"') do set CODEC=%%i

if "%CODEC%"=="Opus" (
    echo [OK] Audio codec is Opus - WebRTC compatible!
) else (
    echo [X] Audio codec is %CODEC% - NOT compatible with WebRTC!
    echo.
    echo WebRTC requires Opus audio. Please push stream with:
    echo   scripts\push-stream-webrtc.bat video.mp4
    exit /b 1
)
echo.

echo [3/4] Checking Edge has stream...
curl -s -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:9081/v1/vhosts/default/apps/app/streams 2>nul | findstr /C:"stream" >nul
if errorlevel 1 (
    echo [X] Edge does not have stream yet
    echo.
    echo Triggering Edge pull...
    curl -s http://localhost:9080/app/stream/llhls.m3u8 >nul
    timeout /t 3 >nul
    echo [OK] Edge pull triggered
) else (
    echo [OK] Edge has stream
)
echo.

echo [4/4] Checking WebRTC port...
netstat -an | findstr ":4333" | findstr "LISTENING" >nul
if errorlevel 1 (
    echo [X] WebRTC port 4333 not listening
    exit /b 1
) else (
    echo [OK] WebRTC port 4333 is listening
)
echo.

echo ========================================
echo   WebRTC is READY!
echo ========================================
echo.
echo Play URL: ws://localhost:4333/app/stream
echo.
echo OvenPlayer Demo:
echo   https://demo.ovenplayer.com/
echo.
echo JSON config:
echo [
echo   {
echo     "type": "webrtc",
echo     "file": "ws://localhost:4333/app/stream"
echo   }
echo ]
echo.
