
# homelab
Homelab documentation to showcase developing skills in IT.

## Homelab
A single-node Proxmox homelab I use to practice the day-to-day work of IT support: network segmentation, DNS and DHCP, remote access, file sharing, backups, and supporting real users (family and friends across western Canada). Everything here is something I run, break, and fix on a regular basis.

Skills demonstrated: VLAN segmentation · DNS filtering · Remote access (VPN and reverse proxy) · SMB file shares · Linux administration · Service monitoring · Troubleshooting and documentation

<img width="1777" height="1522" alt="homelab0-3-blur" src="https://github.com/user-attachments/assets/059093e1-5284-4da1-8009-8902e8384e86" />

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

<ins> Network Hardware </ins>
|  |  |
|--|--|
|**UniFI Cloud Gateway Ultra:**|Router, firewall, DHCP, inter-VLAN routing, wireguard server|
|**UniFi U7 Lite:**|Wi-Fi 7 access point with SSIDs mapped to VLANs|
|**Linksys unmanaged switches**|Wired port expansion

## Network Design

Generic IP addresses have been filled in.

<ins>VLANs </ins>
| VLAN | Subnet | Purpose | notes |
|--|--|--|--|
| **Default** | 10.1.1.0/26 | Trusted devices, some services, and the Proxmox Host | Firewall rules: Access and return for IoT and DMZ
| **IoT:** | 10.1.1.160/27 | Smart Devices | Firewall rules: Can be accessed by default only. IP specific rules allow media drive access.
| **DMZ:** | 10.1.1.64/27 | Services reachable from outside via VPN | (see Remote Access below) Firewall rules: can be accessed by default only
| **Guest:** | 10.1.1.224/27 | Internet only | 

**VLAN assignment:** Wireless devices reach VLANs with Wi-Fi SSIDs mapped to VLANs on the access point. Wired devices assigned by tagged traffic to a VLAN-aware Proxmox bridge. The Linksys switch is unmanaged and has no VLAN tagging function. Network addresses 10.1.1.96/27, 10.1.1.128/27 and 10.1.1.192/27 are un-assigned and available for future use. 

**Remote access:** WireGuard connects my own devices to internal services from anywhere. I also share one service (a game server) with friends, which means I'm the support contact when their access breaks. Each user and device has their own split-tunnel wireguard config file.

Previously, services were public via cloudflared at a domain I own. I only recently (prompted by recent cybersecurity news) removed the cloudflared service. I moved everything to Tailscale which was easy, but I still didn't like trusting a third party.

Now the DMZ VLAN is currently accessible via WireGuard VPN only. This VLAN is still named DMZ for now, despite that not being the best name for it, because I don't want to reconfigure everything until I decide how I want to access services in the future. 

## DNS, reverse proxy, and TLS

Every service is reached by a name like `jellyfin.example.ca` over HTTPS instead of an IP address and port. Three pieces make that work.

**Pi-hole (DNS).** Besides filtering ads and trackers network-wide, Pi-hole serves my internal names. It has one local A record, `npm.example.ca`, pointing at the Nginx Proxy Manager container's LAN IP. Every service then gets a CNAME record, `<service>.example.ca`, targeting `npm.example.ca`. Adding a service means adding one CNAME, and if Nginx Proxy Manager ever moves to a new IP, I update one record instead of fifteen.

**Nginx Proxy Manager (reverse proxy).** NPM contains my proxy hosts and each maps a hostname to a container's local `IP:port`. This way, services keep their default ports and I only need to remember a name. Nginx Proxy Manager terminates HTTPS and forwards the request to the service.

**Let's Encrypt wildcard certificate (TLS).** One `*.example.ca` certificate covers every service. Nginx Proxy Manager requests and renews it automatically using the DNS challenge through the Cloudflare API, which proves domain ownership by creating a temporary DNS record, so no ports need to be opened for validation. 

**Access model.** The names are defined only in Pi-hole, so they resolve only for devices that use it.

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

## Storage


| Drive | Size and type | Layout | Mount points | Used for
|--|--|--|--|--|
| sda| 1 TB SSD| EFI partition + LVM (root, swap, thin pool)| `/`| Proxmox OS and all container/VM disks |
| sdb |8 TB HDD | 4 ext4 partitions| `/mnt/images` (1 TB), `/mnt/docs` (1 TB), `/mnt/backups` (1 TB), `/mnt/media01` (4.3 TB)| `images`: family photos and videos. `docs`: documents shared across my devices. `backups`: Proxmox backup target (see Operations). `media01`: video and audio media library |
| sdc | 8 TB HDD | ext4 (whole disk)| `/mnt/media02`| Video and audio media library |
| sdd | 2 TB HDD | ext4 (whole disk)| `/mnt/media03`| Video and audio media library |

**Backup scope:** I back up the boot SSD only (every container, the VM, and the host configuration), because the media drives are bigger than the spare capacity I have. Family photos are also copied to Google Photos. The media libraries have no backup, other than physical disks I've ripped from and I treat that as an accepted risk.

----------


## Operations

-   **Monitoring:** A Glance dashboard shows the Proxmox host's CPU, memory, and boot-disk usage, read through the Proxmox API with a read-only API token, and checks each service by requesting its URL. A service that stops answering shows as "Timed Out", so I can see what is down "at a glance". A response check shows that a service is reachable, not that it is working correctly, so backups and drive health have their own logs and reports (see the next two items).
-   **Backups:** Proxmox backup jobs write compressed snapshot-mode backups to `/mnt/backups`, which is on a different physical drive from the boot SSD. Containers run nightly and the CachyOS VM weekly, with a short retention. A script archives the host configuration (storage definitions, network, fstab, Samba, GPU passthrough settings) every night. Full details and recovery steps are in docs/backups-and-updates.md. 
-   **Updates:** A weekly script snapshots each running container, then patches its operating system packages. Applications that aren't installed through the package manager, and the Proxmox host itself, are updated by hand after a backup check, because a kernel or app update can break GPU passthrough or an app's database. If an update goes wrong, I roll the container back to its pre-update snapshot or restore it from backup. The scripts are in scripts/.

----------

## Lessons learned and next steps

-   **Lesson Learned:** If I could go back, I would plan my hard drive purchases to facilitate a RAID configuration with striping and mirroring. I added hard drives in what ever size as I needed them and partitioned without proper consideration years before I took the time to learn about RAID or file systems generally. I am sitting on 14TB of data at this point. Shuffling it around while I re-format drives is too large a task for right now. 
- **Next Steps:** Spin up a Windows Server with Active Directory and a Windows 11 client and a ticketing system (GLPI or Zammad)
- **Next Steps:** Document backup-restore testing.
- **Next Steps:** Create a management VLAN to separate daily drivers from services. 
