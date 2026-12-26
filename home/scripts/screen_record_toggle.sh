#!/usr/bin/env bash

# Toggle: run once to start recording, again to stop and name the file.
#   no argument  records the whole screen
#   area         records a selected rectangle
#   pause        pauses or resumes the recording and the video
# (pgrep -f because the process name is too long for pgrep -x)
PATTERN="gpu-screen-recorder -w"
DIR=~/Videos/recordings
# exists while paused; lists the players to resume
PAUSED="${XDG_RUNTIME_DIR:-/tmp}/screen-record-paused"

# Runs inside the small terminal window opened after recording
if [ "$1" = "--rename" ]; then
    file=$2
    old=$(basename "$file" .mkv)
    echo "Enter saves. Ctrl+U clears the line."
    while read -e -r -i "$old" -p "Name: " name; do
        name=${name%.mkv}
        name=${name//\//-}   # no slashes in file names
        new="$DIR/$name.mkv"
        [ -z "$name" ] || [ "$new" = "$file" ] && break   # keep the old name
        if [ -e "$new" ]; then
            echo "That name is taken."
            continue
        fi
        mv "$file" "$new"
        break
    done
    exit
fi

if [ "$1" = "pause" ]; then
    pgrep -f "$PATTERN" > /dev/null || exit 0   # nothing is recording
    pkill -SIGUSR2 -f "$PATTERN"                # pauses or resumes
    if [ -f "$PAUSED" ]; then
        while read -r player; do
            playerctl -p "$player" play
        done < "$PAUSED"
        rm "$PAUSED"
    else
        # remember what was playing, so only that gets resumed
        playerctl -a -f '{{playerInstance}} {{status}}' status 2>/dev/null |
            awk '$2 == "Playing" {print $1}' > "$PAUSED"
        while read -r player; do
            playerctl -p "$player" pause
        done < "$PAUSED"
        notify-send -t 1500 "Screen Recording" "Paused."
    fi
    exit
fi

if pgrep -f "$PATTERN" > /dev/null; then
    # the instance that started the recording takes it from here
    pkill -SIGINT -f "$PATTERN"
else
    if [ "$1" = "area" ]; then
        # drag to select; Escape cancels
        region=$(slurp -f "%wx%h+%x+%y") || exit 0
        capture=(-w region -region "$region")
        bitrate=2000
    else
        capture=(-w screen)
        bitrate=4000
    fi

    rm -f "$PAUSED"   # left over if the last recording was stopped while paused
    mkdir -p "$DIR"
    FILE="$DIR/recording_$(date +'%Y-%m-%d_%H-%M-%S').mkv"
    notify-send -t 2000 "Screen Recording" "Recording started."

    # -q is the video bitrate in kbps (4000 is about 1.8 GB per hour)
    # keep "${capture[@]}" first: PATTERN relies on -w following the name
    gpu-screen-recorder "${capture[@]}" -f 30 \
        -k hevc -bm cbr -q "$bitrate" \
        -a "default_output|default_input" \
        -o "$FILE" \
        || notify-send "Screen Recording" "The recorder exited with an error."

    # ask for a name only if something was saved
    if [ -s "$FILE" ]; then
        foot --app-id=rename-recording --window-size-chars=60x6 \
            bash "$0" --rename "$FILE"
    fi
fi
