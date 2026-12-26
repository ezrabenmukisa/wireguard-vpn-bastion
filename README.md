# Encrypted Remote Access VPN & Hardened Linux Bastion

## Problem Statement
When a company puts an internal dashboard or database directly on the public internet, attackers immediately find it with port scanners and bombard it with login attacks. On the other hand, letting remote workers connect over unencrypted links exposes sensitive data on untrusted networks.

In this lab, I built an internal-only web portal on an Ubuntu server (`192.168.139.38`) and hid it behind a **WireGuard VPN**. Without the VPN tunnel active, the web portal is completely unreachable and invisible to external scans. Once an authorized peer (`kali`) connects over WireGuard, its traffic travels inside an encrypted UDP tunnel (`10.200.200.0/24`) and reaches the internal web app safely.

## Lab Architecture & Environment

![Architecture Diagram](architecture/wireguard-bastion-topology.png)

- **Ubuntu Server (VPN Gateway & Internal App):**
  - Physical interface `eth0` (`192.168.139.38`): Listens only for encrypted WireGuard traffic on `UDP 51820`.
  - Virtual VPN interface `wg0` (`10.200.200.1`): Hosts an internal-only `nginx` dashboard on port `8080`.
- **Kali Linux (External Attacker → Authorized Remote Peer):**
  - Physical interface `eth0` (`192.168.139.226`): Used first to test external port scans before connecting to the VPN.
  - Virtual VPN interface `wg0` (`10.200.200.2`): Used after authenticating to reach `http://10.200.200.1:8080`.
- **macOS Host (Monitoring & Design):** Wireshark for packet inspection, `tcpdump`, `journalctl` for privilege logs, and Cisco Packet Tracer for the network diagram.

## What I Built & Configured
1. **Local Key Generation (No Shared Private Keys):**
   - Ubuntu and Kali each generated their own private and public keys locally (`wg genkey`). Private keys never left their machines—only public keys were exchanged.
2. **Internal-Only Web Service (`nginx`) & Interface Firewall (`ufw`):**
   - Configured `nginx` to listen **only** on the private VPN IP (`10.200.200.1:8080`), not on the external Ethernet IP (`192.168.139.38`).
   - Configured `ufw` to open `UDP 51820` for WireGuard handshakes while restricting `TCP 8080` strictly to traffic coming through the `wg0` interface.
3. **Split-Tunnel Routing (`WireGuard`):**
   - Set `AllowedIPs = 10.200.200.0/24` on Kali so only traffic meant for the private VPN subnet enters the encrypted tunnel, leaving regular traffic untouched.
4. **Privilege Action Logging (`journalctl`):**
   - Exported `sudo` execution logs on Ubuntu to keep a clear audit trail of administrative changes on the bastion host.

## Test Results: External View vs. VPN Tunnel View

| Test Scenario | External Attacker (No VPN) | Authorized Peer (With WireGuard VPN) | How It Was Verified |
| :--- | :--- | :--- | :--- |
| **Access to Web Portal (`Port 8080`)** | **Blocked / Filtered** (`curl` times out) | **Allowed** (`HTTP/1.1 200 OK` on `10.200.200.1:8080`) | `nmap -p 8080` & `curl` |
| **What Appears on Physical Wire (`eth0`)** | Dropped `SYN` probes to port `8080` | Encrypted `WireGuard` UDP packets on port `51820` | `tcpdump -i eth0` & Wireshark |
| **What Appears Inside Tunnel (`wg0`)** | Tunnel does not exist | Plaintext TCP handshake & HTTP `GET /` request | `tcpdump -i wg0` & Wireshark |
| **Peer Authentication** | Rejected (no valid cryptographic key) | Verified via Curve25519 public key handshake | `wg show` |

## Packet-Level Verification (Wireshark)

### 1. Outer Physical Interface (`eth0`) — Encrypted WireGuard Traffic
![Wireshark Encrypted Outer](screenshots/01-wireshark-eth0-encrypted.png)
*Capturing on `eth0` (`192.168.139.226` ↔ `192.168.139.38:51820`) shows that an eavesdropper on the physical network sees only encrypted WireGuard UDP packets—the inner IP addresses and HTTP page contents are completely hidden.*

### 2. Inner Virtual Interface (`wg0`) — Decrypted Internal Session
![Wireshark Decrypted Inner](screenshots/02-wireshark-wg0-decrypted.png)
*Capturing on `wg0` (`10.200.200.2` ↔ `10.200.200.1:8080`) shows the decrypted traffic inside the tunnel: a standard TCP 3-way handshake followed by the HTTP request to the internal dashboard.*

## Repository Structure
- `architecture/` - Cisco Packet Tracer topology (`.pkt`) and exported diagram (`.png`).
- `screenshots/` - Wireshark captures comparing encrypted `eth0` packets with decrypted `wg0` packets.
- `configs/` - Sanitized `wg0` server config, `ufw` firewall rules, and internal `nginx` site config.
- `audit-logs/` - External scan outputs, split-tunnel routing table, `wg show` output, and `sudo` logs.
- `pcaps/` - Raw `tcpdump` captures from `eth0` and `wg0`.
- `scripts/` - Setup script (`setup-vpn-bastion.sh`) to automate the Ubuntu bastion configuration.
