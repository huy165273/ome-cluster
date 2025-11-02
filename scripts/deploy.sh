#!/bin/bash
set -e

echo "====================================="
echo "Deploying OME Origin-Edge Cluster"
echo "====================================="

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Check Docker
if ! command -v docker &> /dev/null; then
    echo -e "${RED}Error: Docker is not installed${NC}"
    exit 1
fi

# Check Docker Compose
if ! command -v docker-compose &> /dev/null; then
    echo -e "${RED}Error: Docker Compose is not installed${NC}"
    exit 1
fi

# Environment setup
echo -e "${YELLOW}Setting up environment...${NC}"

# Get public IPs (replace with your actual IPs)
read -p "Enter Origin Public IP (default: auto-detect): " ORIGIN_IP
read -p "Enter Edge-01 Public IP: " EDGE01_IP
read -p "Enter Edge-02 Public IP: " EDGE02_IP
read -p "Enter Edge-03 Public IP: " EDGE03_IP

# Auto-detect if not provided
if [ -z "$ORIGIN_IP" ]; then
    ORIGIN_IP=$(curl -s ifconfig.me)
    echo "Auto-detected Origin IP: $ORIGIN_IP"
fi

# Create .env file
cat > .env << EOF
ORIGIN_PUBLIC_IP=${ORIGIN_IP}
EDGE01_PUBLIC_IP=${EDGE01_IP}
EDGE02_PUBLIC_IP=${EDGE02_IP}
EDGE03_PUBLIC_IP=${EDGE03_IP}
EOF

echo -e "${GREEN}Environment configured${NC}"

# Deploy Gateway
echo -e "${YELLOW}Deploying Gateway...${NC}"
cd gateway && docker-compose up -d && cd ..

# Wait for Gateway
sleep 5

# Deploy Origin
echo -e "${YELLOW}Deploying Origin...${NC}"
cd origin && docker-compose up -d && cd ..

# Wait for Origin
sleep 10

# Deploy Edges
echo -e "${YELLOW}Deploying Edge Cluster...${NC}"
cd edge && docker-compose up -d && cd ..

# Health check
echo -e "${YELLOW}Waiting for services to be healthy...${NC}"
sleep 20

# Verify
echo -e "${YELLOW}Verifying deployment...${NC}"

# Check Origin
if docker exec ome-origin-01 curl -sf http://localhost:8081/v1/stats > /dev/null; then
    echo -e "${GREEN}✓ Origin is healthy${NC}"
else
    echo -e "${RED}✗ Origin health check failed${NC}"
fi

# Check Edges
for i in {1..3}; do
    if docker exec ome-edge-0$i curl -sf http://localhost:8081/v1/stats > /dev/null; then
        echo -e "${GREEN}✓ Edge-0$i is healthy${NC}"
    else
        echo -e "${RED}✗ Edge-0$i health check failed${NC}"
    fi
done

echo ""
echo -e "${GREEN}====================================="
echo "Deployment Complete!"
echo "=====================================${NC}"
echo ""
echo "Access points:"
echo "- RTMP Ingest: rtmp://${ORIGIN_IP}:1935/live"
echo "- Edge-01 WebRTC: wss://${EDGE01_IP}:3334/live"
echo "- Edge-02 WebRTC: wss://${EDGE02_IP}:13334/live"
echo "- Edge-03 WebRTC: wss://${EDGE03_IP}:23334/live"
echo "- HAProxy Stats: http://${ORIGIN_IP}:8404/stats"
echo ""
echo "Test stream:"
echo "ffmpeg -re -i test.mp4 -c:v copy -c:a aac -f flv rtmp://${ORIGIN_IP}:1935/live/test"
echo ""