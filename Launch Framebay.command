#!/bin/zsh
cd "$(dirname "$0")" || exit 1
for godot in /Applications/Godot.app/Contents/MacOS/Godot "$HOME/Downloads/Godot.app/Contents/MacOS/Godot" godot; do
    if command -v "$godot" >/dev/null; then
        exec "$godot" --path "$PWD" "$@"
    fi
done
echo "Install Godot 4.8 in Applications or Downloads to start Framebay."
exit 1
