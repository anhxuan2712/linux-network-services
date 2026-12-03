# HƯỚNG DẪN ĐẦY ĐỦ CÁC BƯỚC THỰC HIỆN & DEMO BÀI LAB 3 (FILE TẠM — XÓA SAU KHI THUYẾT TRÌNH)

> **Nội dung Lab 3:** Các thao tác với dịch vụ địa chỉ IP (Static IP, DHCP Server, SSH Server & Client)  
> **Môi trường:** Ubuntu Server (`enp10s0`: `192.168.10.10/24`) & Ubuntu Desktop Client (`enp2s0`: DHCP) trên mạng cô lập `vmnet2`

---

## PHẦN 1: CÀI ĐẶT IP TĨNH (STATIC IP) CHO UBUNTU SERVER

### 1.1. Kiểm tra tên card mạng hiện có trên Server
```bash
ip -br link
ip -4 a
```
* `enp2s0`: Card NAT (*Share with my Mac*) dùng để tải gói `apt`.
* `enp10s0`: Card mạng nội bộ gắn vào mạng cô lập **`vmnet2`** để nối với Ubuntu Client.

### 1.2. Sao lưu Netplan cũ và cấu hình IP tĩnh `192.168.10.10/24`
```bash
sudo mkdir -p /etc/netplan/backup
sudo mv /etc/netplan/*.yaml /etc/netplan/backup/ 2>/dev/null || true

sudo tee /etc/netplan/01-netcfg.yaml << 'EOF'
network:
  version: 2
  ethernets:
    enp2s0:
      dhcp4: true
    enp10s0:
      dhcp4: false
      addresses:
        - 192.168.10.10/24
EOF
```

### 1.3. Phân quyền bảo mật, áp dụng và kiểm tra
```bash
sudo chmod 600 /etc/netplan/01-netcfg.yaml
sudo netplan apply
ip -4 a show enp10s0
```
* **Kết quả mong đợi:** `enp10s0` hiện `inet 192.168.10.10/24` (`valid_lft forever`).

---

## PHẦN 2: CÀI ĐẶT DỊCH VỤ DHCP SERVER CẤP IP CHO CLIENT

### 2.1. Cài đặt gói `isc-dhcp-server` trên Ubuntu Server
```bash
sudo apt update && sudo apt install -y isc-dhcp-server
```

### 2.2. Chỉ định card mạng lắng nghe (`enp10s0`)
```bash
sudo sed -i 's/^INTERFACESv4=.*/INTERFACESv4="enp10s0"/' /etc/default/isc-dhcp-server
grep INTERFACESv4 /etc/default/isc-dhcp-server
# Kết quả bắt buộc: INTERFACESv4="enp10s0"
```

### 2.3. Cấu hình dải IP cấp phát trong `/etc/dhcp/dhcpd.conf`
```bash
sudo cp /etc/dhcp/dhcpd.conf /etc/dhcp/dhcpd.conf.bak
sudo tee /etc/dhcp/dhcpd.conf << 'EOF'
default-lease-time 600;
max-lease-time 7200;
authoritative;

subnet 192.168.10.0 netmask 255.255.255.0 {
    range 192.168.10.100 192.168.10.150;
    option routers 192.168.10.1;
    option subnet-mask 255.255.255.0;
    option domain-name-servers 192.168.10.10, 8.8.8.8;
    option domain-name "lab.local";
}
EOF
```

### 2.4. Kiểm tra cú pháp và khởi động dịch vụ DHCP
```bash
sudo dhcpd -t -cf /etc/dhcp/dhcpd.conf
sudo systemctl enable --now isc-dhcp-server
sudo systemctl restart isc-dhcp-server
sudo systemctl status isc-dhcp-server --no-pager
```

### 2.5. Tắt DHCP của phần mềm ảo hóa (VMware Fusion)
* Trong **VMware Fusion $\rightarrow$ Settings (`Cmd + ,`) $\rightarrow$ Network**, tạo mạng Custom **`vmnet2`** và **bỏ tích** cả *NAT* lẫn *Provide addresses on this network via DHCP*.
* Chuyển card nội bộ của cả Server (`enp10s0`) và Client (`enp2s0`) sang **`vmnet2`** để Server là DHCP Server duy nhất trong mạng.

### 2.6. Kiểm thử cấp phát IP động trên Ubuntu Client & Server
* **Trên Ubuntu Client:**
  ```bash
  nmcli dev disconnect enp2s0 && nmcli dev connect enp2s0
  ip -4 a show enp2s0
  ```
  *(Kết quả: Client nhận IP động `192.168.10.100/24` thuộc dải `100–150`).*
* **Trên Ubuntu Server (xem bảng cấp phát lease):**
  ```bash
  tail -n 15 /var/lib/dhcp/dhcpd.leases
  ```
  *(Kết quả: Ghi nhận `lease 192.168.10.100`, địa chỉ MAC của Client và `client-hostname "ubuntu-client"`).*

---

## PHẦN 3: BẬT SSH TRÊN SERVER & KẾT NỐI TỪ UBUNTU CLIENT

### 3.1. Cài đặt, cấu hình bảo mật và bật OpenSSH trên Ubuntu Server
```bash
# Cài đặt nếu chưa có:
sudo apt update && sudo apt install -y openssh-server

# Cấu hình bảo mật cơ bản (cổng 22, cấm login trực tiếp bằng root, tối đa 5 lần thử):
sudo tee /etc/ssh/sshd_config.d/01-lab-security.conf << 'EOF'
Port 22
PermitRootLogin no
MaxAuthTries 5
PasswordAuthentication yes
EOF

# Kiểm tra cú pháp, kích hoạt và xem cổng 22:
sudo sshd -t && sudo systemctl enable --now ssh && sudo systemctl restart ssh
sudo systemctl status ssh --no-pager
sudo ss -tulnp | grep :22
```
*(Nếu Server đang bật tường lửa UFW, đảm bảo đã mở cổng 22 và 67: `sudo ufw allow 22/tcp && sudo ufw allow 67/udp`).*

### 3.2. Kết nối từ Ubuntu Client sang Server qua SSH
```bash
ping -c 3 192.168.10.10
ssh anhxuan-devops@192.168.10.10
```
* Lần đầu gõ `yes` để lưu Host Key vào `~/.ssh/known_hosts`, nhập mật khẩu của `anhxuan-devops`.
* Sau khi vào được Server, gõ `whoami && hostname` để xác nhận đang đứng trong `ubuntu-server`, rồi gõ `exit` để thoát.

---

## PHẦN 4: LỆNH CHẠY NHANH LÚC DEMO TRÊN LỚP (KHI ĐÃ CÀI SẴN)

1. **Server — Show Static IP & DHCP & SSH:**
   ```bash
   sudo cat /etc/netplan/01-netcfg.yaml && ip -4 a show enp10s0
   cat /etc/dhcp/dhcpd.conf && sudo systemctl status isc-dhcp-server --no-pager
   sudo systemctl status ssh --no-pager && sudo ss -tulnp | grep :22
   ```
2. **Client — Xin lại IP động & SSH sang Server:**
   ```bash
   nmcli dev disconnect enp2s0 && nmcli dev connect enp2s0 && ip -4 a show enp2s0
   ping -c 3 192.168.10.10 && ssh anhxuan-devops@192.168.10.10
   ```
3. **Server — Show bảng Lease sau khi Client xin IP:**
   ```bash
   tail -n 15 /var/lib/dhcp/dhcpd.leases
   ```
