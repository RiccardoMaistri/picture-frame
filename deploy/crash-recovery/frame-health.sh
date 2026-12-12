#!/usr/bin/env bash
# frame-health: heal the failures that leave the kernel alive, so the hardware
# watchdog never fires, but the frame useless. Run every minute by
# frame-health.timer.
#
# Display: after a DPMS change, i915 can leave the DSI-1 connector busy. labwc
#   then logs "Basic output test failed for DSI-1" for every frame and never
#   draws again: the panel shows a stale picture and the clock stops.
#   Fix: restart labwc (kiosk-browser follows through PartOf=, and the backend
#   reconciles the screen state when the kiosk reconnects).
#
# Wi-Fi: mwifiex_pcie firmware stops answering ("cmd_wait_q terminated: -110")
#   and never recovers on its own; the frame drops off the network for good.
#   Fix: reload the driver.
#
# If a fix doesn't hold, reboot (at most once per 30 min of uptime, so a
# persistent fault can't turn into a reboot loop).
#
# FRAME_HEALTH_DRY_RUN=1 logs the actions without taking them.
set -uo pipefail

STATE_DIR="${FRAME_HEALTH_STATE_DIR:-/run/frame-health}" # tmpfs: counters reset on reboot
DRY_RUN="${FRAME_HEALTH_DRY_RUN:-0}"

WINDOW=360          # look back this far in the journal (s)
GRACE=30            # ignore lines this soon after our own action (s)
SETTLE=300          # wait this long after an action before judging it (s)
MIN_UPTIME=1800     # never reboot before this much uptime (s)

DISPLAY_THRESHOLD=3 # labwc commit failures in the window (~1/min while stuck)
WIFI_THRESHOLD=2    # mwifiex command timeouts in the window

mkdir -p "$STATE_DIR"
now="${FRAME_HEALTH_NOW:-$(date +%s)}"   # override for testing
uptime_s=$(cut -d. -f1 /proc/uptime)

log() { echo "$*"; }

# Timestamp of the last time we took action $1, 0 if never.
last_action() { tail -n1 "$STATE_DIR/$1" 2>/dev/null || echo 0; }

# How many times we took action $1 in the last $2 seconds.
actions_within() {
  [ -f "$STATE_DIR/$1" ] || { echo 0; return; }
  awk -v cutoff=$((now - $2)) '$1 > cutoff' "$STATE_DIR/$1" | wc -l
}

record() { echo "$now" >>"$STATE_DIR/$1"; }

# Start of the window to search: the normal look-back, but never before our
# last action (+grace), so we only judge what happened after a fix.
since_for() {
  local s=$((now - WINDOW)) a
  a=$(($(last_action "$1") + GRACE))
  [ "$a" -gt "$s" ] && s=$a
  echo "$s"
}

run() {
  if [ "$DRY_RUN" = 1 ]; then log "dry-run: $*"; return 0; fi
  "$@"
}

reboot_now() {
  if [ "$uptime_s" -lt "$MIN_UPTIME" ]; then
    log "want to reboot ($1), but uptime ${uptime_s}s < ${MIN_UPTIME}s: not rebooting"
    return
  fi
  log "rebooting: $1"
  # If the reboot itself hangs on a stuck driver, RebootWatchdogSec resets us.
  run systemctl reboot
  exit 0
}

check_display() {
  local since fails last
  since=$(since_for display-restart)
  fails=$(journalctl -u labwc.service --since "@$since" --until "@$now" -o cat --no-pager 2>/dev/null |
    grep -c -E 'Basic output test failed|Failed to commit frame')
  [ "$fails" -ge "$DISPLAY_THRESHOLD" ] || return 0

  last=$(last_action display-restart)
  if [ $((now - last)) -lt "$SETTLE" ]; then
    log "display: $fails commit failures, waiting for the last restart to settle"
  elif [ "$(actions_within display-restart 3600)" -ge 2 ]; then
    reboot_now "display: $fails commit failures after 2 labwc restarts in the last hour"
  else
    log "display: $fails labwc commit failures since $(date -d "@$since" +%T), restarting labwc"
    record display-restart
    run systemctl restart labwc.service
  fi
}

check_wifi() {
  local since timeouts last
  [ -d /sys/module/mwifiex_pcie ] || return 0
  since=$(since_for wifi-reload)
  timeouts=$(journalctl -k --since "@$since" --until "@$now" -o cat --no-pager 2>/dev/null |
    grep -c 'mwifiex.*cmd_wait_q terminated')
  [ "$timeouts" -ge "$WIFI_THRESHOLD" ] || return 0

  last=$(last_action wifi-reload)
  if [ $((now - last)) -lt "$SETTLE" ]; then
    log "wifi: $timeouts firmware timeouts, waiting for the last reload to settle"
  elif [ "$(actions_within wifi-reload 3600)" -ge 1 ]; then
    reboot_now "wifi: $timeouts firmware timeouts after reloading mwifiex_pcie"
  else
    log "wifi: $timeouts mwifiex firmware timeouts since $(date -d "@$since" +%T), reloading driver"
    record wifi-reload
    # A wedged driver can hang in rmmod; treat that as a failed reload.
    if ! run timeout 60 modprobe -r mwifiex_pcie || ! run timeout 60 modprobe mwifiex_pcie; then
      reboot_now "wifi: reloading mwifiex_pcie failed"
    fi
  fi
}

check_display
check_wifi
