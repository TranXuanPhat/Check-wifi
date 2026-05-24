#!/usr/bin/env bash
# check-wifi.sh — Kiem tra chat luong va toc do mang WiFi hien tai
# Chay: bash check-wifi.sh

set -u

GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; CYAN='\033[0;36m'; NC='\033[0m'

header() { echo -e "\n${CYAN}=== $1 ===${NC}"; }
ok()     { echo -e "${GREEN}[OK]${NC} $*"; }
warn()   { echo -e "${YELLOW}[!]${NC}  $*"; }
err()    { echo -e "${RED}[X]${NC}  $*"; }

# 1. Thong tin interface WiFi
header "1. Thiet bi WiFi"
IFACE=$(iw dev 2>/dev/null | awk '$1=="Interface"{print $2; exit}')
if [ -z "${IFACE:-}" ]; then
  err "Khong tim thay interface WiFi. Kiem tra lai card mang."
  exit 1
fi
ok "Interface: $IFACE"

# 2. SSID, tin hieu, toc do link
header "2. Tin hieu & toc do ket noi"
if command -v iw >/dev/null 2>&1; then
  iw dev "$IFACE" link | sed 's/^/   /'
else
  iwconfig "$IFACE" 2>/dev/null | sed 's/^/   /'
fi

SIGNAL=$(iw dev "$IFACE" link 2>/dev/null | awk -F': ' '/signal/{print $2}' | awk '{print $1}')
if [ -n "${SIGNAL:-}" ]; then
  if   [ "$SIGNAL" -ge -55 ]; then ok  "Tin hieu ${SIGNAL} dBm — Rat tot"
  elif [ "$SIGNAL" -ge -67 ]; then ok  "Tin hieu ${SIGNAL} dBm — Tot"
  elif [ "$SIGNAL" -ge -75 ]; then warn "Tin hieu ${SIGNAL} dBm — Trung binh, nen lai gan router"
  else                              err  "Tin hieu ${SIGNAL} dBm — Yeu, can chuyen vi tri"
  fi
fi

# 3. Kenh va bang tan
header "3. Kenh & bang tan"
FREQ=$(iw dev "$IFACE" link 2>/dev/null | awk '/freq:/{print $2}')
if [ -n "${FREQ:-}" ]; then
  if [ "$FREQ" -lt 3000 ]; then
    warn "Dang dung 2.4 GHz (freq=${FREQ} MHz) — cham hon. Neu router co 5 GHz, hay ket noi vao SSID 5 GHz."
  else
    ok "Dang dung 5 GHz (freq=${FREQ} MHz) — toc do toi uu."
  fi
fi

# 4. Do tre (latency) toi gateway va Internet
header "4. Do tre (ping)"
GW=$(ip route | awk '/default/{print $3; exit}')
if [ -n "${GW:-}" ]; then
  echo "   -> Router ($GW):"
  ping -c 4 -W 2 "$GW" 2>/dev/null | tail -2 | sed 's/^/   /' || err "Khong ping duoc router"
fi
echo "   -> Internet (1.1.1.1):"
ping -c 4 -W 2 1.1.1.1 2>/dev/null | tail -2 | sed 's/^/   /' || err "Khong ping duoc Internet"

# 5. DNS
header "5. Do tre DNS"
for d in 1.1.1.1 8.8.8.8 9.9.9.9; do
  T=$(LC_ALL=C dig @"$d" google.com +tries=1 +time=2 2>/dev/null | awk '/Query time/{print $4" "$5}')
  [ -n "$T" ] && echo "   $d : $T" || echo "   $d : (khong phan hoi / chua co dig)"
done

# 6. Toc do download/upload (speedtest)
header "6. Toc do download/upload"
if command -v speedtest >/dev/null 2>&1; then
  speedtest --accept-license --accept-gdpr 2>/dev/null | sed 's/^/   /'
elif command -v speedtest-cli >/dev/null 2>&1; then
  speedtest-cli --simple 2>/dev/null | sed 's/^/   /'
else
  warn "Chua cai speedtest. De do toc do, cai mot trong cac goi sau:"
  echo "      sudo apt install speedtest-cli           # phien ban Python (don gian)"
  echo "      # hoac Ookla chinh chu:"
  echo "      curl -s https://packagecloud.io/install/repositories/ookla/speedtest-cli/script.deb.sh | sudo bash"
  echo "      sudo apt install speedtest"
  echo "   Tam thoi do bang curl:"
  if command -v curl >/dev/null 2>&1; then
    echo "   -> Tai 50MB tu Cloudflare..."
    curl -o /dev/null -s -w "   Toc do tai: %{speed_download} B/s  (~ %{size_download} bytes trong %{time_total}s)\n" \
         "https://speed.cloudflare.com/__down?bytes=50000000"
  fi
fi

# 7. Mat goi (packet loss) keo dai 20 goi
header "7. Mat goi (20 ping)"
LOSS=$(ping -c 20 -i 0.2 -W 2 1.1.1.1 2>/dev/null | awk -F',' '/packet loss/{print $3}' | awk '{print $1}')
if [ -n "${LOSS:-}" ]; then
  echo "   Mat goi: $LOSS"
  PCT=${LOSS%\%}
  if [ "${PCT:-0}" -ge 5 ]; then warn "Mat goi cao — co the do nhieu song hoac tin hieu yeu."; else ok "Mang on dinh."; fi
fi

echo -e "\n${CYAN}=== HOAN TAT ===${NC}"
echo "Neu thay cham/khong on dinh, chay tiep: bash speedup-wifi.sh"
