#!/bin/bash
# share_internet.sh
# Shares internet from one interface to another (permanent)
#
# Usage:
#   sudo ./share_internet.sh [OPTIONS]
#
# Options:
#   -w, --wan <iface>   WAN (internet) interface  (default: wlan0)
#   -l, --lan <iface>   LAN (share to) interface  (default: eth0)
#   -i, --ip  <ip>      Static IP for LAN iface   (default: 192.168.50.1)
#   -h, --help          Show this help message
#
# Examples:
#   sudo ./share_internet.sh
#   sudo ./share_internet.sh -w wlan0 -l eth1
#   sudo ./share_internet.sh --wan enp3s0 --lan eth0 --ip 10.0.0.1

set -e

# --- Defaults ---
WAN="wlan0"
LAN="eth0"
ETH_IP="192.168.50.1"

# --- Argument parsing ---
usage() {
  sed -n '3,14p' "$0" | sed 's/^# \{0,1\}//'
  exit 0
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -w|--wan) WAN="$2"; shift 2 ;;
    -l|--lan) LAN="$2"; shift 2 ;;
    -i|--ip)  ETH_IP="$2"; shift 2 ;;
    -h|--help) usage ;;
    *) echo "Unknown option: $1"; usage ;;
  esac
done

# Derive DHCP range from the chosen IP (replaces last octet with 100-200)
BASE_IP="${ETH_IP%.*}"
DHCP_START="${BASE_IP}.100"
DHCP_END="${BASE_IP}.200"

# --- Root check ---
if [[ $EUID -ne 0 ]]; then
  echo "Please run as root: sudo $0 $*"
  exit 1
fi

# --- Validate interfaces exist ---
for IFACE in "$WAN" "$LAN"; do
  if ! ip link show "$IFACE" &>/dev/null; then
    echo "Error: interface '$IFACE' not found. Available interfaces:"
    ip -o link show | awk -F': ' '{print "  "$2}'
    exit 1
  fi
done

echo "============================================"
echo "  WAN (internet) : $WAN"
echo "  LAN (share to) : $LAN  ($ETH_IP)"
echo "  DHCP range     : $DHCP_START - $DHCP_END"
echo "============================================"
echo ""

echo "[1/6] Enabling IP forwarding..."
echo "net.ipv4.ip_forward=1" > /etc/sysctl.d/99-ip-forward.conf
sysctl -p /etc/sysctl.d/99-ip-forward.conf

echo "[2/6] Configuring $LAN static IP..."
cat > /etc/network/interfaces.d/${LAN}-share.cfg << EOF
auto ${LAN}
iface ${LAN} inet static
    address ${ETH_IP}
    netmask 255.255.255.0
EOF
ip addr flush dev "$LAN" 2>/dev/null || true
ip addr add "${ETH_IP}/24" dev "$LAN"
ip link set "$LAN" up

echo "[3/6] Setting up iptables NAT rules..."
iptables -t nat -C POSTROUTING -o "$WAN" -j MASQUERADE 2>/dev/null || \
  iptables -t nat -A POSTROUTING -o "$WAN" -j MASQUERADE

iptables -C FORWARD -i "$WAN" -o "$LAN" -m state --state RELATED,ESTABLISHED -j ACCEPT 2>/dev/null || \
  iptables -A FORWARD -i "$WAN" -o "$LAN" -m state --state RELATED,ESTABLISHED -j ACCEPT

iptables -C FORWARD -i "$LAN" -o "$WAN" -j ACCEPT 2>/dev/null || \
  iptables -A FORWARD -i "$LAN" -o "$WAN" -j ACCEPT

echo "[4/6] Saving iptables rules..."
apt-get install -y iptables-persistent -qq
netfilter-persistent save

echo "[5/6] Configuring dnsmasq..."
apt-get install -y dnsmasq -qq

# Back up existing config if present
[[ -f /etc/dnsmasq.conf ]] && cp /etc/dnsmasq.conf /etc/dnsmasq.conf.bak

cat > /etc/dnsmasq.d/${LAN}-share.conf << EOF
interface=${LAN}
bind-interfaces
dhcp-range=${DHCP_START},${DHCP_END},255.255.255.0,24h
dhcp-option=3,${ETH_IP}
dhcp-option=6,8.8.8.8,8.8.4.4
EOF

echo "[6/6] Starting and enabling dnsmasq..."
systemctl enable dnsmasq
systemctl restart dnsmasq

echo ""
echo "Done! Internet sharing is active and will persist across reboots."
echo "  $WAN  -->  $LAN ($ETH_IP)"
echo "  DHCP range: $DHCP_START - $DHCP_END"
