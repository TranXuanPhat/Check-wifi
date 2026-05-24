#!/usr/bin/env bash
# speedup-wifi.sh — Toi uu (tang toc) ket noi WiFi tren Linux
# Yeu cau: chay voi sudo de ap dung cac thay doi he thong
# Chay: sudo bash speedup-wifi.sh

set -u

GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; CYAN='\033[0;36m'; NC='\033[0m'
header() { echo -e "\n${CYAN}=== $1 ===${NC}"; }
ok()     { echo -e "${GREEN}[OK]${NC} $*"; }
warn()   { echo -e "${YELLOW}[!]${NC}  $*"; }
err()    { echo -e "${RED}[X]${NC}  $*"; }

if [ "$(id -u)" -ne 0 ]; then
  warn "Script can chay voi quyen root de doi DNS/MTU/sysctl. Hay chay lai voi: sudo bash $0"
  echo "Tiep tuc o che do chi kiem tra (khong thay doi gi)..."
  DRY=1
else
  DRY=0
fi

IFACE=$(iw dev 2>/dev/null | awk '$1=="Interface"{print $2; exit}')
[ -z "${IFACE:-}" ] && { err "Khong tim thay interface WiFi"; exit 1; }
ok "Toi uu cho interface: $IFACE"

# 1. Doi DNS sang Cloudflare + Google (nhanh hon DNS ISP)
header "1. Doi DNS sang Cloudflare/Google"
CONN=$(nmcli -t -f NAME,DEVICE c show --active | awk -F: -v i="$IFACE" '$2==i{print $1; exit}')
if [ -n "${CONN:-}" ]; then
  echo "   Connection dang dung: $CONN"
  if [ "$DRY" -eq 0 ]; then
    nmcli con mod "$CONN" ipv4.dns "1.1.1.1 8.8.8.8" ipv4.ignore-auto-dns yes
    nmcli con mod "$CONN" ipv6.dns "2606:4700:4700::1111 2001:4860:4860::8888" ipv6.ignore-auto-dns yes
    nmcli con down "$CONN" >/dev/null 2>&1; nmcli con up "$CONN" >/dev/null 2>&1
    ok "Da doi DNS thanh 1.1.1.1 / 8.8.8.8"
  else
    warn "(dry-run) Bo qua doi DNS — can sudo"
  fi
else
  warn "Khong tim thay NetworkManager connection cho $IFACE"
fi

# 2. Tat power-saving cua card WiFi (giam latency, tang throughput)
header "2. Tat che do tiet kiem dien cua WiFi"
CURR_PS=$(iw dev "$IFACE" get power_save 2>/dev/null | awk '{print $NF}')
echo "   Hien tai: power_save = $CURR_PS"
if [ "$DRY" -eq 0 ]; then
  iw dev "$IFACE" set power_save off && ok "Da tat power_save"
  # Lam vinh vien cho NetworkManager
  CFG=/etc/NetworkManager/conf.d/wifi-powersave-off.conf
  cat > "$CFG" <<EOF
[connection]
wifi.powersave = 2
EOF
  ok "Da ghi $CFG (vinh vien sau khi reboot)"
else
  warn "(dry-run) Bo qua — can sudo"
fi

# 3. Tuning TCP / sysctl cho mang nhanh hon
header "3. Tuning TCP (BBR + buffer lon hon)"
SYSCTL=/etc/sysctl.d/99-wifi-speedup.conf
if [ "$DRY" -eq 0 ]; then
  cat > "$SYSCTL" <<'EOF'
# Su dung BBR (Google) — thuat toan congestion tot hon cubic mac dinh
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr

# Tang buffer cho throughput cao
net.core.rmem_max = 26214400
net.core.wmem_max = 26214400
net.ipv4.tcp_rmem = 4096 87380 26214400
net.ipv4.tcp_wmem = 4096 65536 26214400

# Bat fast-open & giam thoi gian giu ket noi cu
net.ipv4.tcp_fastopen = 3
net.ipv4.tcp_fin_timeout = 15
net.ipv4.tcp_keepalive_time = 300

# Tang so ket noi dong thoi
net.core.somaxconn = 4096
net.core.netdev_max_backlog = 16384
EOF
  sysctl --system >/dev/null 2>&1
  CC=$(sysctl -n net.ipv4.tcp_congestion_control)
  ok "Da ap dung sysctl. tcp_congestion_control = $CC"
else
  warn "(dry-run) Bo qua — can sudo"
fi

# 4. MTU — kiem tra MTU toi uu de tranh fragment
header "4. Kiem tra MTU"
CURR_MTU=$(ip link show "$IFACE" | awk '{for(i=1;i<=NF;i++) if($i=="mtu") print $(i+1)}')
echo "   MTU hien tai: $CURR_MTU"
# Tim MTU lon nhat khong bi fragment toi 1.1.1.1
BEST=0
for size in 1500 1492 1472 1454 1400; do
  pl=$((size-28))
  if ping -c1 -W1 -M do -s "$pl" 1.1.1.1 >/dev/null 2>&1; then
    BEST=$size; break
  fi
done
if [ "$BEST" -gt 0 ]; then
  echo "   MTU toi uu (khong fragment): $BEST"
  if [ "$BEST" != "$CURR_MTU" ] && [ "$DRY" -eq 0 ]; then
    ip link set "$IFACE" mtu "$BEST" && ok "Da doi MTU -> $BEST"
  fi
fi

# 5. Xoa cache DNS systemd-resolved
header "5. Xoa cache DNS"
if [ "$DRY" -eq 0 ] && command -v resolvectl >/dev/null 2>&1; then
  resolvectl flush-caches && ok "Da xoa DNS cache"
fi

# 6. Roaming: yeu cau roam neu signal yeu (chi goi y)
header "6. Goi y khac"
echo "   - Neu router co ca 2.4 GHz va 5 GHz: ket noi vao SSID 5 GHz khi o gan router."
echo "   - Doi kenh router (vd 1/6/11 cho 2.4 GHz; 36/40/44/149 cho 5 GHz) neu nhieu hang xom."
echo "   - Khoi dong lai router moi 1-2 tuan."
echo "   - Cap nhat firmware router va driver WiFi: sudo apt update && sudo apt full-upgrade"

echo -e "\n${CYAN}=== HOAN TAT — Hay chay lai 'bash check-wifi.sh' de so sanh truoc/sau ===${NC}"
