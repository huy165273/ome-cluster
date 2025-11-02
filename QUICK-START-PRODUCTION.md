# 🚀 QUICK START - Production Origin-Edge

## TL;DR

```bash
# 1. Khởi động
docker-compose -f docker-compose-simple.yml down
docker-compose -f docker-compose-simple.yml up -d

# Đợi 15 giây

# 2. Push stream AAC
scripts\push-stream.bat C:\Users\ADMIN\Downloads\video.mp4

# 3. Test
scripts\test-edge-webrtc.bat

# 4. Play WebRTC từ EDGE (Production)
ws://localhost:4333/app/stream
```

---

## 🏗️ Kiến Trúc

```
ffmpeg (AAC) ──RTMP──> Origin (transcode) ──OVT(Opus)──> Edge ──WebRTC──> Viewers
     :1935               :9000                              :4333
                    AAC → Opus                         Opus → Viewers
```

**Origin:** Ingestion + Transcode
**Edge:** Distribution (scalable)

---

## ⚡ Lệnh Nhanh

### Push Stream
```bash
ffmpeg -re -stream_loop -1 -i video.mp4 ^
       -c:v libx264 -preset veryfast -tune zerolatency ^
       -c:a aac -b:a 128k ^
       -f flv rtmp://localhost:1935/app/stream
```

### Kiểm Tra

```bash
# Origin output (phải là Opus)
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:8081/v1/vhosts/default/apps/app/streams/stream | jq ".response.output.tracks"

# Trigger Edge pull
curl http://localhost:9080/app/stream/llhls.m3u8

# Edge input (phải là Opus)
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:9081/v1/vhosts/default/apps/app/streams/stream | jq ".response.input.tracks"
```

---

## 🎮 Play URLs

### WebRTC (Production - from Edge)
```
ws://localhost:4333/app/stream  ← PRODUCTION (Edge serve viewers)
```

### LLHLS (from Edge)
```
http://localhost:9080/app/stream/llhls.m3u8
```

### Test từ Origin (Optional)
```
ws://localhost:3333/app/stream  (Chỉ dùng test Origin)
```

---

## 🎯 OvenPlayer

**URL:** https://demo.ovenplayer.com/

**Sources:**
```json
[
  {
    "type": "webrtc",
    "file": "ws://localhost:4333/app/stream"
  }
]
```

---

## ❗ QUAN TRỌNG

### ✅ ĐÚNG
- Push AAC qua RTMP → Origin transcode Opus
- Origin OVT serve Opus
- Edge pull Opus → serve WebRTC cho viewers
- Play từ Edge: `ws://localhost:4333/app/stream`

### ❌ SAI
- ~~Play từ Origin~~ (Origin chỉ cho Edge, không cho viewers!)
- ~~Origin serve AAC qua OVT~~ (Edge WebRTC không play được!)

---

## 🔍 Troubleshooting

### Edge không có stream?
```bash
# Check OVT logs
docker logs ome-origin --tail 50 | grep -i ovt
docker logs ome-edge --tail 50 | grep -i ovt

# Trigger Edge pull
curl http://localhost:9080/app/stream/llhls.m3u8
```

### WebRTC không play?
1. Verify Origin output Opus:
   ```bash
   curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:8081/v1/.../stream | jq .response.output
   ```
2. Verify Edge input Opus:
   ```bash
   curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:9081/v1/.../stream | jq .response.input
   ```
3. Check URL đúng: `ws://localhost:4333/app/stream` (port 4333, NOT 3333)

---

## 📚 Tài Liệu Đầy Đủ

- **PRODUCTION-ARCHITECTURE.md** - Giải thích chi tiết production architecture
- **scripts/test-edge-webrtc.bat** - Script test tự động
- **origin/config/Server.xml** - Config Origin serve Opus qua OVT

---

## 🎓 Flow

```
Input: AAC (RTMP)
  ↓
Origin: Transcode AAC → Opus (profile: webrtc)
  ↓
OVT: Serve Opus (port 9000)
  ↓
Edge: Pull Opus
  ↓
WebRTC: Serve Opus (port 4333)
  ↓
Viewers: Play OK ✅
```

**Origin transcode + Edge distribute = Production-ready!** 🚀
