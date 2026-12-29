# Framebay

Double-click **Launch Framebay.command** on this Mac, or import `project.godot` in Godot 4.8 and press F5. The sample edit is generated locally each time the app starts. Click **New** to start empty. Save first if you want to keep your changes.

## Editing

- **Import** adds media to the library and timeline. Visuals append after the last visual. Audio goes to the selected channel at the playhead. A video soundtrack gets its own independent audio clip. Click a library item to reuse it.
- Click the ruler to seek. Press Space to play or pause, and Left or Right to step a frame. Scroll over the timeline to pan and use + or − to zoom. Drag clips to move them. Drag the edges to trim. Select a clip and press S to split or Delete to remove it. Use Cmd+Z and Cmd+Shift+Z to undo and redo.
- Click **+ Channel** to add an audio lane. Click a channel name to rename, mute, change volume or delete it. Drag the volume number horizontally. Deleting a channel removes its timeline clips. Scroll over the channel names to reach additional lanes. To reroute a selected audio clip, click the destination name and **Move to this channel**.
- Select a visual clip. At the intended frame, drag a transform number horizontally to record a key, or use **+ Key** or K. Each diamond stores all five properties together. Drag diamonds to retime them. Click the outgoing curve button to cycle presets or drag either graph handle vertically for custom easing toward the next key. The last key holds its values until another is added.
- For a dissolve, slide or zoom, drag the incoming clip over the end of the previous one. Select the incoming clip, cycle **Transition in** and drag its duration in seconds. Match the overlap to the duration. An uncovered area shows black.
- Click the project title to rename it. **Save** writes a .framebay file with local source references. Keep source files in place. **Export MP4** renders the full timeline at 960 × 540, 24 fps, using H.264 and AAC when audio is present.

## Scope and setup

This version has one visual lane and multiple audio lanes. It is intended for short edits. Imports cache JPEG frames and PCM audio under Godot's user data folder. Export also needs temporary space for a JPEG sequence. Long sources can take significant disk space and memory. Closing or starting a new project does not automatically save.

Godot loads still images directly. Video, audio conversion and MP4 export use FFmpeg. This workspace has a local Apple Silicon build in the ignored .tools directory. On another machine install FFmpeg with libx264 on PATH or in /opt/homebrew/bin, /usr/local/bin or /usr/bin. Alternatively, on Apple Silicon run `python3 -m pip install --target .tools imageio-ffmpeg==0.8.2` and `touch .tools/.gdignore`.

Run `./Launch\ Framebay.command -- --test` from Terminal for the graphical smoke test. It edits the sample, renders and reimports a short movie, saves and reloads a project, and exits.
