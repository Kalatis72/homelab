#!/usr/bin/env bash
#
# pve-smart-report.sh
#
# Run as root on the Proxmox host. Writes a one-line-per-drive SMART health
# summary to a log and exits non-zero if any drive needs attention. It reads
# results only. The self-tests themselves are scheduled by smartd
# (see docs/backups-and-updates.md).
#
# A drive is flagged ATTENTION when:
#   - the overall health self-assessment is not PASSED
#   - reallocated, pending, or uncorrectable sector counts are above zero
#   - the most recent self-test ended in a failure
#
# Environment variables:
#   DRIVES="sda sdb"   drives to check (default: every physical disk lsblk lists)
#   LOG_FILE=...       log location (default /var/log/pve-smart-report.log)

set -u

LOG="${LOG_FILE:-/var/log/pve-smart-report.log}"
attention=0

if ! command -v smartctl >/dev/null 2>&1; then
  echo "smartctl not found. Install it with: apt install smartmontools" >&2
  exit 2
fi

# Keep the log from growing forever.
if [ -f "$LOG" ] && [ "$(stat -c %s "$LOG")" -gt 1048576 ]; then
  mv "$LOG" "$LOG.1"
fi

log() { printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }

if [ -z "${DRIVES:-}" ]; then
  DRIVES=$(lsblk -dn -o NAME,TYPE | awk '$2=="disk" && $1 !~ /^(zram|loop|nbd)/ {print $1}')
fi

# Raw value of a named SMART attribute from the attribute table in $attrs.
raw() { awk -v n="$1" '$2==n {print $10; exit}' <<<"$attrs"; }

check_drive() {
  local name="$1" dev="/dev/$1" info model health attrs hours temp life last
  local a v short problems="" detail=""

  info=$(smartctl -i "$dev" 2>/dev/null)
  if ! grep -q 'SMART support is: *Enabled' <<<"$info"; then
    log "$name: SMART not available or not enabled, skipped"
    return 0
  fi

  model=$(awk -F: '/^(Device Model|Model Number|Product)/ {sub(/^ +/, "", $2); print $2; exit}' <<<"$info")
  health=$(smartctl -H "$dev" 2>/dev/null | awk -F: '/overall-health/ {gsub(/ /, "", $2); print $2; exit}')
  attrs=$(smartctl -A "$dev" 2>/dev/null)

  [ "${health:-}" = "PASSED" ] || problems+="health=${health:-unknown}; "

  for a in Reallocated_Sector_Ct Current_Pending_Sector Offline_Uncorrectable Reported_Uncorrect; do
    v=$(raw "$a")
    [ -z "$v" ] && continue
    v=${v%%[!0-9]*}                      # keep leading digits only
    case "$a" in
      Reallocated_Sector_Ct)   short=reallocated ;;
      Current_Pending_Sector)  short=pending ;;
      Offline_Uncorrectable)   short=offline_uncorrectable ;;
      Reported_Uncorrect)      short=reported_uncorrectable ;;
    esac
    detail+=" $short=${v:-0}"
    [ "${v:-0}" -gt 0 ] && problems+="$short=$v; "
  done

  hours=$(raw Power_On_Hours); hours=${hours%%[!0-9]*}
  temp=$(raw Temperature_Celsius)
  [ -z "$temp" ] && temp=$(raw Airflow_Temperature_Cel)
  temp=${temp%%[!0-9]*}
  life=$(awk '$2=="Wear_Leveling_Count" {print $4+0; exit}' <<<"$attrs")   # Samsung SSDs: % life left
  [ -n "$hours" ] && detail+=" hours=$hours"
  [ -n "$temp" ] && detail+=" temp=${temp}C"
  [ -n "$life" ] && detail+=" ssd_life_left=${life}%"

  last=$(smartctl -l selftest "$dev" 2>/dev/null | awk '/^# *1 / {print; exit}')
  if [ -z "$last" ]; then
    last="no self-test logged yet"
  elif grep -qiE 'failure|fatal' <<<"$last"; then
    problems+="last self-test failed; "
    last=$(sed -E 's/^# *1 +//; s/ +/ /g' <<<"$last")
  else
    last=$(sed -E 's/^# *1 +//; s/ +/ /g' <<<"$last")
  fi

  if [ -n "$problems" ]; then
    attention=$((attention + 1))
    log "ATTENTION $name (${model:-unknown model}): $problems|$detail | last test: $last"
  else
    log "OK        $name (${model:-unknown model}): ${health:-?} |$detail | last test: $last"
  fi
}

log "=== SMART report ==="
for d in $DRIVES; do
  check_drive "$d"
done
log "=== $attention drive(s) need attention ==="

[ "$attention" -eq 0 ]
