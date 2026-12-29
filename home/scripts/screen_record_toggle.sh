#!/usr/bin/env bash

# Toggle: run once to start recording, again to stop and name the file.
#   no argument  records the whole screen you're on
#   area         records a selected rectangle
#   audio        records only the computer's sound
#   pause        pauses or resumes the recording and the video

# Matches only the recorder itself, not other commands that mention it.
# (-f because the process name is too long for pgrep -x)
PATTERN="^[^ ]*gpu-screen-recorder -w"
DIR=~/Videos/recordings
RUN=${XDG_RUNTIME_DIR:-/tmp}
PAUSED="$RUN/screen-record-paused"   # exists while paused; players to resume
LOCK="$RUN/screen-record.lock"
LOG="$RUN/screen-record.log"

recording() { pgrep -u "$UID" -f "$PATTERN" > /dev/null; }
send() { pkill "$1" -u "$UID" -f "$PATTERN"; }
# on-screen message: unlike a notification, visible over fullscreen windows
osd() { swayosd-client --custom-message "$1" > /dev/null 2>&1; }

# Runs inside the small terminal window opened after recording
if [ "$1" = "--rename" ]; then
    file=$2
    ext=${file##*.}
    old=$(basename "$file" ".$ext")
    echo "Type to add a title, or Ctrl+U to replace the name."
    echo "Enter saves. Esc keeps the date."
    # Esc: empty the line and accept it, which keeps the old name
    bind '"\e": "\C-e\C-u\C-m"' 2> /dev/null
    while read -e -r -i "$old " -p "Name: " name; do
        name=${name%".$ext"}
        name=${name//\//-}   # no slashes in file names
        new="$DIR/$name.$ext"
        [ -z "$name" ] || [ "$new" = "$file" ] && break   # keep the old name
        if [ -e "$new" ]; then
            echo "That name is taken."
            continue
        fi
        mv "$file" "$new" && break   # on failure, show the error and ask again
    done
    exit
fi

if [ "$1" = "pause" ]; then
    recording || { osd "Not recording"; exit 0; }
    exec 8> "$RUN/screen-record-pause.lock"
    flock -n 8 || exit 0   # ignore presses until this one is done
    if [ -f "$PAUSED" ]; then
        osd "Resuming"
        sleep 1.5   # let the message fade, so it is not recorded
        recording || exit 0
        send -SIGUSR2
        while read -r player; do
            playerctl -p "$player" play
        done < "$PAUSED"
        rm "$PAUSED"
    else
        send -SIGUSR2
        # remember what was playing, so only that gets resumed
        playerctl -a -i playerctld -f '{{playerInstance}} {{status}}' status 2>/dev/null |
            awk '$2 == "Playing" {print $1}' > "$PAUSED"
        while read -r player; do
            playerctl -p "$player" pause
        done < "$PAUSED"
        osd "Recording paused"
    fi
    exit
fi

if recording; then
    # the instance that started the recording takes it from here
    send -SIGINT
    exit
fi

# one start at a time: ignores extra presses while slurp is open
exec 9> "$LOCK"
flock -n 9 || exit 0

fps=30
if [ "$1" = "area" ]; then
    # drag to select; Escape cancels
    region=$(slurp -f "%wx%h+%x+%y") || exit 0
    size=${region%%+*}
    if [ "${size%x*}" -lt 128 ] || [ "${size#*x}" -lt 128 ]; then
        osd "Selection too small"
        exit 0
    fi
    capture=(-w region -region "$region")
    bitrate=2000
else
    output=$(swaymsg -t get_outputs | jq -r '.[] | select(.focused).name')
    capture=(-w "${output:-screen}")   # first screen if that fails
    bitrate=4000
    if [ "$1" = "audio" ]; then
        # the recorder needs a picture: keep it tiny and discard it afterwards
        capture+=(-s 320x180)
        bitrate=100
        fps=10
    fi
fi

rm -f "$PAUSED"   # left over if the last recording was stopped while paused
mkdir -p "$DIR"
FILE="$DIR/$(date +'%Y-%m-%d_%H-%M-%S').mkv"
osd "Recording"
sleep 1.5   # let the message fade, so it is not recorded

# -q is the video bitrate in kbps (4000 is about 1.8 GB per hour)
# keep "${capture[@]}" first: PATTERN relies on -w following the name
gpu-screen-recorder "${capture[@]}" -f "$fps" \
    -k hevc -bm cbr -q "$bitrate" \
    -a "default_output" -ac opus \
    -o "$FILE" 2> "$LOG" 9>&- \
    || { osd "Recording failed"; notify-send "Screen Recording" "See $LOG"; }

exec 9>&-   # free the lock, so you can record again while naming this one

# ask for a name only if something was saved
# audio mode: copy the sound out; the .mkv stays if this fails
if [ "$1" = "audio" ] && [ -s "$FILE" ]; then
    sound="${FILE%.mkv}.opus"
    if ffmpeg -nostdin -loglevel error -n -i "$FILE" -vn -c:a copy "$sound" 2>> "$LOG"; then
        rm "$FILE"
        FILE=$sound
    else
        osd "Could not extract the audio"
    fi
fi

if [ -s "$FILE" ]; then
    # sway opens new windows behind a fullscreen one
    swaymsg -q '[workspace=__focused__] fullscreen disable' 2> /dev/null
    foot --app-id=rename-recording --window-size-chars=60x6 \
        bash "$0" --rename "$FILE"
fi
