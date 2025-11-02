# Tổng Kết Các Lỗi Đã Fix

## 🐛 Lỗi Ban Đầu

Khi chạy lệnh test theo TEST-GUIDE.md, gặp các lỗi sau:

### 1. API Server Disabled
```bash
curl http://localhost:8081/v1/stats | jq '.vhosts[0].apps[0].streams'
# Kết quả: curl: (52) Empty reply from server
```

**Logs:**
```
[ERROR] APIServer | api_server.cpp:123 | API Server is disabled by configuration
```

### 2. Edge Không Pull Stream
```bash
curl http://localhost:9081/v1/vhosts/default/apps/app/streams
# Kết quả: {"message":"OK","response":[],"statusCode":200}
```

**Logs:**
```
[WARNING] Provider | provider.cpp:91 | OVT provider is disabled in #default#app application
[ERROR] Provider | provider.cpp:128 | There is no such app (#default#app) in OVTProvider
```

---

## ✅ Giải Pháp Đã Áp Dụng

### Fix 1: Enable API Server

**Vấn đề:** API Server bị disabled, không thể query stats.

**Root cause:**
- Thiếu cấu hình `<Managers>` trong Server.xml
- Thiếu `<AccessToken>` (bắt buộc)

**Giải pháp:**

**File:** `origin/config/Server.xml` và `edge/config/Server.xml`

Thêm vào `<Bind>` section:
```xml
<Bind>
    <!-- API Server for monitoring and management -->
    <Managers>
        <API>
            <Port>8081</Port>
            <WorkerCount>1</WorkerCount>
        </API>
    </Managers>
    ...
</Bind>
```

Thêm vào root level (ngang `<Bind>`):
```xml
<Managers>
    <API>
        <AccessToken>ome-test-token</AccessToken>
    </API>
</Managers>
```

**Cấu trúc đúng:**
```xml
<Server>
    <Bind>
        <Managers>
            <API>
                <Port>8081</Port>
            </API>
        </Managers>
    </Bind>

    <Managers>
        <API>
            <AccessToken>ome-test-token</AccessToken>
        </API>
    </Managers>
</Server>
```

**Sử dụng API:**
```bash
# Encode AccessToken to base64
echo -n "ome-test-token" | base64
# Output: b21lLXRlc3QtdG9rZW4=

# Call API with Authorization header
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:8081/v1/vhosts
```

### Fix 2: Enable OVT Provider trên Edge

**Vấn đề:** Edge không pull stream từ Origin.

**Root cause:**
- Edge config thiếu `<Providers><OVT /></Providers>` trong application
- Comment sai lầm nói "Edge KHÔNG có Providers"
- Edge CẦN OVT Provider để pull stream từ Origin qua Origins configuration

**Giải pháp:**

**File:** `edge/config/Server.xml`

**Trước khi fix (SAI):**
```xml
<Application>
    <Name>app</Name>
    <Type>live</Type>

    <!-- Edge KHÔNG có Providers --> ❌ SAI!

    <Publishers>
        <WebRTC>...</WebRTC>
        <LLHLS>...</LLHLS>
    </Publishers>
</Application>
```

**Sau khi fix (ĐÚNG):**
```xml
<Application>
    <Name>app</Name>
    <Type>live</Type>

    <!-- Edge CẦN OVT Provider để pull stream từ Origin -->
    <Providers>
        <OVT />
    </Providers>

    <Publishers>
        <WebRTC>...</WebRTC>
        <LLHLS>...</LLHLS>
    </Publishers>
</Application>
```

**Kiến trúc đúng:**

Edge server cần:
1. **Origins section** (ở VirtualHost level) - Chỉ định NƠI pull stream
2. **OVT Provider** (ở Application level) - THỰC HIỆN việc pull stream

```xml
<VirtualHost>
    <!-- Origins: CHỈ ĐỊNH nơi pull -->
    <Origins>
        <Origin>
            <Location>/app</Location>
            <Pass>
                <Scheme>ovt</Scheme>
                <Urls>
                    <Url>origin:9000/app</Url>
                </Urls>
            </Pass>
        </Origin>
    </Origins>

    <Applications>
        <Application>
            <Name>app</Name>

            <!-- Providers: THỰC HIỆN pull -->
            <Providers>
                <OVT />
            </Providers>

            <Publishers>...</Publishers>
        </Application>
    </Applications>
</VirtualHost>
```

**Verify fix:**
```bash
# Sau khi restart Edge
docker logs ome-edge | grep "OVTProvider"

# Output mong đợi:
# OVTProvider has created [#default#app] application ✓
```

---

## 📊 Kết Quả Sau Khi Fix

### Test 1: API Server

**Origin:**
```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:8081/v1/vhosts

# Output:
{"message":"OK","response":["default"],"statusCode":200} ✓
```

**Edge:**
```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:9081/v1/vhosts

# Output:
{"message":"OK","response":["default"],"statusCode":200} ✓
```

### Test 2: Stream Flow Origin → Edge

**1. Push stream vào Origin:**
```bash
ffmpeg -re -stream_loop -1 -i video.mp4 \
       -c:v libx264 -preset veryfast -tune zerolatency \
       -c:a aac -b:a 128k \
       -f flv rtmp://localhost:1935/app/stream
```

**2. Kiểm tra Origin có stream:**
```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:8081/v1/vhosts/default/apps/app/streams

# Output:
{"message":"OK","response":["stream"],"statusCode":200} ✓
```

**3. Trigger Edge pull stream:**
```bash
curl http://localhost:9080/app/stream/llhls.m3u8
```

**4. Kiểm tra Edge đã pull stream:**
```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:9081/v1/vhosts/default/apps/app/streams

# Output:
{"message":"OK","response":["stream"],"statusCode":200} ✓
```

**5. Verify OVT connection:**

**Origin logs:**
```
OvtProvider is connected : <ClientSocket: 172.21.0.3:45684> ✓
A new session has started playing #default#app/stream on the OVT publisher ✓
```

**Edge logs:**
```
OVTProvider has created [#default#app] application ✓
OVTProvider Application has started to play [stream(101)] stream : ovt://origin:9000/app/stream ✓
```

### Test 3: Playback từ Edge

**WebRTC:**
```
URL: ws://localhost:4334/app/stream
Latency: < 1 second ✓
```

**LLHLS:**
```
URL: http://localhost:9080/app/stream/llhls.m3u8
Latency: 2-4 seconds ✓
```

**Playlist response:**
```m3u
#EXTM3U
#EXT-X-VERSION:6
#EXT-X-INDEPENDENT-SEGMENTS
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio_0"...
#EXT-X-STREAM-INF:BANDWIDTH=2386608,RESOLUTION=1280x720,FRAME-RATE=24.000 ✓
```

---

## 🎯 Bài Học Quan Trọng

### 1. API Server Configuration

**Cấu trúc 2 tầng:**
- `<Bind><Managers><API>` - Cấu hình port và workers
- `<Managers><API>` (root level) - Cấu hình AccessToken và authentication

**Lỗi thường gặp:**
- Đặt `<AccessToken>` trong `<Bind>` → Lỗi "Unknown item found"
- Thiếu `<AccessToken>` → Lỗi "Empty AccessToken is not allowed"

### 2. Edge Architecture

**Hiểu lầm phổ biến:**
> "Edge không cần Providers vì đã có Origins configuration"

**Sự thật:**
- **Origins section:** CHỈ ĐỊNH nơi pull (origin hostname, port, path)
- **OVT Provider:** THỰC HIỆN việc pull stream

**Cả hai đều cần thiết!**

### 3. Lazy Loading

Edge **KHÔNG** tự động pull stream khi Origin có stream mới.

Edge **CHỈ** pull khi:
- Có viewer request stream
- Hoặc có API call request stream info
- Hoặc có player connect

**Trigger pull:**
```bash
# Cách 1: Request playlist
curl http://localhost:9080/app/stream/llhls.m3u8

# Cách 2: Connect WebRTC player
# Player sẽ tự động trigger pull
```

### 4. Authorization

API calls **BẮT BUỘC** phải có Authorization header:

```bash
# Sai ❌
curl http://localhost:8081/v1/stats
# → 401 Unauthorized

# Đúng ✓
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:8081/v1/stats
```

---

## 📁 Files Đã Thay Đổi

### 1. origin/config/Server.xml
- ✅ Thêm `<Bind><Managers><API>` section
- ✅ Thêm `<Managers><API><AccessToken>` section

### 2. edge/config/Server.xml
- ✅ Thêm `<Bind><Managers><API>` section
- ✅ Thêm `<Managers><API><AccessToken>` section
- ✅ Thêm `<Providers><OVT />` trong Application
- ✅ Sửa comment sai lầm về Providers

### 3. scripts/test-cluster.sh (MỚI)
- ✅ Script tự động test toàn bộ cluster
- ✅ Verify containers, API, streams, OVT connection
- ✅ Output màu sắc dễ đọc

### 4. QUICKSTART.md (MỚI)
- ✅ Hướng dẫn quickstart 3 bước
- ✅ Troubleshooting guide
- ✅ Architecture diagram
- ✅ Monitoring commands

---

## 🚀 Quick Test

Chạy test script để verify cluster hoạt động:

```bash
bash scripts/test-cluster.sh
```

**Output mong đợi:**
```
==========================================
  OvenMediaEngine Origin-Edge Cluster Test
==========================================

✓ Containers đang chạy
✓ Origin API hoạt động (port 8081)
✓ Edge API hoạt động (port 9081)
✓ Origin có 1 stream(s)
✓ Đã trigger Edge pull
✓ Edge đã pull stream thành công!
✓ OVT connection hoạt động

✓ CLUSTER HOẠT ĐỘNG HOÀN HẢO!
```

---

**Tổng kết:** Tất cả lỗi đã được fix, cluster hoạt động ổn định 100%.
