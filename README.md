# homelab
Homelab documentation to showcase developing skills in IT.

## Homelab
A single-node Proxmox homelab I use to practice the day-to-day work of IT support: network segmentation, DNS and DHCP, remote access, file sharing, backups, and supporting real users (family and friends across western Canada). Everything here is something I run, break, and fix on a regular basis.

Skills demonstrated: VLAN segmentation · DNS filtering · Remote access (VPN and reverse proxy) · SMB file shares · Help desk ticketing (GLPI) · Linux administration · Monitoring and alerting · Backups and recovery · Troubleshooting and documentation

## Network Design

Generic IP addresses have been filled in.

<img width="1572" height="693" alt="Network Layout 01" src="https://github.com/user-attachments/assets/980b5acc-1dca-4737-821f-c929bd01e88b" />

<ins>VLANs </ins>
| VLAN | Subnet | Purpose | notes |
|--|--|--|--|
| **Default** | 10.1.1.0/26 | Trusted devices, some services, and the Proxmox Host | Firewall rules: Access and return for IoT and DMZ
| **IoT:** | 10.1.1.160/27 | Smart Devices | Firewall rules: Can be accessed by default only. IP specific rules allow media drive access.
| **DMZ:** | 10.1.1.64/27 | Services reachable from outside via VPN | (see Remote Access below) Firewall rules: can be accessed by default only
| **Guest:** | 10.1.1.224/27 | Internet only | 

<ins> Network Hardware </ins>
| Device | Purpose |
|--|--|
|**UniFI Cloud Gateway Ultra:**|Router, firewall, DHCP, inter-VLAN routing, WireGuard server|
|**UniFi U7 Lite:**|Wi-Fi 7 access point with SSIDs mapped to VLANs|
|**Linksys unmanaged switches**|Wired port expansion

**VLAN assignment:** Wireless devices join a VLAN through the SSID they connect to, since each SSID is mapped to a VLAN on the access point. Wired Proxmox guests are placed on a VLAN by tagging their traffic on a VLAN-aware Proxmox bridge. The Linksys switches are unmanaged and can't tag VLANs. The 10.1.1.96/27, 10.1.1.128/27 and 10.1.1.192/27 ranges are unassigned and reserved for future use.

**Remote access:** WireGuard connects my own devices to internal services from anywhere. I also share services with friends, which makes me their support contact when access breaks. Each user and device has its own split-tunnel WireGuard config.

## DNS, reverse proxy, and TLS

Every service is reached by a name like `jellyfin.example.ca` over HTTPS instead of an IP address and port. Three pieces make that work.

**Pi-hole (DNS).** Besides filtering ads and trackers network-wide, Pi-hole serves my internal names. One local A record, `npm.example.ca`, points at the Nginx Proxy Manager container's LAN IP, and each service gets a CNAME, `<service>.example.ca`, that targets it. Adding a service means adding one CNAME, and if Nginx Proxy Manager ever moves, I update one record instead of thirty.

**Nginx Proxy Manager (reverse proxy).** Each proxy host in NPM maps a hostname to a container's local `IP:port`. Services keep their default ports and I only need to remember a name. NPM terminates HTTPS and forwards the request to the service.

**Let's Encrypt wildcard certificate (TLS).** One `*.example.ca` certificate covers every service. NPM requests and renews it automatically with the DNS challenge through the Cloudflare API, which proves domain ownership by creating a temporary DNS record, so no ports are opened for validation.

**Access model.** The names are defined only in Pi-hole, so they resolve only for devices that use it.

----------

## Operations

- **Monitoring:** A Glance dashboard shows the Proxmox host's CPU, memory and boot-disk usage, read through the Proxmox API with a read-only token, and checks each service by requesting its URL. A service that stops answering shows as "Timed Out", so I can see what's down at a glance. A response check shows that a service is reachable, not that it works correctly, so backups, scheduled jobs and drive health have their own alerts (see below).
- **Alerting:** A self-hosted ntfy server sends push notifications to my phone, at home and over WireGuard. Access is deny-by-default, and each service has its own send-only account, so a leaked credential can't read or post to other topics. Proxmox sends alerts for problems only. Scheduled scripts run through a wrapper that sends an alert if they fail, and smartd runs scheduled drive self-tests and alerts on errors.
- **Help desk:** I log and track support requests in GLPI, an open-source ticketing system. A webhook pushes each new ticket to my phone through ntfy.
- **Backups:** Proxmox backup jobs write compressed snapshot-mode backups to `/mnt/backups`, on a different physical drive from the boot SSD. Containers back up nightly and the CachyOS VM weekly, with short retention. A nightly script archives the host configuration (storage definitions, network, fstab, Samba, GPU passthrough settings) and alerts through ntfy if it fails. Full details and recovery steps are in docs/backups-and-updates.md.
- **Updates:** A weekly script snapshots each running container, then patches its OS packages, and alerts through ntfy if it fails. Applications installed outside the package manager, and the Proxmox host itself, are updated by hand after a backup check, because a kernel or app update can break GPU passthrough or an app's database. If an update goes wrong, I roll the container back to its pre-update snapshot or restore it from backup. The scripts are in scripts/.

----------

## Hardware
<ins> Proxmox Host Hardware </ins>

|  | Device | Roll |
|--|--|--|
|**CPU**|AMD Ryzen 7 8700G (8 cores / 16 threads)| Proxmox host CPU
|**Integrated Graphics**|Radeon 780M integrated graphics | Hardware acceleration for Jellyfin, Immich, Ollama, and Paperless-AI|
|**RAM**|2 × 16 GB  DDR5-6000| Proxmox host RAM
|**PCIe devices**|NVIDIA GeForce RTX 5060 | PCIe passthrough to the CachyOS VM, which is my daily-driver desktop|
|**Storage**|1 TB SSD + three hard drives (2 TB and 2 × 8 TB) see Storage below |SSD for the OS and guest disks; hard drives for media, photos, documents, and backups, shared over SMB	|
|**Chassis**| Standard ATX full-tower | Case for the Proxmox host. 3 x 5.25" drive bays. 6 x 3.5" drive bays. 4 x 2.5" drive bays|

## Storage

| Drive | Size and type | Layout | Mount points | Used for
|--|--|--|--|--|
| sda| 1 TB SSD| EFI partition + LVM (root, swap, thin pool)| `/`| Proxmox OS and all container/VM disks |
| sdb |8 TB HDD | 4 ext4 partitions| `/mnt/images` (1 TB), `/mnt/docs` (1 TB), `/mnt/backups` (1 TB), `/mnt/media01` (4.3 TB)| `images`: family photos and videos. `docs`: documents shared across my devices. `backups`: Proxmox backup target (see Operations). `media01`: video and audio media library |
| sdc | 8 TB HDD | ext4 (whole disk)| `/mnt/media02`| Video and audio media library |
| sdd | 2 TB HDD | ext4 (whole disk)| `/mnt/media03`| Video and audio media library |

**Backup scope:** I back up the boot SSD only (every container, the VM, and the host configuration), because the media drives are bigger than the spare capacity I have. Family photos are also copied to Google Photos. The media libraries have no backup, other than physical disks I've ripped from and I treat that as an accepted risk.

## Services

All services run as LXC containers on Proxmox unless noted. Services blurred above are not named here. 

**Media Access:** Jellyfin, Audiobookshelf, Navidrome, Kavita, Autocaliweb  
**Media Metadata Management:** bazarr (subtitle files), Sonarr (TV series metadata), Radarr (Movie metadata), Lidarr (Music metadata)  
**Photos and Documents:** Immich, Paperless-ngx  
**Household:** Mealie (meal planning, shopping lists), Glance (dashboard)  
**Utilities:** Alpine IT-tools, Ollama, Paperless-AI  
**Game hosting:** DiscoPanel  
**Networking:** Pi-hole, Nginx Proxy Manager, photoframe-smb (see troubleshooting)  
**Desktop VM:** CachyOS daily driver with the RTX 5060 passed through  

----------

## Lessons learned and next steps

-   **Lesson Learned:** If I could go back, I would plan my hard drive purchases to facilitate a RAID configuration with striping and mirroring. I added hard drives in what ever size as I needed them and partitioned without proper consideration years before I took the time to learn about RAID or file systems generally. I am sitting on 14TB of data at this point. Shuffling it around while I re-format drives is too large a task for right now. 
- **Next Steps:** Spin up a Windows Server with Active Directory and a Windows 11 client
- **Next Steps:** Document backup-restore testing.
- **Next Steps:** Create a management VLAN to separate daily drivers from services. 
