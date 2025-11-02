# 🚀 QUICK START - Origin-Edge WebRTC

## TL;DR

```bash
# 1. Khởi động
docker-compose -f docker-compose-simple.yml up -d

# 2. Push stream (AAC audio)
scripts\push-stream.bat C:\Users\ADMIN\Downloads\video.mp4

# 3. Test
scripts\test-webrtc-transcode.bat

# 4. Play URL
ws://localhost:4333/app/stream_webrtc
```

---

## ⚡ Lệnh Nhanh

### Push Stream
```bash
ffmpeg -re -stream_loop -1 -i video.mp4 ^
       -c:v libx264 -preset veryfast -tune zerolatency ^
       -c:a aac -b:a 128k ^
       -f flv rtmp://localhost:1935/app/stream
```

### Kiểm Tra Streams
```bash
# Origin streams (phải có 2: stream + stream_webrtc)
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:8081/v1/vhosts/default/apps/app/streams | jq

# Edge streams
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:9081/v1/vhosts/default/apps/app/streams | jq
```

### Verify Audio Codec
```bash
# Stream gốc (phải là AAC)
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:8081/v1/vhosts/default/apps/app/streams/stream | jq ".response.input.tracks[] | select(.type==\"Audio\") | .audio.codec"

# Stream transcode (phải là Opus)
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:8081/v1/vhosts/default/apps/app/streams/stream_webrtc | jq ".response.output.tracks[] | select(.type==\"Audio\") | .audio.codec"
```

---

## 🎮 Play URLs

### WebRTC (Opus - Transcoded)
```
Origin: ws://localhost:3333/app/stream_webrtc
Edge:   ws://localhost:4333/app/stream_webrtc  ← SỬ DỤNG
```

### LLHLS (AAC - Original)
```
Origin: http://localhost:8080/app/stream/llhls.m3u8
Edge:   http://localhost:9080/app/stream/llhls.m3u8
```

### LLHLS (Opus - Transcoded)
```
Origin: http://localhost:8080/app/stream_webrtc/llhls.m3u8
Edge:   http://localhost:9080/app/stream_webrtc/llhls.m3u8
```

---

## 🎯 OvenPlayer Config

**URL:** https://demo.ovenplayer.com/

**Sources:**
```json
[
  {
    "type": "webrtc",
    "file": "ws://localhost:4333/app/stream_webrtc"
  }
]
```

---

## ❗ QUAN TRỌNG

### ✅ ĐÚNG
- Push AAC qua RTMP
- Play `stream_webrtc` cho WebRTC
- URL kết thúc: `...app/stream_webrtc`

### ❌ SAI
- ~~Push Opus qua RTMP~~ (RTMP không hỗ trợ!)
- ~~Play `stream` cho WebRTC~~ (AAC không tương thích!)
- ~~URL: `...app/stream`~~ (Thiếu `_webrtc`!)

---

## 🔍 Troubleshooting

### Không thấy stream_webrtc?
```bash
# Check Origin logs
docker logs ome-origin --tail 50 | findstr "stream_webrtc"

# Restart Origin
docker restart ome-origin
```

### Edge không pull được?
```bash
# Trigger Edge pull
curl http://localhost:9080/app/stream_webrtc/llhls.m3u8
timeout /t 3

# Check Edge streams
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:9081/v1/vhosts/default/apps/app/streams | jq
```

### WebRTC không play?
1. Verify stream_webrtc có Opus audio
2. Check URL đúng: `stream_webrtc` (không phải `stream`)
3. Try Origin trước: `ws://localhost:3333/app/stream_webrtc`

---

## 📚 Tài Liệu Đầy Đủ

- **SOLUTION-FINAL.md** - Giải pháp chi tiết
- **scripts/test-webrtc-transcode.bat** - Script test tự động
- **origin/config/Server.xml:96-111** - OutputProfile "webrtc"

---

**2 Streams, 2 Codecs, 2 Protocols - Origin Tự Động Xử Lý!** ✨