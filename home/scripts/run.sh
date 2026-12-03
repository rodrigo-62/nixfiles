#!/usr/bin/env bash

BASE_DIR="/home/parrhasius/scripts"

declare -a ALLOWED=(
    "$BASE_DIR/md-lock/encrypt.py"
    "$BASE_DIR/md-lock/decrypt.py"
    "$BASE_DIR/speed-reading"
    "$BASE_DIR/writing-tools/bebop-text/src"
)

# Build menu from the whitelist, without the base folder
MENU=$(printf "%s\n" "${ALLOWED[@]}" | sed "s|$BASE_DIR/||")

SEL=$(echo "$MENU" | rofi -dmenu -i -p "Run Script" \
    -theme-str 'window { width: 30%; padding: 15px; }' \
    -theme-str 'listview { columns: 1; lines: 10; scrollbar: false; }')

[ -z "$SEL" ] && exit 0

TARGET="$BASE_DIR/$SEL"

# Verify the resolved path is exactly one of the allowed entries
if [[ ! " ${ALLOWED[*]} " =~ " $TARGET " ]]; then
    notify-send "Error" "Blocked: '$TARGET' is not an allowed script."
    exit 1
fi

# Python scripts run directly (ignoring Python settings from the environment),
# and the window only stays open if something went wrong
if [[ "$TARGET" == *.py ]]; then
    exec foot --app-id=foot-launcher bash -c "python3 -EsB '$TARGET' || { echo; read -p 'Press Enter to close…' -r; }"
fi

if [ ! -f "$TARGET/shell.nix" ]; then
    notify-send "Error" "No shell.nix found in $TARGET."
    exit 1
fi

foot --app-id=foot-launcher bash -c "cd '$TARGET' && nix-shell; echo ''; read -p 'Press Enter to close…' -r"
