#!/bin/bash

# Script test Origin-Edge Cluster
# Kiểm tra toàn bộ flow từ Origin đến Edge

set -e

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# API Authorization
AUTH_HEADER="Authorization: Basic b21lLXRlc3QtdG9rZW4="

echo "=========================================="
echo "  OvenMediaEngine Origin-Edge Cluster Test"
echo "=========================================="
echo ""

# 1. Kiểm tra containers đang chạy
echo -e "${YELLOW}[1/7]${NC} Kiểm tra containers..."
if ! docker ps | grep -q "ome-origin"; then
    echo -e "${RED}✗ Origin container không chạy${NC}"
    exit 1
fi

if ! docker ps | grep -q "ome-edge"; then
    echo -e "${RED}✗ Edge container không chạy${NC}"
    exit 1
fi
echo -e "${GREEN}✓ Containers đang chạy${NC}"
echo ""

# 2. Kiểm tra Origin API
echo -e "${YELLOW}[2/7]${NC} Kiểm tra Origin API..."
ORIGIN_API=$(curl -s -H "$AUTH_HEADER" http://localhost:8081/v1/vhosts 2>/dev/null | jq -r '.statusCode' 2>/dev/null)
if [ "$ORIGIN_API" != "200" ]; then
    echo -e "${RED}✗ Origin API không phản hồi${NC}"
    exit 1
fi
echo -e "${GREEN}✓ Origin API hoạt động (port 8081)${NC}"
echo ""

# 3. Kiểm tra Edge API
echo -e "${YELLOW}[3/7]${NC} Kiểm tra Edge API..."
EDGE_API=$(curl -s -H "$AUTH_HEADER" http://localhost:9081/v1/vhosts 2>/dev/null | jq -r '.statusCode' 2>/dev/null)
if [ "$EDGE_API" != "200" ]; then
    echo -e "${RED}✗ Edge API không phản hồi${NC}"
    exit 1
fi
echo -e "${GREEN}✓ Edge API hoạt động (port 9081)${NC}"
echo ""

# 4. Kiểm tra stream trên Origin
echo -e "${YELLOW}[4/7]${NC} Kiểm tra stream trên Origin..."
ORIGIN_STREAMS=$(curl -s -H "$AUTH_HEADER" http://localhost:8081/v1/vhosts/default/apps/app/streams 2>/dev/null | jq -r '.response | length' 2>/dev/null)
if [ "$ORIGIN_STREAMS" == "0" ]; then
    echo -e "${RED}✗ Không có stream nào trên Origin${NC}"
    echo -e "${YELLOW}→ Hãy push stream bằng ffmpeg:${NC}"
    echo "  ffmpeg -re -stream_loop -1 -i video.mp4 -c:v libx264 -preset veryfast -tune zerolatency -c:a aac -b:a 128k -f flv rtmp://localhost:1935/app/stream"
    exit 1
fi
echo -e "${GREEN}✓ Origin có $ORIGIN_STREAMS stream(s)${NC}"
STREAM_NAME=$(curl -s -H "$AUTH_HEADER" http://localhost:8081/v1/vhosts/default/apps/app/streams 2>/dev/null | jq -r '.response[0]' 2>/dev/null)
echo -e "  Stream: ${GREEN}$STREAM_NAME${NC}"
echo ""

# 5. Trigger Edge pull stream
echo -e "${YELLOW}[5/7]${NC} Trigger Edge pull stream từ Origin..."
curl -s http://localhost:9080/app/$STREAM_NAME/llhls.m3u8 > /dev/null 2>&1
sleep 3
echo -e "${GREEN}✓ Đã trigger Edge pull${NC}"
echo ""

# 6. Kiểm tra stream trên Edge
echo -e "${YELLOW}[6/7]${NC} Kiểm tra stream trên Edge..."
EDGE_STREAMS=$(curl -s -H "$AUTH_HEADER" http://localhost:9081/v1/vhosts/default/apps/app/streams 2>/dev/null | jq -r '.response | length' 2>/dev/null)
if [ "$EDGE_STREAMS" == "0" ]; then
    echo -e "${RED}✗ Edge chưa pull được stream từ Origin${NC}"
    echo "Kiểm tra logs:"
    echo "  docker logs ome-edge --tail 50 | grep -i ovt"
    exit 1
fi
echo -e "${GREEN}✓ Edge đã pull stream thành công!${NC}"
echo -e "  Edge có $EDGE_STREAMS stream(s)"
echo ""

# 7. Kiểm tra OVT connection
echo -e "${YELLOW}[7/7]${NC} Kiểm tra OVT connection Origin → Edge..."
OVT_SESSION=$(docker logs ome-origin --tail 100 2>&1 | grep -c "OvtProvider is connected" || true)
if [ "$OVT_SESSION" -gt 0 ]; then
    echo -e "${GREEN}✓ OVT connection hoạt động${NC}"
else
    echo -e "${YELLOW}⚠ Không tìm thấy OVT connection log (có thể đã cũ)${NC}"
fi
echo ""

# Tổng kết
echo "=========================================="
echo -e "${GREEN}✓ CLUSTER HOẠT ĐỘNG HOÀN HẢO!${NC}"
echo "=========================================="
echo ""
echo "📺 Stream URLs để xem từ Edge:"
echo ""
echo "  WebRTC (latency < 1s):"
echo "    ws://localhost:4334/app/$STREAM_NAME"
echo ""
echo "  LLHLS (latency 2-4s):"
echo "    http://localhost:9080/app/$STREAM_NAME/llhls.m3u8"
echo ""
echo "🎮 Test với OvenPlayer:"
echo "  1. Mở: https://demo.ovenplayer.com/"
echo "  2. Dán URL WebRTC hoặc LLHLS vào player"
echo "  3. Click Play"
echo ""
echo "📊 Monitoring:"
echo "  Origin stats: curl -H \"$AUTH_HEADER\" http://localhost:8081/v1/vhosts/default/apps/app/streams | jq"
echo "  Edge stats:   curl -H \"$AUTH_HEADER\" http://localhost:9081/v1/vhosts/default/apps/app/streams | jq"
echo ""