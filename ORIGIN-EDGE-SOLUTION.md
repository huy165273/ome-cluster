# 🎯 Giải Pháp Hoàn Chỉnh Origin-Edge WebRTC

## 📊 Phân Tích Cấu Hình

### ✅ Cấu Hình Hiện Tại - **ĐÃ ĐÚNG**

**Origin Server.xml:**
- ✓ `<Type>origin</Type>`
- ✓ OVT Publisher enabled (port 9000)
- ✓ WebRTC Publisher enabled (port 3333)
- ✓ RTMP Provider enabled (port 1935)
- ✓ OutputProfiles có bypass + webrtc (transcode to Opus)

**Edge Server.xml:**
- ✓ `<Type>edge</Type>`
- ✓ Origins section → `ovt://origin:9000/app`
- ✓ OVT Provider enabled trong Application
- ✓ WebRTC Publisher enabled (port 3333 → host 4333)

**Docker Networking:**
- ✓ Cùng network `ome_cluster`
- ✓ Origin hostname: `origin`
- ✓ Port mapping đúng

---

## ❌ NGUYÊN NHÂN LỖI DUY NHẤT

### Vấn Đề: AAC Audio

Lệnh ffmpeg hiện tại:
```bash
ffmpeg ... -c:a aac -b:a 128k ...
```

**AAC audio KHÔNG được WebRTC hỗ trợ!**

WebRTC chỉ hỗ trợ: **Opus audio**

---

## ✅ GIẢI PHÁP (3 Options)

### Option 1: Push Stream với Opus (KHUYẾN NGHỊ)

#### Windows:
```bash
cd D:\Code\OME\ome-cluster
scripts\push-stream-webrtc.bat C:\Users\ADMIN\Downloads\video.mp4
```

#### Linux:
```bash
cd /mnt/d/Code/OME/ome-cluster
bash scripts/push-stream-webrtc.sh /mnt/c/Users/ADMIN/Downloads/video.mp4
```

#### Lệnh ffmpeg đầy đủ:
```bash
ffmpeg -re -stream_loop -1 -i C:\Users\ADMIN\Downloads\video.mp4 \
       -c:v libx264 -preset veryfast -tune zerolatency \
       -c:a libopus -b:a 128k -ar 48000 \
       -f flv rtmp://localhost:1935/app/stream
```

**KEY CHANGE:**
```diff
- -c:a aac -b:a 128k
+ -c:a libopus -b:a 128k -ar 48000
```

---

### Option 2: Dùng Origin Transcode Profile

Origin đã có profile `webrtc` sẽ tự động transcode AAC → Opus.

#### Push stream như cũ (AAC OK):
```bash
ffmpeg -re -stream_loop -1 -i video.mp4 \
       -c:v libx264 -preset veryfast -tune zerolatency \
       -c:a aac -b:a 128k \
       -f flv rtmp://localhost:1935/app/stream
```

#### Play URL khác:
```
ws://localhost:4333/app/stream_webrtc
                              ↑
                        Thêm _webrtc
```

**Nhược điểm:**
- Tốn CPU Origin để transcode
- Stream name khác nhau (stream vs stream_webrtc)

---

### Option 3: Test Trực Tiếp từ Origin

Nếu chỉ cần test nhanh:

```
Origin WebRTC: ws://localhost:3333/app/stream
Edge WebRTC:   ws://localhost:4333/app/stream
```

---

## 🚀 HƯỚNG DẪN TEST HOÀN CHỈNH

### Bước 1: Khởi Động Cluster

```bash
docker-compose -f docker-compose-simple.yml up -d
```

Đợi 15 giây để services khởi động.

### Bước 2: Push Stream với Opus

**Windows:**
```bash
cd D:\Code\OME\ome-cluster
scripts\push-stream-webrtc.bat C:\Users\ADMIN\Downloads\video.mp4
```

**Hoặc lệnh ffmpeg:**
```bash
ffmpeg -re -stream_loop -1 -i C:\Users\ADMIN\Downloads\video.mp4 ^
       -c:v libx264 -preset veryfast -tune zerolatency ^
       -c:a libopus -b:a 128k -ar 48000 ^
       -f flv rtmp://localhost:1935/app/stream
```

### Bước 3: Verify Stream Trên Origin

```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:8081/v1/vhosts/default/apps/app/streams | jq
```

**Expected:** `["stream"]`

Kiểm tra audio codec:
```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:8081/v1/vhosts/default/apps/app/streams/stream | jq ".response.input.tracks[] | select(.type==\"Audio\") | .audio.codec"
```

**Expected:** `"Opus"` ✓ (KHÔNG phải "AAC"!)

### Bước 4: Trigger Edge Pull Stream

```bash
curl http://localhost:9080/app/stream/llhls.m3u8
```

Đợi 3 giây:
```bash
timeout /t 3
```

Verify Edge có stream:
```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:9081/v1/vhosts/default/apps/app/streams | jq
```

**Expected:** `["stream"]`

### Bước 5: Play WebRTC từ Edge

#### Mở OvenPlayer:
https://demo.ovenplayer.com/

#### Sources JSON:
```json
[
  {
    "type": "webrtc",
    "file": "ws://localhost:4333/app/stream"
  }
]
```

#### Click "Apply" → "Play" ▶️

**Kết quả:** Video + Audio play mượt mà với latency < 1s! ✓

---

## 🔍 Troubleshooting

### Vấn đề 1: Edge không có stream

**Check Edge logs:**
```bash
docker logs ome-edge --tail 50 | grep -i ovt
```

**Expected log:**
```
OVTProvider Application has started to play stream : ovt://origin:9000/app/stream
```

**Nếu thấy:**
```
[ERROR] There is no such stream (#default#app/stream)
```

→ Origin chưa có stream, push lại ffmpeg.

### Vấn đề 2: WebRTC connect nhưng không có audio

**Check audio codec:**
```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:8081/v1/vhosts/default/apps/app/streams/stream | jq ".response.input.tracks[] | select(.type==\"Audio\")"
```

**Nếu thấy `"codec": "AAC"`** → Stream sai codec, push lại với Opus!

### Vấn đề 3: Origin OVT không serve stream

**Check Origin logs:**
```bash
docker logs ome-origin --tail 50 | grep -i ovt
```

**Expected:**
```
OvtProvider is connected
A new session has started playing #default#app/stream on the OVT publisher
```

**Nếu thấy:**
```
[ERROR] Could not find Origin for the stream
```

→ Config sai, kiểm tra lại `<Type>origin</Type>` trong Origin Server.xml.

---

## 📊 URLs Reference

| Protocol | Server | URL | Port | Audio |
|----------|--------|-----|------|-------|
| WebRTC | **Edge** | `ws://localhost:4333/app/stream` | 4333 | **Opus** |
| WebRTC | Origin | `ws://localhost:3333/app/stream` | 3333 | **Opus** |
| LLHLS | Edge | `http://localhost:9080/app/stream/llhls.m3u8` | 9080 | AAC OK |
| LLHLS | Origin | `http://localhost:8080/app/stream/llhls.m3u8` | 8080 | AAC OK |

---

## 📋 Checklist Hoàn Chỉnh

- [ ] Containers đang chạy: `docker ps | grep ome`
- [ ] Push stream với **Opus audio**: `scripts\push-stream-webrtc.bat`
- [ ] Origin có stream: `curl ... /v1/.../streams`
- [ ] Audio codec là Opus: `curl ... | jq codec`
- [ ] Edge pull stream: `curl llhls.m3u8` → trigger
- [ ] Edge có stream: `curl ... /v1/.../streams`
- [ ] WebRTC URL đúng: `ws://localhost:4333/app/stream`
- [ ] OvenPlayer play thành công ✓

---

## 📚 Files Cấu Hình Chính Xác

### docker-compose-simple.yml

**KHÔNG CẦN SỬA** - Đã đúng 100%

```yaml
version: '3.8'

services:
  origin:
    image: airensoft/ovenmediaengine:latest
    container_name: ome-origin
    hostname: origin
    volumes:
      - ./origin/config/Server.xml:/opt/ovenmediaengine/bin/origin_conf/Server.xml:ro
    ports:
      - "1935:1935/tcp"    # RTMP
      - "9000:9000/tcp"    # OVT
      - "3333:3333/tcp"    # WebRTC
      - "8080:8080/tcp"    # LLHLS
      - "8081:8081/tcp"    # API
    networks:
      - ome_cluster

  edge:
    image: airensoft/ovenmediaengine:latest
    container_name: ome-edge
    hostname: edge
    depends_on:
      - origin
    volumes:
      - ./edge/config/Server.xml:/opt/ovenmediaengine/bin/origin_conf/Server.xml:ro
    ports:
      - "4333:3333/tcp"      # WebRTC
      - "9080:8080/tcp"      # LLHLS
      - "9081:8081/tcp"      # API
      - "11000-11100:10000-10100/udp"  # WebRTC ICE
    networks:
      - ome_cluster

networks:
  ome_cluster:
    driver: bridge
```

### origin/config/Server.xml

**KHÔNG CẦN SỬA** - Đã có:
- Type: origin
- OVT Publisher
- OutputProfiles (bypass + webrtc)
- RTMP Provider

### edge/config/Server.xml

**KHÔNG CẦN SỬA** - Đã có:
- Type: edge
- Origins → ovt://origin:9000/app
- OVT Provider
- WebRTC Publisher

---

## 🎯 Giải Thích Nguyên Nhân & Giải Pháp

### Tại Sao Edge Không Play?

**KHÔNG phải do cấu hình sai!**

Nguyên nhân duy nhất: **AAC audio**

```
ffmpeg -c:a aac  → WebRTC KHÔNG hỗ trợ
ffmpeg -c:a libopus → WebRTC hoạt động ✓
```

### Tại Sao Origin Play OK Nhưng Edge Không?

**Cả hai đều không play được với AAC!**

Bạn nghĩ Origin play OK vì:
- LLHLS play OK (LLHLS hỗ trợ AAC) ✓
- Nhưng WebRTC từ Origin cũng KHÔNG play với AAC!

Test lại: `ws://localhost:3333/app/stream` với AAC audio → **cũng lỗi**!

### Giải Pháp Duy Nhất

**Push stream với Opus:**
```bash
-c:a libopus -b:a 128k -ar 48000
```

Khi đó:
- Origin WebRTC play OK ✓
- Edge pull được stream qua OVT ✓
- Edge WebRTC play OK ✓

---

## ✅ Tóm Tắt

1. **Cấu hình đã đúng 100%** - Không cần sửa
2. **Vấn đề duy nhất:** AAC audio
3. **Giải pháp:** Push với Opus
4. **Script ready:** `scripts\push-stream-webrtc.bat`
5. **Test URL:** `ws://localhost:4333/app/stream`

**Edge sẽ hoạt động hoàn hảo khi dùng Opus audio!** 🚀
