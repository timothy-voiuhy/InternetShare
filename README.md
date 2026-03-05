# Internet Sharing Script

This repository provides `shareInternet.sh`, a Bash script that shares internet from a WAN interface (for example Wi-Fi) to a LAN interface (for example Ethernet), with persistent settings across reboots.

## What it does

When run as root, the script:

1. Enables IPv4 forwarding (`/etc/sysctl.d/99-ip-forward.conf`).
2. Assigns a static IP to the LAN interface (`/etc/network/interfaces.d/<lan>-share.cfg`).
3. Adds NAT and forwarding rules with `iptables`.
4. Installs and saves firewall rules via `iptables-persistent`.
5. Installs and configures `dnsmasq` DHCP on the LAN interface (`/etc/dnsmasq.d/<lan>-share.conf`).
6. Enables and restarts `dnsmasq`.

## Requirements

- Debian/Ubuntu-based system (uses `apt-get`).
- Root privileges (`sudo`).
- Existing network interfaces for WAN and LAN.
- `systemd` (script uses `systemctl`).

## Usage

```bash
sudo ./shareInternet.sh [OPTIONS]
```

Options:

- `-w, --wan <iface>` WAN (internet) interface. Default: `wlan0`
- `-l, --lan <iface>` LAN (shared) interface. Default: `eth0`
- `-i, --ip <ip>` Static IP for LAN interface. Default: `192.168.50.1`
- `-h, --help` Show help

Examples:

```bash
sudo ./shareInternet.sh
sudo ./shareInternet.sh -w wlan0 -l eth1
sudo ./shareInternet.sh --wan enp3s0 --lan eth0 --ip 10.0.0.1
```

The DHCP range is derived from the LAN IP subnet and defaults to:

- Start: `<LAN_SUBNET>.100`
- End: `<LAN_SUBNET>.200`

## Important notes

- The script modifies system network and firewall configuration.
- It may conflict with NetworkManager or Netplan-managed interface config, depending on your setup.
- Existing `/etc/dnsmasq.conf` is backed up to `/etc/dnsmasq.conf.bak` if present.
- Running this on a remote machine may interrupt connectivity if interface settings change.

## Verify after running

Use these commands to validate:

```bash
ip addr show <lan_iface>
sysctl net.ipv4.ip_forward
iptables -t nat -S
systemctl status dnsmasq
```
