#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "Run with sudo so the script can read power sensors and temporarily switch platform_profile."
  exit 1
fi

PROFILE_FILE="/sys/firmware/acpi/platform_profile"
CHOICES_FILE="/sys/firmware/acpi/platform_profile_choices"
PSTATE_DIR="/sys/devices/system/cpu/intel_pstate"

if [[ ! -w "$PROFILE_FILE" ]]; then
  echo "Error: $PROFILE_FILE is not writable."
  exit 1
fi

ORIG_PROFILE=$(cat "$PROFILE_FILE")
WORKER_PIDS=()

cleanup() {
  if (( ${#WORKER_PIDS[@]} > 0 )); then
    kill "${WORKER_PIDS[@]}" 2>/dev/null || true
    wait "${WORKER_PIDS[@]}" 2>/dev/null || true
    WORKER_PIDS=()
  fi
  echo "$ORIG_PROFILE" > "$PROFILE_FILE" 2>/dev/null || true
  echo
  echo "Restored original platform_profile: $ORIG_PROFILE"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Detect sensors
TEMP_FILE=""
for f in /sys/class/hwmon/hwmon*/name; do
  if [[ -r "$f" ]] && [[ "$(cat "$f")" == "coretemp" ]]; then
    dir=$(dirname "$f")
    [[ -r "$dir/temp1_input" ]] && TEMP_FILE="$dir/temp1_input" && break
  fi
done

FAN_FILE=""
for f in /sys/class/hwmon/hwmon*/name; do
  if [[ -r "$f" ]] && [[ "$(cat "$f")" == "dell_smm" ]]; then
    dir=$(dirname "$f")
    [[ -r "$dir/fan1_input" ]] && FAN_FILE="$dir/fan1_input" && break
  fi
done

RAPL_FILE="/sys/class/powercap/intel-rapl:0/energy_uj"
RAPL_MAX_FILE="/sys/class/powercap/intel-rapl:0/max_energy_range_uj"
RAPL_MAX=0
if [[ -r "$RAPL_FILE" ]]; then
  RAPL_MAX=$(cat "$RAPL_MAX_FILE" 2>/dev/null || echo 0)
else
  RAPL_FILE=""
fi

read_temp_c() {
  local raw=""
  [[ -n "$TEMP_FILE" ]] && raw=$(cat "$TEMP_FILE" 2>/dev/null || true)
  if [[ "$raw" =~ ^[0-9]+$ ]]; then
    awk -v r="$raw" 'BEGIN { printf "%.0f", r/1000 }'
  else
    echo "0"
  fi
}

read_fan_rpm() {
  local raw=""
  [[ -n "$FAN_FILE" ]] && raw=$(cat "$FAN_FILE" 2>/dev/null || true)
  if [[ "$raw" =~ ^[0-9]+$ ]]; then
    echo "$raw"
  else
    echo "0"
  fi
}

read_energy_uj() {
  if [[ -n "$RAPL_FILE" ]]; then
    cat "$RAPL_FILE" 2>/dev/null || echo ""
  else
    echo ""
  fi
}

# Average clock (GHz) across the 8 busiest hardware threads
read_busy_ghz() {
  awk '
    { a[NR] = $1 + 0 }
    END {
      for (i = 2; i <= NR; i++) {
        v = a[i]; j = i - 1
        while (j >= 1 && a[j] < v) { a[j+1] = a[j]; j-- }
        a[j+1] = v
      }
      n = (NR < 8 ? NR : 8)
      s = 0
      for (i = 1; i <= n; i++) s += a[i]
      if (n > 0) printf "%.2f", (s / n) / 1000000
      else printf "0.00"
    }
  ' /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq 2>/dev/null || echo "0.00"
}

calc_watts() {
  local e1="$1" e2="$2" t1="$3" t2="$4"
  if [[ -z "$RAPL_FILE" || ! "$e1" =~ ^[0-9]+$ || ! "$e2" =~ ^[0-9]+$ ]]; then
    echo "n/a"
    return
  fi
  awk -v s="$e1" -v e="$e2" -v m="$RAPL_MAX" -v t1="$t1" -v t2="$t2" '
    BEGIN {
      dt = (t2 - t1) / 1000.0
      diff = e - s
      if (diff < 0 && m > 0) diff += m
      if (dt > 0) printf "%.1fW", (diff / 1000000.0) / dt
      else print "n/a"
    }'
}

run_profile() {
  local prof="$1"
  echo "$prof" > "$PROFILE_FILE"
  sleep 1

  echo
  echo "=== Profile: $prof (45s 8-thread soak + 20s cooldown) ==="
  printf "%-10s | %-6s | %-6s | %-8s | %-6s\n" "Phase" "Clock" "Temp" "Fan" "Power"
  printf '%.0s-' {1..48}; echo

  printf "%-10s | %5sG | %4d C | %4d RPM | %6s\n" \
    "idle (0s)" "$(read_busy_ghz)" "$(read_temp_c)" "$(read_fan_rpm)" "-"

  WORKER_PIDS=()
  for ((w=0; w<8; w++)); do
    nice -n 10 awk 'BEGIN { s=0; i=1; while (1) { s += sqrt(i); i++; if (i > 1000000) { i = 1; s = 0 } } }' &
    WORKER_PIDS+=($!)
  done

  local t1 e1 t2 e2 watts
  t1=$(date +%s%3N)
  e1=$(read_energy_uj)

  for ((sec=5; sec<=45; sec+=5)); do
    sleep 5
    t2=$(date +%s%3N)
    e2=$(read_energy_uj)
    watts=$(calc_watts "$e1" "$e2" "$t1" "$t2")
    printf "%-10s | %5sG | %4d C | %4d RPM | %6s\n" \
      "load ${sec}s" "$(read_busy_ghz)" "$(read_temp_c)" "$(read_fan_rpm)" "$watts"
    t1="$t2"
    e1="$e2"
  done

  kill "${WORKER_PIDS[@]}" 2>/dev/null || true
  wait "${WORKER_PIDS[@]}" 2>/dev/null || true
  WORKER_PIDS=()

  t1=$(date +%s%3N)
  e1=$(read_energy_uj)
  for cool in 10 20; do
    sleep 10
    t2=$(date +%s%3N)
    e2=$(read_energy_uj)
    watts=$(calc_watts "$e1" "$e2" "$t1" "$t2")
    printf "%-10s | %5sG | %4d C | %4d RPM | %6s\n" \
      "cool +${cool}s" "$(read_busy_ghz)" "$(read_temp_c)" "$(read_fan_rpm)" "$watts"
    t1="$t2"
    e1="$e2"
  done
}

wait_cooldown() {
  local target=52
  local waited=0
  while (( waited < 25 )); do
    local t
    t=$(read_temp_c)
    if (( t <= target )); then
      break
    fi
    sleep 2
    waited=$((waited + 2))
  done
}

echo "Active CPU config: no_turbo=$(cat "$PSTATE_DIR/no_turbo"), max_perf_pct=$(cat "$PSTATE_DIR/max_perf_pct")%, thermald=$(systemctl is-active thermald 2>/dev/null || echo unknown)"
echo "Running sustained comparison (~2.5 minutes). Keep charger state unchanged and note fan acoustics."

run_profile "quiet"

if grep -qw "balanced" "$CHOICES_FILE"; then
  wait_cooldown
  run_profile "balanced"
fi
