# Encrypted Remote Access VPN & Hardened Linux Bastion Lab

## Problem Statement
Exposing internal administrative portals, dashboards, or databases directly to the public internet invites continuous port scanning, credential stuffing, and service exploitation. Furthermore, unencrypted remote access leaks sensitive session data across untrusted networks. This project implements a zero-exposure internal web application protected behind a split-tunnel **WireGuard** VPN bastion on Ubuntu Linux, enforcing strict asymmetric key hygiene and firewall interface segmentation.

## Lab Architecture & Environment

![Architecture Diagram](architecture/topology.png)

- **VPN Bastion Server (`ubuntu`):** `eth0` (`192.168.139.38`) | Virtual VPN interface `wg0` (`10.200.200.1/24`, UDP `51820`) hosting an internal-only `nginx` portal bound strictly to `10.200.200.1:8080`.
- **Remote Peer / External Probe (`kali`):** `eth0` (`192.168.139.226`) | Virtual VPN interface `wg0` (`10.200.200.2/24`) testing external port isolation before tunnel activation and encrypted access after tunnel handshake.
- **Monitoring & Design (`macOS`):** Wireshark (dual-interface packet inspection), `tcpdump`, `journalctl` privilege auditing, and Cisco Packet Tracer.

## Security Controls Implemented
1. **Zero-Trust Key Generation Hygiene:**
   - Each endpoint generated its Curve25519 key pair locally (`wg genkey`), ensuring private keys never leave their host machine and only public keys are exchanged between peers.
2. **Service Binding & Interface-Based Firewall Segmentation (`nginx` + `ufw`):**
   - Configured `nginx` to listen exclusively on `10.200.200.1:8080` rather than `0.0.0.0`, eliminating external listener exposure.
   - Configured `ufw` to permit inbound WireGuard handshakes (`51820/udp`) while allowing TCP `8080` **only** on the decrypted `wg0` virtual interface (`allow in on wg0 to any port 8080`).
3. **Split-Tunnel Layer 3 Encapsulation (`WireGuard`):**
   - Configured `AllowedIPs = 10.200.200.0/24` on the client peer so internal corporate subnet traffic is encapsulated inside encrypted UDP packets while general traffic remains isolated.
4. **Host Privilege Auditing (`journalctl`):**
   - Captured structured administrative privilege-escalation logs (`_COMM=sudo`) to maintain accountability on the bastion host.

## Measurable Results (Before vs. After VPN Tunnel)

| Verification Metric | Without VPN Tunnel (External View) | With Active WireGuard Tunnel (`wg0`) | Verification Method |
| :--- | :--- | :--- | :--- |
| **Port `8080` Reachability** | `8080/tcp filtered` (`curl` timeout) | `HTTP/1.1 200 OK` (`10.200.200.1:8080`) | `nmap -p 8080` & `curl` |
| **Physical Wire (`eth0`) Visibility** | N/A | Encrypted `WireGuard` UDP `51820` only | `tcpdump -i eth0` & Wireshark |
| **Virtual Tunnel (`wg0`) Visibility** | Interface inactive | Decrypted inner HTTP/TCP (`10.200.200.2 → .1`) | `tcpdump -i wg0` & Wireshark |
| **Key Exchange Model** | N/A | Local private keys; public-key-only peer auth | `wg show` & sanitized configs |

### Packet-Level Verification (Wireshark)

#### 1. Outer Physical Interface (`eth0`) — Encrypted WireGuard UDP Encapsulation
![Wireshark Encrypted Outer](screenshots/01-wireshark-eth0-encrypted.png)
*On `eth0` (`192.168.139.226` ↔ `192.168.139.38:51820`), all inner IP headers and HTTP payloads are encapsulated inside encrypted WireGuard UDP transport frames.*

#### 2. Inner Virtual Interface (`wg0`) — Decrypted Internal Portal Session
![Wireshark Decrypted Inner](screenshots/02-wireshark-wg0-decrypted.png)
*Inside `wg0` (`10.200.200.2` ↔ `10.200.200.1:8080`), the decrypted inner packet stream completes a standard TCP 3-way handshake and serves the restricted internal web application.*

## Repository Structure
- `architecture/` — Cisco Packet Tracer topology (`.pkt`) and exported architecture diagram (`.png`).
- `screenshots/` — Dual-interface Wireshark captures contrasting encrypted `eth0` traffic with decrypted `wg0` traffic.
- `configs/` — Redacted `wg0` server configuration, `ufw` interface rules, and internal `nginx` server block.
- `audit-logs/` — External blocked baseline logs, split-tunnel routing tables, `wg show` handshake output, and `sudo` audit trails.
- `pcaps/` — Synchronized `tcpdump` captures from `eth0` and `wg0`.
- `scripts/` — Automated bastion provisioning script (`setup-vpn-bastion.sh`).
