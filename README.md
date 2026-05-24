# Check-wifi

Bộ script kiểm tra, tối ưu và khôi phục cấu hình WiFi cho **Linux** và **Windows**.

## Nội dung

| Mục đích | Linux (Bash) | Windows (PowerShell) |
|---|---|---|
| Kiểm tra tốc độ & chất lượng WiFi | `check-wifi.sh` | `check-wifi.ps1` |
| Tối ưu (tăng tốc) WiFi | `speedup-wifi.sh` | `speedup-wifi.ps1` |
| Hoàn tác về mặc định | `restore-wifi.sh` | `restore-wifi.ps1` |

---

## Mỗi script làm gì?

### `check-wifi` — kiểm tra (không cần quyền cao)
- SSID, BSSID, kênh, băng tần (2.4 / 5 GHz), tốc độ link, cường độ tín hiệu.
- Ping tới router và 1.1.1.1, đo độ trễ DNS (Cloudflare / Google / Quad9).
- Test tốc độ tải: dùng `speedtest` của Ookla nếu đã cài, không thì fallback tải 50 MB từ Cloudflare.
- Tỷ lệ mất gói qua 20 lần ping.

### `speedup-wifi` — tối ưu (cần `sudo` / Admin)
- Đổi DNS sang **1.1.1.1 + 8.8.8.8**.
- Bật thuật toán congestion control tốt hơn: **BBR** (Linux) / **BBR2** hoặc **CTCP** (Windows).
- Tăng TCP buffer, bật fast-open, autotuning, RSS, ECN.
- Tắt power-save của card WiFi để giảm độ trễ.
- Dò MTU tối ưu, flush DNS cache.

### `restore-wifi` — hoàn tác (cần `sudo` / Admin)
- DNS trả về **tự động (DHCP)**.
- Congestion control về mặc định (CUBIC).
- Reset TCP global, bật lại power-save, MTU = 1500.
- Flush DNS cache.

---

## Cách dùng trên Linux

```bash
# 1. Cấp quyền chạy (lần đầu)
chmod +x *.sh

# 2. Chạy
bash check-wifi.sh                # đo trước
sudo bash speedup-wifi.sh         # tối ưu
bash check-wifi.sh                # đo lại để so sánh

# Khi muốn khôi phục:
sudo bash restore-wifi.sh
```

Yêu cầu: các lệnh `iw`, `nmcli`, `iproute2`, `systemd-resolved` (hầu hết distro Ubuntu/Debian/Fedora đều có sẵn). Tuỳ chọn: `speedtest-cli` hoặc `speedtest` (Ookla) để đo tốc độ.

---

## Cách dùng trên Windows

> Trên Windows **chỉ dùng 3 file `.ps1`**. Các file `.sh` viết cho Linux, không tác động được vào WiFi của Windows (kể cả khi chạy qua WSL).

### Bước 1 — Copy file sang Windows

Tạo thư mục, ví dụ `C:\Fix-Internet\`, rồi copy 3 file `.ps1` vào.

### Bước 2 — Mở PowerShell với quyền Admin

Chuột phải vào nút **Start** → chọn **Terminal (Admin)** hoặc **Windows PowerShell (Admin)** → bấm **Yes** khi UAC hỏi.

> `check-wifi.ps1` không cần Admin, nhưng `speedup-wifi.ps1` và `restore-wifi.ps1` **bắt buộc** phải Admin.

### Bước 3 — Cho phép chạy script (1 lần duy nhất)

```powershell
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
```

Bấm `Y` khi được hỏi.

### Bước 4 — Chạy

```powershell
cd C:\Fix-Internet

.\check-wifi.ps1          # 1. Đo trạng thái hiện tại
.\speedup-wifi.ps1        # 2. Tối ưu
.\check-wifi.ps1          # 3. Đo lại để so sánh

# Khi muốn khôi phục:
.\restore-wifi.ps1
```

---

## Xử lý lỗi thường gặp (Windows)

**`...không thể được tải vì việc chạy tập lệnh bị tắt trên hệ thống này`**
→ Chưa làm Bước 3. Chạy lại `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`.

**`Truy cập bị từ chối` / `Access is denied`**
→ Đang chạy PowerShell thường, không phải Admin. Đóng và mở lại bằng "Terminal (Admin)".

**`Khong tim thay card WiFi dang ket noi`**
→ Card WiFi chưa kết nối, hoặc Windows đang dùng dây mạng (Ethernet). Bật WiFi và kết nối vào mạng trước khi chạy.

**Test tốc độ chậm dù tín hiệu mạnh**
→ Cài speedtest chính chủ để đo chuẩn hơn:
```powershell
winget install Ookla.Speedtest.CLI
```

**Sau khi tối ưu vẫn không cải thiện**
- Vào router (`192.168.1.1` hoặc `192.168.0.1`) đổi **kênh WiFi**: 2.4 GHz dùng 1/6/11; 5 GHz dùng 36/40/44/149.
- Kết nối vào **SSID 5 GHz** nếu router phát 2 băng tần.
- Cập nhật **driver WiFi** từ trang web hãng laptop (Dell/HP/Lenovo/Asus...).
- Reset network stack (cần khởi động lại sau):
  ```powershell
  netsh winsock reset
  netsh int ip reset
  ```

---

## Lưu ý

Các script `speedup-*` đều **có thể đảo ngược hoàn toàn** bằng `restore-*` tương ứng. Mọi thay đổi cấu hình hệ thống (sysctl, NetworkManager, registry, powercfg) đều được ghi vào file có tên rõ ràng và sẽ bị xoá khi khôi phục.
