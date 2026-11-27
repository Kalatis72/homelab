#!/usr/bin/env bash
#
# pve-config-backup.sh
#
# Run as root on the Proxmox host. Archives the host's own configuration to the
# backups drive. Proxmox's backup jobs cover the guests (containers and VMs) but
# not the host: storage definitions, backup job settings, network config, fstab,
# Samba config, and GPU passthrough settings all live here instead.
#
# The archive contains secrets (everything under /etc/pve, including storage
# credentials). It is created readable by root only. Never commit it to Git.
#
# Environment variables:
#   BACKUP_DIR=/mnt/backups   where the host-config folder is created
#   KEEP=14                   how many archives to keep
#   REQUIRE_MOUNT=1           refuse to run if BACKUP_DIR is not a mount point

set -eu

BACKUP_DIR="${BACKUP_DIR:-/mnt/backups}"
KEEP="${KEEP:-14}"
REQUIRE_MOUNT="${REQUIRE_MOUNT:-1}"
DEST="$BACKUP_DIR/host-config"

# Without this check, a missing mount would fill the boot SSD instead.
if [ "$REQUIRE_MOUNT" = 1 ] && ! mountpoint -q "$BACKUP_DIR"; then
  echo "$BACKUP_DIR is not mounted, aborting." >&2
  exit 1
fi

CANDIDATES="
/etc/pve
/etc/network/interfaces
/etc/hosts
/etc/hostname
/etc/fstab
/etc/samba/smb.conf
/etc/default/grub
/etc/kernel/cmdline
/etc/modprobe.d
/etc/modules
/etc/cron.d
/etc/vzdump.conf
/usr/local/sbin
"

# Only include paths that exist on this host. Paths are stored relative to /.
paths=()
for p in $CANDIDATES; do
  [ -e "$p" ] && paths+=("${p#/}")
done

umask 077
mkdir -p "$DEST"
out="$DEST/pve-host-config-$(date +%F).tar.gz"

# tar exits 1 when a file changes while being read (normal for /etc/pve); only
# exit codes above 1 are real failures.
rc=0
tar --warning=no-file-changed -C / -czf "$out" "${paths[@]}" || rc=$?
if [ "$rc" -gt 1 ]; then
  echo "tar failed with exit code $rc" >&2
  rm -f "$out"
  exit "$rc"
fi

# Keep the newest $KEEP archives.
ls -1t "$DEST"/pve-host-config-*.tar.gz | tail -n +"$((KEEP + 1))" | xargs -r rm --

echo "Wrote $out ($(du -h "$out" | cut -f1)), ${#paths[@]} paths included."
