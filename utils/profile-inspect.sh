#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "Run with sudo so the script can read RAPL powercap files and cycle platform_profile."
  exit 1
fi

PROFILE_FILE="/sys/firmware/acpi/platform_profile"
CHOICES_FILE="/sys/firmware/acpi/platform_profile_choices"

if [[ ! -w "$PROFILE_FILE" || ! -r "$CHOICES_FILE" ]]; then
  echo "Error: ACPI platform_profile interface is unavailable."
  exit 1
fi

ORIG_PROFILE=$(cat "$PROFILE_FILE")
cleanup() {
  echo "$ORIG_PROFILE" > "$PROFILE_FILE" 2>/dev/null || true
  echo
  echo "Restored platform_profile: $ORIG_PROFILE"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

read_w() {
  local f="$1" raw=""
  [[ -r "$f" ]] && raw=$(cat "$f" 2>/dev/null || true)
  if [[ "$raw" =~ ^[0-9]+$ ]]; then
    awk -v v="$raw" 'BEGIN { printf "%.1fW", v/1e6 }'
  else
    echo "n/a"
  fi
}

read_en() {
  local f="$1" raw=""
  [[ -r "$f" ]] && raw=$(cat "$f" 2>/dev/null || true)
  [[ "$raw" =~ ^[01]$ ]] && echo "$raw" || echo "?"
}

TEMP_FILE=""
FAN_FILE=""
for f in /sys/class/hwmon/hwmon*/name; do
  [[ -r "$f" ]] || continue
  name=$(cat "$f" 2>/dev/null || true)
  dir=$(dirname "$f")
  [[ "$name" == "coretemp" && -r "$dir/temp1_input" ]] && TEMP_FILE="$dir/temp1_input"
  [[ "$name" == "dell_smm" && -r "$dir/fan1_input" ]] && FAN_FILE="$dir/fan1_input"
done

echo "=== 1. Platform Profile Comparison (idle, 3s settle per profile) ==="
printf "%-12s | %-15s | %-15s | %-5s | %-8s\n" \
  "Profile" "MSR (PL1/PL2)" "MMIO (PL1/PL2)" "Temp" "Fan"
printf '%.0s-' {1..67}; echo

read -r -a PROFILES < "$CHOICES_FILE"
for p in "${PROFILES[@]}"; do
  echo "$p" > "$PROFILE_FILE"
  sleep 3

  msr_en=$(read_en /sys/class/powercap/intel-rapl:0/enabled)
  msr_pl1=$(read_w /sys/class/powercap/intel-rapl:0/constraint_0_power_limit_uw)
  msr_pl2=$(read_w /sys/class/powercap/intel-rapl:0/constraint_1_power_limit_uw)

  mmio_en=$(read_en /sys/class/powercap/intel-rapl-mmio:0/enabled)
  mmio_pl1=$(read_w /sys/class/powercap/intel-rapl-mmio:0/constraint_0_power_limit_uw)
  mmio_pl2=$(read_w /sys/class/powercap/intel-rapl-mmio:0/constraint_1_power_limit_uw)

  t_raw=""
  [[ -n "$TEMP_FILE" ]] && t_raw=$(cat "$TEMP_FILE" 2>/dev/null || true)
  [[ "$t_raw" =~ ^[0-9]+$ ]] && t_c=$(awk -v r="$t_raw" 'BEGIN { printf "%dC", r/1000 }') || t_c="n/a"

  f_raw=""
  [[ -n "$FAN_FILE" ]] && f_raw=$(cat "$FAN_FILE" 2>/dev/null || true)
  [[ "$f_raw" =~ ^[0-9]+$ ]] && f_rpm="${f_raw} RPM" || f_rpm="n/a"

  printf "%-12s | [%s] %5s/%5s | [%s] %5s/%5s | %-5s | %-8s\n" \
    "$p" "$msr_en" "$msr_pl1" "$msr_pl2" "$mmio_en" "$mmio_pl1" "$mmio_pl2" "$t_c" "$f_rpm"
done

echo "$ORIG_PROFILE" > "$PROFILE_FILE" 2>/dev/null || true

echo
echo "=== 2. All Hardware Sensors (hwmon) ==="
for d in /sys/class/hwmon/hwmon*; do
  [[ -r "$d/name" ]] || continue
  name=$(cat "$d/name" 2>/dev/null || continue)
  vals=()
  for tf in "$d"/temp*_input; do
    [[ -r "$tf" ]] || continue
    raw=$(cat "$tf" 2>/dev/null || true)
    [[ "$raw" =~ ^-?[0-9]+$ ]] || continue
    lbl_file="${tf%_input}_label"
    lbl=""
    [[ -r "$lbl_file" ]] && lbl=$(cat "$lbl_file" 2>/dev/null || true)
    [[ -z "$lbl" ]] && lbl=$(basename "${tf%_input}")
    c=$(awk -v r="$raw" 'BEGIN { printf "%.0fC", r/1000 }')
    vals+=("${lbl}=${c}")
  done
  for ff in "$d"/fan*_input; do
    [[ -r "$ff" ]] || continue
    raw=$(cat "$ff" 2>/dev/null || true)
    [[ "$raw" =~ ^[0-9]+$ ]] || continue
    lbl=$(basename "${ff%_input}")
    vals+=("${lbl}=${raw}RPM")
  done
  if (( ${#vals[@]} > 0 )); then
    printf "%-16s : %s\n" "$name" "${vals[*]}"
  fi
done

echo
echo "=== 3. ACPI / DPTF Thermal Zones ==="
for z in /sys/class/thermal/thermal_zone*; do
  [[ -r "$z/type" && -r "$z/temp" ]] || continue
  zt=$(cat "$z/type" 2>/dev/null || continue)
  raw=$(cat "$z/temp" 2>/dev/null || continue)
  [[ "$raw" =~ ^-?[0-9]+$ ]] || continue
  c=$(awk -v r="$raw" 'BEGIN { printf "%.1fC", r/1000 }')
  printf "%-18s : %s\n" "$zt" "$c"
done

echo
echo "=== 4. thermald Status & Recent Logs ==="
ps -eo pid,args | grep -E "[t]hermald" || echo "thermald not running"
journalctl -u thermald --no-pager -n 12 --output=cat 2>/dev/null || true
