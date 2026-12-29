# Framebay

Double-click **Launch Framebay.command** on this Mac, or import `project.godot` in Godot 4.8 and press F5. The sample edit is generated locally each time the app starts. Click **New** to start empty. Save first if you want to keep your changes.

## Editing

- **Import** adds media to the library and timeline. Visuals append after the last clip on the active video track. Audio goes to the selected channel at the playhead. A video soundtrack gets its own independent audio clip. Click a library item to reuse it.
- Click the ruler to seek. Press Space to play or pause, and Left or Right to step a frame. Scroll over the timeline to pan and use + or − to zoom. Drag clips to move them. Drag the edges to trim. Select a clip and press S to split or Delete to remove it. Use Cmd+Z and Cmd+Shift+Z to undo and redo.
- Click **+ Video** to add a layer. Click a V-number to target that track, or drag a clip vertically to another video lane. V2 draws over V1, V3 over V2 and so on. Reduce the upper clip’s scale for picture-in-picture. **Hide** excludes that track from preview and export. The × button removes a track and its clips after confirmation. Scroll over the video track names to see additional layers.
- Click **+ Audio** to add an audio lane. Click a channel name to rename, mute, change volume or delete it. Drag the volume number horizontally. Deleting a channel removes its timeline clips. Scroll over the channel names to reach additional lanes. To reroute a selected audio clip, click the destination name and **Move to this channel**.
- Select a visual clip. At the intended frame, drag a transform number horizontally to record a key, or use **+ Key** or K. Each diamond stores all five properties together. Drag diamonds to retime them. Click the outgoing curve button to cycle presets or drag either graph handle vertically for custom easing toward the next key. The last key holds its values until another is added.
- For a dissolve, slide or zoom, drag the incoming clip over the end of the previous one. Select the incoming clip, cycle **Transition in** and drag its duration in seconds. Match the overlap to the duration. An uncovered area shows black.
- Click the project title to rename it. **Save** writes a .framebay file with local source references. Keep source files in place. **Export MP4** offers 540p, 720p, 1080p, 1440p and 2160p (4K) at 24, 25, 30, 50 or 60 fps. Choose the settings, click **Choose file…** and save the MP4. Save the project again to retain the settings. Output is H.264 with AAC when audio is present. The chosen frame rate also controls timeline stepping. Existing keyframes retain their timing.

## Audio effects and keyframes

Click an audio clip to open **Audio effects**. Drag a value horizontally at the desired time to create or update a keyframe. Each diamond stores all six controls. Drag it to retime the changes, or adjust the outgoing curve to change how the sound moves toward the next key.

- **Volume** ranges from silence to 200%. For a fade-in, set the first key to 0%, move forward one second and set volume to 100%.
- **Reverb** and **Echo** control the amount of reflected sound from 0 to 100%. Echo repeats every 300 ms. Both effects stop at the clip boundary.
- **Bass**, **Mids** and **Treble** each allow ±12 dB of gain. The equalizer splits the signal at 250 Hz and 4 kHz. Lower clip volume if boosts cause distortion.

**Reset audio at playhead** restores neutral settings there. **Channel settings** controls overall gain, routing and mute separately. Playback and export share the processed clip. The first playback after an edit may take time to prepare long clips. Waveforms show the original audio.

## Video effects

Select a video or still image on the timeline and open **Effects** beside **Motion**. Drag the numbers horizontally to adjust blur (0–40 preview pixels), brightness (−100% to +100%), contrast (0–250%) and saturation (0–250%). Each clip is filtered separately before compositing, so titles and other layers keep their own colours.

- Move the playhead and adjust a value to record a key. Motion and effects share the same keyframes and outgoing easing curve. Removing a diamond removes the whole key.
- Try **Mono**, **Vivid** or **Dream** to set all four effects at the playhead. **Reset effects at playhead** restores neutral values there and preserves motion.
- To animate a fade to black and white, start with saturation at 100%, move forward one second, then drag saturation to 0%. Play from the first key to preview the change.

## Text tracks

1. Move the playhead and click **+ Text**. Type one or more lines, choose an installed font, size and colour, then select an existing text lane or **+ New text track**. Click **Apply** to create a three-second clip. Drag its edges to change the duration.
2. Select the text clip and drag in the preview to position it. Move the playhead and drag again to animate it. Position, scale, rotation, opacity, font size and colour share one keyframe. Use the curve controls to ease the motion.
3. Click **Edit text & font** to change wording or font family for the whole clip. Size and colour changes apply at the current playhead and create a keyframe when needed. You can also drag the size number in the inspector.
4. Higher-numbered text tracks appear above lower ones. Text always appears over video. Drag between text lanes, scroll over their names to see more, or use **Hide** to exclude a lane from preview and export. The × button removes the lane and its clips.

Font sizes and positions use the 960 × 540 preview coordinate system and scale with the export. Projects store font names. Install the same fonts when moving a project between computers.

## Scope and setup

The timeline shows up to two text, two video and two audio lanes at once. Older projects open with their visuals on V1. Preview uses 540p, 24 fps proxies. Export decodes the original video at the selected size and frame rate and samples keyframe animation at every output frame. Lower-rate footage repeats frames at higher rates. The bundled sample images are 960 × 540. Imports cache JPEG frames and PCM audio under Godot's user data folder. Export also needs temporary space for decoded source frames and rendered frames at output resolution, especially at 4K or 60 fps. Long sources can take significant disk space and memory. Closing or starting a new project does not automatically save.

Godot loads still images directly. Video, audio conversion and MP4 export use FFmpeg. This workspace has a local Apple Silicon build in the ignored .tools directory. On another machine install FFmpeg with libx264 on PATH or in /opt/homebrew/bin, /usr/local/bin or /usr/bin. Alternatively, on Apple Silicon run `python3 -m pip install --target .tools imageio-ffmpeg==0.8.2` and `touch .tools/.gdignore`.

Run `./Launch\ Framebay.command -- --test` from Terminal for the graphical smoke test. It checks stereo isolation, audio effects, fades, legacy projects, track movement and visibility, animated text, all four effects and interpolation, edits the sample, renders and reimports a 1080p60 movie, saves and reloads a project, then exports again.
