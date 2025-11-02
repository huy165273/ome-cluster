#!/bin/bash

ORIGIN_IP="your-origin-ip"
EDGE_IP="your-edge-ip"
STREAM_KEY="test"

echo "========================================="
echo "Testing OME Origin-Edge Cluster"
echo "========================================="

# 1. Test RTMP push
echo "1. Testing RTMP ingestion..."
ffmpeg -re -f lavfi -i testsrc=duration=10:size=1280x720:rate=30 \
    -f lavfi -i sine=frequency=1000:duration=10 \
    -c:v libx264 -preset ultrafast -tune zerolatency -c:a aac \
    -f flv rtmp://${ORIGIN_IP}:1935/live/${STREAM_KEY} &

FFMPEG_PID=$!
sleep 5

# 2. Test Origin API
echo "2. Checking Origin stats..."
curl -s http://${ORIGIN_IP}:8081/v1/stats | jq .

# 3. Test Edge pull from Origin
echo "3. Checking Edge stats..."
curl -s http://${EDGE_IP}:8081/v1/stats | jq .

# 4. Test WebRTC playback URL
echo "4. WebRTC playback URL:"
echo "wss://${EDGE_IP}:3334/live/${STREAM_KEY}"

# Cleanup
kill $FFMPEG_PID 2>/dev/null

echo ""
echo "Test complete!"