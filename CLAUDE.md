# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This is an OvenMediaEngine (OME) Origin-Edge cluster deployment using Docker Compose for large-scale live streaming. The architecture separates ingestion (Origin) from distribution (Edge) to handle 2,000-5,000 concurrent WebRTC viewers efficiently.

**Key Technology**: OvenMediaEngine (airensoft/ovenmediaengine:latest) - open-source streaming server supporting RTMP/SRT ingest and WebRTC/LLHLS distribution.

## Architecture

### Three-Tier Design

1. **Gateway Layer** (gateway/)
   - NGINX RTMP server for stream authentication and routing
   - Forwards streams to Origin server via rtmp://haproxy:1935/live
   - Includes authentication callbacks and stream notifications
   - Optional HAProxy for load balancing

2. **Origin Cluster** (origin/)
   - Single origin server (ome-origin-01) at 172.20.0.10
   - Handles RTMP/SRT ingestion on ports 1935/9999
   - Performs adaptive bitrate transcoding (1080p, 720p, 480p, bypass)
   - Distributes to Edge servers via OVT protocol (port 9000)
   - Resource allocation: 8-16 CPUs, 16-32GB RAM

3. **Edge Cluster** (edge/)
   - Multiple edge servers (ome-edge-01, ome-edge-02, ome-edge-03)
   - Pulls streams from Origin via OVT protocol
   - Serves WebRTC clients (signalling on 3333/3334, ICE on 10000-10100/udp)
   - Each edge handles WebRTC/LLHLS distribution
   - Resource allocation: 4-16 CPUs, 8-32GB RAM per edge

### Network Architecture

- **ome_internal**: Bridge network (172.20.0.0/16) for Origin-Edge communication
- **ome_public**: Bridge network for external client access
- Origin uses OVT protocol to push streams to Edge servers
- Edge servers pull streams on-demand from Origin

### Port Allocation

**Origin (ome-origin-01)**:
- 1935/tcp: RTMP ingest
- 9999/udp: SRT ingest
- 9000/tcp: OVT distribution to edges
- 8080/tcp, 8443/tcp: LLHLS
- 8081/tcp: Monitoring API

**Edge Servers**:
- Edge-01: 3333/3334 (signalling), 11000-11100/udp (ICE), 18080/18081 (HTTP/API)
- Edge-02: 13333/13334 (signalling), 12000-12100/udp (ICE), 28080/28081 (HTTP/API)
- Edge-03: 23333/23334 (signalling), 13000-13100/udp (ICE), 38080/38081 (HTTP/API)

## Configuration Files

### Server.xml Structure

**Origin Configuration** (origin/config/Server.xml):
- `<Type>origin</Type>` - Declares origin mode
- Input providers: RTMP (1935), SRT (9999)
- Output publishers: OVT (9000), WebRTC, LLHLS
- Transcoding profiles in `<OutputProfiles>`:
  - 1080p: 1920x1080, 3000kbps, H.264/Opus
  - 720p: 1280x720, 2000kbps
  - 480p: 854x480, 1000kbps
  - bypass: No transcoding
- Worker counts: 4 RTMP workers, 4 OVT workers, 4 app/stream workers

**Edge Configuration** (edge/config/Server.xml):
- `<Type>edge</Type>` - Declares edge mode
- Input provider: OVT (9000) from Origin
- Output publishers: WebRTC, LLHLS
- `<Origins>` section points to Origin: `ovt://ome-origin-01:9000`
- Higher worker counts for client handling: 8 signalling, 8 app, 16 stream workers
- WebRTC timeout: 30 seconds

### Monitoring

Prometheus configuration (monitoring/prometheus/prometheus.yml):
- Origin scrape target: 172.20.0.10:8081
- Edge scrape targets: ome-edge-01:8081, ome-edge-02:8081, ome-edge-03:8081
- Scrape interval: 15s
- Access OME stats API at http://{host}:8081/v1/stats

## Development Commands

### Deployment

Full cluster deployment:
```bash
./scripts/deploy.sh
```
This script will:
- Prompt for public IPs (Origin, Edge-01, Edge-02, Edge-03)
- Create .env file with IP configuration
- Deploy Gateway, Origin, then Edge servers sequentially
- Run health checks on all services
- Display access points and test commands

Manual deployment:
```bash
# Set environment variables first
export ORIGIN_PUBLIC_IP=your-ip
export EDGE_PUBLIC_IP=your-ip

# Deploy from root
docker-compose up -d

# Or deploy components separately
cd origin && docker-compose up -d && cd ..
cd edge && docker-compose up -d && cd ..
```

### Testing

Run cluster tests:
```bash
./scripts/test.sh
```
This tests RTMP ingestion, checks Origin/Edge stats, and provides WebRTC playback URL.

Manual testing:
```bash
# Push test stream to Origin
ffmpeg -re -i test.mp4 -c:v copy -c:a aac -f flv rtmp://{ORIGIN_IP}:1935/live/test

# Generate test pattern
ffmpeg -re -f lavfi -i testsrc=duration=10:size=1280x720:rate=30 \
    -f lavfi -i sine=frequency=1000:duration=10 \
    -c:v libx264 -preset ultrafast -c:a aac \
    -f flv rtmp://{ORIGIN_IP}:1935/live/test
```

### Health Checks and Monitoring

```bash
# Check Origin health
docker exec ome-origin-01 curl http://localhost:8081/v1/stats

# Check Edge health
docker exec ome-edge-01 curl http://localhost:8081/v1/stats

# View Origin logs
docker logs -f ome-origin-01
# Or check mounted logs
tail -f origin/logs/ovenmediaengine.log

# View Edge logs
docker logs -f ome-edge-01
tail -f edge/logs/ovenmediaengine.log

# Check all container status
docker-compose ps

# Check resource usage
docker stats
```

### Container Management

```bash
# Stop cluster
docker-compose down

# Restart specific service
docker-compose restart origin-01
docker-compose restart edge-01

# Scale edge servers (edit docker-compose.yml first to uncomment edge-02, edge-03)
docker-compose up -d edge-02 edge-03

# Remove all containers and networks
docker-compose down -v
```

## Stream URLs

### Ingest (to Origin)
- RTMP: `rtmp://{ORIGIN_IP}:1935/live/{stream_key}`
- SRT: `srt://{ORIGIN_IP}:9999?streamid=live/{stream_key}`

### Playback (from Edge)
- WebRTC: `wss://{EDGE_IP}:3334/live/{stream_key}`
- LLHLS: `http://{EDGE_IP}:8080/live/{stream_key}/llhls.m3u8`

Multiple quality variants (if transcoding enabled):
- `{stream_key}_1080p`
- `{stream_key}_720p`
- `{stream_key}_480p`
- `{stream_key}` (original/bypass)

## Important Notes

### Resource Limits
- Origin and Edge containers have ulimit settings for 1,000,000 file descriptors
- Commented-out sysctl settings in docker-compose.yml for kernel network optimization
- Deploy resource limits are configured but may need adjustment based on actual load

### IP Configuration
- Set `ORIGIN_PUBLIC_IP` and `EDGE_PUBLIC_IP` environment variables before deployment
- These IPs are used for WebRTC ICE candidates
- Default is 0.0.0.0 which may not work for remote clients

### Edge Server Scaling
- Edge servers ome-edge-02 and ome-edge-03 are commented out in root docker-compose.yml
- Uncomment and configure unique EDGE_PUBLIC_IP for each edge server
- Each edge needs unique port mappings (already configured in edge/docker-compose.yml)

### OVT Protocol
- OVT is OME's proprietary origin-edge protocol (similar to RTMP relay)
- Provides low-latency stream distribution between Origin and Edge
- Edge servers pull streams on-demand when clients connect
- Configuration in Edge's `<Origins>` section: `ovt://ome-origin-01:9000`

### Transcoding Behavior
- Origin performs all transcoding (CPU-intensive)
- Edge servers only distribute pre-encoded streams (CPU-light, bandwidth-heavy)
- Disable transcoding profiles in Origin config for lower CPU usage (use bypass only)

### Docker Compose Extension
- Both origin/ and edge/ contain full docker-compose.yml files
- Root docker-compose.yml uses `extends` to reference these services
- Modify configurations in origin/docker-compose.yml and edge/docker-compose.yml
- Root file only sets environment-specific variables (IPs)