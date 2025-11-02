# ✅ GIẢI PHÁP CUỐI CÙNG - Origin-Edge WebRTC

## 🎯 Vấn Đề Đã Phát Hiện

### Lỗi Ban Đầu
User thử push Opus qua RTMP nhưng gặp lỗi:
```
[ERROR] Provider | stream.cpp:222 | The packet type must be specified.
```

### Nguyên Nhân
**RTMP không hỗ trợ Opus codec!**

RTMP chỉ hỗ trợ:
- ✅ AAC audio
- ✅ MP3 audio
- ✅ Speex audio
- ❌ Opus audio (KHÔNG hỗ trợ!)

Nhưng WebRTC yêu cầu:
- ✅ Opus audio
- ❌ AAC audio (KHÔNG hỗ trợ!)

**Mâu thuẫn:** RTMP input không thể trực tiếp dùng cho WebRTC output!

---

## ✅ GIẢI PHÁP - Dùng OutputProfile Transcode

Origin đã có sẵn **OutputProfile "webrtc"** (origin/config/Server.xml:96-111):

```xml
<OutputProfile>
    <Name>webrtc</Name>
    <OutputStreamName>${OriginStreamName}_webrtc</OutputStreamName>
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
```

### Cách Hoạt Động

1. **Input:** Push AAC qua RTMP (RTMP hỗ trợ AAC)
2. **Origin xử lý:**
   - Profile "bypass" → Tạo stream `stream` (AAC) cho LLHLS
   - Profile "webrtc" → Tạo stream `stream_webrtc` (Opus) cho WebRTC
3. **Output:** 2 streams với codec khác nhau

```
┌─────────┐    AAC     ┌────────────────────────────┐
│  ffmpeg │ ─────────> │ Origin                     │
└─────────┘   RTMP     │                            │
              :1935    │ ┌────────────────────────┐ │   OVT    ┌──────┐
                       │ │ OutputProfile: bypass  │ │ ───────> │ Edge │
                       │ │ stream (AAC)           │ │          └──────┘
                       │ └────────────────────────┘ │             │
                       │                            │             │
                       │ ┌────────────────────────┐ │   OVT       │
                       │ │ OutputProfile: webrtc  │ │ ───────────>│
                       │ │ stream_webrtc (Opus)   │ │             │
                       │ └────────────────────────┘ │             ▼
                       └────────────────────────────┘        WebRTC Opus
```

---

## 🚀 HƯỚNG DẪN SỬ DỤNG

### Bước 1: Khởi động cluster

```bash
docker-compose -f docker-compose-simple.yml up -d
```

Đợi 15 giây để containers khởi động.

### Bước 2: Push stream với AAC

```bash
scripts\push-stream.bat C:\Users\ADMIN\Downloads\video.mp4
```

Hoặc lệnh ffmpeg trực tiếp:
```bash
ffmpeg -re -stream_loop -1 -i C:\Users\ADMIN\Downloads\video.mp4 ^
       -c:v libx264 -preset veryfast -tune zerolatency ^
       -c:a aac -b:a 128k ^
       -f flv rtmp://localhost:1935/app/stream
```

**Lưu ý:** Dùng AAC, KHÔNG dùng libopus!

### Bước 3: Chạy test

```bash
scripts\test-webrtc-transcode.bat
```

**Output mong đợi:**
```
[OK] Containers running
[OK] Origin has input stream
[OK] Input stream uses AAC (RTMP compatible)
[OK] Transcoded stream stream_webrtc exists
[OK] Transcoded stream has Opus audio - WebRTC compatible!
[OK] Edge pull triggered
[OK] Edge has transcoded stream

WEBRTC TRANSCODE IS READY!

Edge WebRTC: ws://localhost:4333/app/stream_webrtc
```

### Bước 4: Play WebRTC

#### Mở OvenPlayer:
https://demo.ovenplayer.com/

#### Sources JSON:
```json
[
  {
    "type": "webrtc",
    "file": "ws://localhost:4333/app/stream_webrtc"
  }
]
```

**Chú ý:** URL kết thúc bằng `stream_webrtc` (KHÔNG phải `stream`)!

#### Click Apply → Play ▶️

**Kết quả:** Video + Audio play mượt mà! ✅

---

## 📊 So Sánh 2 Streams

| Stream Name | Audio Codec | Protocols | URL |
|-------------|-------------|-----------|-----|
| `stream` | AAC | LLHLS | `http://localhost:9080/app/stream/llhls.m3u8` |
| `stream_webrtc` | Opus | WebRTC, LLHLS | `ws://localhost:4333/app/stream_webrtc` |

**Lưu ý:**
- LLHLS hỗ trợ cả AAC và Opus → Cả 2 streams đều play được
- WebRTC chỉ hỗ trợ Opus → Chỉ `stream_webrtc` play được

---

## 🔧 Kiểm Tra Streams Qua API

### Liệt kê tất cả streams trên Origin:
```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:8081/v1/vhosts/default/apps/app/streams | jq
```

**Expected:**
```json
{
  "message": "OK",
  "response": ["stream", "stream_webrtc"],
  "statusCode": 200
}
```

### Kiểm tra codec của stream gốc:
```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:8081/v1/vhosts/default/apps/app/streams/stream | jq ".response.input.tracks[] | select(.type==\"Audio\") | .audio.codec"
```

**Expected:** `"AAC"`

### Kiểm tra codec của stream đã transcode:
```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:8081/v1/vhosts/default/apps/app/streams/stream_webrtc | jq ".response.output.tracks[] | select(.type==\"Audio\") | .audio.codec"
```

**Expected:** `"Opus"`

---

## 🎓 Giải Thích Chi Tiết

### Tại Sao RTMP Không Hỗ Trợ Opus?

RTMP được Adobe phát triển năm 2002, trước khi Opus ra đời (2012).

RTMP spec (RTMP Message Format 1.0) định nghĩa audio codecs:
- 0 = Uncompressed
- 2 = MP3
- 10 = AAC
- 11 = Speex

Opus không có trong spec → RTMP không thể mang Opus audio.

### Tại Sao WebRTC Yêu Cầu Opus?

WebRTC spec (RFC 7874) quy định:
- **Mandatory:** Opus (RFC 6716)
- **Optional:** G.711, iLBC, iSAC

AAC không phải mandatory hoặc optional codec → WebRTC không hỗ trợ AAC.

### OutputProfile Giải Quyết Như Thế Nào?

Origin nhận AAC từ RTMP, sau đó:
1. Decode AAC → Raw PCM
2. Encode PCM → Opus (theo OutputProfile "webrtc")
3. Tạo stream mới `stream_webrtc` với Opus audio
4. Serve qua OVT Publisher cho Edge
5. Edge pull và serve qua WebRTC Publisher

**CPU Usage:** Transcoding audio AAC→Opus ít tốn CPU hơn video transcoding.

---

## 🔍 Troubleshooting

### Vấn đề 1: Không thấy stream_webrtc

**Check Origin logs:**
```bash
docker logs ome-origin --tail 100 | grep -i profile
```

**Expected:**
```
Created output stream: stream_webrtc by OutputProfile(webrtc)
```

**Nếu không thấy:**
- Kiểm tra OutputProfile có enabled không
- Kiểm tra input stream đã tồn tại chưa
- Restart Origin container

### Vấn đề 2: Edge không pull được stream_webrtc

**Check Edge logs:**
```bash
docker logs ome-edge --tail 50 | grep stream_webrtc
```

**Expected:**
```
OVTProvider Application has started to play stream : ovt://origin:9000/app/stream_webrtc
```

**Nếu lỗi "There is no such stream":**
- Trigger Edge pull: `curl http://localhost:9080/app/stream_webrtc/llhls.m3u8`
- Verify Origin có stream_webrtc: Check API ở Bước 3

### Vấn đề 3: WebRTC connect nhưng không có audio

**Check output tracks:**
```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:9081/v1/vhosts/default/apps/app/streams/stream_webrtc | jq ".response.output.tracks"
```

**Expected:** Phải thấy track Audio với codec "Opus"

**Nếu không:**
- Stream_webrtc chưa được transcode đúng
- Check Origin OutputProfile configuration
- Restart Origin và push lại stream

---

## 📋 Checklist Hoàn Chỉnh

- [ ] Containers đang chạy: `docker ps | grep ome`
- [ ] Push stream với **AAC audio**: `scripts\push-stream.bat`
- [ ] Origin có 2 streams: `stream` và `stream_webrtc`
- [ ] Stream gốc có AAC: `curl ... /streams/stream | jq codec`
- [ ] Stream transcode có Opus: `curl ... /streams/stream_webrtc | jq codec`
- [ ] Edge pull stream_webrtc: `curl llhls.m3u8` → trigger
- [ ] Edge có stream_webrtc: `curl ... /v1/.../streams`
- [ ] WebRTC URL đúng: `ws://localhost:4333/app/stream_webrtc`
- [ ] OvenPlayer play thành công ✅

---

## 📚 Files Quan Trọng

### 1. scripts/push-stream.bat (MỚI)
Push AAC audio qua RTMP - Origin tự transcode sang Opus

### 2. scripts/test-webrtc-transcode.bat (MỚI)
Test tự động kiểm tra cả input và output streams

### 3. origin/config/Server.xml
Không cần sửa - đã có OutputProfile "webrtc" sẵn!

### 4. edge/config/Server.xml
Không cần sửa - Edge pull cả 2 streams từ Origin qua OVT

---

## 🎯 Tóm Tắt 1 Dòng

**Push AAC qua RTMP → Origin transcode sang Opus → Play `ws://localhost:4333/app/stream_webrtc` ✅**

---

## ✅ Ưu Điểm Giải Pháp Này

1. ✅ **Tương thích RTMP:** Dùng AAC - codec chuẩn của RTMP
2. ✅ **Tự động:** Origin tự transcode, không cần can thiệp
3. ✅ **Linh hoạt:** Có cả AAC (LLHLS) và Opus (WebRTC)
4. ✅ **Đúng chuẩn:** Opus là mandatory codec cho WebRTC
5. ✅ **Không sửa config:** OutputProfile đã có sẵn!

---

**Edge sẽ hoạt động hoàn hảo với stream_webrtc!** 🚀
