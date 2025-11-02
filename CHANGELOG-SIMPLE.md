
# Thay đổi cấu hình Origin-Edge Cluster

## Tổng quan

Đã tạo cấu hình **đơn giản và đúng chuẩn** cho Origin-Edge cluster với 2 containers theo tài liệu chính thức của OvenMediaEngine.

---

## Files đã tạo

1. **docker-compose-simple.yml** - Docker Compose cho 2 containers
2. **origin/config/Server-simple.xml** - Cấu hình Origin server
3. **edge/config/Server-simple.xml** - Cấu hình Edge server
4. **TEST-GUIDE.md** - Hướng dẫn test chi tiết

---

## Các thay đổi chính

### 1. Docker Compose (docker-compose-simple.yml)

**Thay đổi:**
- Đơn giản hóa từ nhiều containers xuống còn 2: `origin` và `edge`
- Loại bỏ gateway layer (nginx) - không cần thiết cho test
- Sử dụng hostname đơn giản: `origin` và `edge`
- Port mapping rõ ràng hơn

**Chi tiết ports:**

**Origin container:**
- 1935: RTMP input (ffmpeg push vào đây)
- 9000: OVT output (Edge pull từ đây)
- 3333/3334: WebRTC (optional - test trực tiếp)
- 8080: LLHLS (optional - test trực tiếp)
- 8081: API/Stats

**Edge container:**
- 4333/4334: WebRTC signalling (viewers kết nối)
- 11000-11100: WebRTC ICE (UDP - viewers)
- 9080: LLHLS (viewers)
- 9081: API/Stats

**Network:**
- Cùng bridge network `ome_cluster`
- Origin và Edge có thể giao tiếp qua hostname

---

### 2. Origin Server.xml

**Thay đổi chính:**

#### ✅ Đúng:
```xml
<Type>origin</Type>
```

#### ✅ Bind Providers - Nhận RTMP input:
```xml
<Providers>
    <RTMP>
        <Port>1935</Port>
    </RTMP>
</Providers>
```

#### ✅ Bind Publishers - Enable OVT để Edge pull:
```xml
<Publishers>
    <OVT>
        <Port>9000</Port>
    </OVT>
    <!-- WebRTC/LLHLS optional cho test trực tiếp -->
</Publishers>
```

#### ✅ Application "app" với bypass transcoding:
```xml
<Application>
    <Name>app</Name>
    <Type>live</Type>

    <OutputProfiles>
        <OutputProfile>
            <Name>bypass</Name>
            <!-- Không transcode - bypass để test nhanh -->
        </OutputProfile>
    </OutputProfiles>

    <Providers>
        <RTMP />
    </Providers>

    <Publishers>
        <OVT />  <!-- QUAN TRỌNG -->
        <WebRTC />
        <LLHLS />
    </Publishers>
</Application>
```

**Lý do thay đổi:**
- Application name đổi từ "live" → "app" theo yêu cầu
- Loại bỏ multiple transcoding profiles (1080p, 720p, 480p)
- Chỉ dùng bypass profile để không transcode (nhanh hơn, ít CPU hơn)
- Đảm bảo OVT Publisher được enable

---

### 3. Edge Server.xml - THAY ĐỔI QUAN TRỌNG NHẤT

**Vấn đề trong cấu hình cũ:**

❌ **SAI - Cấu hình cũ:**
```xml
<Bind>
    <Providers>
        <OVT>
            <Port>9000</Port>
        </OVT>
    </Providers>
</Bind>
```

**Giải thích tại sao SAI:**
- Edge **KHÔNG** nhận OVT input từ Provider
- Edge **CHỈ** pull stream từ Origin qua `<Origins>` section
- `<Providers><OVT>` là để nhận push input, nhưng Edge không nhận push
- Theo tài liệu OME: Edge sử dụng Origins section để pull, không phải Providers

✅ **ĐÚNG - Cấu hình mới:**
```xml
<Bind>
    <!-- KHÔNG có Providers/OVT -->
    <Publishers>
        <WebRTC>...</WebRTC>
        <LLHLS>...</LLHLS>
    </Publishers>
</Bind>
```

**Origins Configuration - Cấu hình pull từ Origin:**

✅ **ĐÚNG:**
```xml
<Origins>
    <Properties>
        <NoInputFailoverTimeout>3000</NoInputFailoverTimeout>
        <UnusedStreamDeletionTimeout>60000</UnusedStreamDeletionTimeout>
    </Properties>

    <Origin>
        <!-- Location: Path mà user request trên Edge -->
        <Location>/app</Location>

        <!-- Pass: Nơi pull stream từ Origin -->
        <Pass>
            <Scheme>ovt</Scheme>
            <Urls>
                <!-- origin:9000/app -->
                <!-- - origin: hostname của Origin container -->
                <!-- - 9000: OVT port của Origin -->
                <!-- - /app: application name trên Origin -->
                <Url>origin:9000/app</Url>
            </Urls>
        </Pass>
    </Origin>
</Origins>
```

**Giải thích Origins:**
- `<Location>/app</Location>`: Khi user request `ws://edge:3334/app/stream` trên Edge
- Edge sẽ pull từ `ovt://origin:9000/app/stream`
- Scheme `ovt` vì Origin là OvenMediaEngine
- URL format: `{hostname}:{port}/{app}`

**Application Configuration:**

✅ **ĐÚNG:**
```xml
<Application>
    <Name>app</Name>
    <Type>live</Type>

    <!-- KHÔNG có Providers section -->

    <Publishers>
        <WebRTC />
        <LLHLS />
    </Publishers>
</Application>
```

**Lý do:**
- Edge không có Providers vì stream được pull từ Origin
- Edge chỉ có Publishers để phục vụ viewers

---

## So sánh luồng dữ liệu

### Cấu hình cũ (SAI):
```
ffmpeg → Origin RTMP (1935)
         ↓
Origin → ??? Edge OVT Provider (9000) ???
         ↓
Edge → Viewers WebRTC/LLHLS
```
❌ Edge có OVT Provider nhưng không biết pull từ đâu vì thiếu Origins config hợp lệ

### Cấu hình mới (ĐÚNG):
```
ffmpeg → Origin RTMP (1935)
         ↓
Origin OVT Publisher (9000)
         ↓ (Edge pull qua Origins section)
Edge → Viewers WebRTC/LLHLS
```
✅ Rõ ràng: Edge pull từ Origin thông qua Origins configuration

---

## Cách hoạt động của Origin-Edge

### 1. Origin Server:
- **Nhận stream:** RTMP từ ffmpeg → port 1935
- **Xử lý:** Decode/Encode (hoặc bypass)
- **Publish:** Enable OVT Publisher trên port 9000
- **Chờ:** Edge sẽ kết nối vào port 9000 để pull stream

### 2. Edge Server:
- **Không nhận input trực tiếp**
- **Khi viewer request:** `ws://edge:4334/app/stream`
  1. Edge check application "app" có stream "stream" không
  2. Không có → Check Origins configuration
  3. Tìm thấy Origin rule: Location="/app" → Pull from "origin:9000/app"
  4. Kết nối đến Origin: `ovt://origin:9000/app/stream`
  5. Origin response với stream data qua OVT protocol
  6. Edge nhận stream và serve cho viewer qua WebRTC

### 3. Viewer:
- Kết nối đến Edge (không phải Origin)
- Edge tự động pull từ Origin nếu chưa có stream
- Edge cache stream và serve cho nhiều viewers

---

## URL Mapping

### ffmpeg push:
```
rtmp://localhost:1935/app/stream
```
→ Origin nhận RTMP trên port 1935, app "app", stream "stream"

### Edge pull từ Origin:
```
ovt://origin:9000/app/stream
```
→ Edge pull từ Origin OVT port 9000, app "app", stream "stream"

### Viewer xem từ Edge:
```
WebRTC: ws://localhost:4334/app/stream
LLHLS:  http://localhost:9080/app/stream/llhls.m3u8
```
→ Viewer kết nối Edge, Edge tự động pull từ Origin

### (Optional) Viewer xem trực tiếp từ Origin:
```
WebRTC: ws://localhost:3334/app/stream
LLHLS:  http://localhost:8080/app/stream/llhls.m3u8
```
→ Để test Origin hoạt động OK

---

## Kiểm tra cấu hình đúng

### Kiểm tra Origin:
```bash
# Có OVT Publisher không?
grep -A5 "<OVT>" origin/config/Server-simple.xml

# Output mong đợi:
# <Publishers>
#     <OVT>
#         <Port>9000</Port>
#     </OVT>
```

### Kiểm tra Edge:
```bash
# KHÔNG có OVT Provider
grep -A5 "<Providers>" edge/config/Server-simple.xml

# Output mong đợi:
# (Không có OVT trong Providers, chỉ có trong Bind/Publishers)

# Có Origins configuration
grep -A10 "<Origins>" edge/config/Server-simple.xml

# Output mong đợi:
# <Origins>
#     <Origin>
#         <Location>/app</Location>
#         <Pass>
#             <Scheme>ovt</Scheme>
#             <Urls><Url>origin:9000/app</Url></Urls>
```

---

## Tóm tắt lỗi cấu hình cũ

1. **Edge có OVT Provider** → SAI
   - Edge không nhận OVT push input
   - Edge chỉ pull từ Origin qua Origins section

2. **Application name "live"** → Không match với yêu cầu "app"

3. **Origins configuration không rõ ràng** → Cần verify lại mapping

4. **Quá phức tạp** → Nhiều transcoding profiles không cần thiết cho test

---

## Best Practices theo tài liệu OME

### Origin Server:
1. Enable RTMP/SRT Provider để nhận input
2. Enable OVT Publisher để Edge pull
3. (Optional) Enable WebRTC/LLHLS cho direct access
4. Configure OutputProfiles (bypass hoặc transcode)

### Edge Server:
1. **KHÔNG** có OVT Provider trong Bind/Providers
2. **BẮT BUỘC** có Origins section với:
   - Location: Path mapping
   - Pass/Scheme: ovt
   - Pass/Urls: Origin OVT address
3. Enable WebRTC/LLHLS Publishers cho viewers
4. Application name phải match với Origin

### Docker Network:
1. Cùng bridge network
2. Origin hostname phải resolve được từ Edge
3. Port mapping rõ ràng

---

## Tham khảo

- [OvenMediaEngine Official Docs - Origin-Edge Clustering](https://docs.ovenmediaengine.com/origin-edge-clustering)
- File: `TEST-GUIDE.md` - Hướng dẫn test chi tiết
- File: `CLAUDE.md` - Tài liệu codebase tổng quan

---

## Checklist trước khi test

- [ ] Copy file Server-simple.xml thành Server.xml
- [ ] Verify Origin có OVT Publisher
- [ ] Verify Edge KHÔNG có OVT Provider
- [ ] Verify Edge có Origins section đúng
- [ ] Verify Docker network configuration
- [ ] Verify port mapping
- [ ] Có video test file (video.mp4 hoặc tạo test pattern)

---

## Next Steps

1. Đọc file `TEST-GUIDE.md` để test từng bước
2. Chạy `docker-compose -f docker-compose-simple.yml up -d`
3. Push stream bằng ffmpeg
4. Verify trên OvenPlayer tại https://demo.ovenplayer.com/
5. Check logs và stats API để debug nếu cần

**Chúc may mắn!** 🚀
