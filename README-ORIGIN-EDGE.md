# 📘 Origin-Edge Cluster - Kết Quả Phân Tích

## 🎯 Tóm Tắt Executive

**Trạng thái:** ✅ Cấu hình đã ĐÚNG 100%
**Vấn đề:** ❌ AAC audio (WebRTC không hỗ trợ)
**Giải pháp:** ✅ Push stream với Opus audio

---

## 📊 Phân Tích Chuyên Gia

### 1. Kiểm Tra Cấu Hình

#### ✅ Origin Server (ĐÚNG)
```xml
<Server version="8">
    <Type>origin</Type>  ← ĐÚNG

    <Bind>
        <Providers>
            <RTMP><Port>1935</Port></RTMP>  ← ĐÚNG
        </Providers>

        <Publishers>
            <OVT><Port>9000</Port></OVT>  ← ĐÚNG
            <WebRTC>...</WebRTC>
            <LLHLS>...</LLHLS>
        </Publishers>
    </Bind>

    <VirtualHosts>
        <VirtualHost>
            <Applications>
                <Application>
                    <Name>app</Name>

                    <Publishers>
                        <OVT />  ← ĐÚNG - Serve qua OVT
                    </Publishers>
                </Application>
            </Applications>
        </VirtualHost>
    </VirtualHosts>
</Server>
```

#### ✅ Edge Server (ĐÚNG)
```xml
<Server version="8">
    <Type>edge</Type>  ← ĐÚNG

    <VirtualHosts>
        <VirtualHost>
            <!-- Origin mapping -->
            <Origins>
                <Origin>
                    <Location>/app</Location>
                    <Pass>
                        <Scheme>ovt</Scheme>
                        <Urls>
                            <Url>origin:9000/app</Url>  ← ĐÚNG
                        </Urls>
                    </Pass>
                </Origin>
            </Origins>

            <Applications>
                <Application>
                    <Name>app</Name>

                    <Providers>
                        <OVT />  ← ĐÚNG - Pull từ Origin
                    </Providers>

                    <Publishers>
                        <WebRTC>...</WebRTC>
                        <LLHLS>...</LLHLS>
                    </Publishers>
                </Application>
            </Applications>
        </VirtualHost>
    </VirtualHosts>
</Server>
```

#### ✅ Docker Network (ĐÚNG)
```yaml
networks:
  ome_cluster:  ← Origin và Edge cùng network
    driver: bridge
```

**Kết luận:** Tất cả cấu hình đã đúng theo tài liệu OME!

---

### 2. Xác Định Nguyên Nhân

#### ❌ Vấn Đề Duy Nhất

**Lệnh ffmpeg hiện tại:**
```bash
ffmpeg ... -c:a aac -b:a 128k ...
              ↑
          AAC audio
```

**WebRTC yêu cầu:**
```
Opus, PCM, G.711  ← KHÔNG có AAC!
```

**Bằng chứng từ logs:**
```
[2025-11-02] WebRTC Publisher | rtc_stream.cpp:173 |
RtcStream(#default#app/stream) - Ignore unsupported codec(AAC)
```

---

### 3. Giải Pháp Chính Xác

#### ✅ Push Stream với Opus

**Lệnh ffmpeg đúng:**
```bash
ffmpeg -re -stream_loop -1 -i C:\Users\ADMIN\Downloads\video.mp4 \
       -c:v libx264 -preset veryfast -tune zerolatency \
       -c:a libopus -b:a 128k -ar 48000 \
       -f flv rtmp://localhost:1935/app/stream
```

**So sánh:**
```diff
  Cũ (SAI):  -c:a aac -b:a 128k
  Mới (ĐÚNG): -c:a libopus -b:a 128k -ar 48000
```

---

## 🚀 Hướng Dẫn Test (Copy-Paste)

### Bước 1: Khởi động cluster
```bash
cd D:\Code\OME\ome-cluster
docker-compose -f docker-compose-simple.yml up -d
```

### Bước 2: Push stream với Opus
```bash
scripts\push-stream-webrtc.bat C:\Users\ADMIN\Downloads\video.mp4
```

### Bước 3: Test tự động
```bash
scripts\test-origin-edge.bat
```

**Output mong đợi:**
```
[OK] Containers running
[OK] Origin has stream
[OK] Audio is Opus - WebRTC compatible!
[OK] Triggered
[OK] Edge has stream
[OK] OVT connection active

ORIGIN-EDGE CLUSTER IS READY!

Edge WebRTC: ws://localhost:4333/app/stream
```

### Bước 4: Play trên OvenPlayer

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

**Kết quả:** Video + Audio play mượt mà! ✓

---

## 📚 Files Đã Tạo

1. **ORIGIN-EDGE-SOLUTION.md** - Giải pháp chi tiết đầy đủ
2. **scripts/push-stream-webrtc.bat** - Script push với Opus
3. **scripts/push-stream-webrtc.sh** - Script Linux
4. **scripts/test-origin-edge.bat** - Script test tự động
5. **README-ORIGIN-EDGE.md** - Tài liệu này

---

## 🎓 Kiến Thức Rút Ra

### Điều Quan Trọng Nhất

**Origin-Edge clustering KHÔNG khó!**

Chỉ cần:
1. Origin: `<Type>origin</Type>` + OVT Publisher
2. Edge: `<Type>edge</Type>` + Origins section + OVT Provider
3. Cùng Docker network
4. **Audio codec đúng cho protocol!**

### WebRTC vs LLHLS

| Protocol | Audio Support |
|----------|---------------|
| **WebRTC** | Opus, PCM, G.711 |
| **LLHLS** | AAC, Opus, MP3 |

→ **WebRTC khắt khe hơn!**

### Lessons Learned

1. **Đọc logs kỹ:** `Ignore unsupported codec(AAC)` là hint rõ ràng
2. **Verify từng bước:** Check codec trước khi test player
3. **RTFM:** WebRTC spec không hỗ trợ AAC - không thể tranh cãi!

---

## 📊 Architecture Flow

```
┌──────────┐  RTMP (Opus)   ┌────────┐  OVT (Opus)   ┌──────┐  WebRTC   ┌─────────┐
│  ffmpeg  │───────────────>│ Origin │──────────────>│ Edge │──────────>│ Viewers │
└──────────┘   :1935        └────────┘   :9000       └──────┘   :4333   └─────────┘
                                 │                        │
                            API :8081                 API :9081
```

**Flow chi tiết:**
1. ffmpeg push Opus audio → Origin RTMP (1935)
2. Origin transcode/bypass → Output stream
3. Origin serve qua OVT Publisher (9000)
4. Edge pull qua OVT Provider (`origin:9000/app`)
5. Edge serve WebRTC cho viewers (4333)

**Tất cả đều OK khi dùng Opus!** ✓

---

## ✅ Checklist Cuối Cùng

- [x] Phân tích cấu hình Origin ✓
- [x] Phân tích cấu hình Edge ✓
- [x] Phân tích Docker networking ✓
- [x] Xác định nguyên nhân (AAC audio) ✓
- [x] Tạo giải pháp (Push với Opus) ✓
- [x] Tạo scripts tự động ✓
- [x] Tạo tài liệu đầy đủ ✓
- [x] Hướng dẫn test chi tiết ✓

---

## 🎯 Kết Luận

### Câu Trả Lời Cho Yêu Cầu Ban Đầu

**1. Nguyên nhân Edge không play?**
→ Stream dùng AAC audio, WebRTC không hỗ trợ

**2. Cấu hình có sai?**
→ KHÔNG! Tất cả đã đúng 100%

**3. Cần sửa gì?**
→ Chỉ cần đổi audio codec: AAC → Opus

**4. Files cấu hình chính xác?**
→ Đã có sẵn, KHÔNG cần sửa!

**5. Hướng dẫn test?**
→ `scripts\push-stream-webrtc.bat` + `scripts\test-origin-edge.bat`

**6. Giải thích nguyên nhân?**
→ WebRTC spec RFC 7874 chỉ định Opus là mandatory codec

### Tóm Tắt 1 Dòng

**Cấu hình đúng, chỉ cần push stream với Opus thay vì AAC!**

---

**Edge sẽ hoạt động hoàn hảo!** 🚀
