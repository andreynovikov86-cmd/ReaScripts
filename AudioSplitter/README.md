**English** · [Русский](README_RU.md)

# Audio Splitter for REAPER

Separate a mix or a close-mic recording into tracks, or restore a vocal take directly in REAPER. Processing runs locally on Apple Silicon. Download models individually as needed.

[Download Audio Splitter.lua](Audio%20Splitter.lua)

![Audio Splitter interface preview in English](images/audio-splitter-en.png)

## Install and run

### With ReaPack

1. Add the URL below in **Extensions → ReaPack → Import repositories**. If the repository is already installed, run **Synchronize packages**.

```text
https://raw.githubusercontent.com/andreynovikov86-cmd/ReaScripts/main/index.xml
```

2. In **Browse packages**, find **Audio Splitter (Andrey Novikov)**, choose **Install**, then click **Apply**.
3. Run **Audio Splitter.lua** from the Action List and click **Install required components**. Restart REAPER if requested.

### Manual installation

1. On an **Apple Silicon Mac**, open the script link and use GitHub’s **Download raw file** button. Save the file as `Audio Splitter.lua`.
2. In REAPER, open **Actions → Show action list → New action → Load ReaScript** and select the Lua file. Put it somewhere you intend to keep it before registering the action.
3. Run **Audio Splitter.lua** and click **Install required components**. Keep an internet connection and at least **5 GB** of free disk space for setup. Restart REAPER if asked, then run the action again. The installer sets up a separate runtime and installs ReaImGui when needed.
4. Select one or more audio items in the arrange view. In Audio Splitter, open **…** beside the part you want. Download a model, then click **Set as default** to use that model for the part. A model already in use is marked **In use**.
5. Check the parts you want, review **Result in REAPER**, then click **Separate**.

English is the initial language. Click **RU** in the title bar to switch to Russian. The script remembers the language. Internet is needed for setup, model downloads and updates. Separation uses local files, and **Ultimate Vocal Remover (UVR) is optional**. The build targets native Apple Silicon REAPER on macOS. Use the ARM build of REAPER if you normally run it through Rosetta.

## Window controls

| Control | What it does |
| --- | --- |
| **Split Audio** | Selects parts to extract from a mix or recording. Every checked output is shown in the preview. |
| **Restore Audio** | Shows restoration processes grouped by the type of recording they are designed for. Checked processes run in sequence. Use the arrows in **Restoration order** to move a process up. |
| **Presets** | Enter a name and click **Save preset** to remember the checked parts and mode. For vocal restoration, the order is saved too. Click a name to load it. Enter the same name and click **Replace preset** to update it, or use **×** to delete it. Model defaults and output settings are saved separately. |
| **Clear selection** | Clears the current selections. |
| **Arrows and checkboxes** | Arrows open groups, while checkboxes select their corresponding outputs. Hold the left mouse button and drag through the list to check or uncheck several parts. Gold on a closed group means it contains a selected part. Hover over a row for a description. |
| **…** or right-click a part | Opens the model catalog for that part where a model can be chosen. Hover over **…** to see the current model. |
| **Result in REAPER** | Shows the planned tracks, folders, muted tracks and new-take output before you run the separation. |
| **Combine selected parts into one track** | Sums the selected parts into one file per source item. It uses the parts that would be audible in the separate-track output. **Other**, when selected, remains a separate file. The setting is remembered. |
| **Group tracks into folders** | On by default. Organizes results in a Stems folder with subfolders for groups. Turn it off for individual tracks without new folders. The setting is remembered. |
| **Render as New Take** | The default when there is exactly one result per item. Adds an active take to the existing item, preserving its position, length and previous takes. Turn it off to create tracks. The script remembers your choice. |
| **Mute original track** | When creating tracks, check this to mute each source track after successful import. It mutes the whole track, including other items on it. Leave it unchecked to keep that track’s existing mute state. New-take mode hides this control. |
| **Separate** / **Restore** | Starts the current job. The separation button shows the number of selected outputs. |
| **Cancel**, **×** | Close the window or cancel processing. The script imports results only after successful processing and validation. Cancel a model transfer with **Cancel transfer**. |

## Split Audio outputs

| Part | Result |
| --- | --- |
| **All Vocals** | Lead vocals, backing vocals and harmonies together in one file. |
| **Lead Vocal** | The featured vocal. The karaoke model may include nearby doubles or other voices. |
| **Backing Vocals** | Supporting voices and harmonies. Audio Splitter first isolates all vocals when this output is requested. Changing the **All Vocals** model can therefore change the backing-vocal result. |
| **Bass** | Bass guitar or a similar bass part. Use **Double Bass** for the upright instrument. |
| **All Drums** | The complete estimated drum kit in one file. |
| **Kick**, **Snare**, **Hi-Hat**, **Toms**, **Cymbals** | The respective kit components. DrumSep works on the extracted kit. Selected parts that share a model are produced in one pass. The list can vary with supported model outputs. |
| **Other Drums** | The whole kit minus the kit components selected for extraction. It has no separate model. If you select only **Toms** and **Cymbals** with it, the remainder still contains kick, snare and hi-hat. |
| **All Percussion** | A combined percussion track from the source. Choose **Mega 53 All Percussion** or **X-LANCE Percussion** under **…**. |
| **Tambourine**, **Congas**, **Triangle**, **Timpani**, **Bells**, **Wind Chimes**, **Glockenspiel**, **Marimba** | Each instrument is extracted directly from the source. Compare the individual models with **MVSep Mega 53 Stems v1**, a larger download shared by these eight parts. The model computes selected parts together in one pass. **Wind Chimes** here means bar chimes. |
| **Guitar** | A combined guitar part. **Acoustic Guitar**, **Electric Guitar** and **Dobro** target the named guitar types. **Banjo**, **Mandolin**, **Sitar** and **Ukulele** have their own models. |
| **All Keyboards** | A combined keyboard part. **Piano** targets piano, **Digital Piano** targets electric or digital piano sounds, and **Organ**, **Synthesizer**, **Harpsichord** and **Accordion** target those instruments individually. |
| **All Winds** | A combined wind and brass part. |
| **Brass** | A combined brass section. **Trumpet**, **Trombone**, **French Horn** and **Tuba** can be selected individually. |
| **Woodwinds** | A combined woodwind section. **Saxophone**, **Flute**, **Clarinet**, **Oboe** and **Bassoon** can be selected individually. **Harmonica** has a separate model. |
| **All Bowed Strings** | A combined bowed-string part. **String Ensemble** targets a section. **Violin**, **Viola**, **Cello** and **Double Bass** target the individual instruments. |
| **Harp** | The harp part using a dedicated model. |
| **Instrumental** | The source with the estimated all-vocal signal removed. |
| **Instrumental + Backing Vocals** | The accompaniment and backing voices with the lead vocal reduced. Some karaoke models estimate this output directly. Others derive it by subtracting the estimated lead from the source. |
| **Other** | The source minus the exported outputs that will play. It can contain unselected instruments and anything the models left behind. Outputs marked muted in the preview are excluded from the subtraction. |

A group and its children can all be checked. In supported parent/child combinations, the preview marks overlapping outputs **Muted** so you can compare them without automatically playing both. For example, select **All Drums**, the kit pieces and **Other Drums** to get the whole kit for reference and play the component tracks instead. **All Drums** and **All Percussion** use separate estimates from the original audio, so a sound such as tambourine can appear in both.

## Choosing models

| Task | Starting point and alternatives |
| --- | --- |
| **All Vocals / Instrumental** | **MelBand KJ** is a starting point. Compare **BS-RoFormer Viperx 1297**, **Leap** or **anvuew** on a passage with the instruments that bleed through. |
| **Lead, backing and karaoke** | Compare **MelBand Karaoke** with **BS Roformer Karaoke** by **anvuew** or **Frazer & Becruily**. Larger options by **Gabox** and **Becruily** give further alternatives. Lead and backing models can be assigned independently. |
| **Bass** | **BS-RoFormer SW** is the standard shared model. **Mega 53 Bass** is a dedicated 78 MB alternative. **BS-RoFormer 4 Stems by ZFTurbo** is a 527 MB alternative for the Bass row. |
| **Guitar, piano and the whole kit** | **BS-RoFormer SW** covers the shared outputs. **MelBand Guitar by Becruily** is a guitar alternative. Choose a dedicated Mega 53 model for a specific timbre such as electric guitar or digital piano. |
| **Kit pieces** | Compare **MDX23C DrumSep 6 Stems** and **MDX23C DrumSep 5 Stems (2025)** on the same extracted kit. Listen to the snare attack, stereo cymbal decay and leakage between cymbals and hi-hat. You can assign different models per piece. |
| **Winds, percussion, keyboards and strings** | **Mega 53** provides both family and instrument-specific models. Start with the specific instrument for a close-mic cleanup. A group model is useful when you want the whole section together. |

The catalog shows the model’s file size and a score bar where a comparable published benchmark is available for that part. Compare bars within the same part and test. A dash means there is no score shown for that comparison. Disk size is not a speed or quality rating.

- **Download** retrieves the model and its configuration. The transfer shows a percentage and estimated time when available. After cancelling or losing connection, completed weight blocks can be reused on retry.
- **Set as default** chooses the model for the current part. The active profile shows **In use**. A model’s linked name opens its source.
- **Check for updates** checks supported sources for compatible models and published scores. It does not install models automatically.
- **Link downloaded copy…** is under **…** in the model’s row. Use it to connect a copy of that catalog model already on disk. Select its matching YAML if prompted. Audio Splitter can also detect a matching model in UVR.
- **Delete** moves managed model downloads to the Trash. **Disconnect** drops the link to an external file. Removing a custom registration keeps the original files.
- **Add Custom Model** accepts compatible BS RoFormer, MelBand RoFormer and MDX23C checkpoints (`.ckpt`, `.pth`, `.pt`) with MSST-style YAML. Enter **Model Name**, choose the **Model File** and **Config File**, then set **Category** and map **Output Stems** to the parts you want. Leave **Architecture** on **Auto** or select a known architecture. **Read configuration** helps fill in the architecture and labels. The model and YAML download URLs are optional. **Save and validate** registers the model, and **Edit** reopens those fields. Tensor compatibility is checked on the first run. ONNX, SCNet and HT-RoFormer require other adapters.

Click **…** in the **Set** column for a BS Roformer or MelBand Karaoke model to change **Window length** and **Window overlap**. The settings are saved per model. Pick **Model default** to restore the original value. For a fair comparison on the same audio, change one setting at a time.

## Restore Audio

| Process | When to use it |
| --- | --- |
| **Vocal Restore** | Improve a muffled or degraded vocal recording. Choose Smule Renaissance Small or LOUDAR Vocals from the model picker. Compare timbre, breaths and consonants. |
| **Guitar Restore** | Try LOUDAR Guitar on a recorded guitar part with unwanted distortion. Use a short clip to compare the result with the original. |
| **DeReverb Room** | Reduce early room reflections and boxiness in a close-mic recording. |
| **DeReverb** | Reduce a reverberant tail. For a single vocal mic, try MelBand DeReverb Mono · anvuew from the model picker. Check held notes and the decay between words. |
| **DeBleed** | Reduce other instruments picked up by a vocal mic. Compare with **All Vocals** on the same fragment. |
| **DeNoise** | Reduce background noise on a vocal recording. Check soft consonants and fades for loss of detail. |
| **DeEffect** | Reduce baked-in vocal effects. The exact result depends on the original processing. |
| **DeCrowd** | Reduce crowd noise in a live recording. Check any backing singers or crowd singalongs you want to keep. |

Start with one process and compare it with the original take. Add a second process only if there is a specific problem left. Later processes receive the output of earlier ones.

## Troubleshooting and artifacts

| Symptom | What to check |
| --- | --- |
| **Installation fails** or REAPER cannot open the window | Verify Apple Silicon, native REAPER, internet access and free disk space. Restart after an installation that included ReaImGui. In the installer, **Log** opens details. Setup logs are under `~/Library/Application Support/Audio Splitter/setup/`. |
| **An output is grey or a model fails to load** | Open **…**, download a compatible model and select it. A lead or backing job can need a karaoke model, and backing vocals also need an All Vocals model. Individual drum parts need a whole-kit model and a DrumSep model. For a local import, make sure the checkpoint and config match. |
| **Download stopped, checksum failed, or the download is slow** | Keep REAPER open and retry. The downloader verifies the model against the catalog. Check that the host is reachable and the disk has room. A failed or incomplete download cannot be used. |
| **A saxophone gets into the vocal, or a Rhodes is hard to find** | Similar harmonics can confuse a model. Try a different All Vocals model on the same section. Select **Saxophone** or **Digital Piano** if you need those parts, or export **Other** to hear what remains after subtraction. Soft or quiet parts can still be missing. |
| **Metallic or watery sound, softened attacks, pumping, or a cut-off cymbal tail** | Listen at matched levels and solo the outputs. Compare one alternate model over a few representative attacks and decays. Aggressive restoration or multiple passes can make these artifacts more apparent. |
| **Two stems contain the same sound** | Check the preview for muted reference outputs. Independently estimated parts can overlap, especially drums and percussion, or a wind instrument and vocals. Other uses subtraction, so leakage and phase-like artifacts may become more obvious there. |
| **Long jobs, heat, memory or disk pressure** | Start with a representative excerpt and only the outputs you need. The script processes audio in chunks and allows one worker at a time. There is no fixed separation timeout. Large checkpoints and several independent passes still need time, memory and free disk space. |
| **The item cannot be processed** | Use a mono or stereo WAV, FLAC or MP3 with one audible take. Render or glue a copy first if the take uses Take FX, take envelopes or multiple audible takes. Track FX stay in REAPER and are not baked into the new WAV. |
| **Result missing, waveforms still blank, or item changed during processing** | Let REAPER finish generating peaks. Save the project and use a writable project folder. The script validates the source item before import. If it changed, the saved WAV can be imported manually. For an engine error, check `engine.log` in the job folder. |

An ordinary trimmed item produces its selected span. The model can receive up to 16 seconds of available context on either side for continuity, and the output is cut back to the item. Edited takes that need preparation are rendered before model inference. Output WAVs use RF64 float32 and the original sample rate. Mono stays mono. Float32 output can be larger than the source, especially for MP3 or FLAC.

Output WAVs go directly into the project media folder set in **File → Project Settings → Media**. Look for files starting with *Audio Splitter*, including when the result is added as a new take. If REAPER returns no media folder, the script uses the saved project’s folder or, for an unsaved project, the source audio’s folder. Job logs are in the *Audio Splitter* subfolder. To report an issue, include the REAPER and macOS versions, the selected parts and model names, and the relevant error lines from the log.

[Third-party notices and model sources](THIRD_PARTY_NOTICES.md)
