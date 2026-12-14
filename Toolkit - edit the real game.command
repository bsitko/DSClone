#!/bin/bash
# Opens the Bramblemoor Toolkit on the game's own files (not a mods folder).
# Put Godot 4.3 (Godot.app from the standard Mac download) in the "godot" folder next to this file.
cd "$(dirname "$0")"
APP=$(ls -d godot/Godot*.app 2>/dev/null | head -1)
if [ -z "$APP" ]; then
  echo "Can't find Godot. Put Godot.app (Godot 4.3) in the \"godot\" folder next to this file."
  read -n 1 -p "Press any key to close."
  exit 1
fi
"$APP/Contents/MacOS/Godot" --path . -- --toolkit &
