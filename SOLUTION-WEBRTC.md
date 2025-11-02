# ✅ GIẢI PHÁP WebRTC - Test Từ Origin Trực Tiếp

## 🎯 Vấn Đề Hiện Tại

Edge không thể pull stream từ Origin do lỗi cấu hình OVT. Trong khi chờ fix, **bạn có thể test WebRTC trực tiếp từ Origin**!

---

## 🚀 Giải Pháp Nhanh - Play Từ Origin

### Bước 1: Đảm bảo stream đang chạy với Opus

Kiểm tra audio codec:
```bash
curl -H "Authorization: Basic b21lLXRlc3QtdG9rZW4=" http://localhost:8081/v1/vhosts/default/apps/app/streams/stream 2>nul | jq ".response.input.tracks[] | select(.type==\"Audio\") | .audio.codec"
```

**Phải thấy:** `"Opus"`

**Nếu thấy "AAC"**, push lại stream:
```bash
scripts\push-stream-webrtc.bat video.mp4
```

### Bước 2: Play WebRTC từ Origin (Port 3333)

#### URL WebRTC từ Origin:
```
ws://localhost:3333/app/stream
         ↑
    Port 3333 (KHÔNG phải 4333!)
```

#### Mở OvenPlayer:
https://demo.ovenplayer.com/

#### Cấu hình Sources:
```json
[
  {
    "type": "webrtc",
    "file": "ws://localhost:3333/app/stream"
  }
]
```

#### Click Apply → Play ▶️

**Kết quả:** Nếu stream có Opus audio, sẽ play ngay! ✓

---

## 📊 So Sánh Ports

| Server | Port Host | URL | Trạng thái |
|--------|-----------|-----|------------|
| **Origin** | **3333** | `ws://localhost:3333/app/stream` | ✅ **SỬ DỤNG CÁI NÀY** |
| Edge | 4333 | `ws://localhost:4333/app/stream` | ❌ Lỗi OVT (đang fix) |

**Lưu ý:**
- Port **3333** = Origin WebRTC
- Port **4333** = Edge WebRTC (hiện đang lỗi)

---

## 🔧 Fix Lỗi Origin-Edge OVT (Nếu muốn dùng Edge)

### Vấn đề

Origin logs cho thấy:
```
[ERROR] Could not find Origin for the stream: [#default#app/stream]
```

Origin đang hoạt động sai mode (như Edge thay vì Origin).

### Nguyên nhân

Container có thể không load đúng Server.xml hoặc có vấn đề với image.

### Giải pháp

#### Option 1: Dùng Origin trực tiếp (KHUYẾN NGHỊ)

Không cần Edge cho testing, chỉ cần Origin:
- Stream URL: `ws://localhost:3333/app/stream`
- LLHLS URL: `http://localhost:8080/app/stream/llhls.m3u8`

#### Option 2: Fix OVT Publisher

**Kiểm tra container đang dùng config nào:**
```bash
docker exec ome-origin ls -la /opt/ovenmediaengine/bin/origin_conf/
```

**Xem config đang load:**
```bash
docker exec ome-origin cat /opt/ovenmediaengine/bin/origin_conf/Server.xml | grep "<Type>"
```

**Nếu thấy `<Type>edge</Type>`** → Container đang load sai file!

**Fix:**
1. Dừng containers:
```bash
docker-compose -f docker-compose-simple.yml down
```

2. Xóa volumes cũ:
```bash
docker volume prune -f
```

3. Khởi động lại:
```bash
docker-compose -f docker-compose-simple.yml up -d
```

4. Push stream lại với Opus

---

## ✅ Checklist Test WebRTC từ Origin

- [ ] Stream đang chạy (check API)
- [ ] Audio codec là **Opus** (NOT AAC!)
- [ ] URL dùng port **3333**: `ws://localhost:3333/app/stream`
- [ ] OvenPlayer connect thành công
- [ ] Video + Audio play mượt mà

---

## 🎮 Test URLs

### WebRTC (Origin):
```
URL: ws://localhost:3333/app/stream
Player: https://demo.ovenplayer.com/
```

### LLHLS (Origin):
```
URL: http://localhost:8080/app/stream/llhls.m3u8
Player: https://demo.ovenplayer.com/
```

---

## 📝 Tóm Tắt

1. **Vấn đề:** Edge OVT không hoạt động
2. **Workaround:** Play trực tiếp từ Origin (port 3333)
3. **Requirements:** Stream phải có Opus audio
4. **URL:** `ws://localhost:3333/app/stream`

**Play ngay từ Origin trong khi chờ fix OVT!** 🚀