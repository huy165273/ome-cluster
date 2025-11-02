# Quickstart Guide - Origin-Edge Cluster

## ✅ Đã Fix Các Lỗi

Project đã được fix các vấn đề sau:

1. **API Server disabled** → Đã enable API Server với AccessToken
2. **Edge không pull stream** → Đã thêm OVT Provider vào Edge config
3. **Cluster hoạt động hoàn hảo** → Flow: ffmpeg → Origin → Edge → Viewers

## 🚀 Bắt Đầu Nhanh (3 Bước)

### Bước 1: Khởi động cluster

```bash
docker-compose -f docker-compose-simple.yml up -d
```

Đợi 10 giây cho services khởi động.

### Bước 2: Push stream vào Origin

**Cho WebRTC (với Opus audio):**
```bash
# Windows
scripts\push-stream-webrtc.bat video.mp4

# Linux/Mac
bash scripts/push-stream-webrtc.sh video.mp4
```

**Hoặc lệnh ffmpeg trực tiếp:**
```bash
ffmpeg -re -stream_loop -1 -i video.mp4 \
       -c:v libx264 -preset veryfast -tune zerolatency \
       -c:a libopus -b:a 128k -ar 48000 \
       -f flv rtmp://localhost:1935/app/stream
```

**Cho LLHLS (với AAC audio):**
```bash
ffmpeg -re -stream_loop -1 -i video.mp4 \
       -c:v libx264 -preset veryfast -tune zerolatency \
       -c:a aac -b:a 128k \
       -f flv rtmp://localhost:1935/app/stream
```

**Lưu ý:**
- Thay `video.mp4` bằng file video của bạn
- **WebRTC yêu cầu Opus audio**, AAC sẽ không có tiếng!

### Bước 3: Verify cluster

```bash
bash scripts/test-cluster.sh
```

Nếu tất cả ✓ xanh → Cluster hoạt động hoàn hảo!

## 📺 Xem Stream từ Edge

### WebRTC (latency < 1s)

**QUAN TRỌNG:** Sử dụng port **4333** (KHÔNG phải 4334!)

1. Mở: https://demo.ovenplayer.com/
2. Paste URL: `ws://localhost:4333/app/stream`
3. Click Play

**Lưu ý:**
- Port **4333** = ws:// (non-TLS) ✓
- Port **4334** = wss:// (TLS) - cần SSL certificate ❌
- WebRTC chỉ hoạt động với **Opus audio**!

### LLHLS (latency 2-4s)

1. Mở: https://demo.ovenplayer.com/
2. Paste URL: `http://localhost:9080/app/stream/llhls.m3u8`
3. Click Play

## 🔍 Monitoring & Debugging

### Kiểm tra streams

**Origin streams:**
```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:8081/v1/vhosts/default/apps/app/streams | jq
```

**Edge streams:**
```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:9081/v1/vhosts/default/apps/app/streams | jq
```

### Xem logs

```bash
# Origin logs
docker logs -f ome-origin

# Edge logs
docker logs -f ome-edge

# Chỉ xem OVT logs
docker logs ome-origin 2>&1 | grep -i ovt
docker logs ome-edge 2>&1 | grep -i ovt
```

### Kiểm tra OVT connection

```bash
# Trên Origin: Xem Edge có kết nối không
docker logs ome-origin 2>&1 | grep "OvtProvider is connected"

# Trên Edge: Xem có pull stream không
docker logs ome-edge 2>&1 | grep "started to play.*ovt://"
```

## 🛠️ Troubleshooting

### Vấn đề 1: Edge không có stream

**Triệu chứng:** Edge API trả về `[]` (rỗng)

**Nguyên nhân:** Edge chỉ pull stream khi có viewer request (lazy loading)

**Giải pháp:**
```bash
# Trigger Edge pull bằng cách request stream
curl http://localhost:9080/app/stream/llhls.m3u8

# Sau đó kiểm tra lại
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:9081/v1/vhosts/default/apps/app/streams
```

### Vấn đề 2: API trả về 401 Unauthorized

**Triệu chứng:**
```json
{"message":"[HTTP] Authorization header is required to call API (401)","statusCode":401}
```

**Giải pháp:** Thêm Authorization header
```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:8081/v1/vhosts
```

**AccessToken:** `ome-test-token` (đã được encode base64 thành `b21lLXRlc3QtdG9rZW4=`)

### Vấn đề 3: ffmpeg không push được

**Kiểm tra:**
```bash
# Xem Origin RTMP port có mở không
docker exec ome-origin netstat -tuln | grep 1935

# Xem logs Origin
docker logs ome-origin --tail 50
```

**URL đúng:**
```
rtmp://localhost:1935/app/stream
         ↑         ↑    ↑    ↑
       host      port  app  stream_name
```

### Vấn đề 4: Container unhealthy

```bash
# Kiểm tra container status
docker ps

# Restart container
docker restart ome-origin
docker restart ome-edge

# Hoặc restart toàn bộ
docker-compose -f docker-compose-simple.yml restart
```

## 📋 Ports Reference

| Service | Protocol | Host Port | Container Port | Mục đích |
|---------|----------|-----------|----------------|----------|
| Origin  | RTMP     | 1935      | 1935           | Ingest stream từ ffmpeg |
| Origin  | OVT      | 9000      | 9000           | Distribution to Edge |
| Origin  | WebRTC   | 3333/3334 | 3333/3334      | Direct playback (optional) |
| Origin  | LLHLS    | 8080      | 8080           | Direct playback (optional) |
| Origin  | API      | 8081      | 8081           | Monitoring API |
| Edge    | WebRTC   | 4333/4334 | 3333/3334      | Viewer playback |
| Edge    | LLHLS    | 9080      | 8080           | Viewer playback |
| Edge    | API      | 9081      | 8081           | Monitoring API |
| Edge    | ICE      | 11000-11100 | 10000-10100  | WebRTC media |

## 🏗️ Architecture Flow

```
┌─────────┐  RTMP   ┌────────┐  OVT    ┌──────┐  WebRTC/LLHLS  ┌─────────┐
│ ffmpeg  │────────>│ Origin │────────>│ Edge │───────────────>│ Viewers │
└─────────┘ :1935   └────────┘ :9000   └──────┘    :4334/:9080  └─────────┘
                         │                 │
                         │                 │
                    API :8081         API :9081
```

**Flow chi tiết:**
1. ffmpeg push stream qua RTMP (port 1935) vào Origin
2. Origin transcode/bypass stream
3. Origin publish stream qua OVT (port 9000)
4. Edge pull stream từ Origin khi có viewer request
5. Edge serve stream cho viewers qua WebRTC (port 4334) hoặc LLHLS (port 9080)

## 📊 Test Scenarios

### Scenario 1: Basic Streaming

```bash
# 1. Start cluster
docker-compose -f docker-compose-simple.yml up -d

# 2. Push stream
ffmpeg -re -stream_loop -1 -i test.mp4 \
       -c:v libx264 -preset veryfast -tune zerolatency \
       -c:a aac -b:a 128k \
       -f flv rtmp://localhost:1935/app/stream &

# 3. Wait 5 seconds
sleep 5

# 4. Verify Origin has stream
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:8081/v1/vhosts/default/apps/app/streams | jq '.response[]'

# 5. Trigger Edge pull
curl http://localhost:9080/app/stream/llhls.m3u8 > /dev/null

# 6. Verify Edge has stream
sleep 2
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:9081/v1/vhosts/default/apps/app/streams | jq '.response[]'

# 7. Check OVT connection
docker logs ome-origin 2>&1 | grep "OvtProvider is connected"
```

### Scenario 2: Load Test (Multiple Streams)

```bash
# Push multiple streams
for i in {1..3}; do
  ffmpeg -re -stream_loop -1 -i test.mp4 \
         -c:v libx264 -preset veryfast -tune zerolatency \
         -c:a aac -b:a 128k \
         -f flv rtmp://localhost:1935/app/stream$i &
done

# Verify all streams on Origin
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:8081/v1/vhosts/default/apps/app/streams | jq '.response | length'
```

## 🔧 Configuration Files

### Origin Server.xml

Đặc điểm chính:
- **Type:** `origin`
- **Providers:** RTMP (port 1935)
- **Publishers:** OVT (port 9000), WebRTC, LLHLS
- **API:** Port 8081 với AccessToken

### Edge Server.xml

Đặc điểm chính:
- **Type:** `edge`
- **Providers:** OVT (pull from Origin)
- **Publishers:** WebRTC, LLHLS
- **Origins:** Cấu hình pull từ `ovt://origin:9000/app`
- **API:** Port 8081 với AccessToken

### Quan trọng

Edge **CẦN** có OVT Provider trong application config:
```xml
<Providers>
    <OVT />
</Providers>
```

Nếu thiếu, Edge sẽ không pull được stream từ Origin!

## 📚 Tài Liệu Tham Khảo

- [OvenMediaEngine Docs](https://airensoft.gitbook.io/ovenmediaengine/)
- [Origin-Edge Clustering](https://airensoft.gitbook.io/ovenmediaengine/clustering)
- [REST API Reference](https://airensoft.gitbook.io/ovenmediaengine/rest-api)
- [WebRTC Streaming](https://airensoft.gitbook.io/ovenmediaengine/streaming/webrtc-publishing)

---

**Phiên bản:** 2.0 (Fixed & Tested)
**Ngày cập nhật:** 2025-11-02
**Tác giả:** Claude Code
