# Hướng dẫn Test Origin-Edge Cluster

## Bước 1: Chuẩn bị file cấu hình

### 1.1. Sao chép file cấu hình mới

```bash
# Backup file cũ
cp origin/config/Server.xml origin/config/Server-backup.xml
cp edge/config/Server.xml edge/config/Server-backup.xml

# Sử dụng file mới
cp origin/config/Server-simple.xml origin/config/Server.xml
cp edge/config/Server-simple.xml edge/config/Server.xml
```

### 1.2. Hoặc sử dụng docker-compose-simple.yml

```bash
# Chạy với file compose mới
docker-compose -f docker-compose-simple.yml up -d
```

---

## Bước 2: Khởi động cluster

```bash
# Dừng các container cũ nếu đang chạy
docker-compose down

# Xóa logs cũ (optional)
rm -rf origin/logs/* edge/logs/*

# Khởi động cluster
docker-compose -f docker-compose-simple.yml up -d

# Xem logs real-time
docker-compose -f docker-compose-simple.yml logs -f
```

### Kiểm tra containers đã chạy:

```bash
docker ps
```

Bạn sẽ thấy 2 containers:
- `ome-origin` - Origin server
- `ome-edge` - Edge server

---

## Bước 3: Kiểm tra kết nối Origin-Edge

### 3.1. Kiểm tra Origin health

```bash
# Kiểm tra API Origin
curl http://localhost:8081/v1/stats | jq

# Kiểm tra logs Origin
docker logs ome-origin
```

### 3.2. Kiểm tra Edge health

```bash
# Kiểm tra API Edge
curl http://localhost:9081/v1/stats | jq

# Kiểm tra logs Edge
docker logs ome-edge
```

### 3.3. Kiểm tra kết nối mạng giữa Origin và Edge

```bash
# Từ Edge container, ping Origin
docker exec ome-edge ping -c 3 origin

# Từ Edge container, kiểm tra port OVT của Origin
docker exec ome-edge nc -zv origin 9000
```

Nếu thành công, bạn sẽ thấy: `origin (172.x.x.x:9000) open`

---

## Bước 4: Push stream bằng ffmpeg

### 4.1. Tạo test video (nếu chưa có video.mp4)

```bash
# Tạo test pattern video 10 giây
ffmpeg -f lavfi -i testsrc=duration=10:size=1280x720:rate=30 \
       -f lavfi -i sine=frequency=1000:duration=10 \
       -c:v libx264 -preset ultrafast -tune zerolatency \
       -c:a aac -b:a 128k \
       test-video.mp4
```

### 4.2. Push stream vào Origin

```bash
# Push với loop vô hạn
ffmpeg -re -stream_loop -1 -i video.mp4 \
       -c:v libx264 -preset veryfast -tune zerolatency \
       -c:a aac -b:a 128k \
       -f flv rtmp://localhost:1935/app/stream
```

**Giải thích command:**
- `-re`: Real-time mode
- `-stream_loop -1`: Loop video vô hạn
- `-i video.mp4`: Input file
- `-c:v libx264`: Encode video bằng H.264
- `-preset veryfast`: Tốc độ encode nhanh
- `-tune zerolatency`: Tối ưu cho low latency
- `-c:a aac -b:a 128k`: Encode audio AAC 128kbps
- `-f flv`: Format FLV cho RTMP
- `rtmp://localhost:1935/app/stream`: RTMP URL
  - `localhost:1935`: Origin RTMP port
  - `app`: Application name
  - `stream`: Stream key

### 4.3. Kiểm tra stream đã nhận trên Origin

Mở terminal mới:

```bash
# Kiểm tra stats Origin
curl http://localhost:8081/v1/stats | jq '.vhosts[0].apps[0].streams'
```

Bạn sẽ thấy stream `stream` trong application `app`.

---

## Bước 5: Kiểm tra Edge pull stream từ Origin

### 5.1. Xem logs Edge

```bash
docker logs -f ome-edge
```

**Lưu ý:** Edge chỉ pull stream KHI có viewer request. Nếu không có viewer, Edge sẽ không pull.

### 5.2. Trigger Edge pull bằng cách request stream

```bash
# Request stream info từ Edge API
curl http://localhost:9081/v1/vhosts/default/apps/app
```

---

## Bước 6: Phát stream từ Edge bằng OvenPlayer

### 6.1. Truy cập OvenPlayer Demo

Mở trình duyệt và vào: https://demo.ovenplayer.com/

### 6.2. Cấu hình player

**Cho WebRTC (khuyến nghị - latency thấp nhất):**

1. Trong "Sources", nhập:
   ```
   [
     {
       "type": "webrtc",
       "file": "ws://localhost:4334/app/stream"
     }
   ]
   ```

2. Click "Apply" và "Play"

**Cho LLHLS (fallback):**

1. Trong "Sources", nhập:
   ```
   [
     {
       "type": "llhls",
       "file": "http://localhost:9080/app/stream/llhls.m3u8"
     }
   ]
   ```

2. Click "Apply" và "Play"

### 6.3. URLs phát stream từ Edge

| Protocol | URL | Latency |
|----------|-----|---------|
| WebRTC   | `ws://localhost:4334/app/stream` | < 1s |
| LLHLS    | `http://localhost:9080/app/stream/llhls.m3u8` | 2-4s |

### 6.4. URLs phát stream trực tiếp từ Origin (để so sánh)

| Protocol | URL | Latency |
|----------|-----|---------|
| WebRTC   | `ws://localhost:3334/app/stream` | < 1s |
| LLHLS    | `http://localhost:8080/app/stream/llhls.m3u8` | 2-4s |

---

## Bước 7: Verify Origin-Edge hoạt động đúng

### 7.1. Kiểm tra Origin stats

```bash
curl http://localhost:8081/v1/stats | jq '.vhosts[0].apps[0].streams[0]'
```

Bạn sẽ thấy:
- Input: RTMP
- Output sessions: OVT (Edge đang pull)

### 7.2. Kiểm tra Edge stats

```bash
curl http://localhost:9081/v1/stats | jq '.vhosts[0].apps[0].streams[0]'
```

Bạn sẽ thấy:
- Input: OVT (từ Origin)
- Output sessions: WebRTC hoặc LLHLS (viewers)

### 7.3. Kiểm tra logs Edge

```bash
docker logs ome-edge | grep -i "ovt"
```

Bạn sẽ thấy log kiểu:
```
[OvtProvider] Trying to pull stream from origin:9000/app/stream
[OvtProvider] Stream has been created: app/stream
```

---

## Troubleshooting

### Vấn đề 1: Edge không pull được stream từ Origin

**Kiểm tra:**
1. Origin có OVT publisher không?
   ```bash
   docker exec ome-origin cat /opt/ovenmediaengine/bin/origin_conf/Server.xml | grep -A5 OVT
   ```

2. Edge có thể kết nối đến Origin port 9000?
   ```bash
   docker exec ome-edge nc -zv origin 9000
   ```

3. Application name có khớp không?
   - Origin: app name trong Server.xml
   - Edge: Location và Pass URL trong Origins section

### Vấn đề 2: ffmpeg không push được stream

**Kiểm tra:**
1. Origin RTMP port có mở không?
   ```bash
   docker exec ome-origin netstat -tuln | grep 1935
   ```

2. ffmpeg output có lỗi gì?
   - Kiểm tra ffmpeg console output
   - Thường gặp: connection refused, authentication failed

### Vấn đề 3: Player không phát được

**Kiểm tra:**
1. Stream có tồn tại trên Edge không?
   ```bash
   curl http://localhost:9081/v1/vhosts/default/apps/app/streams
   ```

2. WebRTC signalling port có mở không?
   ```bash
   netstat -tuln | grep 4334
   ```

3. Thử phát từ Origin trước để verify stream OK

---

## Kiểm tra chi tiết Origin-Edge relay

```bash
# Kiểm tra Origin có session OVT output không
curl http://localhost:8081/v1/stats | jq '.vhosts[0].apps[0].streams[0].output'

# Kiểm tra Edge có session OVT input không
curl http://localhost:9081/v1/stats | jq '.vhosts[0].apps[0].streams[0]'

# So sánh stream name trên Origin và Edge
curl http://localhost:8081/v1/stats | jq '.vhosts[0].apps[0].streams[].name'
curl http://localhost:9081/v1/stats | jq '.vhosts[0].apps[0].streams[].name'
```

---

## Test nhanh toàn bộ flow

```bash
# 1. Start cluster
docker-compose -f docker-compose-simple.yml up -d

# 2. Đợi 10 giây cho services khởi động
sleep 10

# 3. Push stream (chạy ở background)
ffmpeg -re -stream_loop -1 -i test-video.mp4 \
       -c:v libx264 -preset veryfast -tune zerolatency \
       -c:a aac -b:a 128k \
       -f flv rtmp://localhost:1935/app/stream &

# 4. Đợi 5 giây cho stream stable
sleep 5

# 5. Kiểm tra Origin có stream
curl http://localhost:8081/v1/stats | jq '.vhosts[0].apps[0].streams[].name'

# 6. Request stream từ Edge (để trigger pull)
curl http://localhost:9081/v1/vhosts/default/apps/app

# 7. Kiểm tra Edge đã pull stream
sleep 3
curl http://localhost:9081/v1/stats | jq '.vhosts[0].apps[0].streams[].name'

# 8. Mở OvenPlayer và phát
echo "Mở https://demo.ovenplayer.com/"
echo 'Nhập URL: ws://localhost:4334/app/stream'
```

---

## Kết quả mong đợi

✅ **Origin:**
- Nhận RTMP stream từ ffmpeg
- Có stream "stream" trong app "app"
- Có OVT output session (Edge đang pull)

✅ **Edge:**
- Pull stream từ Origin via OVT
- Có stream "stream" trong app "app"
- Có WebRTC/LLHLS output session (viewers)

✅ **Player:**
- Phát stream mượt mà từ Edge
- Latency < 1s với WebRTC
- Không có buffering

---

## Cleanup

```bash
# Dừng stream ffmpeg (Ctrl+C)

# Dừng cluster
docker-compose -f docker-compose-simple.yml down

# Xóa logs (optional)
rm -rf origin/logs/* edge/logs/*
```
