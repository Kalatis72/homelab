Work in progress

How I protect the Proxmox host, how I patch it, and how I get back to a working state when something breaks.

Scope
|What	| Protected?	| How |
|--|--|--|
| Every LXC container |	Yes |	Nightly Proxmox backup job to `/mnt/backups` |
| CachyOS VM (daily driver) |	Yes |	Weekly Proxmox backup job to `/mnt/backups` |
| Proxmox host configuration | Yes |	Nightly script archives it to `/mnt/backups/host-config` |
| Container state before an update |	Yes |	One rolling `pre-update` snapshot per container |
| Family photos |	Partly	| Copied to Google Photos |
| Video and audio media drives |	No	| Not enough spare capacity. Accepted risk |
| Drive health (all four drives) |Monitored | Scheduled SMART self-tests and a weekly health report |

`/mnt/backups` is a partition on a different physical drive from the boot SSD, so it survives a failure of the SSD. It does not survive a power surge or a fire, because nothing is off-site. Folders bind-mounted into containers (the media drives) are outside both backups and snapshots, which matches the decision above.

Schedule

All times are the host's local time (check with `timedatectl`).

| When |	What | Run by |
|--|--|--|
| Daily 01:30 |	Archive host configuration |	cron |
| Daily 02:00 |	Back up all containers |	Proxmox backup job |
| Tuesday 03:00, one drive per week |	Long SMART self-test: `sba` on the first Tuesday of the month, `sdb` on the second, `sdc` on the third, `sdd` on the fourth |	smartd |
| Wednesday 03:00	| Short SMART self-test on every drive |	smartd |
| Wednesday 04:00 |	SMART health report |	cron |
| Saturday 04:00 |	Back up the CachyOS VM |	Proxmox backup job |
| Sunday 04:00 |	Snapshot and patch containers, list pending host updates | cron |
| Monthly, by hand | Upgrade the Proxmox host |	Me, using the checklist below |

The Sunday update runs after Sunday's 02:00 container backup, so there is always a fresh backup and a fresh snapshot before anything is patched.

Long SMART tests are on Tuesdays, which has no VM backup or weekly update. A long test on an 8 TB drive can run for many hours, and that drive is a little slower while it does. No two drives run a long test on the same day.

Monthly host upgrade checklist
- Confirm last night's container backup and the host-config archive both exist.
- Take a manual disk-only snapshot of the CachyOS VM.
- Run `apt update && apt dist-upgrade`.
- If a new kernel was installed, reboot outside the hours I'm using the desktop.
- After the reboot, confirm the containers start, Pi-hole answers DNS, and the CachyOS VM boots with the GPU passed through.
- Note the date and anything unexpected in the log below.

Rolling back and recovering
|Situation | What I do | Notes |
|--|--|--|
| A container misbehaves after a weekly update | `pct rollback <ID> pre-update` |	Returns the container's disk to the pre-update state. Anything stored inside the container since then is lost, including app databases. Bind-mounted media is not affected |
| The snapshot is missing, or the container is broken in another way | Restore from the latest backup: `backups` storage → select backup → Restore |	Restoring over the same ID replaces the container |
| The CachyOS VM breaks	| Restore from the weekly backup, or roll back my manual snapshot	| Up to a week of changes inside the VM can be lost. sync documents also live on /mnt/sync |
| The host won't boot after an upgrade | Choose the previous kernel under GRUB's Advanced options | |	
| The boot SSD dies |	Replace it, reinstall Proxmox, then restore |	 |

Limits
- No off-site copy of the guest backups. A fire or theft would lose them along with the server.
- Guest backups and the media drives share one physical drive (`sdb`). Losing it loses the backups and part of the media at once. Losing only the boot SSD is fully covered.
- Media libraries aren't backed up.
- SMART gives early warning for many drive failures but not all of them.
