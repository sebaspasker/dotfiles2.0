#!/bin/bash

VIDEO="$HOME/Vídeos/wallpaper1.mp4"
OPTS='--loop-file=inf --vo=gpu --gpu-context=wayland --profile=low-power --fps=24 --no-audio --start=0 --end=10 --hwdec=auto'

# siempre en laptop
mpvpaper -o "$OPTS" "*" "$VIDEO" &
