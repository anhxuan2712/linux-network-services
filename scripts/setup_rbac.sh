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
