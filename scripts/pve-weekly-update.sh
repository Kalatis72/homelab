#!/usr/bin/env bash
#
# pve-weekly-update.sh
#
# Run as root on the Proxmox host. For every running LXC container it:
#   1. replaces the container's rolling "pre-update" snapshot with a fresh one
#   2. patches the container's OS packages (apt for Debian/Ubuntu, apk for Alpine)
# Then it lists pending updates for the Proxmox host itself. It does NOT install
# them: host upgrades are a manual monthly task (see docs/backups-and-updates.md).
#
# Safety rule: if a container's snapshot fails, that container is NOT patched.
#
# Environment variables:
#   DRY_RUN=1            show what would happen and change nothing
#   SKIP_CTS="101 102"   container IDs to leave alone
#   LOG_FILE=...         log location (default /var/log/pve-weekly-update.log)

set -u

SNAP_NAME="pre-update"
LOG="${LOG_FILE:-/var/log/pve-weekly-update.log}"
LOCK="${LOCK_FILE:-/var/lock/pve-weekly-update.lock}"
DRY_RUN="${DRY_RUN:-0}"
SKIP_CTS="${SKIP_CTS:-}"
failures=0

# Don't let two runs overlap.
exec 9>"$LOCK"
flock -n 9 || { echo "Another run is in progress, exiting."; exit 0; }

# Keep the log from growing forever.
if [ -f "$LOG" ] && [ "$(stat -c %s "$LOG")" -gt 1048576 ]; then
  mv "$LOG" "$LOG.1"
fi

log() { printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }

patch_ct() {
  local id="$1" os
  os=$(pct exec "$id" -- sh -c '. /etc/os-release && echo "$ID"' 2>/dev/null) || return 2
  case "$os" in
    debian|ubuntu)
      pct exec "$id" -- sh -c \
        'apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get -y -qq -o Dpkg::Options::=--force-confold upgrade' \
        >>"$LOG" 2>&1
      ;;
    alpine)
      pct exec "$id" -- sh -c 'apk update -q && apk upgrade -q' >>"$LOG" 2>&1
      ;;
    *)
      log "CT $id: unsupported OS '$os'"
      return 2
      ;;
  esac
}

log "=== Weekly update started (dry run: $DRY_RUN) ==="

for id in $(pct list | awk 'NR>1 && $2=="running" {print $1}'); do
  name=$(pct config "$id" | awk '/^hostname:/ {print $2}')
  label="CT $id (${name:-unknown})"

  case " $SKIP_CTS " in
    *" $id "*) log "$label: skipped (in SKIP_CTS)"; continue ;;
  esac

  if [ "$DRY_RUN" = 1 ]; then
    log "$label: [dry run] would replace the '$SNAP_NAME' snapshot and patch OS packages"
    continue
  fi

  # Keep only one rolling snapshot per container so thin-pool space doesn't pile up.
  if pct listsnapshot "$id" | grep -qw -- "$SNAP_NAME"; then
    if ! pct delsnapshot "$id" "$SNAP_NAME" >>"$LOG" 2>&1; then
      log "$label: FAILED to delete the old snapshot, not patching"
      failures=$((failures + 1))
      continue
    fi
  fi

  if ! pct snapshot "$id" "$SNAP_NAME" --description "Before weekly update $(date +%F)" >>"$LOG" 2>&1; then
    log "$label: FAILED to take a snapshot, not patching"
    failures=$((failures + 1))
    continue
  fi

  if patch_ct "$id"; then
    log "$label: snapshot taken, packages patched"
  else
    log "$label: FAILED while patching (roll back with: pct rollback $id $SNAP_NAME)"
    failures=$((failures + 1))
  fi
done

# Host: report only, never install.
if [ "$DRY_RUN" != 1 ]; then
  apt-get update -qq >>"$LOG" 2>&1 || log "Host: apt-get update failed"
fi
pending=$(apt-get -s dist-upgrade 2>/dev/null | grep -c '^Inst')
log "Host: $pending package(s) waiting for the monthly manual upgrade"

log "=== Finished with $failures failure(s) ==="
[ "$failures" -eq 0 ]
