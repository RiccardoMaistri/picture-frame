#!/usr/bin/env bash
# Crash recovery for the frame: reboot by itself after a freeze, and keep
# enough logs to find out why it froze.
#
#   sudo bash install.sh [--user <login>]
#
# - Hardware watchdog (iTCO_wdt) fed by systemd: if the whole system hangs,
#   the watchdog resets the machine after 30 s.
# - Kernel lockups, oopses and hung CPUs turn into a panic; the panic writes
#   the kernel log to EFI pstore, then reboots after 10 s.
# - journald flushes to disk every 30 s, so the last lines before a crash
#   are not lost.
# - The login user joins systemd-journal so the full log is readable
#   without sudo.
# - frame-health.timer heals the faults that leave the kernel alive (so the
#   watchdog never fires): a display stuck after DPMS, and a dead mwifiex
#   Wi-Fi driver. See frame-health.sh.
# - NetworkManager: Wi-Fi power saving and scan MAC randomization off, both
#   known to destabilize mwifiex on the Surface 3.
#
# Safe to run more than once.
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "run with sudo" >&2; exit 1; }

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LOGIN_USER="${SUDO_USER:-}"
if [ "${1:-}" = "--user" ]; then LOGIN_USER="${2:-}"; fi

# 1. Hardware watchdog
if [ -e /dev/watchdog0 ]; then
  install -d /etc/systemd/system.conf.d
  cat > /etc/systemd/system.conf.d/10-watchdog.conf <<'EOF'
[Manager]
RuntimeWatchdogSec=30s
RebootWatchdogSec=2min
EOF
  echo "watchdog: configured ($(cat /sys/class/watchdog/watchdog0/identity 2>/dev/null || echo unknown))"
else
  echo "watchdog: no /dev/watchdog0, skipped" >&2
fi

# 2. Panic on lockups/oops, reboot after panic
cat > /etc/sysctl.d/90-crash-recovery.conf <<'EOF'
kernel.panic = 10
kernel.panic_on_oops = 1
kernel.softlockup_panic = 1
kernel.hardlockup_panic = 1
kernel.nmi_watchdog = 1
EOF
/usr/sbin/sysctl -q -p /etc/sysctl.d/90-crash-recovery.conf
echo "sysctl: panic settings applied"

# 3. journald: persistent, flushed every 30 s
install -d /etc/systemd/journald.conf.d
cat > /etc/systemd/journald.conf.d/10-crash-recovery.conf <<'EOF'
[Journal]
Storage=persistent
SyncIntervalSec=30s
EOF
systemctl restart systemd-journald
echo "journald: persistent, sync every 30s"

# 4. Pstore archiving at boot
systemctl enable --quiet systemd-pstore.service || true

# 5. Journal readable by the login user
if [ -n "$LOGIN_USER" ] && id "$LOGIN_USER" >/dev/null 2>&1; then
  usermod -aG systemd-journal "$LOGIN_USER"
  echo "journal: $LOGIN_USER added to systemd-journal (takes effect at next login)"
fi

# 6. Self-healing for a stuck display and a dead Wi-Fi driver
install -m 0755 "$SCRIPT_DIR/frame-health.sh" /usr/local/sbin/frame-health
cat > /etc/systemd/system/frame-health.service <<'EOF'
[Unit]
Description=Picture frame self-healing check (display, Wi-Fi)

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/frame-health
EOF
cat > /etc/systemd/system/frame-health.timer <<'EOF'
[Unit]
Description=Run the picture frame self-healing check every minute

[Timer]
OnBootSec=5min
OnUnitActiveSec=1min
AccuracySec=10s

[Install]
WantedBy=timers.target
EOF
systemctl daemon-reload
systemctl enable --now --quiet frame-health.timer
echo "frame-health: timer enabled"

# 7. mwifiex: no Wi-Fi power saving, no scan MAC randomization
if [ -d /sys/module/mwifiex_pcie ] && [ -d /etc/NetworkManager ]; then
  install -d /etc/NetworkManager/conf.d
  cat > /etc/NetworkManager/conf.d/90-mwifiex.conf <<'EOF'
[device]
wifi.scan-rand-mac-address=no

[connection]
# 2 = disable
wifi.powersave=2
EOF
  echo "networkmanager: mwifiex settings written (applied at next reboot)"
fi

# Apply the watchdog setting now
systemctl daemon-reexec
echo "systemd: re-executed"

echo
echo "== current state"
systemctl show -p RuntimeWatchdogUSec -p RebootWatchdogUSec
for k in panic panic_on_oops softlockup_panic hardlockup_panic; do
  printf 'kernel.%s = %s\n' "$k" "$(cat /proc/sys/kernel/$k)"
done
systemctl list-timers --no-pager frame-health.timer | head -2

# Show the crash dumps already saved, so we can read them
if compgen -G "/var/lib/systemd/pstore/*/*/dmesg.txt" >/dev/null; then
  echo
  echo "== saved crash dumps (last 40 lines each)"
  for f in /var/lib/systemd/pstore/*/*/dmesg.txt; do
    echo "--- $f"
    tail -n 40 "$f"
  done
fi
