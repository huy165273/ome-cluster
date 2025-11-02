#!/bin/bash

# Script push stream với Opus audio cho WebRTC

echo "========================================"
echo "  Push Stream cho WebRTC (với Opus)"
echo "========================================"
echo ""

if [ -z "$1" ]; then
    echo "Lỗi: Thiếu file video!"
    echo ""
    echo "Cách dùng: ./push-stream-webrtc.sh video.mp4"
    echo ""
    exit 1
fi

if [ ! -f "$1" ]; then
    echo "Lỗi: File không tồn tại: $1"
    exit 1
fi

echo "File: $1"
echo "Stream URL: rtmp://localhost:1935/app/stream"
echo ""
echo "Press Ctrl+C để dừng stream"
echo ""

# Push stream với libopus audio (WebRTC compatible)
ffmpeg -re -stream_loop -1 -i "$1" \
       -c:v libx264 -preset veryfast -tune zerolatency \
       -c:a libopus -b:a 128k -ar 48000 \
       -f flv rtmp://localhost:1935/app/stream

echo ""
echo "Stream đã dừng."
