# 🚀 PRODUCTION ARCHITECTURE - Origin-Edge WebRTC

## 🎯 YÊU CẦU

**Kiến trúc Production:**
- **Origin**: Chỉ ingestion + transcode (1 server)
- **Edge**: Distribution cho viewers (nhiều servers, hàng trăm nghìn viewers)
- **Viewers**: Play WebRTC từ Edge (`ws://localhost:4333/app/stream`)

---

## ✅ GIẢI PHÁP CUỐI CÙNG

### Vấn Đề & Giải Pháp

**Vấn đề:**
- RTMP input chỉ hỗ trợ AAC
- WebRTC chỉ hỗ trợ Opus
- Edge không thể transcode (Edge mode chỉ relay)

**Giải pháp:**
```
Origin transcode AAC → Opus → Serve qua OVT
   ↓
Edge pull Opus qua OVT
   ↓
Edge serve Opus cho WebRTC viewers ✓
```

---

## 🏗️ KIẾN TRÚC

### Flow Diagram

```
┌──────────┐  AAC   ┌─────────────────────┐  Opus  ┌──────────────────┐  WebRTC  ┌──────────┐
│  ffmpeg  │ ─────> │ Origin              │ ─────> │ Edge             │ ───────> │ Viewers  │
└──────────┘  RTMP  │                     │  OVT   │                  │          └──────────┘
    :1935           │ - Nhận RTMP (AAC)   │ :9000  │ - Pull Opus      │  :4333
                    │ - Transcode → Opus  │        │ - Serve WebRTC   │
                    │ - Serve qua OVT     │        │ - Serve LLHLS    │
                    └─────────────────────┘        └──────────────────┘
```

### Roles

**Origin Server:**
- ✅ Nhận RTMP input (AAC) từ ffmpeg
- ✅ Transcode AAC → Opus (profile: webrtc)
- ✅ Serve Opus qua OVT Publisher (port 9000)
- ❌ KHÔNG serve trực tiếp cho viewers (chỉ cho Edge)

**Edge Server:**
- ✅ Pull Opus từ Origin qua OVT (port 9000)
- ✅ Relay Opus cho WebRTC viewers (port 4333)
- ✅ Relay Opus cho LLHLS viewers (port 9080)
- ✅ Scale horizontally (thêm nhiều Edge servers)

---

## 🔧 CẤU HÌNH

### Origin: origin/config/Server.xml

**OutputProfiles:**

```xml
<OutputProfiles>
    <!-- Profile webrtc: Transcode AAC → Opus -->
    <OutputProfile>
        <Name>webrtc</Name>
        <OutputStreamName>${OriginStreamName}</OutputStreamName>
        <Encodes>
            <Audio>
                <Codec>opus</Codec>
                <Bitrate>128000</Bitrate>
                <Samplerate>48000</Samplerate>
                <Channel>2</Channel>
            </Audio>
            <Video>
                <Bypass>true</Bypass>
            </Video>
        </Encodes>
    </OutputProfile>
</OutputProfiles>
```

**Publishers (TẤT CẢ dùng webrtc profile = Opus):**

```xml
<Publishers>
    <!-- OVT: Serve Opus cho Edge -->
    <OVT>
        <OutputProfiles>webrtc</OutputProfiles>
    </OVT>

    <!-- WebRTC: Optional - cho test Origin -->
    <WebRTC>
        <Timeout>30000</Timeout>
        <OutputProfiles>webrtc</OutputProfiles>
    </WebRTC>

    <!-- LLHLS: Optional - cho test Origin -->
    <LLHLS>
        <ChunkDuration>0.5</ChunkDuration>
        <SegmentDuration>6</SegmentDuration>
        <SegmentCount>10</SegmentCount>
        <OutputProfiles>webrtc</OutputProfiles>
    </LLHLS>
</Publishers>
```

**Giải thích:**
- OVT dùng `webrtc` profile → Serve **Opus** cho Edge
- Edge pull Opus → Edge WebRTC serve Opus → Viewers OK ✓

### Edge: edge/config/Server.xml

**KHÔNG CẦN SỬA GÌ!**

Edge chỉ cần:
- Pull từ Origin qua OVT Provider
- Relay cho viewers qua Publishers

```xml
<Application>
    <Name>app</Name>
    <Type>live</Type>

    <!-- Pull từ Origin -->
    <Providers>
        <OVT />
    </Providers>

    <!-- Serve cho viewers -->
    <Publishers>
        <WebRTC>...</WebRTC>
        <LLHLS>...</LLHLS>
    </Publishers>
</Application>
```

---

## 🚀 HƯỚNG DẪN TEST

### Bước 1: Restart Containers

```bash
cd D:\Code\OME\ome-cluster
docker-compose -f docker-compose-simple.yml down
docker-compose -f docker-compose-simple.yml up -d
```

Đợi 15 giây.

### Bước 2: Push Stream AAC

```bash
scripts\push-stream.bat C:\Users\ADMIN\Downloads\video.mp4
```

Hoặc lệnh ffmpeg:
```bash
ffmpeg -re -stream_loop -1 -i C:\Users\ADMIN\Downloads\video.mp4 ^
       -c:v libx264 -preset veryfast -tune zerolatency ^
       -c:a aac -b:a 128k ^
       -f flv rtmp://localhost:1935/app/stream
```

**Lưu ý:** Push AAC, Origin sẽ tự transcode sang Opus!

### Bước 3: Test Tự Động

```bash
scripts\test-edge-webrtc.bat
```

**Output mong đợi:**
```
[OK] Containers running
[OK] Origin has stream
[OK] Origin has output stream
[OK] Edge pull triggered
[OK] Edge has stream
[OK] Edge has Opus input from Origin
[OK] OVT connection active

PRODUCTION ARCHITECTURE READY!

Edge WebRTC: ws://localhost:4333/app/stream
```

### Bước 4: Verify Manual

#### Check Origin output (phải là Opus):

```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:8081/v1/vhosts/default/apps/app/streams/stream | jq ".response.output.tracks[] | select(.type==\"Audio\") | .audio.codec"
```

**Expected:** `"Opus"` ✓

#### Trigger Edge pull:

```bash
curl http://localhost:9080/app/stream/llhls.m3u8
timeout /t 5
```

#### Check Edge input (phải là Opus từ Origin):

```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:9081/v1/vhosts/default/apps/app/streams/stream | jq ".response.input.tracks[] | select(.type==\"Audio\") | .audio.codec"
```

**Expected:** `"Opus"` ✓

### Bước 5: Play WebRTC từ Edge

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

**Kết quả:** Video + Audio play hoàn hảo từ Edge! ✅

---

## 📊 VERIFY

### Check Flow

```bash
# 1. Origin có stream với Opus output
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:8081/v1/vhosts/default/apps/app/streams/stream | jq ".response.output"

# 2. Edge có stream với Opus input
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:9081/v1/vhosts/default/apps/app/streams/stream | jq ".response.input"

# 3. OVT logs trên Origin
docker logs ome-origin --tail 50 | grep -i ovt

# 4. Edge logs
docker logs ome-edge --tail 50 | grep -i ovt
```

**Expected OVT logs:**
```
# Origin:
OvtProvider is connected
A new session has started playing #default#app/stream on the OVT publisher

# Edge:
OVTProvider Application has started to play stream : ovt://origin:9000/app/stream
```

---

## 🎓 GIẢI THÍCH CHI TIẾT

### Tại Sao Edge Phải Pull Opus?

**WebRTC Requirements:**
- WebRTC PHẢI có Opus audio (RFC 7874)
- AAC KHÔNG được WebRTC hỗ trợ
- Edge không thể transcode (Edge mode chỉ relay)

**→ Edge phải pull Opus từ Origin!**

### Tại Sao KHÔNG Thể Pull AAC?

**Nếu Origin OVT serve AAC:**
```
Origin OVT (AAC) → Edge pull AAC → Edge WebRTC (AAC)
                                        ↓
                                    ERROR: AAC not compatible!
```

**→ Edge WebRTC không play được!**

### Tại Sao PHẢI Origin Transcode?

**Các options:**

1. **ffmpeg push Opus qua RTMP?**
   - ❌ RTMP không hỗ trợ Opus!

2. **Edge transcode AAC → Opus?**
   - ❌ Edge mode không hỗ trợ transcode!

3. **Origin transcode AAC → Opus → Edge pull Opus?**
   - ✅ DUY NHẤT giải pháp khả thi!

### LLHLS Có Bị Ảnh Hưởng?

**Không!** LLHLS hỗ trợ cả AAC và Opus:

```
Edge pull Opus từ Origin
   ↓
Edge LLHLS serve Opus → Viewers play OK ✓
```

**LLHLS spec hỗ trợ:**
- AAC ✓
- Opus ✓
- MP3 ✓

---

## ⚡ SCALING

### Thêm Edge Servers

**docker-compose.yml:**

```yaml
services:
  origin:
    # ... (1 Origin server)

  edge-01:
    container_name: ome-edge-01
    ports:
      - "4333:3333/tcp"  # WebRTC
      - "9080:8080/tcp"  # LLHLS
    # ...

  edge-02:
    container_name: ome-edge-02
    ports:
      - "5333:3333/tcp"  # WebRTC
      - "10080:8080/tcp" # LLHLS
    # ...

  edge-03:
    container_name: ome-edge-03
    ports:
      - "6333:3333/tcp"  # WebRTC
      - "11080:8080/tcp" # LLHLS
    # ...
```

**Viewers distribution:**
- Edge-01: `ws://your-ip:4333/app/stream`
- Edge-02: `ws://your-ip:5333/app/stream`
- Edge-03: `ws://your-ip:6333/app/stream`

**Load balancing:**
- Dùng Load Balancer (HAProxy, Nginx) ở trước Edges
- Hoặc CDN với multiple Edge endpoints

---

## 🔥 CPU USAGE

### Origin Server

**CPU Load:**
- Transcode AAC → Opus: **Medium**
- Video bypass (no transcode): **Low**
- Total: **Medium load**

**Optimization:**
- 1 Origin có thể handle nhiều Edge servers
- Edge chỉ relay, không tốn CPU Origin

### Edge Servers

**CPU Load:**
- Pull Opus từ Origin: **Very Low**
- Relay Opus cho viewers: **Low**
- No transcoding: **Very Low**

**Scaling:**
- 1 Edge có thể serve ~5,000-10,000 concurrent viewers
- Thêm Edge servers để scale horizontally

---

## 📋 CHECKLIST

- [x] Sửa Origin OVT serve Opus (webrtc profile)
- [x] Restart Origin và Edge
- [x] Push stream AAC → Origin transcode Opus
- [x] Edge pull Opus từ Origin
- [x] Edge serve WebRTC với Opus
- [x] Test play `ws://localhost:4333/app/stream`

---

## 🎯 TÓM TẮT

### Cấu Hình Cuối Cùng

**Origin:**
- Nhận AAC từ RTMP
- Transcode AAC → Opus (profile: webrtc)
- OVT Publisher serve Opus (port 9000)

**Edge:**
- Pull Opus từ Origin qua OVT (port 9000)
- Serve WebRTC Opus cho viewers (port 4333)

### URL Play

```
ws://localhost:4333/app/stream  (Edge WebRTC - Production)
```

### Tại Sao Hoạt Động?

```
AAC input → Origin transcode → Opus → OVT → Edge pull Opus → WebRTC Opus ✓
```

**Edge pull Opus từ Origin → WebRTC compatible → Works!** ✅

---

**Production Architecture: Origin (transcode) + Edge (distribute) = Scalable!** 🚀
