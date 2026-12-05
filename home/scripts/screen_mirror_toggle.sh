#!/usr/bin/env bash

# Show the laptop screen on the external monitor too, or go back to separate screens

LAPTOP="eDP-1"

mirroring() {
    swaymsg -t get_tree | jq -e 'any(.. | .app_id? // empty; . == "at.yrlf.wl_mirror")' > /dev/null
}

if mirroring; then
    swaymsg '[app_id="at.yrlf.wl_mirror"] kill'
    systemctl --user restart kanshi # puts the workspaces back on their screens
    exit 0
fi

# HDMI comes last, so it wins over the tablet (DP-1)
MONITOR=$(swaymsg -t get_outputs | jq -r --arg laptop "$LAPTOP" \
    '[.[] | select(.active and .name != $laptop) | .name] | sort | last // empty')

if [ -z "$MONITOR" ]; then
    notify-send "Screen Mirroring" "No external monitor connected."
    exit 1
fi

CURRENT=$(swaymsg -t get_workspaces | jq -r '.[] | select(.focused) | .name')

# bring the monitor's workspaces to the laptop, so nothing stays hidden behind the mirror
swaymsg -t get_workspaces | jq -r --arg monitor "$MONITOR" '.[] | select(.output == $monitor) | .name' |
    while read -r WORKSPACE; do
        swaymsg "workspace \"$WORKSPACE\", move workspace to output $LAPTOP"
    done

# until mirroring stops, send workspaces that open on the monitor (like workspace 1)
# to the laptop, because they would cover the mirror
swaymsg -m -t subscribe '["workspace"]' |
    jq --unbuffered -r --arg monitor "$MONITOR" \
        'select(.change == "init" and .current.output == $monitor and .current.name != "mirror") | .current.name' |
    while read -r WORKSPACE; do
        swaymsg "workspace \"$WORKSPACE\", move workspace to output $LAPTOP"
    done &

swaymsg "workspace mirror, move workspace to output $MONITOR"
wl-mirror --fullscreen-output "$MONITOR" "$LAPTOP" &
MIRROR=$!

# go back to the laptop once the mirror is open
for _ in {1..30}; do
    mirroring && break
    sleep 0.1
done
swaymsg "workspace \"$CURRENT\""

wait "$MIRROR"
pkill -P $$
