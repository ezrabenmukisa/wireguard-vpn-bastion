#!/usr/bin/env bash
# Configures WireGuard VPN Bastion (10.200.200.1) and internal-only Nginx portal (8080)
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "[!] Run as root: sudo $0 <CLIENT_PUBLIC_KEY>"
  exit 1
fi

CLIENT_PUB="${1:?Usage: sudo $0 <CLIENT_PUBLIC_KEY>}"

apt-get update -y && apt-get install -y wireguard wireguard-tools nginx ufw

mkdir -p /var/www/internal-portal
echo "<h1>CONFIDENTIAL: Internal Engineering Dashboard (VPN Access Only)</h1>" > /var/www/internal-portal/index.html

cat << 'NGINX_EOF' > /etc/nginx/sites-available/internal-portal
server {
    listen 10.200.200.1:8080;
    root /var/www/internal-portal;
    index index.html;
}
NGINX_EOF
ln -sf /etc/nginx/sites-available/internal-portal /etc/nginx/sites-enabled/

mkdir -p /etc/wireguard && chmod 700 /etc/wireguard
wg genkey | tee /etc/wireguard/server_private.key | wg pubkey > /etc/wireguard/server_public.key
chmod 600 /etc/wireguard/server_private.key
SERVER_PRIV=$(cat /etc/wireguard/server_private.key)

cat << WG_EOF > /etc/wireguard/wg0.conf
[Interface]
Address = 10.200.200.1/24
ListenPort = 51820
PrivateKey = $SERVER_PRIV

[Peer]
PublicKey = $CLIENT_PUB
AllowedIPs = 10.200.200.2/32
WG_EOF
chmod 600 /etc/wireguard/wg0.conf

ufw allow 51820/udp comment 'Allow WireGuard VPN Tunnel'
ufw allow in on wg0 to any port 8080 proto tcp comment 'Allow Internal Portal via VPN only'

systemctl enable --now wg-quick@wg0
nginx -t && systemctl reload nginx
echo "[+] Bastion active. Server Public Key: $(cat /etc/wireguard/server_public.key)"
