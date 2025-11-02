# Test WebRTC - Hướng Dẫn Nhanh

## 🚀 Test WebRTC trong 3 Bước

### Bước 1: Khởi động cluster
```bash
docker-compose -f docker-compose-simple.yml up -d
```

### Bước 2: Push stream với Opus audio

**Windows:**
```bash
scripts\push-stream-webrtc.bat video.mp4
```

**Linux/Mac:**
```bash
bash scripts/push-stream-webrtc.sh video.mp4
```

**Lệnh ffmpeg đầy đủ:**
```bash
ffmpeg -re -stream_loop -1 -i video.mp4 \
       -c:v libx264 -preset veryfast -tune zerolatency \
       -c:a libopus -b:a 128k -ar 48000 \
       -f flv rtmp://localhost:1935/app/stream
```

**Key changes:**
- ❌ Cũ: `-c:a aac -b:a 128k`
- ✅ Mới: `-c:a libopus -b:a 128k -ar 48000`

### Bước 3: Play stream

#### Mở OvenPlayer:
https://demo.ovenplayer.com/

#### Cấu hình Sources:
```json
[
  {
    "type": "webrtc",
    "file": "ws://localhost:4333/app/stream"
  }
]
```

**QUAN TRỌNG:**
- Dùng port **4333** (KHÔNG phải 4334!)
- Port 4333 = ws:// (non-TLS)
- Port 4334 = wss:// (TLS - cần certificate)

#### Click Apply → Play ▶️

**Kết quả mong đợi:**
- Video play mượt mà ✓
- Audio nghe rõ ràng ✓
- Latency < 1 giây ✓

---

## 🔍 Troubleshooting

### Vấn đề 1: "Could not handle connection event: there is no certificate"

**Nguyên nhân:** Đang dùng port 4334 (TLS port)

**Giải pháp:**
```
❌ ws://localhost:4334/app/stream
✅ ws://localhost:4333/app/stream
```

### Vấn đề 2: Player connect được nhưng không có audio

**Nguyên nhân:** Stream dùng AAC audio thay vì Opus

**Kiểm tra:**
```bash
docker logs ome-origin 2>&1 | grep "Ignore unsupported codec"
```

Nếu thấy:
```
WebRTC Publisher - Ignore unsupported codec(AAC)
```

**Giải pháp:** Push stream với Opus (dùng script push-stream-webrtc)

### Vấn đề 3: Connection refused

**Kiểm tra containers:**
```bash
docker ps | grep ome
```

**Kiểm tra Edge logs:**
```bash
docker logs ome-edge --tail 50
```

---

## ✅ Verify Checklist

- [ ] Containers đang chạy (docker ps)
- [ ] Push stream với **Opus audio** (`-c:a libopus`)
- [ ] Dùng port **4333** (KHÔNG phải 4334)
- [ ] URL: `ws://localhost:4333/app/stream`
- [ ] OvenPlayer connect thành công
- [ ] Video + Audio play mượt mà

---

## 📚 Tài Liệu Liên Quan

- **WEBRTC-FIX.md** - Chi tiết về lỗi WebRTC và cách fix
- **QUICKSTART.md** - Hướng dẫn quickstart tổng quát
- **FIXES-SUMMARY.md** - Tổng kết tất cả các lỗi đã fix

---

**Tóm tắt:** WebRTC hoạt động với port **4333** + audio **Opus**. Đơn giản! ✅
