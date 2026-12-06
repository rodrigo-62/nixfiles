#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "Run with sudo so the script can adjust intel_pstate and read power sensors."
  exit 1
fi

PSTATE_DIR="/sys/devices/system/cpu/intel_pstate"
if [[ ! -w "$PSTATE_DIR/no_turbo" || ! -w "$PSTATE_DIR/max_perf_pct" ]]; then
  echo "Error: $PSTATE_DIR is not writable (is intel_pstate active?)."
  exit 1
fi

ORIG_NO_TURBO=$(cat "$PSTATE_DIR/no_turbo")
ORIG_MAX_PERF=$(cat "$PSTATE_DIR/max_perf_pct")
TMP_LOG=$(mktemp)
SAMPLER_PID=""
WORKER_PIDS=()

cleanup() {
  if [[ -n "$SAMPLER_PID" ]]; then
    kill "$SAMPLER_PID" 2>/dev/null || true
    wait "$SAMPLER_PID" 2>/dev/null || true
    SAMPLER_PID=""
  fi
  if (( ${#WORKER_PIDS[@]} > 0 )); then
    kill "${WORKER_PIDS[@]}" 2>/dev/null || true
    wait "${WORKER_PIDS[@]}" 2>/dev/null || true
    WORKER_PIDS=()
  fi

  echo "$ORIG_NO_TURBO" > "$PSTATE_DIR/no_turbo" 2>/dev/null || true
  echo "$ORIG_MAX_PERF" > "$PSTATE_DIR/max_perf_pct" 2>/dev/null || true
  rm -f "$TMP_LOG"
  echo
  echo "Restored original settings: no_turbo=$ORIG_NO_TURBO, max_perf_pct=${ORIG_MAX_PERF}%"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Detect CPU package temp sensor
TEMP_FILE=""
for f in /sys/class/hwmon/hwmon*/name; do
  if [[ -r "$f" ]] && [[ "$(cat "$f")" == "coretemp" ]]; then
    dir=$(dirname "$f")
    if [[ -r "$dir/temp1_input" ]]; then
      TEMP_FILE="$dir/temp1_input"
      break
    fi
  fi
done
if [[ -z "$TEMP_FILE" ]]; then
  for f in /sys/class/thermal/thermal_zone*/type; do
    if [[ -r "$f" ]] && [[ "$(cat "$f")" == "x86_pkg_temp" ]]; then
      TEMP_FILE="$(dirname "$f")/temp"
      break
    fi
  done
fi

# Detect fan RPM sensor (prefer Dell SMM)
FAN_FILE=""
for f in /sys/class/hwmon/hwmon*/name; do
  if [[ -r "$f" ]] && [[ "$(cat "$f")" == "dell_smm" ]]; then
    dir=$(dirname "$f")
    if [[ -r "$dir/fan1_input" ]]; then
      FAN_FILE="$dir/fan1_input"
      break
    fi
  fi
done
if [[ -z "$FAN_FILE" ]]; then
  for f in /sys/class/hwmon/hwmon*/fan1_input; do
    if [[ -r "$f" ]]; then
      FAN_FILE="$f"
      break
    fi
  done
fi

# Detect Intel RAPL package energy counter
RAPL_FILE="/sys/class/powercap/intel-rapl:0/energy_uj"
RAPL_MAX_FILE="/sys/class/powercap/intel-rapl:0/max_energy_range_uj"
if [[ ! -r "$RAPL_FILE" ]]; then
  RAPL_FILE=""
fi

read_temp_c() {
  local raw=""
  if [[ -n "$TEMP_FILE" ]]; then
    raw=$(cat "$TEMP_FILE" 2>/dev/null || true)
  fi
  if [[ "$raw" =~ ^[0-9]+$ ]]; then
    awk -v r="$raw" 'BEGIN { printf "%.0f", r/1000 }'
  else
    echo "0"
  fi
}

read_fan_rpm() {
  local raw=""
  if [[ -n "$FAN_FILE" ]]; then
    raw=$(cat "$FAN_FILE" 2>/dev/null || true)
  fi
  if [[ "$raw" =~ ^[0-9]+$ ]]; then
    echo "$raw"
  else
    echo "0"
  fi
}

read_max_ghz() {
  awk 'BEGIN{m=0} {if($1+0>m) m=$1+0} END{printf "%.2f", m/1000000}' \
    /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq 2>/dev/null || echo "0.00"
}

run_test() {
  local label="$1"
  local mode="$2" # "1-CPU" (burst) or "8-CPU" (sustained)
  local workers=1
  local iters=25000000
  if [[ "$mode" == "8-CPU" ]]; then
    workers=8
    iters=60000000
  fi

  : > "$TMP_LOG"
  (
    while true; do
      echo "$(read_temp_c) $(read_fan_rpm) $(read_max_ghz)" >> "$TMP_LOG"
      sleep 0.4
    done
  ) &
  SAMPLER_PID=$!

  local t_start t_end e_start=0 e_end=0
  t_start=$(date +%s%3N)
  if [[ -n "$RAPL_FILE" ]]; then
    e_start=$(cat "$RAPL_FILE" 2>/dev/null || echo 0)
  fi

  WORKER_PIDS=()
  for ((w=0; w<workers; w++)); do
    nice -n 10 awk -v n="$iters" 'BEGIN { s=0; for (i=1; i<=n; i++) s+=sqrt(i); }' &
    WORKER_PIDS+=($!)
  done
  for pid in "${WORKER_PIDS[@]}"; do
    wait "$pid"
  done
  WORKER_PIDS=()

  if [[ -n "$RAPL_FILE" ]]; then
    e_end=$(cat "$RAPL_FILE" 2>/dev/null || echo 0)
  fi
  t_end=$(date +%s%3N)

  echo "$(read_temp_c) $(read_fan_rpm) $(read_max_ghz)" >> "$TMP_LOG"
  kill "$SAMPLER_PID" 2>/dev/null || true
  wait "$SAMPLER_PID" 2>/dev/null || true
  SAMPLER_PID=""

  local dur_s watts peak_t peak_fan peak_ghz
  dur_s=$(awk -v s="$t_start" -v e="$t_end" 'BEGIN{printf "%.2f", (e-s)/1000}')

  if [[ -n "$RAPL_FILE" ]]; then
    local rapl_max
    rapl_max=$(cat "$RAPL_MAX_FILE" 2>/dev/null || echo 0)
    watts=$(awk -v s="$e_start" -v e="$e_end" -v m="$rapl_max" -v d="$dur_s" '
      BEGIN {
        diff = e - s;
        if (diff < 0 && m > 0) diff += m;
        if (d > 0) printf "%.1fW", (diff / 1000000) / d;
        else print "n/a";
      }')
  else
    watts="n/a"
  fi

  read -r peak_t peak_fan peak_ghz < <(awk '
    BEGIN { mt=0; mf=0; mg=0 }
    NF == 3 { if($1+0>mt) mt=$1+0; if($2+0>mf) mf=$2+0; if($3+0>mg) mg=$3+0 }
    END { printf "%d %d %.2f\n", mt, mf, mg }
  ' "$TMP_LOG")

  printf "%-14s | %-5s | %5ss | %4sG | %3d C | %4d RPM | %6s\n" \
    "$label" "$mode" "$dur_s" "$peak_ghz" "$peak_t" "$peak_fan" "$watts"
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

# Format: "Label:no_turbo:max_perf_pct"
PROFILES=(
  "NoTurbo (2.5G):1:100"
  "Cap 60%:0:60"
  "Cap 70%:0:70"
  "Cap 80%:0:80"
  "Full 100%:0:100"
)

echo "Running sweep (~2 minutes). Keep AC/battery state unchanged; Ctrl+C safely aborts and restores."
echo "Sensors: temp=${TEMP_FILE:-none} | fan=${FAN_FILE:-none} | power=${RAPL_FILE:-none}"
echo
printf "%-14s | %-5s | %-6s | %-5s | %-5s | %-8s | %-6s\n" \
  "Profile" "Test" "Time" "Clock" "Temp" "Fan" "Power"
printf '%.0s-' {1..68}; echo

for entry in "${PROFILES[@]}"; do
  IFS=':' read -r label nt pct <<< "$entry"

  echo "$nt" > "$PSTATE_DIR/no_turbo"
  echo "$pct" > "$PSTATE_DIR/max_perf_pct"
  sleep 1

  run_test "$label" "1-CPU"
  sleep 2
  run_test "$label" "8-CPU"
  wait_cooldown
done
