Work in progress

How I protect the Proxmox host, how I patch it, and how I get back to a working state when something breaks.

Scope
|What	| Protected?	| How |
|--|--|--|
| Every LXC container |	Yes |	Nightly Proxmox backup job to /mnt/backups |
| CachyOS VM (daily driver) |	Yes |	Weekly Proxmox backup job to /mnt/backups |
| Proxmox host configuration | Yes |	Nightly script archives it to /mnt/backups/host-config |
| Container state before an update |	Yes |	One rolling pre-update snapshot per container |
| Family photos |	Partly	| Copied to Google Photos |
| Video and audio media drives |	No	| Not enough spare capacity. Accepted risk |
| Drive health (all four drives) |Monitored | Scheduled SMART self-tests and a weekly health report |
