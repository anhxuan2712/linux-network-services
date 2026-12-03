# KỊCH BẢN DEMO BÀI LAB 3 (FILE TẠM — XÓA SAU KHI THUYẾT TRÌNH)

## 1. Demo cài đặt IP tĩnh (Static IP) trên **Ubuntu Server**
*(Cho xem file cấu hình Netplan, áp dụng lại và kiểm tra IP `192.168.10.10/24` trên `enp10s0`):*
```bash
sudo cat /etc/netplan/01-netcfg.yaml
sudo netplan apply
ip -4 a show enp10s0
```

---

## 2. Demo DHCP Server cấp IP cho **Ubuntu Client**

* **Trên Ubuntu Server** *(show card lắng nghe, file cấu hình dải `100–150` và trạng thái chạy)*:
  ```bash
  grep INTERFACESv4 /etc/default/isc-dhcp-server
  cat /etc/dhcp/dhcpd.conf
  sudo systemctl status isc-dhcp-server --no-pager
  ```

* **Trên Ubuntu Server — Bật theo dõi trực tiếp tiến trình DORA (`Discover → Offer → Request → Acknowledge`) trước khi Client xin IP:**
  ```bash
  # Cách 1 (Khuyên dùng - hiện rõ từng dòng DHCPDISCOVER / DHCPOFFER / DHCPREQUEST / DHCPACK):
  sudo journalctl -u isc-dhcp-server -f

  # Cách 2 (Bắt gói tin thực tế trên card enp10s0 cổng 67/68 UDP):
  sudo tcpdump -i enp10s0 -n port 67 or port 68
  ```
  *(Để nguyên cửa sổ này chạy, sau đó sang Client thực hiện bước dưới đây để thấy 4 bước DORA nhảy trực tiếp; bấm `Ctrl + C` để thoát khi xem xong).*

* **Trên Ubuntu Client** *(ngắt/bật lại mạng để kích hoạt DORA và xin lại IP động `192.168.10.100/24`)*:
  ```bash
  nmcli dev disconnect enp2s0 && nmcli dev connect enp2s0
  ip -4 a show enp2s0
  ```

* **Quay lại Ubuntu Server** *(show bảng lease chứng minh Server đã cấp IP cho MAC của Client)*:
  ```bash
  tail -n 15 /var/lib/dhcp/dhcpd.leases
  ```

---

## 3. Demo bật SSH trên Server & kết nối từ **Ubuntu Client**

* **Trên Ubuntu Server** *(chứng minh `ssh` đang `active (running)` và mở cổng `22`)*:
  ```bash
  sudo systemctl status ssh --no-pager
  sudo ss -tulnp | grep :22
  ```

* **Trên Ubuntu Client** *(ping kiểm tra thông mạng rồi SSH vào Server)*:
  ```bash
  ping -c 3 192.168.10.10
  ssh anhxuan-devops@192.168.10.10
  ```
  *(Nhập mật khẩu của `anhxuan-devops`, thấy dấu nhắc đổi thành `anhxuan-devops@ubuntu-server:~$` là hoàn tất trọn vẹn Bài Lab 3!).*
