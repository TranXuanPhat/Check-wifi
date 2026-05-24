#!/usr/bin/env bash
# restore-wifi.sh — Hoan tac moi thay doi do speedup-wifi.sh tao ra
# Chay: sudo bash restore-wifi.sh
#
# Ghi chu: check-wifi.sh chi doc thong tin, khong thay doi gi nen khong can hoan tac.

set -u

GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; CYAN='\033[0;36m'; NC='\033[0m'
header() { echo -e "\n${CYAN}=== $1 ===${NC}"; }
ok()     { echo -e "${GREEN}[OK]${NC} $*"; }
warn()   { echo -e "${YELLOW}[!]${NC}  $*"; }
err()    { echo -e "${RED}[X]${NC}  $*"; }

if [ "$(id -u)" -ne 0 ]; then
  err "Can quyen root. Chay lai: sudo bash $0"
  exit 1
fi

IFACE=$(iw dev 2>/dev/null | awk '$1=="Interface"{print $2; exit}')
[ -z "${IFACE:-}" ] && { err "Khong tim thay interface WiFi"; exit 1; }
ok "Khoi phuc cho interface: $IFACE"

# 1. Tra DNS ve tu dong (DHCP)
header "1. Tra DNS ve mac dinh (lay tu router/DHCP)"
CONN=$(nmcli -t -f NAME,DEVICE c show --active | awk -F: -v i="$IFACE" '$2==i{print $1; exit}')
if [ -n "${CONN:-}" ]; then
  echo "   Connection: $CONN"
  nmcli con mod "$CONN" ipv4.dns "" ipv4.ignore-auto-dns no
  nmcli con mod "$CONN" ipv6.dns "" ipv6.ignore-auto-dns no
  nmcli con down "$CONN" >/dev/null 2>&1; nmcli con up "$CONN" >/dev/null 2>&1
  ok "Da xoa DNS thu cong, dung lai DNS tu DHCP"
else
  warn "Khong tim thay connection cho $IFACE — bo qua"
fi

# 2. Bat lai power-saving cua WiFi (mac dinh cua he thong)
header "2. Bat lai che do tiet kiem dien WiFi"
iw dev "$IFACE" set power_save on 2>/dev/null && ok "Da bat lai power_save (runtime)"
CFG=/etc/NetworkManager/conf.d/wifi-powersave-off.conf
if [ -f "$CFG" ]; then
  rm -f "$CFG" && ok "Da xoa $CFG"
  systemctl reload NetworkManager 2>/dev/null || systemctl restart NetworkManager 2>/dev/null
else
  warn "Khong thay $CFG — co the chua tao bao gio"
fi

# 3. Go bo tuning sysctl (BBR, buffer, fastopen...)
header "3. Go bo tuning sysctl"
SYSCTL=/etc/sysctl.d/99-wifi-speedup.conf
if [ -f "$SYSCTL" ]; then
  rm -f "$SYSCTL" && ok "Da xoa $SYSCTL"
else
  warn "Khong thay $SYSCTL"
fi

# Reset cac tham so runtime ve mac dinh kernel
# (chi nhung gi speedup-wifi.sh da chinh)
sysctl -w net.core.default_qdisc=fq_codel >/dev/null 2>&1
sysctl -w net.ipv4.tcp_congestion_control=cubic >/dev/null 2>&1
sysctl -w net.core.rmem_max=212992 >/dev/null 2>&1
sysctl -w net.core.wmem_max=212992 >/dev/null 2>&1
sysctl -w net.ipv4.tcp_rmem="4096 131072 6291456" >/dev/null 2>&1
sysctl -w net.ipv4.tcp_wmem="4096 16384 4194304" >/dev/null 2>&1
sysctl -w net.ipv4.tcp_fastopen=1 >/dev/null 2>&1
sysctl -w net.ipv4.tcp_fin_timeout=60 >/dev/null 2>&1
sysctl -w net.ipv4.tcp_keepalive_time=7200 >/dev/null 2>&1
sysctl -w net.core.somaxconn=4096 >/dev/null 2>&1
sysctl -w net.core.netdev_max_backlog=1000 >/dev/null 2>&1
sysctl --system >/dev/null 2>&1
CC=$(sysctl -n net.ipv4.tcp_congestion_control)
ok "tcp_congestion_control hien tai: $CC (mac dinh: cubic)"

# 4. Tra MTU ve mac dinh 1500
header "4. Tra MTU ve 1500"
CURR_MTU=$(ip link show "$IFACE" | awk '{for(i=1;i<=NF;i++) if($i=="mtu") print $(i+1)}')
echo "   MTU hien tai: $CURR_MTU"
if [ "$CURR_MTU" != "1500" ]; then
  ip link set "$IFACE" mtu 1500 && ok "Da doi MTU -> 1500"
else
  ok "MTU da o 1500, khong can doi"
fi

# 5. Xoa cache DNS (de chac chan)
header "5. Xoa cache DNS"
command -v resolvectl >/dev/null 2>&1 && resolvectl flush-caches && ok "Da xoa DNS cache"

echo -e "\n${CYAN}=== HOAN TAT — Da khoi phuc trang thai ban dau ===${NC}"
echo "Nen reboot de chac chan moi thay doi (nhat la NetworkManager) duoc reset hoan toan:"
echo "   sudo reboot"
