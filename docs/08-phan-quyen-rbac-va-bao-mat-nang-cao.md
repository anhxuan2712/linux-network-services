# PHẦN MỞ RỘNG: TRIỂN KHAI PHÂN QUYỀN HỆ THỐNG (RBAC) & BẢO MẬT NÂNG CAO

> **Phạm vi:** Mở rộng bảo mật hệ điều hành Linux (Phòng thủ nhiều lớp — Defense in Depth)  
> **Người phụ trách:** Nguyễn Thành Đạt (TV4 — An toàn hệ thống & Tường lửa UFW)  
> **Tương thích hệ thống:** Ubuntu Server 24.04 LTS / 26.04 LTS (`192.168.10.10/24`) — Không ảnh hưởng 11/11 Test Cases cốt lõi  
> **Test Case mở rộng:** **TC-12** (Kiểm soát truy cập theo vai trò RBAC, phân quyền tệp tin & chặn SSH theo nhóm)  
> **Script tự động hóa:** `scripts/setup_rbac.sh`  
> **File cấu hình hệ thống tạo mới:** `/etc/sudoers.d/lab-rbac`, `/etc/ssh/sshd_config.d/02-rbac-ssh.conf`

---

## 1. Mục tiêu & Mô hình Phòng thủ Nhiều lớp (Defense in Depth)

Trong Giai đoạn 5 ([05-trien-khai-firewall-ufw.md](05-trien-khai-firewall-ufw.md)), tường lửa **UFW** đã bảo vệ hệ thống ở **tầng mạng** theo nguyên tắc *Đặc quyền tối thiểu (Least Privilege)* bằng cách chỉ mở 4 cổng `22, 53, 67, 80`. Tuy nhiên, trong môi trường doanh nghiệp nhiều quản trị viên cùng vận hành chung một máy chủ, chỉ dùng một tài khoản quản trị toàn quyền (`sudo` full) sẽ tiềm ẩn rủi ro lớn: một thao tác nhầm hoặc một tài khoản bị lộ có thể làm tê liệt toàn bộ dịch vụ.

Phần mở rộng này bổ sung **kiểm soát truy cập ở tầng Hệ điều hành & Ứng dụng** theo mô hình **RBAC (Role-Based Access Control)** và phân quyền tệp tin Linux (`chmod`/`chown`):

```text
                       [NGƯỜI DÙNG / CLIENT KẾT NỐI VÀO SERVER]
                                          │
      Lớp 1 — Tầng Mạng (UFW)             ▼
      ┌──────────────────────────────────────────────────────────────────┐
      │ Chỉ cho phép Port 22, 53, 67, 80 — Chặn toàn bộ cổng lạ (DROP)   │
      └───────────────────────────────────┬──────────────────────────────┘
                                          │
      Lớp 2 — Tầng Truy cập SSH           ▼
      ┌──────────────────────────────────────────────────────────────────┐
      │ PermitRootLogin no | MaxAuthTries 5                              │
      │ AllowGroups sudo netops webops secops  (Chặn nhóm 'staff')       │
      └───────────────────────────────────┬──────────────────────────────┘
                                          │
      Lớp 3 — Tầng Lệnh Quản trị (sudoers.d)
      ┌───────────────────────────────────┴──────────────────────────────┐
      │ Phân tách quyền thực thi: netops ≠ webops ≠ secops ≠ sysadmin    │
      └───────────────────────────────────┬──────────────────────────────┘
                                          │
      Lớp 4 — Tầng Tệp tin & Ứng dụng     ▼
      ┌──────────────────────────────────────────────────────────────────┐
      │ chmod/chown (Web Read-only cho www-data, Zone 640, Script 750)   │
      │ POSIX ACL (setfacl): trao đổi liên nhóm khác mức quyền + Sticky  │
      │ Grafana (http://monitor.lab.local): tách tài khoản Admin/Viewer  │
      └──────────────────────────────────────────────────────────────────┘
```

---

## 2. Ma trận Phân quyền theo Vai trò (RBAC Matrix)

Hệ thống được phân tách thành **5 nhóm vai trò (phòng ban chức năng)** theo nguyên tắc **Phân tách trách nhiệm (Separation of Duties)** trong doanh nghiệp:

| Nhóm Linux | Tài khoản chức danh | Vai trò phòng ban doanh nghiệp | Quyền `sudo` được cấp | Quyền SSH | Bị giới hạn / Chặn |
|---|---|---|---|:---:|---|
| **`sudo`** | `anhxuan-devops` / `servers` | Quản trị hệ thống tổng (SysAdmin) | Toàn quyền `ALL` | ✅ Cho phép | Không (giữ nguyên để chạy Demo 11 TC) |
| **`netops`** | `netadmin` | Phòng Hạ tầng mạng (DHCP & DNS) | Xem/khởi động lại `isc-dhcp-server`, `bind9` | ✅ Cho phép | Không được tắt UFW, SSH, Nginx hay sửa code Web |
| **`webops`** | `webadmin` | Phòng Vận hành Web (Nginx) | Sở hữu `/var/www/lab.local/html`; chạy `nginx -t`, `reload/restart nginx` | ✅ Cho phép | Không được tắt UFW, không sửa DHCP/DNS |
| **`secops`** *(+ `adm`, `systemd-journal`)* | `secadmin` | Phòng An ninh mạng (Firewall & Log) | Chỉ chạy `ufw` qua `sudo`; đọc trực tiếp `/var/log/ufw.log` & `journalctl -k` **không cần `sudo`** | ✅ Cho phép | Không được sửa file Web, không tắt Nginx/DHCP/DNS |
| **`staff`** | `nhanvien` | Nhân viên phổ thông | **Không có quyền `sudo`** | ❌ **Bị chặn** | Không thể đăng nhập SSH vào máy chủ |

> **Lưu ý thiết kế (Separation of Duties):** Khi chia công việc triển khai bài lab, nhóm chia khối lượng dựng dịch vụ cho 4 thành viên. Còn ở mô hình vận hành RBAC doanh nghiệp, hệ thống đặt tài khoản theo **phòng ban chức năng**: **DHCP và DNS** là hai dịch vụ hạ tầng mạng lõi nên gom về phòng **`netops` (`netadmin`)**, tách biệt hoàn toàn với phòng **`webops` (`webadmin`)** để đội Web không thể vô tình chỉnh sửa nhầm DNS làm gián đoạn tên miền toàn công ty (`web.lab.local`, `monitor.lab.local`).

---

## 3. Quy trình Triển khai Chi tiết trên Ubuntu Server

*(Có thể chạy tự động 1 lệnh bằng `./scripts/setup_rbac.sh` — xem toàn bộ mã nguồn và cách chạy tại **Mục 4**, hoặc thực hiện tay từng bước dưới đây để nắm rõ từng lệnh).*

> **Lưu ý tương thích:** Các lệnh dưới đây sử dụng `command -v` để tự động nhận diện đường dẫn nhị phân chính xác trên cả **Ubuntu 24.04 LTS** (`sudo` truyền thống) và **Ubuntu 26.04 LTS** (`sudo-rs`), đồng thời luôn kiểm tra cú pháp bằng `visudo -cf` và `sshd -t` trước khi áp dụng để đảm bảo không bao giờ khóa mất quyền quản trị.

### Bước 1: Kiểm tra tài khoản quản trị hiện tại
Đảm bảo tài khoản quản trị hiện tại (`anhxuan-devops` hoặc `servers`) đang thuộc nhóm `sudo`:
```bash
id
# Kết quả bắt buộc phải chứa: 27(sudo)
```

### Bước 2: Tạo các Nhóm (Group) và Tài khoản (User) theo vai trò
```bash
# 1. Tạo 4 nhóm phân quyền
sudo groupadd -f netops
sudo groupadd -f webops
sudo groupadd -f secops
sudo groupadd -f staff

# 2. Tạo 4 tài khoản chức danh gắn vào đúng nhóm vai trò
#    (Riêng secadmin thêm vào 2 nhóm hệ thống có sẵn: adm & systemd-journal để đọc log không cần sudo)
sudo useradd -m -s /bin/bash -G netops netadmin
sudo useradd -m -s /bin/bash -G webops webadmin
sudo useradd -m -s /bin/bash -G secops,adm,systemd-journal secadmin
sudo useradd -m -s /bin/bash -G staff  nhanvien

# 3. Đặt mật khẩu phục vụ kiểm thử Lab (trong thực tế dùng mật khẩu mạnh / SSH Key)
echo "netadmin:123456" | sudo chpasswd
echo "webadmin:123456" | sudo chpasswd
echo "secadmin:123456" | sudo chpasswd
echo "nhanvien:123456" | sudo chpasswd

# 4. Kiểm tra kết quả tạo nhóm và tài khoản
id netadmin; id webadmin; id secadmin; id nhanvien
```

> **Chuẩn bảo mật doanh nghiệp khi đọc log (`adm` & `systemd-journal`):**
> * Nhóm **`adm`** (có sẵn trên Ubuntu) cho phép **chỉ đọc** các file log hệ thống trong `/var/log/` (`ufw.log`, `auth.log`, `syslog`, `nginx/*.log` — quyền mặc định `640`).
> * Nhóm **`systemd-journal`** cho phép chạy trực tiếp `journalctl -k`, `journalctl -f` **không cần `sudo`**.
> * **Lợi ích bảo mật lớn:** Triệt tiêu hoàn toàn nguy cơ leo thang đặc quyền `root` qua trình đọc trang `less` của `sudo journalctl` (kỹ thuật *GTFOBins*: gõ `!/bin/bash` trong `less` khi chạy dưới quyền `root`) và tuân thủ đúng triết lý *không mượn quyền `root` nếu chỉ cần đọc dữ liệu*.

### Bước 3: Phân quyền lệnh `sudo` có giới hạn qua `/etc/sudoers.d/lab-rbac`
Sử dụng thư mục drop-in `/etc/sudoers.d/` giúp tách biệt cấu hình phân quyền khỏi file gốc `/etc/sudoers`. Nhờ đã dùng nhóm `adm` & `systemd-journal` để đọc log ở Bước 2, nhóm `%secops` trong `sudoers.d` chỉ cần giữ **duy nhất quyền quản trị `ufw`** (tác vụ thực sự cần `root`):

```bash
UFW_BIN=$(command -v ufw)
NGINX_BIN=$(command -v nginx)
SYSCTL_BIN=$(command -v systemctl)

sudo tee /etc/sudoers.d/lab-rbac << EOF
%secops ALL=(root) ${UFW_BIN}
%webops ALL=(root) ${NGINX_BIN} -t, ${SYSCTL_BIN} status nginx, ${SYSCTL_BIN} reload nginx, ${SYSCTL_BIN} restart nginx
%netops ALL=(root) ${SYSCTL_BIN} status isc-dhcp-server, ${SYSCTL_BIN} restart isc-dhcp-server, ${SYSCTL_BIN} status bind9, ${SYSCTL_BIN} restart bind9
EOF

# Bắt buộc cấp quyền 440 và kiểm tra cú pháp trước khi dùng
sudo chmod 440 /etc/sudoers.d/lab-rbac
sudo visudo -cf /etc/sudoers.d/lab-rbac
```
* **Kết quả đạt:** Hệ thống báo `/etc/sudoers.d/lab-rbac: parsed OK`.

### Bước 4: Siết chặt Phân quyền Tệp tin & Thư mục (`chmod` / `chown`)

1. **Bảo vệ thư mục mã nguồn Web (Nguyên tắc Read-only cho tiến trình Web):**
   * *Vấn đề bảo mật:* Nếu để `www-data:www-data`, khi Nginx hoặc ứng dụng web gặp lỗ hổng, kẻ tấn công chiếm quyền `www-data` có thể tự ý ghi đè `index.html` (tấn công thay đổi giao diện — Defacement).
   * *Giải pháp:* Giao quyền sở hữu cho `webadmin`, nhóm là `www-data`, đặt quyền thư mục `750` và file `640` để tiến trình Nginx (`www-data`) **chỉ có quyền đọc**:
   ```bash
   sudo chown -R webadmin:www-data /var/www/lab.local/html
   sudo chmod 750 /var/www/lab.local/html
   sudo find /var/www/lab.local/html -type f -exec chmod 640 {} +
   sudo ls -la /var/www/lab.local/html
   ```
   *(Nếu trên máy cá nhân chưa tạo `/var/www/lab.local/html`, thay bằng thư mục mặc định `/var/www/html`).*

2. **Bảo vệ thư mục cấu hình DNS Zones (nếu BIND9 đã cài đặt):**
   ```bash
   sudo chown -R root:bind /etc/bind/zones
   sudo chmod 750 /etc/bind/zones
   sudo find /etc/bind/zones -type f -exec chmod 640 {} +
   ```

3. **Bảo vệ các Script triển khai dự án & Netplan:**
   ```bash
   # Chỉ chủ sở hữu và nhóm được phép sửa/thực thi script, chặn người ngoài (others = 0)
   chmod 750 ~/linux-network-services/scripts/*.sh
   ls -l ~/linux-network-services/scripts/

   # Đảm bảo file Netplan chỉ root được đọc/ghi (600)
   sudo chmod 600 /etc/netplan/*.yaml
   ```

4. **Phân quyền mở rộng bằng POSIX ACL (`setfacl`) cho kịch bản Trao đổi Liên nhóm:**
   * *Tại sao cần kết hợp ACL?* Quyền truyền thống `chmod/chown` chỉ gán được **1 chủ sở hữu + 1 nhóm** cho mỗi thư mục. Khi nhiều nhóm nghiệp vụ cần tương tác trên cùng một thư mục với **mức quyền khác nhau**, dùng **POSIX ACL (`setfacl`)** giúp phân quyền chi tiết mà **không phải mở quyền `Others` (`755`)** gây lộ dữ liệu cho người ngoài.
   * **Bảng thiết kế 2 kịch bản ACL phù hợp với 5 vai trò:**

     | Thư mục | `sudo` (SysAdmin) | `netops` (`netadmin`) | `webops` (`webadmin`) | `secops` (`secadmin`) | `staff` (`nhanvien`) | Dịch vụ (`www-data`) | Ý nghĩa nghiệp vụ |
     |---|:---:|:---:|:---:|:---:|:---:|:---:|---|
     | **`/var/www/lab.local/html`** *(Kiểm toán Web)* | Full | ❌ Cấm | **Đọc/Ghi** (`rwx`) | **Chỉ đọc** (`rX`) | ❌ Cấm | **Chỉ đọc** (`rX`) | Phòng SecOps kiểm tra mã nguồn/mã độc web nhưng không sửa được code của phòng WebOps |
     | **`/srv/ops-exchange`** *(Trao đổi chung + Sticky Bit `+t`)* | **Đọc/Ghi** | **Đọc/Ghi** (`rwx`) | **Đọc/Ghi** (`rwx`) | **Đọc/Ghi** (`rwx`) | **Chỉ đọc** (`r-x`) | ❌ Cấm | 3 phòng vận hành trao đổi file cấu hình/báo cáo (không xóa được file của nhau nhờ `+t`); `staff` chỉ xem thông báo |

   * **Lệnh triển khai (cần gói `acl` — cài 1 lần qua `sudo apt install -y acl` nếu máy chưa có `setfacl`):**
     ```bash
     # Kịch bản A: Cấp quyền CHỈ ĐỌC cho nhóm secops vào Web Root để kiểm toán bảo mật
     # (-R: áp dụng đệ quy; -d: Default ACL để file mới tạo tự động kế thừa; X hoa: chỉ cấp x cho thư mục, không cấp x cho file HTML)
     sudo setfacl -R -m g:secops:rX /var/www/lab.local/html
     sudo setfacl -R -d -m g:www-data:rX,g:secops:rX /var/www/lab.local/html

     # Kịch bản B: Tạo thư mục trao đổi liên nhóm /srv/ops-exchange kèm Sticky Bit (1770)
     sudo mkdir -p /srv/ops-exchange
     sudo chown root:sudo /srv/ops-exchange
     sudo chmod 1770 /srv/ops-exchange   # Số '1' = Sticky Bit: chỉ chủ tạo file mới được xóa file của mình!

     # Phân quyền ACL chi tiết cho từng vai trò trên thư mục trao đổi
     sudo setfacl -m g:netops:rwx,g:webops:rwx,g:secops:rwx,g:staff:r-x /srv/ops-exchange
     # Default ACL cho file mới tạo bên trong: các nhóm khác tự động chỉ đọc được để phối hợp, chủ file giữ quyền sửa/xóa
     sudo setfacl -d -m g:netops:rX,g:webops:rX,g:secops:rX,g:staff:rX /srv/ops-exchange

     # Kiểm tra bảng ACL chi tiết (lệnh ls -la sẽ hiển thị thêm dấu '+' ở cuối chuỗi quyền)
     getfacl /var/www/lab.local/html /srv/ops-exchange
     ```

### Bước 5: Phân quyền Đăng nhập SSH theo Nhóm (`AllowGroups`)
Bổ sung file drop-in `/etc/ssh/sshd_config.d/02-rbac-ssh.conf` (chạy song song với `01-lab-security.conf` của Giai đoạn 2):

```bash
sudo tee /etc/ssh/sshd_config.d/02-rbac-ssh.conf << 'EOF'
# Chi cho phep 4 nhom quan tri duoc phep dang nhap SSH tu xa
# Nhom 'staff' (nhanvien) va cac tai khoan khac se bi tu choi ngay tu cong SSH
AllowGroups sudo netops webops secops
EOF

# Bắt buộc kiểm tra cú pháp trước khi restart dịch vụ SSH
sudo sshd -t && sudo systemctl restart ssh
sudo sshd -T | grep -i allowgroups
```

### Bước 6: Phân quyền Tầng Ứng dụng cho Grafana (`http://monitor.lab.local`)
Trên giao diện web Grafana (Giai đoạn 6 — `TC-11`), thay vì dùng chung tài khoản mặc định `admin/admin`:
1. Đổi mật khẩu mạnh cho tài khoản **`admin`** (*Administration $\rightarrow$ Users and access $\rightarrow$ Users*).
2. Tạo thêm tài khoản **`monitor-viewer`** và gán Organization Role là **`Viewer`**:
   * Chỉ được xem Dashboard `1860` (*Node Exporter Full*) theo thời gian thực.
   * **Không thể** xóa biểu đồ, sửa cảnh báo hoặc thay đổi cấu hình Data Source Prometheus.

---

## 4. Tự động hóa Triển khai bằng Script `scripts/setup_rbac.sh`

Thay vì gõ tay từng lệnh ở Mục 3, toàn bộ quy trình phân quyền đã được đóng gói thành Shell Script chuẩn hóa tại [`scripts/setup_rbac.sh`](../scripts/setup_rbac.sh) để triển khai nhất quán trên mọi máy chủ Ubuntu Server.

### 4.1. Cách chạy script trên Ubuntu Server
```bash
cd ~/linux-network-services
chmod +x scripts/setup_rbac.sh
./scripts/setup_rbac.sh
```
*(Nếu copy script từ Windows sang Linux qua `scp`, chạy thêm `sed -i 's/\r$//' scripts/setup_rbac.sh` trước khi chạy để tránh lỗi xuống dòng CRLF).*

### 4.2. Các cơ chế an toàn nổi bật trong script
* **`set -euo pipefail`:** Tự động dừng ngay nếu có bất kỳ lệnh lỗi hoặc biến chưa định nghĩa nào, tránh chạy dở dang gây sai lệch cấu hình.
* **Kiểm tra chống tự khóa SSH:** Xác minh tài khoản đang chạy thuộc nhóm `sudo` (hoặc `root`) trước khi áp dụng `AllowGroups`.
* **Hàm `create_or_update_user` (Idempotent):** Kiểm tra user bằng `if id "$username"` trước khi tạo mới hoặc cập nhật nhóm — chạy lại nhiều lần vẫn an toàn mà không nuốt lỗi thật.
* **Đọc log không cần `sudo` (`adm` & `systemd-journal`):** Gán `secadmin` vào 2 nhóm đọc log mặc định của Ubuntu, thu gọn `sudoers.d` cho `%secops` chỉ còn đúng `ufw` nhằm loại bỏ rủi ro leo thang đặc quyền qua `sudo journalctl` / `sudo tail`.
* **Nạp `sudoers.d` qua file tạm (`mktemp` + `visudo -cf` + `install -m 440`):** Chỉ ghi đè vào `/etc/sudoers.d/lab-rbac` sau khi `visudo -cf` xác nhận cú pháp hợp lệ 100%.
* **Phân quyền chính xác theo loại tệp (`find ... -type f`) & Hỗ trợ POSIX ACL:** Giữ thư mục `750`, file `640`; tự động thiết lập ACL trao đổi liên nhóm (`/var/www/lab.local/html` & `/srv/ops-exchange` kèm Sticky Bit `1770`) nếu hệ thống đã cài `setfacl` (tự bỏ qua an toàn trên máy cô lập chưa cài gói `acl`).

### 4.3. Toàn bộ nội dung mã nguồn `scripts/setup_rbac.sh`

```bash
#!/bin/bash
# ==============================================================================
# Script: setup_rbac.sh
# Tac gia: Nguyen Thanh Dat (TV4)
# Muc dich: Thiet lap tu dong mo hinh phan quyen RBAC, sudoers.d, chmod/chown,
#           POSIX ACL va SSH AllowGroups cho Ubuntu Server 24.04 / 26.04 LTS
# ==============================================================================

set -euo pipefail

echo "========================================================"
echo "   KHOI TAO PHAN QUYEN HE THONG RBAC (TV4 - DAT)        "
echo "========================================================"

# Kiem tra tai khoan hien tai co thuoc nhom sudo khong (tranh tu khoa SSH)
if ! id -nG "$USER" | grep -qw "sudo" && [ "$(id -u)" -ne 0 ]; then
    echo "[LOI] Tai khoan '$USER' khong thuoc nhom 'sudo'. Dung de tranh mat quyen SSH!"
    exit 1
fi

# 1. Tao 4 nhom vai tro (Roles)
echo "[1/5] Tao cac nhom vai tro (netops, webops, secops, staff)..."
sudo groupadd -f netops
sudo groupadd -f webops
sudo groupadd -f secops
sudo groupadd -f staff

# 2. Tao 4 tai khoan chuc danh (dung if id de kiem tra truoc, KHONG nuot loi that)
echo "[2/5] Tao va gan nhom cho 4 tai khoan chuc danh..."
create_or_update_user() {
    local username="$1"
    local groupname="$2"
    local password="$3"

    if id "$username" &>/dev/null; then
        echo "      -> Tai khoan '$username' da ton tai, cap nhat nhom '$groupname'..."
        sudo usermod -aG "$groupname" "$username"
    else
        echo "      -> Tao moi tai khoan '$username' thuoc nhom '$groupname'..."
        sudo useradd -m -s /bin/bash -G "$groupname" "$username"
    fi

    echo "${username}:${password}" | sudo chpasswd
}

create_or_update_user "netadmin" "netops"                     "123456"
create_or_update_user "webadmin" "webops"                     "123456"
create_or_update_user "secadmin" "secops,adm,systemd-journal" "123456"
create_or_update_user "nhanvien" "staff"                      "123456"

# 3. Phan quyen lenh sudo co gioi han trong /etc/sudoers.d/lab-rbac
echo "[3/5] Cau hinh quyen sudo theo nguyen tac Least Privilege..."
UFW_BIN=$(command -v ufw || echo "/usr/sbin/ufw")
NGINX_BIN=$(command -v nginx || echo "/usr/sbin/nginx")
SYSCTL_BIN=$(command -v systemctl)

TMP_SUDOERS=$(mktemp)
cat > "$TMP_SUDOERS" << EOF
%secops ALL=(root) ${UFW_BIN}
%webops ALL=(root) ${NGINX_BIN} -t, ${SYSCTL_BIN} status nginx, ${SYSCTL_BIN} reload nginx, ${SYSCTL_BIN} restart nginx
%netops ALL=(root) ${SYSCTL_BIN} status isc-dhcp-server, ${SYSCTL_BIN} restart isc-dhcp-server, ${SYSCTL_BIN} status bind9, ${SYSCTL_BIN} restart bind9
EOF

# Kiem tra cu phap file tam truoc khi dua vao /etc/sudoers.d/ (an toan 100%)
sudo visudo -cf "$TMP_SUDOERS"
sudo install -m 440 -o root -g root "$TMP_SUDOERS" /etc/sudoers.d/lab-rbac
rm -f "$TMP_SUDOERS"

# 4. Siet chat phan quyen Tep tin & Thu muc (chmod / chown / POSIX ACL)
echo "[4/5] Siet chat phan quyen tep tin & thu muc..."

# 4a. Thu muc Web Root: webadmin so huu, www-data (Nginx) chi duoc doc (Read-only)
WEB_DIR=""
if [ -d /var/www/lab.local/html ]; then
    WEB_DIR="/var/www/lab.local/html"
elif [ -d /var/www/html ]; then
    WEB_DIR="/var/www/html"
fi

if [ -n "$WEB_DIR" ]; then
    echo "      -> Phan quyen Read-only cho Nginx tai: $WEB_DIR"
    sudo chown -R webadmin:www-data "$WEB_DIR"
    sudo chmod 750 "$WEB_DIR"
    sudo find "$WEB_DIR" -type f -exec chmod 640 {} +
fi

# 4b. Thu muc DNS Zones (neu BIND9 da cai dat)
if [ -d /etc/bind/zones ] && getent group bind &>/dev/null; then
    echo "      -> Phan quyen thu muc DNS Zones: /etc/bind/zones"
    sudo chown -R root:bind /etc/bind/zones
    sudo chmod 750 /etc/bind/zones
    sudo find /etc/bind/zones -type f -exec chmod 640 {} +
fi

# 4c. Bao ve cac shell script trong thu muc scripts/
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
echo "      -> Cap quyen 750 cho cac script tai: $SCRIPT_DIR"
chmod 750 "$SCRIPT_DIR"/*.sh

# 4d. Bao ve file cau hinh Netplan (chi root doc/ghi)
if compgen -G "/etc/netplan/*.yaml" > /dev/null; then
    sudo chmod 600 /etc/netplan/*.yaml
fi

# 4e. Phan quyen POSIX ACL trao doi lien nhom (neu may da cai goi acl)
if command -v setfacl &>/dev/null; then
    echo "      -> Thiet lap POSIX ACL trao doi lien nhom..."
    if [ -n "$WEB_DIR" ]; then
        sudo setfacl -R -m g:secops:rX "$WEB_DIR"
        sudo setfacl -R -d -m g:www-data:rX,g:secops:rX "$WEB_DIR"
    fi

    sudo mkdir -p /srv/ops-exchange
    sudo chown root:sudo /srv/ops-exchange
    sudo chmod 1770 /srv/ops-exchange
    sudo setfacl -m g:netops:rwx,g:webops:rwx,g:secops:rwx,g:staff:r-x /srv/ops-exchange
    sudo setfacl -d -m g:netops:rX,g:webops:rX,g:secops:rX,g:staff:rX /srv/ops-exchange
else
    echo "      -> Bo qua buoc ACL (chua cai goi 'acl'; cai bang: sudo apt install -y acl)"
fi

# 5. Phan quyen dang nhap SSH theo nhom (AllowGroups)
echo "[5/5] Thiet lap AllowGroups cho OpenSSH Server..."
sudo tee /etc/ssh/sshd_config.d/02-rbac-ssh.conf > /dev/null << 'EOF'
# Chi cho phep 4 nhom quan tri duoc phep dang nhap SSH tu xa
# Nhom 'staff' (nhanvien) va cac tai khoan khac se bi tu choi ngay tu cong SSH
AllowGroups sudo netops webops secops
EOF

# Kiem tra cu phap SSH truoc khi restart dich vu
sudo sshd -t
sudo systemctl restart ssh

echo "========================================================"
echo " HOAN TAT THIET LAP PHAN QUYEN RBAC!"
echo "--------------------------------------------------------"
echo "Thong tin 4 tai khoan vua thiet lap:"
id netadmin
id webadmin
id secadmin
id nhanvien
echo "--------------------------------------------------------"
echo "Cau hinh SSH dang ap dung:"
sudo sshd -T | grep -i allowgroups
echo "========================================================"
```

---

## 5. Giám sát Nhật ký Tường lửa UFW (Security Auditing)

Nhờ tài khoản `secadmin` đã được thêm vào 2 nhóm hệ thống **`adm`** và **`systemd-journal`**, quản trị viên bảo mật có thể đọc và theo dõi nhật ký tường lửa **trực tiếp mà không cần dùng `sudo`** (chỉ bật `ufw logging on` mới cần `sudo` một lần duy nhất):

```bash
# 1. Bật chế độ ghi log của UFW (chạy 1 lần với quyền sudo ufw)
sudo ufw logging on

# 2. Chuyển sang tài khoản secadmin và theo dõi log KHÔNG CẦN SUDO:
su - secadmin

# Cách 1: Theo dõi trực tiếp file log chuyên dụng (nhờ nhóm adm)
tail -f /var/log/ufw.log
grep "UFW BLOCK" /var/log/ufw.log

# Cách 2: Theo dõi trực tiếp nhật ký nhân Linux / Netfilter (nhờ nhóm systemd-journal)
journalctl -k -f | grep UFW
journalctl -k -n 30 | grep UFW
```

**Giải thích một bản ghi chặn mẫu:**
```text
[UFW BLOCK] IN=ens33 OUT= MAC=... SRC=192.168.10.100 DST=192.168.10.10 PROTO=TCP SPT=54321 DPT=3306
```
* `[UFW BLOCK]`: Gói tin bị tường lửa hủy theo chính sách `Default Deny`.
* `IN=ens33` (hoặc `enp10s0`): Card mạng tiếp nhận gói tin.
* `SRC` / `DST`: Địa chỉ IP nguồn (máy quét cổng) và IP đích (Ubuntu Server).
* `PROTO=TCP`, `DPT=3306`: Giao thức và cổng đích trái phép đang bị dò quét.

---

## 6. Kịch bản Kiểm thử Nghiệm thu Phân quyền (Test Cases Mở rộng — TC-12)

| Test ID | Nội dung kiểm thử | Lệnh thực hiện | Kết quả mong đợi |
|:---:|---|---|---|
| **TC-12A** | SecOps (`secadmin`) chạy đúng quyền UFW & đọc log không cần `sudo` | `su - secadmin` $\rightarrow$ `sudo ufw status verbose` và `journalctl -k -n 20` | Hiển thị bảng luật UFW (`Status: active`) và đọc log kernel **không cần `sudo`** |
| **TC-12B** | SecOps (`secadmin`) bị chặn thao tác ngoài quyền | `su - secadmin` $\rightarrow$ `sudo systemctl stop nginx` | Bị từ chối: `user secadmin is not allowed to execute...` |
| **TC-12C** | WebOps (`webadmin`) chạy Nginx OK nhưng bị chặn tắt UFW | `su - webadmin` $\rightarrow$ `sudo nginx -t` (OK) và `sudo ufw disable` (Fail) | `nginx -t` thành công; `ufw disable` bị từ chối quyền |
| **TC-12D** | Nhân viên (`nhanvien`) bị chặn từ cửa SSH | Từ Client: `ssh nhanvien@192.168.10.10` | Báo `Permission denied` dù nhập đúng mật khẩu `123456` |
| **TC-12E** | ACL trao đổi liên nhóm & Sticky Bit hoạt động đúng vai trò | `secadmin` đọc Web Root (OK) nhưng sửa (Fail); `webadmin` tạo file trong `/srv/ops-exchange` (OK), `secadmin` đọc (OK) nhưng xóa file của `webadmin` (Fail); `nhanvien` đọc `/srv/ops-exchange` (OK) nhưng tạo file (Fail) | Phân tách chính xác quyền giữa 4 nhóm mà không phải mở `Others` |

### Lệnh kiểm thử nhanh trên Ubuntu Server:
```bash
# 1. Xem danh sách lệnh sudo mà từng tài khoản được cấp
sudo -l -U secadmin
sudo -l -U webadmin
sudo -l -U netadmin
sudo -l -U nhanvien

# 2. Thử đăng nhập chuyển quyền và kiểm chứng đọc log không cần sudo + chặn quyền vượt cấp
su - secadmin -c "sudo ufw status verbose"      # Thành công (quyền sudo ufw)
su - secadmin -c "journalctl -k -n 10"          # Thành công KHÔNG cần sudo (nhờ systemd-journal)
su - secadmin -c "sudo systemctl stop nginx"    # Bị từ chối (Đạt!)
su - webadmin -c "sudo nginx -t"                # Thành công
su - webadmin -c "sudo ufw disable"             # Bị từ chối (Đạt!)

# 3. Kiểm chứng POSIX ACL trao đổi liên nhóm & Sticky Bit (TC-12E)
su - secadmin -c "head -n 3 /var/www/lab.local/html/index.html"        # Thành công (ACL secops:rX)
su - secadmin -c "touch /var/www/lab.local/html/hack.txt"              # Permission denied (Đạt!)
su - nhanvien -c "ls /var/www/lab.local/html"                          # Permission denied (Đạt!)
su - webadmin -c "echo 'Web OK' > /srv/ops-exchange/web-note.txt"      # Thành công (ACL webops:rwx)
su - secadmin -c "cat /srv/ops-exchange/web-note.txt"                  # Thành công (Default ACL rX)
su - secadmin -c "rm -f /srv/ops-exchange/web-note.txt"                # Operation not permitted (Sticky Bit +t!)
su - nhanvien -c "cat /srv/ops-exchange/web-note.txt"                  # Thành công (ACL staff:r-x)
su - nhanvien -c "touch /srv/ops-exchange/staff-test.txt"              # Permission denied (Đạt!)
```

### Minh chứng đề xuất lưu vào kho mã nguồn:
* `evidence/firewall/tc12-rbac-sudoers-test.png` — Ảnh kết quả `secadmin` chạy `ufw` thành công nhưng bị chặn khi thử tắt `nginx`.
* `evidence/firewall/tc12-ssh-allowgroups-deny.png` — Ảnh Client thử SSH bằng `nhanvien` bị từ chối, trong khi `secadmin` đăng nhập bình thường.

---

## 7. Nguyên tắc An toàn với Demo & Lệnh Hoàn tác (Rollback)

1. **Không giới hạn IP cứng trên Port 22 UFW** nếu không có thỏa thuận trước với TV1, vì Client nhận IP động từ DHCP (`192.168.10.100–150`) và TV1 có thể SSH qua card NAT (`enp2s0`). Việc giữ `22/tcp ALLOW` kết hợp `AllowGroups` ở tầng SSH vừa đảm bảo an toàn phân quyền, vừa không phá vỡ **TC-03** và kịch bản Demo 5 bước.
2. **Cách hoàn tác (gỡ bỏ phần mở rộng RBAC nếu cần quay về trạng thái gốc):**
   ```bash
   sudo rm -f /etc/sudoers.d/lab-rbac /etc/ssh/sshd_config.d/02-rbac-ssh.conf
   sudo sshd -t && sudo systemctl restart ssh
   sudo setfacl -R -b /var/www/lab.local/html 2>/dev/null || true
   sudo rm -rf /srv/ops-exchange
   sudo userdel -r netadmin
   sudo userdel -r webadmin
   sudo userdel -r secadmin
   sudo userdel -r nhanvien
   sudo groupdel netops
   sudo groupdel webops
   sudo groupdel secops
   ```
   *(Lưu ý: Không chạy `groupdel staff` vì `staff` là nhóm mặc định có sẵn của Ubuntu).*

---

## 8. Câu hỏi Phản biện Thường gặp về Phân quyền (TV4)

* **Câu 1: *"Tại sao không cấp thẳng quyền sở hữu `www-data:www-data` cho thư mục Web mà phải đổi thành `webadmin:www-data` và `chmod 750 / 640`?"***
  * 👉 **Trả lời:** *"Dạ vì tiến trình Nginx chạy dưới tài khoản `www-data`. Nếu để `www-data` sở hữu toàn quyền ghi (write) lên thư mục web, khi kẻ tấn công khai thác được lỗ hổng web sẽ có thể tự ý sửa `index.html` hoặc chèn mã độc. Đổi sang `webadmin:www-data` với quyền `750/640` giúp chỉ quản trị viên web mới sửa được mã nguồn, còn Nginx chỉ có quyền đọc (Read-only)."*
* **Câu 2: *"Tại sao trong mô hình RBAC lại gom DHCP và DNS vào phòng `netops` (`netadmin`) mà không gộp DNS sang phòng `webops` (`webadmin`)?"***
  * 👉 **Trả lời:** *"Dạ theo nguyên tắc **Phân tách trách nhiệm (Separation of Duties)** trong vận hành doanh nghiệp, DHCP và DNS là hai dịch vụ hạ tầng mạng lõi ảnh hưởng tới toàn bộ máy trạm và mọi tên miền (`web.lab.local`, `monitor.lab.local`), nên thuộc phòng Hạ tầng mạng (`netops`). Phòng Web (`webops`) chỉ quản lý Nginx và mã nguồn website, tránh trường hợp chỉnh sửa nhầm DNS làm gián đoạn toàn mạng."*
* **Câu 3: *"Tại sao khi phân quyền `sudo` lại tạo file trong `/etc/sudoers.d/` thay vì sửa trực tiếp file `/etc/sudoers`?"***
  * 👉 **Trả lời:** *"Dạ tạo file drop-in trong `/etc/sudoers.d/` giúp tách biệt rõ ràng cấu hình mở rộng với mặc định hệ thống, dễ bảo trì, dễ gỡ bỏ khi cần và không bị ghi đè khi nâng cấp hệ điều hành. Bắt buộc đặt quyền `440` và kiểm tra bằng `visudo -cf` để tránh lỗi cú pháp làm hỏng quyền `sudo` toàn máy chủ."*
* **Câu 4: *"Khi thêm `AllowGroups sudo netops webops secops` vào SSH thì tài khoản chính của nhóm có bị khóa không?"***
  * 👉 **Trả lời:** *"Dạ không ạ, vì tài khoản quản trị chính (`anhxuan-devops` / `servers`) thuộc nhóm `sudo` đã được khai báo trong `AllowGroups`. Nhóm em cũng luôn chạy `sudo sshd -t` để kiểm tra cú pháp hợp lệ trước khi khởi động lại dịch vụ SSH."*
* **Câu 5: *"Trong doanh nghiệp thực tế có hàng trăm máy chủ, người ta có chạy Bash script tạo user thủ công từng máy thế này không?"***
  * 👉 **Trả lời:** *"Dạ với quy mô doanh nghiệp nhỏ (1 đến vài chục server) như bài lab, nhóm em áp dụng RBAC cục bộ kết hợp Bash script (`scripts/setup_rbac.sh`) hoặc tự động hóa bằng **Ansible**. Khi doanh nghiệp mở rộng lên hàng trăm máy chủ, hướng phát triển sẽ là quản lý danh tính tập trung (Centralized IAM) bằng **FreeIPA / OpenLDAP** hoặc **Active Directory** để chỉ cần tạo hay thu hồi tài khoản tại một nơi duy nhất ạ."*
* **Câu 6: *"Tại sao nhóm không cấp quyền `sudo tail` hoặc `sudo journalctl` cho `secadmin` mà lại thêm vào nhóm `adm` và `systemd-journal`?"***
  * 👉 **Trả lời:** *"Dạ theo chuẩn bảo mật doanh nghiệp, việc chỉ đọc log không nên mượn quyền `root`. Đặc biệt, nếu cấp `sudo journalctl` thì mặc định lệnh mở qua trình đọc trang `less` dưới quyền `root` — kẻ tấn công có thể lợi dụng gõ `!/bin/bash` trong `less` (kỹ thuật GTFOBins) để leo thang lên shell `root`. Thêm `secadmin` vào nhóm có sẵn của Ubuntu là `adm` (đọc `/var/log/*`) và `systemd-journal` (đọc `journalctl`) giúp đọc log an toàn hoàn toàn không cần `sudo`, đồng thời thu gọn quyền `sudo` của nhóm `secops` về duy nhất công cụ `ufw` ạ."*
* **Câu 7: *"Khi nào nên dùng `chmod/chown` và khi nào bắt buộc phải dùng POSIX ACL (`setfacl`)?"***
  * 👉 **Trả lời:** *"Dạ với các tài nguyên chỉ có 1 chủ sở hữu và 1 nhóm dịch vụ như Netplan (`600`), `sudoers.d` (`440`) hay DNS Zones (`root:bind`), dùng `chmod/chown` là đơn giản, minh bạch và đúng yêu cầu hệ thống nhất. Còn khi nhiều nhóm nghiệp vụ cần tương tác trên cùng một thư mục với **mức quyền khác nhau** — như `secops` cần chỉ đọc thư mục web của `webops` để kiểm toán, hay thư mục trao đổi chung `/srv/ops-exchange` nơi 3 nhóm vận hành đọc/ghi còn `staff` chỉ đọc — thì `chmod` không đủ slot nhóm, bắt buộc phải dùng **POSIX ACL (`setfacl`)** kết hợp **Default ACL (`-d`)** và **Sticky Bit (`+t`)** để vừa trao đổi linh hoạt vừa không làm lộ quyền cho `Others` ạ."*
