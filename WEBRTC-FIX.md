# Fix WebRTC Playback Issue

## 🐛 Vấn Đề

WebRTC không play được với lỗi:
```
[ERROR] Could not handle connection event: there is no certificate
```

## 🔍 Nguyên Nhân

### 1. Sai Port
- **Bạn dùng:** `ws://localhost:4334/app/stream`
- **Port 4334** = TLS port (wss://) - yêu cầu SSL certificate
- **Port 4333** = Non-TLS port (ws://) - KHÔNG cần certificate

### 2. Sai Audio Codec
- **ffmpeg encode:** AAC audio (`-c:a aac`)
- **WebRTC yêu cầu:** Opus audio
- WebRTC **KHÔNG hỗ trợ AAC**!

## ✅ Giải Pháp

### Giải Pháp 1: Push Stream với Opus (KHUYẾN NGHỊ)

**Cách đơn giản nhất:** Encode Opus ngay từ ffmpeg

#### Windows:
```bash
scripts\push-stream-webrtc.bat video.mp4
```

#### Linux/Mac:
```bash
bash scripts/push-stream-webrtc.sh video.mp4
```

#### Lệnh ffmpeg trực tiếp:
```bash
ffmpeg -re -stream_loop -1 -i video.mp4 \
       -c:v libx264 -preset veryfast -tune zerolatency \
       -c:a libopus -b:a 128k -ar 48000 \
       -f flv rtmp://localhost:1935/app/stream
```

**Thay đổi:**
- ❌ Cũ: `-c:a aac -b:a 128k`
- ✅ Mới: `-c:a libopus -b:a 128k -ar 48000`

#### WebRTC URL:
```
ws://localhost:4333/app/stream
         ↑              ↑
      port 4333    (KHÔNG phải 4334!)
```

---

### Giải Pháp 2: Dùng Profile Transcode (Phức tạp hơn)

Nếu không muốn đổi lệnh ffmpeg, có thể dùng profile `webrtc` đã được config.

#### Push stream như cũ (AAC):
```bash
ffmpeg -re -stream_loop -1 -i video.mp4 \
       -c:v libx264 -preset veryfast -tune zerolatency \
       -c:a aac -b:a 128k \
       -f flv rtmp://localhost:1935/app/stream
```

Origin sẽ tự động tạo **2 streams**:
1. `stream` - Bypass (AAC) - cho LLHLS
2. `stream_webrtc` - Transcode (Opus) - cho WebRTC

#### WebRTC URL:
```
ws://localhost:4333/app/stream_webrtc
         ↑                    ↑
      port 4333         stream name có _webrtc
```

**Nhược điểm:**
- Tốn CPU để transcode audio trên Origin
- Stream name khác nhau cho WebRTC và LLHLS

---

## 🧪 Test WebRTC

### 1. Khởi động cluster
```bash
docker-compose -f docker-compose-simple.yml up -d
```

### 2. Push stream với Opus

**Windows:**
```bash
scripts\push-stream-webrtc.bat video.mp4
```

**Linux:**
```bash
bash scripts/push-stream-webrtc.sh video.mp4
```

### 3. Kiểm tra stream trên Origin
```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:8081/v1/vhosts/default/apps/app/streams | jq
```

Output mong đợi:
```json
{
  "message": "OK",
  "response": ["stream"],
  "statusCode": 200
}
```

### 4. Trigger Edge pull
```bash
curl http://localhost:9080/app/stream/llhls.m3u8
```

### 5. Play WebRTC stream

#### Mở OvenPlayer Demo:
https://demo.ovenplayer.com/

#### Cấu hình:
1. Click vào ô **"Sources"**
2. Paste JSON sau:
```json
[
  {
    "type": "webrtc",
    "file": "ws://localhost:4333/app/stream"
  }
]
```
3. Click **"Apply"**
4. Click **"Play"** ▶️

**Kết quả:** Stream phải play mượt mà với latency < 1s! ✓

---

## 📊 So Sánh Ports

| Port Host | Port Container | Protocol | SSL | URL Example |
|-----------|----------------|----------|-----|-------------|
| **4333** ✓ | 3333 | WebRTC Signalling | No | `ws://localhost:4333/app/stream` |
| **4334** ❌ | 3334 | WebRTC Signalling | **Yes** | `wss://localhost:4334/app/stream` (cần cert) |
| 9080 | 8080 | LLHLS | No | `http://localhost:9080/app/stream/llhls.m3u8` |

**Lưu ý:**
- Port **4333** = ws:// (non-TLS) ✓ SỬ DỤNG CÁI NÀY
- Port **4334** = wss:// (TLS) - cần setup SSL certificate

---

## 🎯 Verify Audio Codec

### Kiểm tra stream có Opus không:

```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:8081/v1/vhosts/default/apps/app/streams/stream 2>/dev/null | \
     jq '.response.input.tracks[] | select(.type=="audio")'
```

**Output mong đợi (với Opus):**
```json
{
  "type": "audio",
  "codec": "Opus",
  "bitrate": "128000",
  "samplerate": "48000",
  "channel": 2
}
```

**Nếu thấy AAC:**
```json
{
  "type": "audio",
  "codec": "AAC",  ← SAI! WebRTC sẽ không có audio
  ...
}
```
→ Cần push lại stream với `-c:a libopus`

---

## 🔧 Troubleshooting

### Vấn đề: "Could not handle connection event: there is no certificate"

**Nguyên nhân:** Đang dùng port 4334 (TLS port)

**Giải pháp:** Đổi sang port 4333
```
❌ ws://localhost:4334/app/stream
✅ ws://localhost:4333/app/stream
```

### Vấn đề: Player connect được nhưng không có audio

**Nguyên nhân:** Stream dùng AAC audio

**Kiểm tra logs:**
```bash
docker logs ome-origin 2>&1 | grep "Ignore unsupported codec"
```

Nếu thấy:
```
WebRTC Publisher - Ignore unsupported codec(AAC)
```

**Giải pháp:** Push stream với Opus
```bash
# Thay vì -c:a aac
ffmpeg ... -c:a libopus -b:a 128k -ar 48000 ...
```

### Vấn đề: "Stream not found"

**Kiểm tra stream có tồn tại:**
```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:8081/v1/vhosts/default/apps/app/streams
```

Nếu `[]` (rỗng) → ffmpeg chưa push hoặc đã stop

**Giải pháp:** Push lại stream

---

## 📝 Summary

### Checklist WebRTC

- [ ] Dùng port **4333** (KHÔNG phải 4334)
- [ ] Push stream với audio codec **Opus** (KHÔNG phải AAC)
- [ ] URL đúng: `ws://localhost:4333/app/stream`
- [ ] Origin có stream (check API)
- [ ] Edge đã pull stream (trigger bằng LLHLS request)

### URLs Đúng

| Protocol | URL | Codec Audio |
|----------|-----|-------------|
| WebRTC   | `ws://localhost:4333/app/stream` | **Opus** |
| LLHLS    | `http://localhost:9080/app/stream/llhls.m3u8` | AAC OK |

**WebRTC và LLHLS yêu cầu audio codec khác nhau!**

---

**Kết luận:** WebRTC chỉ hoạt động với **port 4333** + **Opus audio**.
