[English](README.md) · [Русский](README_RU.md)

# Folder Items

Edit a choir, a stack of guitars or a group of instruments from a collapsed REAPER folder. Folder Items creates timeline blocks that act on the media items inside the folder.

![Collapsed folder editing overview](images/folder-items-en.svg)

*Illustration of the workflow. The appearance of controls follows your REAPER theme.*

## Editing

- Collapse a folder to see blocks spanning the overlapping media inside it. Gaps and shared split boundaries create separate blocks.
- Select Folder Items together with audio or MIDI items and drag any selected item horizontally. Blocks, their child media and selected ordinary items follow the pointer on their original tracks. Esc restores the starting positions, and one Undo reverses the move.
- Copy, cut and paste with REAPER actions. Paste at the edit cursor into the original folder, or select another folder as the destination. Child-track positions are preserved. The destination needs enough child tracks.
- Use standard Split actions at the edit cursor, time selection or mouse cursor. A split affects the items inside the block.
- Draw a Razor area on the collapsed folder to edit that time range across its contents. REAPER handles the drag preview, snapping and the Move or Copy assignment. The **Razor edits in media item lane affect all track envelopes** preference controls whether a media Razor area also includes automation.
- Use REAPER’s item Mute and Unmute commands on a block to mute or unmute its contents. Unmute preserves manual track and item mutes and mutes from other folders. Save the project to keep these states in its `.RPP` file.
- Press Backspace or Delete to remove the selected block and its media contents. Folder and child tracks remain. Undo restores the edit.
- Move split blocks into an overlap to join them. Crossing audio edges on the same child track get a crossfade for the overlap duration. Undo restores the move, crossfades and separate blocks together.
- Double-click a block to expand its folder.

The Move and Copy assignments under **Mouse Modifiers → Media item → left drag** and **Razor edit area → left drag** control supported drag gestures, including ignoring snap. The lock icon marks the generated block's protection against native vertical dragging.

![Expanded folder workflow](images/folder-items-expanded-en.svg)

## Changes in 1.5.1

- Mute and Unmute use REAPER’s native item actions for a faster response during playback.
- Folder mute states survive reopening a saved project.
- Razor move, copy and paste use REAPER’s native gestures and preview, including automation when enabled in REAPER.

## Mute response during playback

REAPER can continue playing buffered audio after an item's Mute state changes. To reduce this delay for a Folder Item, expand the folder, select the child tracks that contain its audio, and choose **Track performance options → Prevent media buffering** from the track context menu. Save the project to retain the setting.

Apply this setting to the child audio tracks. In a REAPER 7.86 project with one audio file, output silence was confirmed about 1.26 seconds after Mute with media buffering, and within 60 ms after preventing media buffering on the child track. Timing depends on the audio device, plug-ins and project.

Preventing media buffering reduces read-ahead for those tracks and can affect playback performance in large projects. **Allow media buffering** restores their usual buffering. [REAPER User Guide](https://dlz.reaper.fm/userguide/ReaperUserGuide770.pdf#page=118)

## Requirements

This release is for **native macOS REAPER on Apple Silicon**. It contains Lua scripts and a compiled REAPER extension. It was tested with REAPER 7.86 and requires **js_ReaScriptAPI**, available through ReaPack's ReaTeam Extensions repository.

## Install

1. [Download the complete Folder Items ZIP](https://github.com/andreynovikov86-cmd/ReaScripts/raw/refs/heads/main/downloads/FolderItems-1.5.1.zip) and extract it. Keep the Lua files and `reaper_folderitems-arm64.dylib` together.
2. In REAPER choose **Actions → Show action list → New action → Load ReaScript** and load `FolderItems_Install.lua`.
3. Run the installer. It copies the scripts and extension into REAPER's resource directory and adds the startup entry.
4. Restart REAPER.
5. Find **Folder Items - Toggle** in the Action List to enable or disable the feature. Its state is remembered between launches.

Update by running the installer from the new full package, then restarting REAPER. The installer preserves other startup entries and backs up an existing startup file when it changes.

## Waveforms and scope

REAPER's **Draw faint peaks in folder tracks** preference controls the native background waveform. Folder Items uses empty service blocks. Recordings stay on their child tracks, with their original channel formats. A legacy waveform source from version 1.4 is converted when the service updates its blocks.

Standard actions and the documented gestures are supported. Custom actions depend on the REAPER commands they invoke. Deletion edits project items and supports Undo. Review an edit before saving over a project.

Version **1.5.1** · By **Andrey Novikov**

