#!/usr/bin/env bash

# Copy the text in a selected area of the screen (Portuguese or English)

AREA=$(slurp) || exit 0

IMAGE=$(mktemp --suffix=.png)
trap 'rm -f "$IMAGE"' EXIT
grim -g "$AREA" "$IMAGE"

# Enlarged, with a margin in the background colour, the text is read more reliably
# (letters at the very edge get lost otherwise). Portuguese first, or accents get dropped.
BACKGROUND=$(magick "$IMAGE" -format '%[pixel:p{0,0}]' info:)
TEXT=$(magick "$IMAGE" -resize 300% -bordercolor "$BACKGROUND" -border 30 png:- |
    tesseract stdin stdout -l por+eng 2> /dev/null)

if [ -z "${TEXT//[[:space:]]/}" ]; then
    notify-send "No text found"
    exit 1
fi

printf '%s' "$TEXT" | wl-copy
notify-send "Text copied" "$(printf '%s' "$TEXT" | head -c 120)"
