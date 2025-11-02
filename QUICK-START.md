# 🚀 QUICK START - Origin-Edge WebRTC

## TL;DR

```bash
# 1. Khởi động
docker-compose -f docker-compose-simple.yml down
docker-compose -f docker-compose-simple.yml up -d

# 2. Push stream (AAC audio)
scripts\push-stream.bat C:\Users\ADMIN\Downloads\video.mp4

# 3. Test
scripts\test-final.bat

# 4. Play WebRTC từ Origin (Opus)
ws://localhost:3333/app/stream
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

### WebRTC (Origin auto-transcode AAC → Opus)
```
Origin: ws://localhost:3333/app/stream  ← SỬ DỤNG (Origin transcode Opus)
Edge:   ws://localhost:4333/app/stream  (KHÔNG hoạt động - AAC không compatible)
```

### LLHLS (AAC - Works fine)
```
Origin: http://localhost:8080/app/stream/llhls.m3u8
Edge:   http://localhost:9080/app/stream/llhls.m3u8  ← SỬ DỤNG
```

---

## 🎯 OvenPlayer Config

**URL:** https://demo.ovenplayer.com/

**Sources:**
```json
[
  {
    "type": "webrtc",
    "file": "ws://localhost:3333/app/stream"
  }
]
```

---

## ❗ QUAN TRỌNG

### ✅ ĐÚNG
- Push AAC qua RTMP (RTMP hỗ trợ AAC)
- Origin auto-transcode AAC → Opus cho WebRTC Publisher
- Play WebRTC từ Origin: `ws://localhost:3333/app/stream`
- Play LLHLS từ Edge: `http://localhost:9080/app/stream/llhls.m3u8`

### ❌ SAI
- ~~Push Opus qua RTMP~~ (RTMP không hỗ trợ Opus!)
- ~~Play WebRTC từ Edge~~ (Edge pull AAC, không compatible với WebRTC!)
- ~~Cần stream_webrtc~~ (Không cần - cùng stream name, khác profile!)

---

## 🔍 Troubleshooting

### Edge output vẫn là AAC, chưa transcode Opus?
```bash
# Check Edge logs
docker logs ome-edge --tail 50 | findstr /I "transcode"

# Restart Edge để load config mới
docker restart ome-edge
```

### Edge không pull được từ Origin?
```bash
# Trigger Edge pull
curl http://localhost:9080/app/stream/llhls.m3u8
timeout /t 3

# Check Edge streams
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:9081/v1/vhosts/default/apps/app/streams | jq
```

### WebRTC không play?
1. Verify Edge output là Opus:
   ```bash
   curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:9081/v1/vhosts/default/apps/app/streams/stream | jq ".response.output.tracks"
   ```
2. Check URL đúng: `ws://localhost:4333/app/stream`
3. Restart Edge nếu cần: `docker restart ome-edge`

---

## 📚 Tài Liệu Đầy Đủ

- **SOLUTION-CORRECT.md** - Giải pháp cuối cùng đúng nhất
- **scripts/test-final.bat** - Script test tự động
- **origin/config/Server.xml** - Publisher-specific OutputProfiles

---

## 🎓 Kiến Trúc

```
ffmpeg (AAC) ──RTMP──> Origin ──┬──OVT (AAC)──> Edge ──LLHLS──> Viewers
                  :1935          │     :9000        │
                                 │               LLHLS works
                                 │
                                 └──WebRTC (Opus)──> Viewers
                                      :3333
                               Origin transcode AAC→Opus
```

**Origin: Publisher-Specific Profiles = Giải pháp đúng!** ✨