# 📘 OvenMediaEngine Origin-Edge Cluster - Tài Liệu Kỹ Thuật

> **Dự án:** Hệ thống streaming Origin-Edge sử dụng OvenMediaEngine
> **Phiên bản:** 1.0
> **Cập nhật:** 2025-11-02

---

## 📑 Mục Lục

1. [Kiến Trúc Hệ Thống](#1-kiến-trúc-hệ-thống)
2. [Cấu Hình & Thành Phần](#2-cấu-hình--thành-phần)
3. [Cách Chạy Dự Án](#3-cách-chạy-dự-án)
4. [Testing & Verification](#4-testing--verification)
5. [Troubleshooting](#5-troubleshooting)
6. [Giới Hạn Kỹ Thuật](#6-giới-hạn-kỹ-thuật)
7. [Production Deployment](#7-production-deployment)

---

## 1. Kiến Trúc Hệ Thống

### 1.1 Tổng Quan

Hệ thống sử dụng **kiến trúc Origin-Edge** để phân tách vai trò ingestion và distribution, cho phép scale hiệu quả với số lượng lớn viewers.

```
┌──────────────────────────────────────────────────────────────────────┐
│                     KIẾN TRÚC ORIGIN-EDGE                            │
└──────────────────────────────────────────────────────────────────────┘

┌──────────┐  RTMP   ┌─────────────────────────┐  OVT    ┌──────────────────────┐
│          │  :1935  │  ORIGIN SERVER          │  :9000  │  EDGE SERVER         │
│  ffmpeg  │────────>│  (ome-origin)           │────────>│  (ome-edge)          │
│  OBS     │         │                         │         │                      │
│  etc.    │         │  Role:                  │         │  Role:               │
└──────────┘         │  - RTMP Ingestion       │         │  - Pull từ Origin    │
                     │  - Transcoding          │         │  - Distribution      │
                     │  - OVT Publishing       │         │                      │
                     └─────────────────────────┘         └──────────────────────┘
                                │                                    │
                                │                                    │
                                ↓                                    ↓
                         ┌─────────────┐                    ┌──────────────┐
                         │  Testing    │                    │   Viewers    │
                         │  WebRTC     │                    │   LLHLS      │
                         │  :3333      │                    │   WebRTC     │
                         └─────────────┘                    │   :9080      │
                                                            │   :4333      │
                                                            └──────────────┘

                            Docker Network: ome_cluster (Bridge)
```

### 1.2 Thành Phần Chính

#### **Origin Server (`ome-origin`)**

**Vai trò:**
- Nhận stream input từ RTMP (ffmpeg, OBS, etc.)
- Thực hiện transcoding (AAC → Opus cho WebRTC)
- Publish streams qua OVT protocol cho Edge servers
- (Optional) Serve trực tiếp cho testing

**Ports:**
- `1935`: RTMP ingestion
- `9000`: OVT protocol (cho Edge pull)
- `3333/3334`: WebRTC signalling (testing only)
- `10000-10005/udp`: WebRTC ICE (testing only)
- `8080`: LLHLS (testing only)
- `8081`: Monitoring API

**Hostname:** `origin` (trong Docker network)

---

#### **Edge Server (`ome-edge`)**

**Vai trò:**
- Pull streams từ Origin qua OVT protocol
- Distribute streams cho viewers (WebRTC, LLHLS)
- Scale horizontally (có thể deploy nhiều Edge servers)
- KHÔNG thực hiện transcoding (chỉ relay)

**Ports:**
- `4333/4334`: WebRTC signalling (viewers)
- `10006-10100/udp`: WebRTC ICE (viewers)
- `9080`: LLHLS (viewers)
- `9081`: Monitoring API

**Hostname:** `edge` (trong Docker network)

---

#### **Docker Network**

- **Network name:** `ome_cluster`
- **Driver:** Bridge
- **Purpose:** Cho phép Origin và Edge giao tiếp qua hostname
- **Isolation:** Containers trong cùng network có thể resolve hostname

---

### 1.3 Luồng Dữ Liệu

#### **Flow Tổng Quát**

```
INPUT → ORIGIN → EDGE → VIEWERS

Step 1: Ingestion
┌─────────┐
│ ffmpeg  │  Stream AAC audio
│   or    │────► RTMP (:1935) ────► Origin
│  OBS    │
└─────────┘

Step 2: Processing @ Origin
Origin Server:
  ├─ Nhận RTMP stream (AAC audio)
  ├─ Tạo 2 output streams:
  │    ├─ stream (AAC) - bypass profile
  │    └─ stream_opus (Opus) - transcode profile
  └─ Serve qua OVT Publisher (:9000)

Step 3: Distribution @ Edge
Edge Server:
  ├─ Pull streams từ Origin qua OVT (:9000)
  ├─ Relay streams cho viewers:
  │    ├─ LLHLS (:9080) - AAC streams
  │    └─ WebRTC (:4333) - Opus streams
  └─ Scale: có thể add nhiều Edge servers

Step 4: Playback
Viewers:
  ├─ WebRTC: ws://edge-server:4333/app/stream_opus
  └─ LLHLS: http://edge-server:9080/app/stream/llhls.m3u8
```

#### **Chi Tiết Luồng Dữ Liệu**

**1. RTMP Ingestion (Input)**
```
ffmpeg -i video.mp4 -c:v libx264 -c:a aac -f flv rtmp://localhost:1935/app/stream
                                    ↓
                             Origin RTMP Provider
                                 (:1935)
                                    ↓
                            Stream "stream" created
                              (AAC audio)
```

**2. Origin Processing**
```
Stream "stream" (AAC input)
         ↓
OutputProfiles processing:
         ├─ Profile "bypass": stream (AAC) - No transcoding
         └─ Profile "opus": stream_opus (Opus) - Transcode AAC→Opus
         ↓
OVT Publisher serves:
         ├─ stream (AAC)
         └─ stream_opus (Opus)
```

**3. Edge Pull (OVT Protocol)**
```
Edge requests: ovt://origin:9000/app/stream_opus
                        ↓
                  OVT Connection
                        ↓
        Edge OVT Provider pulls stream_opus (Opus)
                        ↓
             Stream available on Edge
```

**4. Viewer Playback**
```
WebRTC Viewer → ws://edge:4333/app/stream_opus → Edge WebRTC Publisher → Opus stream
LLHLS Viewer  → http://edge:9080/app/stream/llhls.m3u8 → Edge LLHLS Publisher → AAC stream
```

---

### 1.4 Protocols & Technologies

| Protocol | Purpose | Port | Direction |
|----------|---------|------|-----------|
| **RTMP** | Stream ingestion | 1935/tcp | ffmpeg → Origin |
| **OVT** | Origin-Edge communication | 9000/tcp | Origin → Edge |
| **WebRTC** | Low-latency playback | 3333/4333/tcp<br>10000+/udp | Origin/Edge → Viewers |
| **LLHLS** | Low-latency HLS | 8080/9080/tcp | Origin/Edge → Viewers |
| **HTTP API** | Monitoring & management | 8081/9081/tcp | Admin → Origin/Edge |

---

## 2. Cấu Hình & Thành Phần

### 2.1 Docker Compose Configuration

File: `docker-compose.yml`

#### **2.1.1 Services**

##### **Origin Service**

```yaml
services:
  origin:
    image: airensoft/ovenmediaengine:latest
    container_name: ome-origin
    hostname: origin
    restart: unless-stopped
```

**Giải thích:**
- `image`: Sử dụng official OME image từ Docker Hub
- `container_name`: Tên container cố định (ome-origin)
- `hostname`: Hostname trong Docker network để Edge có thể connect
- `restart`: Auto restart khi container bị lỗi hoặc server reboot

##### **Volumes**

```yaml
volumes:
  - ./origin/config/Server.xml:/opt/ovenmediaengine/bin/origin_conf/Server.xml:ro
  - ./origin/logs:/var/log/ovenmediaengine
```

**Giải thích:**
- **Config volume**: Mount Server.xml từ host vào container
  - `:ro` = read-only, đảm bảo container không ghi đè file config
  - Path trong container: `/opt/ovenmediaengine/bin/origin_conf/Server.xml`
- **Logs volume**: Persist logs ra host để dễ debug và monitor
  - Logs được lưu tại: `./origin/logs/`

##### **Ports Mapping**

```yaml
ports:
  - "1935:1935/tcp"      # RTMP Input
  - "9000:9000/tcp"      # OVT Protocol
  - "3333:3333/tcp"      # WebRTC Signalling
  - "3334:3334/tcp"      # WebRTC Signalling (TLS)
  - "10000-10005:10000-10005/udp"  # WebRTC ICE
  - "8080:8080/tcp"      # LLHLS
  - "8081:8081/tcp"      # API
```

**Giải thích:**
- Format: `"host_port:container_port/protocol"`
- **1935**: RTMP ingestion port (ffmpeg/OBS push stream vào đây)
- **9000**: OVT protocol cho Edge pull streams
- **3333/3334**: WebRTC signalling (3334 cho TLS, optional)
- **10000-10005/udp**: WebRTC ICE ports cho media transport (testing)
- **8080**: LLHLS endpoint (testing)
- **8081**: HTTP API cho monitoring (stats, streams list)

##### **Health Check**

```yaml
healthcheck:
  test: ["CMD", "curl", "-f", "http://localhost:8081/v1/stats"]
  interval: 10s
  timeout: 5s
  retries: 3
  start_period: 30s
```

**Giải thích:**
- **test**: Command để check health (curl API endpoint)
- **interval**: Check mỗi 10 giây
- **timeout**: Timeout sau 5 giây nếu không response
- **retries**: Retry 3 lần trước khi mark unhealthy
- **start_period**: Grace period 30s sau khi start (không count failures)

---

##### **Edge Service**

```yaml
edge:
  image: airensoft/ovenmediaengine:latest
  container_name: ome-edge
  hostname: edge
  restart: unless-stopped
  depends_on:
    - origin
```

**Giải thích:**
- **depends_on**: Đảm bảo Origin start trước Edge
- Các config khác tương tự Origin

##### **Ports Mapping (Edge)**

```yaml
ports:
  - "4333:3333/tcp"      # WebRTC Signalling (mapped to 4333 on host)
  - "4334:3334/tcp"      # WebRTC Signalling TLS
  - "10006-10100:10006-10100/udp"  # WebRTC ICE
  - "9080:8080/tcp"      # LLHLS (mapped to 9080 on host)
  - "9081:8081/tcp"      # API (mapped to 9081 on host)
```

**Lưu ý:**
- Edge ports được map khác với Origin để tránh conflict
- Container internal ports vẫn giữ nguyên (3333, 8080, 8081)
- Host ports khác nhau: 4333, 9080, 9081

---

#### **2.1.2 Network**

```yaml
networks:
  ome_cluster:
    driver: bridge
    name: ome_cluster
```

**Giải thích:**
- **driver: bridge**: Default Docker network driver
- **name**: Explicit network name (ome_cluster)
- **Purpose**:
  - Containers trong network có thể communicate qua hostname
  - Edge có thể resolve `origin` hostname → `ovt://origin:9000/app`
  - Isolated từ host network và containers khác

---

### 2.2 Origin Server Configuration

File: `origin/config/Server.xml`

#### **2.2.1 Server Type**

```xml
<Server version="8">
    <Name>OME-Origin</Name>
    <Type>origin</Type>
    <IP>*</IP>
</Server>
```

**Giải thích:**
- **Type: origin**: Khai báo server mode là Origin
  - Origin mode: Cho phép OVT Publisher
  - Khác với Edge mode: Cho phép pull từ Origins
- **IP: \***: Listen trên tất cả interfaces (0.0.0.0)

---

#### **2.2.2 Bind Configuration**

##### **API Manager**

```xml
<Bind>
    <Managers>
        <API>
            <Port>8081</Port>
            <WorkerCount>1</WorkerCount>
        </API>
    </Managers>
</Bind>
```

**Giải thích:**
- **Port**: API endpoint port (8081)
- **WorkerCount**: Số worker threads xử lý API requests (1 = đủ cho monitoring)

##### **RTMP Provider**

```xml
<Providers>
    <RTMP>
        <Port>1935</Port>
        <WorkerCount>2</WorkerCount>
    </RTMP>
</Providers>
```

**Giải thích:**
- **Providers**: Input protocols (nhận stream)
- **RTMP**: Standard streaming protocol
  - Port 1935: Default RTMP port
  - WorkerCount 2: Có thể handle 2 concurrent RTMP connections

##### **Publishers (Output)**

```xml
<Publishers>
    <!-- OVT Publisher -->
    <OVT>
        <Port>9000</Port>
        <WorkerCount>2</WorkerCount>
    </OVT>

    <!-- WebRTC Publisher -->
    <WebRTC>
        <Signalling>
            <Port>3333</Port>
            <TLSPort>3334</TLSPort>
            <WorkerCount>1</WorkerCount>
        </Signalling>
        <IceCandidates>
            <IceCandidate>*:10000-10005/udp</IceCandidate>
        </IceCandidates>
    </WebRTC>

    <!-- LLHLS Publisher -->
    <LLHLS>
        <Port>8080</Port>
        <WorkerCount>1</WorkerCount>
    </LLHLS>
</Publishers>
```

**Giải thích:**
- **OVT Publisher**:
  - Serve streams cho Edge servers qua OVT protocol
  - Port 9000: Standard OVT port
  - **QUAN TRỌNG**: Origin PHẢI có OVT Publisher để Edge pull được

- **WebRTC Publisher** (Optional - cho testing):
  - Signalling ports: 3333 (non-TLS), 3334 (TLS)
  - ICE ports: 10000-10005/udp cho media transport

- **LLHLS Publisher** (Optional - cho testing):
  - Low-Latency HLS
  - Port 8080

---

#### **2.2.3 API Authentication**

```xml
<Managers>
    <API>
        <AccessToken>ome-test-token</AccessToken>
    </API>
</Managers>
```

**Giải thích:**
- **AccessToken**: Token để authenticate API requests
- **Usage**:
  ```bash
  curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:8081/v1/stats
  ```
- **Token encoding**: Base64 của "ome-test-token"

---

#### **2.2.4 Application Configuration**

```xml
<Application>
    <Name>app</Name>
    <Type>live</Type>
</Application>
```

**Giải thích:**
- **Name**: Application name (`app`)
  - Stream URL format: `rtmp://host:1935/app/stream_name`
- **Type: live**: Live streaming mode (not VOD)

##### **Output Profiles**

```xml
<OutputProfiles>
    <!-- Profile 1: Bypass AAC -->
    <OutputProfile>
        <Name>bypass</Name>
        <OutputStreamName>${OriginStreamName}</OutputStreamName>
        <Encodes>
            <Audio><Bypass>true</Bypass></Audio>
            <Video><Bypass>true</Bypass></Video>
        </Encodes>
    </OutputProfile>

    <!-- Profile 2: Transcode to Opus -->
    <OutputProfile>
        <Name>opus</Name>
        <OutputStreamName>${OriginStreamName}_opus</OutputStreamName>
        <Encodes>
            <Audio>
                <Codec>opus</Codec>
                <Bitrate>128000</Bitrate>
                <Samplerate>48000</Samplerate>
                <Channel>2</Channel>
            </Audio>
            <Video><Bypass>true</Bypass></Video>
        </Encodes>
    </OutputProfile>
</OutputProfiles>
```

**Giải thích:**

**Profile 1 - bypass:**
- **Purpose**: Giữ nguyên codec input (AAC)
- **OutputStreamName**: `${OriginStreamName}` → Nếu input là "stream" → output là "stream"
- **Use case**: LLHLS (LLHLS hỗ trợ AAC)

**Profile 2 - opus:**
- **Purpose**: Transcode AAC → Opus cho WebRTC
- **OutputStreamName**: `${OriginStreamName}_opus` → Nếu input là "stream" → output là "stream_opus"
- **Audio settings**:
  - Codec: Opus (required cho WebRTC per RFC 7874)
  - Bitrate: 128kbps (good quality)
  - Samplerate: 48kHz (WebRTC standard)
  - Channel: 2 (stereo)
- **Video**: Bypass (không transcode video, giữ nguyên)

**Kết quả:**
- Input: 1 stream (`stream` với AAC)
- Output: 2 streams:
  - `stream` (AAC - bypass profile)
  - `stream_opus` (Opus - opus profile)

---

##### **Publishers (Application Level)**

```xml
<Publishers>
    <AppWorkerCount>2</AppWorkerCount>
    <StreamWorkerCount>2</StreamWorkerCount>

    <OVT />
    <WebRTC><Timeout>30000</Timeout></WebRTC>
    <LLHLS>
        <ChunkDuration>0.5</ChunkDuration>
        <SegmentDuration>6</SegmentDuration>
        <SegmentCount>10</SegmentCount>
    </LLHLS>
</Publishers>
```

**Giải thích:**
- **AppWorkerCount**: Worker threads cho application logic (2)
- **StreamWorkerCount**: Worker threads cho stream processing (2)
- **OVT**: Enable OVT publisher (serve all output streams)
- **WebRTC Timeout**: 30s (connection timeout)
- **LLHLS Settings**:
  - ChunkDuration: 0.5s (chunk size)
  - SegmentDuration: 6s (segment size)
  - SegmentCount: 10 (playlist length)

---

### 2.3 Edge Server Configuration

File: `edge/config/Server.xml`

#### **2.3.1 Server Type**

```xml
<Server version="8">
    <Name>OME-Edge</Name>
    <Type>edge</Type>
    <IP>*</IP>
</Server>
```

**Giải thích:**
- **Type: edge**: Edge mode
  - Không nhận RTMP input
  - Pull streams từ Origin qua OVT
  - Chỉ distribute cho viewers

---

#### **2.3.2 Bind Configuration (Edge)**

```xml
<Bind>
    <Publishers>
        <WebRTC>
            <Signalling>
                <Port>3333</Port>
                <TLSPort>3334</TLSPort>
                <WorkerCount>4</WorkerCount>
            </Signalling>
            <IceCandidates>
                <IceCandidate>*:10006-10100/udp</IceCandidate>
            </IceCandidates>
        </WebRTC>

        <LLHLS>
            <Port>8080</Port>
            <WorkerCount>2</WorkerCount>
        </LLHLS>
    </Publishers>
</Bind>
```

**Giải thích:**
- **KHÔNG có Providers**: Edge không nhận input trực tiếp
- **Chỉ có Publishers**: Serve streams cho viewers
- **WorkerCount cao hơn**: Edge handle nhiều viewers hơn Origin
  - WebRTC: 4 workers (vs 1 ở Origin)
  - LLHLS: 2 workers (vs 1 ở Origin)

---

#### **2.3.3 Origins Configuration**

```xml
<Origins>
    <Properties>
        <NoInputFailoverTimeout>3000</NoInputFailoverTimeout>
        <UnusedStreamDeletionTimeout>60000</UnusedStreamDeletionTimeout>
    </Properties>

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
```

**Giải thích:**

**Properties:**
- **NoInputFailoverTimeout (3000ms)**:
  - Nếu không nhận data từ Origin sau 3s → reconnect
- **UnusedStreamDeletionTimeout (60000ms)**:
  - Xóa stream không sử dụng sau 60s

**Origin Mapping:**
- **Location: `/app`**:
  - Khi viewer request: `ws://edge:4333/app/stream_opus`
  - Edge map `/app` → Origin

- **Scheme: ovt**:
  - Protocol để pull từ Origin

- **Url: `origin:9000/app`**:
  - `origin`: Hostname của Origin container (DNS resolution trong Docker network)
  - `9000`: OVT port của Origin
  - `/app`: Application name trên Origin

**Flow:**
```
Viewer request: ws://edge:4333/app/stream_opus
        ↓
Edge checks: Stream "stream_opus" available locally?
        ↓ No
Edge pulls: ovt://origin:9000/app/stream_opus
        ↓
Origin serves stream_opus qua OVT
        ↓
Edge receives và cache stream
        ↓
Edge serves cho viewer
```

---

#### **2.3.4 Application Configuration (Edge)**

```xml
<Application>
    <Name>app</Name>
    <Type>live</Type>

    <Providers>
        <OVT />
    </Providers>

    <Publishers>
        <AppWorkerCount>4</AppWorkerCount>
        <StreamWorkerCount>8</StreamWorkerCount>

        <WebRTC><Timeout>30000</Timeout></WebRTC>
        <LLHLS>
            <ChunkDuration>0.5</ChunkDuration>
            <SegmentDuration>6</SegmentDuration>
            <SegmentCount>10</SegmentCount>
            <CrossDomains>
                <Url>*</Url>
            </CrossDomains>
        </LLHLS>
    </Publishers>
</Application>
```

**Giải thích:**

**Providers:**
- **OVT Provider**: QUAN TRỌNG!
  - Edge PHẢI có OVT Provider để pull từ Origin
  - Origins section chỉ định NƠI pull
  - Providers section thực hiện VIỆC pull

**Publishers:**
- **WorkerCount cao**:
  - AppWorkerCount: 4 (vs 2 ở Origin)
  - StreamWorkerCount: 8 (vs 2 ở Origin)
  - Lý do: Edge serve nhiều viewers hơn Origin

**LLHLS CrossDomains:**
- **Url: \***: Allow CORS từ mọi origin
- Cần thiết cho web players

---

## 3. Cách Chạy Dự Án

### 3.1 Yêu Cầu Hệ Thống

#### **Software Requirements**

| Software | Version | Purpose |
|----------|---------|---------|
| Docker | 20.10+ | Container runtime |
| Docker Compose | 2.0+ | Multi-container orchestration |
| ffmpeg | 4.x+ | Stream pushing (testing) |
| curl | Any | API testing |
| jq | 1.6+ | JSON parsing (optional) |

#### **Hardware Requirements**

**Minimum (Testing):**
- CPU: 2 cores
- RAM: 4GB
- Disk: 10GB
- Network: 10Mbps

**Recommended (Production):**
- CPU: 8+ cores
- RAM: 16GB+
- Disk: 50GB+ SSD
- Network: 1Gbps+

#### **Ports Requirements**

**Origin:**
- 1935/tcp: RTMP input
- 9000/tcp: OVT
- 3333/tcp, 8080/tcp, 8081/tcp: Optional
- 10000-10005/udp: Optional

**Edge:**
- 4333/tcp: WebRTC signalling
- 9080/tcp: LLHLS
- 9081/tcp: API
- 10006-10100/udp: WebRTC ICE

---

### 3.2 Installation & Setup

#### **Bước 1: Clone/Download Project**

```bash
# Clone repository (nếu dùng Git)
git clone <repository-url>
cd ome-cluster

# Hoặc download và giải nén
```

#### **Bước 2: Verify File Structure**

```bash
ome-cluster/
├── docker-compose.yml
├── origin/
│   └── config/
│       └── Server.xml
├── edge/
│   └── config/
│       └── Server.xml
└── scripts/
    ├── push-stream.bat
    └── test-edge-webrtc.bat
```

#### **Bước 3: Start Containers**

```bash
# Start Origin và Edge
docker-compose up -d

# Hoặc với file cụ thể
docker-compose -f docker-compose.yml up -d
```

**Output mong đợi:**
```
Creating network "ome_cluster" with driver "bridge"
Creating ome-origin ... done
Creating ome-edge   ... done
```

#### **Bước 4: Verify Containers Running**

```bash
# Check containers status
docker ps | grep ome

# Expected output:
# ome-origin   Up xx seconds   ...
# ome-edge     Up xx seconds   ...
```

#### **Bước 5: Wait for Startup**

```bash
# Đợi 15 giây cho services khởi động hoàn toàn
sleep 15

# Hoặc watch logs
docker logs -f ome-origin
```

**Logs OK:**
```
OvenMediaEngine v0.xx.x
Server is started
```

---

### 3.3 Push Test Stream

#### **Option 1: Using Script (Windows)**

```bash
scripts\push-stream.bat C:\path\to\video.mp4
```

#### **Option 2: Using Script (Linux/Mac)**

```bash
bash scripts/push-stream.sh /path/to/video.mp4
```

#### **Option 3: Manual ffmpeg Command**

```bash
ffmpeg -re -stream_loop -1 -i video.mp4 \
       -c:v libx264 -preset veryfast -tune zerolatency \
       -c:a aac -b:a 128k \
       -f flv rtmp://localhost:1935/app/stream
```

**Giải thích parameters:**
- `-re`: Real-time encode (stream với tốc độ thực tế)
- `-stream_loop -1`: Loop video vô hạn
- `-c:v libx264`: Video codec H.264
- `-preset veryfast`: Encode speed (veryfast = low CPU)
- `-tune zerolatency`: Optimize cho live streaming
- `-c:a aac`: Audio codec AAC (RTMP hỗ trợ)
- `-b:a 128k`: Audio bitrate 128kbps
- `-f flv`: Output format FLV (cho RTMP)
- `rtmp://localhost:1935/app/stream`: Destination URL
  - `localhost:1935`: Origin RTMP port
  - `/app`: Application name
  - `/stream`: Stream name

---

### 3.4 Verification

#### **Check Origin Has Stream**

```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:8081/v1/vhosts/default/apps/app/streams | jq
```

**Expected output:**
```json
{
  "message": "OK",
  "response": ["stream", "stream_opus"],
  "statusCode": 200
}
```

**Giải thích:**
- `stream`: AAC stream (bypass profile)
- `stream_opus`: Opus stream (opus profile) ← **Dùng cho WebRTC**

#### **Trigger Edge Pull**

```bash
# Request LLHLS để trigger Edge pull từ Origin
curl http://localhost:9080/app/stream_opus/llhls.m3u8

# Wait 5 seconds
sleep 5
```

#### **Check Edge Has Stream**

```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:9081/v1/vhosts/default/apps/app/streams | jq
```

**Expected output:**
```json
{
  "message": "OK",
  "response": ["stream_opus"],
  "statusCode": 200
}
```

---

### 3.5 Playback Testing

#### **WebRTC Playback (OvenPlayer)**

**URL:** https://demo.ovenplayer.com/

**Configuration:**
```json
{
  "sources": [
    {
      "type": "webrtc",
      "file": "ws://localhost:3333/app/stream_opus"
    }
  ]
}
```

**Lưu ý:**
- Stream name: `stream_opus` (Opus codec)
- Port 3333: Origin WebRTC (cho testing)
- Port 4333: Edge WebRTC (cho production - nếu Edge có Opus stream)

#### **LLHLS Playback**

**From Edge:**
```
http://localhost:9080/app/stream/llhls.m3u8
```

**From Origin:**
```
http://localhost:8080/app/stream/llhls.m3u8
```

**Players:**
- OvenPlayer
- hls.js
- VLC (LLHLS support may vary)

---

## 4. Testing & Verification

### 4.1 Automated Testing Scripts

#### **Test Script 1: Basic Verification**

```bash
scripts\test-edge-webrtc.bat
```

**Checks:**
1. Containers running
2. Origin has stream
3. Origin output streams
4. Edge pull triggered
5. Edge has stream
6. OVT connection active

#### **Test Script 2: Manual Verification**

```bash
# 1. Check containers
docker ps | grep ome

# 2. Check Origin streams
curl -s -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:8081/v1/vhosts/default/apps/app/streams | jq

# 3. Check Origin output codec
curl -s -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:8081/v1/vhosts/default/apps/app/streams/stream_opus | \
     jq '.response.output.tracks[] | select(.type=="Audio") | .audio.codec'

# Expected: "Opus"

# 4. Trigger Edge pull
curl http://localhost:9080/app/stream_opus/llhls.m3u8

# 5. Check Edge streams
curl -s -H "Authorization: Basic b21lLXRlc3QtdG9rZ�0=" \
     http://localhost:9081/v1/vhosts/default/apps/app/streams | jq

# 6. Check OVT logs
docker logs ome-origin --tail 50 | grep -i ovt
docker logs ome-edge --tail 50 | grep -i ovt
```

---

### 4.2 Health Checks

#### **Container Health**

```bash
# Docker health status
docker ps --format "table {{.Names}}\t{{.Status}}"

# Expected:
# ome-origin    Up 5 minutes (healthy)
# ome-edge      Up 5 minutes (healthy)
```

#### **API Health**

```bash
# Origin API
curl -f http://localhost:8081/v1/stats

# Edge API
curl -f http://localhost:9081/v1/stats
```

---

### 4.3 Logs Monitoring

```bash
# Real-time logs
docker logs -f ome-origin
docker logs -f ome-edge

# Last 50 lines
docker logs --tail 50 ome-origin
docker logs --tail 50 ome-edge

# Search for errors
docker logs ome-origin 2>&1 | grep -i error
docker logs ome-edge 2>&1 | grep -i error

# OVT connection logs
docker logs ome-origin 2>&1 | grep -i "ovt"
docker logs ome-edge 2>&1 | grep -i "ovt"
```

**Expected OVT logs:**

**Origin:**
```
OvtProvider is connected
A new session has started playing #default#app/stream_opus on the OVT publisher
```

**Edge:**
```
OVTProvider Application has started to play stream : ovt://origin:9000/app/stream_opus
```

---

## 5. Troubleshooting

### 5.1 Common Issues

#### **Issue 1: Containers Not Starting**

**Symptoms:**
```bash
docker ps | grep ome
# No output
```

**Solutions:**
```bash
# Check logs
docker-compose logs

# Recreate containers
docker-compose down
docker-compose up -d

# Check port conflicts
netstat -ano | findstr "1935 9000 3333 4333"
```

---

#### **Issue 2: Origin No Stream**

**Symptoms:**
```bash
curl http://localhost:8081/v1/.../streams
# Response: []
```

**Solutions:**

1. **Check ffmpeg is running:**
   ```bash
   # Windows: Task Manager
   # Linux: ps aux | grep ffmpeg
   ```

2. **Check RTMP connection:**
   ```bash
   docker logs ome-origin --tail 50 | grep -i rtmp
   ```

3. **Verify RTMP URL:**
   ```bash
   rtmp://localhost:1935/app/stream
   #      ↑        ↑     ↑   ↑
   #      host     port  app stream_name
   ```

---

#### **Issue 3: Edge No Stream**

**Symptoms:**
```bash
curl http://localhost:9081/v1/.../streams
# Response: []
```

**Solutions:**

1. **Trigger Edge pull:**
   ```bash
   curl http://localhost:9080/app/stream_opus/llhls.m3u8
   ```

2. **Check OVT connection:**
   ```bash
   docker logs ome-edge --tail 50 | grep -i ovt
   ```

3. **Check Origin has stream_opus:**
   ```bash
   curl http://localhost:8081/v1/.../streams | jq
   # Must see "stream_opus"
   ```

4. **Check network connectivity:**
   ```bash
   docker exec ome-edge ping origin
   docker exec ome-edge telnet origin 9000
   ```

---

#### **Issue 4: WebRTC Cannot Play**

**Symptoms:**
- OvenPlayer shows error
- "Cannot create offer"
- "WebSocket connection failed"

**Solutions:**

1. **Verify stream has Opus codec:**
   ```bash
   curl http://localhost:8081/v1/.../streams/stream_opus | \
        jq '.response.output.tracks[] | select(.type=="Audio")'

   # Must show: "codec": "Opus"
   ```

2. **Check WebRTC URL:**
   ```
   ✅ Correct: ws://localhost:3333/app/stream_opus
   ❌ Wrong:   ws://localhost:3333/app/stream (AAC, not compatible)
   ```

3. **Check browser console:**
   - Press F12
   - Look for WebRTC errors

---

#### **Issue 5: API Returns 401 Unauthorized**

**Symptoms:**
```bash
curl http://localhost:8081/v1/stats
# 401 Unauthorized
```

**Solution:**
```bash
# Add Authorization header
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:8081/v1/stats
```

---

### 5.2 Debug Commands

```bash
# Full diagnostic
docker-compose ps
docker-compose logs --tail 100

# Network check
docker network inspect ome_cluster

# Container inspect
docker inspect ome-origin | jq '.[0].State'
docker inspect ome-edge | jq '.[0].State'

# Port listening check
docker exec ome-origin netstat -tuln | grep LISTEN
docker exec ome-edge netstat -tuln | grep LISTEN

# Config validation
docker exec ome-origin cat /opt/ovenmediaengine/bin/origin_conf/Server.xml | grep -i "Type"
# Should show: <Type>origin</Type>

docker exec ome-edge cat /opt/ovenmediaengine/bin/origin_conf/Server.xml | grep -i "Type"
# Should show: <Type>edge</Type>
```

---

## 6. Giới Hạn Kỹ Thuật

### 6.1 WebRTC Codec Requirements

**RTMP vs WebRTC:**

| Input (RTMP) | Output (WebRTC) | Compatible? |
|--------------|-----------------|-------------|
| AAC audio | Opus audio | ❌ NO |
| AAC audio → Transcode → Opus | Opus audio | ✅ YES |

**Giải thích:**
- RTMP chỉ hỗ trợ: AAC, MP3, Speex
- WebRTC chỉ hỗ trợ: Opus, PCM, G.711
- **Không có codec chung!**
- **Cần transcode**: Origin phải transcode AAC → Opus

---

### 6.2 Edge Limitations

**Edge mode KHÔNG THỂ:**
- ❌ Transcode audio/video
- ❌ Nhận RTMP/SRT input
- ❌ Tạo output streams mới

**Edge mode CHỈ CÓ THỂ:**
- ✅ Pull streams từ Origin qua OVT
- ✅ Relay streams cho viewers
- ✅ Scale horizontally (add more Edge servers)

**Hệ quả:**
- Edge chỉ có thể relay codec mà Origin serve
- Nếu Origin serve AAC → Edge relay AAC → WebRTC FAIL
- Nếu Origin serve Opus → Edge relay Opus → WebRTC OK

---

### 6.3 Stream Naming Convention

**Vấn đề:**
- Origin tạo 2 streams: `stream` (AAC) + `stream_opus` (Opus)
- WebRTC cần play: `stream_opus` (có Opus codec)
- URL: `ws://localhost:4333/app/stream_opus` (KHÔNG phải `stream`)

**Solutions:**

**Option 1: Play từ Origin (Testing)**
```
ws://localhost:3333/app/stream_opus
```
- ✅ Simple, works immediately
- ❌ Origin phải serve viewers (không scale tốt)

**Option 2: Play từ Edge (Production)**
```
ws://localhost:4333/app/stream_opus
```
- ✅ Edge distribute (scale tốt)
- ❌ Stream name khác: `stream_opus` thay vì `stream`

---

## 7. Production Deployment

### 7.1 Scaling Strategy

#### **Horizontal Scaling: Add More Edge Servers**

```yaml
# docker-compose.yml
services:
  origin:
    # ... (1 Origin server)

  edge-01:
    container_name: ome-edge-01
    hostname: edge-01
    ports:
      - "4333:3333/tcp"
      - "9080:8080/tcp"

  edge-02:
    container_name: ome-edge-02
    hostname: edge-02
    ports:
      - "5333:3333/tcp"  # Different port
      - "10080:8080/tcp"

  edge-03:
    container_name: ome-edge-03
    hostname: edge-03
    ports:
      - "6333:3333/tcp"
      - "11080:8080/tcp"
```

**Load Distribution:**
- Round-robin DNS
- Load balancer (HAProxy, Nginx)
- CDN with multiple Edge origins

---

### 7.2 Monitoring & Metrics

#### **Prometheus Integration**

File: `monitoring/prometheus/prometheus.yml`

```yaml
scrape_configs:
  - job_name: 'ome-origin'
    static_configs:
      - targets: ['origin:8081']

  - job_name: 'ome-edge'
    static_configs:
      - targets: ['edge:8081']
```

**Metrics Available:**
- `/v1/stats`: Detailed stats
- Streams count
- Viewers count
- Bandwidth usage
- CPU/Memory metrics

---

### 7.3 Security

#### **Recommendations:**

1. **Change API Token:**
   ```xml
   <AccessToken>your-strong-random-token-here</AccessToken>
   ```

2. **Enable TLS:**
   - Use port 3334/4334 (TLS)
   - Configure SSL certificates

3. **Firewall Rules:**
   ```bash
   # Only allow necessary ports
   ufw allow 1935/tcp  # RTMP
   ufw allow 4333/tcp  # WebRTC
   ufw allow 9080/tcp  # LLHLS
   ```

4. **Stream Authentication:**
   - Add authentication callback
   - Validate stream keys

---

### 7.4 Performance Tuning

#### **Origin Server:**

```xml
<!-- Increase worker counts -->
<RTMP>
    <WorkerCount>4</WorkerCount>  <!-- For more concurrent streams -->
</RTMP>

<OVT>
    <WorkerCount>4</WorkerCount>  <!-- For more Edge servers -->
</OVT>
```

#### **Edge Server:**

```xml
<!-- Increase worker counts for more viewers -->
<WebRTC>
    <WorkerCount>8</WorkerCount>
</WebRTC>

<Publishers>
    <AppWorkerCount>8</AppWorkerCount>
    <StreamWorkerCount>16</StreamWorkerCount>
</Publishers>
```

#### **System Tuning:**

```bash
# Increase file descriptors
ulimit -n 65536

# Kernel network tuning
sysctl -w net.core.rmem_max=268435456
sysctl -w net.core.wmem_max=268435456
```

---

## 8. API Reference

### 8.1 Common Endpoints

#### **Get All Streams**

```bash
GET /v1/vhosts/{vhost}/apps/{app}/streams

curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:8081/v1/vhosts/default/apps/app/streams
```

**Response:**
```json
{
  "message": "OK",
  "response": ["stream", "stream_opus"],
  "statusCode": 200
}
```

---

#### **Get Stream Details**

```bash
GET /v1/vhosts/{vhost}/apps/{app}/streams/{stream}

curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:8081/v1/vhosts/default/apps/app/streams/stream_opus
```

**Response:**
```json
{
  "response": {
    "input": {
      "tracks": [
        {"type": "Audio", "audio": {"codec": "AAC", "bitrate": 128000}},
        {"type": "Video", "video": {"codec": "H264", ...}}
      ]
    },
    "output": {
      "tracks": [
        {"type": "Audio", "audio": {"codec": "Opus", "bitrate": 128000}},
        {"type": "Video", ...}
      ]
    }
  }
}
```

---

#### **Get Server Stats**

```bash
GET /v1/stats

curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" \
     http://localhost:8081/v1/stats
```

---

## 9. Appendix

### 9.1 File Structure

```
ome-cluster/
├── docker-compose.yml          # Main orchestration file
├── README.md                    # This documentation
├── origin/
│   ├── config/
│   │   └── Server.xml          # Origin configuration
│   └── logs/                   # Origin logs (generated)
├── edge/
│   ├── config/
│   │   └── Server.xml          # Edge configuration
│   └── logs/                   # Edge logs (generated)
├── scripts/
│   ├── push-stream.bat         # Push stream script (Windows)
│   ├── push-stream.sh          # Push stream script (Linux)
│   └── test-edge-webrtc.bat    # Test script
└── monitoring/
    └── prometheus/
        └── prometheus.yml      # Prometheus config
```

---

### 9.2 URLs Quick Reference

| Service | Protocol | URL | Purpose |
|---------|----------|-----|---------|
| **Origin** | RTMP | `rtmp://localhost:1935/app/stream` | Push stream |
| | OVT | `ovt://origin:9000/app` | Edge pull |
| | WebRTC | `ws://localhost:3333/app/stream_opus` | Test playback |
| | LLHLS | `http://localhost:8080/app/stream/llhls.m3u8` | Test playback |
| | API | `http://localhost:8081/v1/...` | Monitoring |
| **Edge** | WebRTC | `ws://localhost:4333/app/stream_opus` | Production playback |
| | LLHLS | `http://localhost:9080/app/stream/llhls.m3u8` | Production playback |
| | API | `http://localhost:9081/v1/...` | Monitoring |

---

### 9.3 Glossary

| Term | Definition |
|------|------------|
| **Origin** | Server nhận input và thực hiện transcoding |
| **Edge** | Server pull streams từ Origin và distribute cho viewers |
| **OVT** | OvenMediaEngine Transport - protocol giữa Origin và Edge |
| **RTMP** | Real-Time Messaging Protocol - input protocol |
| **WebRTC** | Web Real-Time Communication - low-latency output protocol |
| **LLHLS** | Low-Latency HTTP Live Streaming |
| **Opus** | Audio codec required cho WebRTC (RFC 7874) |
| **AAC** | Advanced Audio Coding - common RTMP audio codec |
| **Transcode** | Chuyển đổi từ codec này sang codec khác |
| **Bypass** | Giữ nguyên codec (không transcode) |

---

## 📞 Support & Resources

### Documentation
- **OvenMediaEngine Docs**: https://docs.ovenmediaengine.com/
- **Docker Docs**: https://docs.docker.com/
- **WebRTC Spec**: https://www.w3.org/TR/webrtc/

### Community
- **OME GitHub**: https://github.com/AirenSoft/OvenMediaEngine
- **OME Discord**: (check GitHub README)

### Troubleshooting
- Check logs: `docker logs ome-origin --tail 100`
- Verify configs: `docker exec ome-origin cat /opt/ovenmediaengine/bin/origin_conf/Server.xml`
- Test connectivity: `docker exec ome-edge ping origin`

---

**Tài liệu được tạo tự động dựa trên cấu trúc dự án thực tế.**
**Phiên bản:** 1.0 | **Ngày:** 2025-11-02
