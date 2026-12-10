<div align="center">

<img src="design/AppIcon1024.png" alt="Missing app icon" width="128">

# Missing

**The everyday features macOS left out, in one menu bar app. Turn on only the ones you want.**

[**Download**](https://github.com/firewallstudio/Missing/releases/latest) · [Install](#install-and-update) · [Shortcuts](#shortcuts) · [Suggest a feature](https://github.com/firewallstudio/Missing/issues/new?template=feature_request.yml) · [**Türkçe**](README.tr.md)

<img src="docs/images/en/hero.gif" alt="Animation: ⌘Tab switching between windows, ⌘⇧ moving the sound to headphones, ⌘< splitting the screen, ⌘Space searching files in Finder, Space previewing a photo in Files, and ⌘⇧< keeping the Mac awake" width="800">

</div>

Install in one step, in Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/firewallstudio/Missing/main/install.sh | bash
```

Missing adds the things people usually install a separate app for: a ⌘Tab that shows windows, one key for the sound output, split screen, file search in Finder, its own file window that also cuts B-roll videos, an equalizer, volume for your monitor, external display controls, mouse settings, keep awake and a cleaner. Each one has its own switch. A feature you leave off shows nothing, asks for no permission and does not run.

## Contents

- [Windows](#windows)
- [Sound](#sound)
- [Screen](#screen)
- [Files](#files)
- [B-roll videos](#b-roll-videos)
- [Finder and Dock](#finder-and-dock)
- [Mouse](#mouse)
- [System](#system)
- [The menu bar panel](#the-menu-bar-panel)
- [Switch off what you do not use](#switch-off-what-you-do-not-use)
- [Shortcuts](#shortcuts)
- [Move your settings to another Mac](#move-your-settings-to-another-mac)
- [Permissions and privacy](#permissions-and-privacy)
- [Install and update](#install-and-update)
- [Build from source](#build-from-source)
- [Third-party software](#third-party-software)
- [Licence](#licence)

## Windows

<div align="center"><img src="docs/images/en/windows.gif" alt="Animation: ⌥Tab with live window previews, W closing the selected window from the panel, and a window dragged to the snap bar at the top of the screen" width="640"></div>

**⌘Tab switcher.** Hold ⌘ and press Tab: one card per window, not per app. Release ⌘ to switch. While the panel is open:

- **⇧Tab** goes back, the arrow keys move, **Esc** cancels.
- **W** closes the selected window, **M** minimizes it, **H** hides its app, **Q** quits its app.
- **S** gives the selected app the next sound device; from then on its sound goes there.
- **A** shows only one app's windows; each press moves to the next app.
- Drop a file on a card to send it to that window. On a Finder or Files window the file moves into that folder.

Turn it off and macOS's own ⌘Tab comes back.

**⌥Tab switcher with previews.** The same, with live previews of the windows and its own settings.

Under these two, in **Settings › Features**:

- **Grouped view:** splits the panel into Browsers, Projects, Apps and Folders.
- **Always find windows:** also lists windows on other desktops and in full screen.
- **Browser profiles:** a badge on each browser card shows which profile the window belongs to.

**Split screen (⌘<).** Pick a layout, then fill it window by window, or let Missing fill it with the most recently used windows on that screen.

**Snap bar.** It has its own switch and works with ⌘< off too. Drag a window by its title bar to the top of the screen: a small tab opens with layouts, and the window snaps into the zone you drop it on. On MacBooks with a notch the bar opens around the notch, with your two most used layouts right under it.

## Sound

<div align="center"><img src="docs/images/en/eq.gif" alt="Animation: Settings › Sound. As the output moves from Speakers A to Headphones B to Display Audio C, the equalizer and leveler show each device's own setting" width="820"></div>

**Audio device shortcut.** Hold **⌘** and tap **⇧** to move to the next output device (or **⌘⇪**, chosen in Settings › Sound). The shortcut either switches to the next device or shows a list. **Sound devices** on the same page has two columns per device: **⌘⇧ cycle** (which devices the shortcut moves through) and **In list** (which devices that list shows, or all of them). The devices in the menu bar panel are set in [Settings › Menu Bar](#the-menu-bar-panel).

**Sound device per app.** Give an app its own output: when that app comes to the front, the sound moves there. You can also assign it from the ⌘Tab panel with **S**.

**Equalizer.** Ten bands from 32 Hz to 16 kHz (±12 dB each), a preamp, and the presets Flat, Bass, Treble, Voice and Night, for all system audio. Each output device keeps its own setting: plug in headphones and their curve comes back, switch to the speakers and theirs does. A button copies the setting from another device.

**Volume leveler.** Raises quiet sound and lowers loud sound to the target level you pick. Silence and pauses between sentences are not boosted, and sudden loud sounds are lowered without clipping. It is also kept per output device.

**Volume.** A slider and a mute button for the output you hear, in the menu bar panel under the sound devices. It works with the device's own volume, or, when the sound goes out through an external display, with the display's volume over DDC/CI. When neither is possible the row stays hidden.

**Volume keys for display audio.** macOS has no volume control when the sound plays through a monitor over HDMI or DisplayPort, so the volume keys do nothing. In that case, and only then, Missing takes the keys: they change the monitor's own volume in 16 steps (**⌥⇧** for quarter steps), mute remembers the level, and a small indicator shows the monitor's name and level. Everywhere else the keys work as before. It goes off with External displays.

<div align="center"><img src="docs/images/en/volume-hud.png" alt="The volume indicator: a speaker icon, Monitor A and a bar of sixteen segments, nine of them lit" width="334"></div>

The equalizer and the leveler need **macOS 14.2 or later**. They use macOS's own audio tap, so there is no driver to install. The first time, macOS asks for audio recording permission; nothing is recorded.

## Screen

<div align="center"><img src="docs/images/en/screen.gif" alt="Animation: ⌘⇧4 selecting an area, ⌘⇧5 recording the screen, and ⌘⇧6 capturing a page while it scrolls" width="640"></div>

**Screenshots and recording**

| Shortcut | Does |
|---|---|
| ⌘⇧3 | Captures the display the pointer is on |
| ⌘⇧4 | Captures an area; **Space** switches to picking a window |
| ⌘⇧5 | Opens the capture palette and records MP4 (H.264); press it again to stop |
| ⌘⇧6 | Scrolling capture: pick an area, the page scrolls by itself and becomes one long image; **Esc** ends it |

The ⌘⇧5 palette can also capture or record just one window. Window captures have their own save folder.

**External displays**

<div align="center"><img src="docs/images/en/monitor.png" alt="Settings › Screen › External displays: Monitor A with brightness and volume sliders, its inputs with one tagged This Mac, Try buttons, Add input, and the Treat as off while on another input switch turned on" width="577"></div>

- **Brightness and volume** sliders in the menu bar panel, over DDC/CI. The volume slider can be set per display to **Automatic**, **Always show** or **Don't show**. When the sound plays through the display, the keyboard's volume keys change its volume too (see [Sound](#sound)).
- **Switch the input** from the menu bar. Press **Identify inputs** once in Settings › Screen: the Mac asks the display which inputs it has and which one it is on. Each display is remembered by its model and serial number, so unplugging it keeps everything.
- **Remove** inputs you never use, and **add** one the display did not report (USB-C, for example). Name the inputs and test one with **Try**. Some LG and Samsung displays need **Try another way**.
- The input the Mac is plugged into is tagged **This Mac**. When the display shows another input but stays connected (often over HDMI), **Switch back** appears.
- **Treat as off while on another input** (per display, under its inputs in Settings, off at first): when you switch that display to another input from the menu bar, the Mac treats it as unplugged a couple of seconds later, so the pointer cannot wander onto it and its windows move to your other displays. The panel lists it as **Treated as off** with **Bring back**; that, or choosing the Mac's own input, turns the display back on and switches it to the Mac.
- It does this straight away only when Missing can tell you still have a screen you can see: the Mac's own display is open, another display shows this Mac, or you confirmed that display before. Otherwise a 15-second prompt, **Monitor A is treated as off**, appears on your other displays: **Keep** keeps it off and that display is not asked about again; **Undo**, or no answer, brings it back. If no other display would stay on, nothing is turned off and the panel shows **Not treated as off** for a few seconds. Missing gives displays back when it quits, at its next launch, when your other display goes away, and when you turn the switch or the feature off.
- A display treated as off also comes back by itself within a few seconds when you switch the monitor back to this Mac with its own buttons, as long as the monitor still answers the Mac. A display that does not come back is retried, and if Missing quits unexpectedly a small guard process turns it back on.

Limits: the display has to support DDC/CI, and some ignore the commands. Once a display switches away, the Mac usually can no longer talk to it; come back with the display's own button or from the other device. For the same reason **Bring back** may still need the display's own input button, and a switch made with the display's buttons is only noticed if the display still answers the Mac. Two displays of the same model can't be told apart, so neither is treated as off; you can still switch their inputs. Apple silicon only, and not through DisplayLink docks.

## Files

<div align="center"><img src="docs/images/en/files.gif" alt="Animation: switching tabs in Files with ⌘ and the key above Tab, marking up a photo in the preview, and splitting a clip with S in the video editor" width="640"></div>

Missing's own file window, separate from Finder. Open it from **Settings › Files**, with the Files tile in the menu bar panel, or from Missing's Dock icon once you add it to the Dock.

- **Four themes:** Missing, Finder, Windows and Glass. All follow the system's light or dark mode.
- **Views:** list (**⌘1**), icons with real thumbnails (**⌘2**) and columns (**⌘3**). **⇧⌘P** opens a preview pane on the right.
- **Tabs:** **⌘T** opens one; a middle-click or **⌘W** closes it. A middle-click or **⌘**-click on a folder in the path bar opens it in a new tab next to the current one. **⌘"** (**⌘`** on US keyboards) shows your tabs as cards, like ⌘Tab. Drag a tab along the bar to reorder it, out of the bar to give it its own window, or onto another Files window's tab bar to move it there; a folder dropped on **+** opens in a new tab.
- **Address bar:** click the path or press **⌘L** and type a folder. **⇧⌘G** goes to a folder.
- **Search (⌘Space):** opens file search in the folder you are in; **Tab** widens it to the whole Mac.
- **Preview (Space):** a preview window in the theme's style that does not take focus, so the arrow keys keep moving the selection. Pinch, or **⌥** + scroll wheel, zooms a picture or a video toward the pointer; double-click goes back.
- **Mark up photos:** pen, highlighter, arrow, rectangle, ellipse and text, with undo. Save over the original (it goes to the Trash) or as a new file next to it.
- **Audio and video editor:** cut, trim, split, reorder and join clips on a timeline. Save over the original, as a new file, or export as MP4 (H.264 or HEVC), MOV, M4A, WAV, AIFF or CAF. Cuts that stay in the same format are written without re-encoding. The editor runs as **Missing Video**, a small app inside Missing with its own Dock icon and place in ⌘Tab; it quits when you close its last window, and quitting or logging out with unsaved changes asks about each edited video first.
- **Rename many at once:** select two or more items and choose Rename. They become `name-1`, `name-2`, … in the order you see them, each keeping its extension, with a preview before you confirm. One **⌘Z** undoes the whole rename.
- **Sidebar:** favorites kept in sync with Finder's, disks with their free space and an eject button, cloud folders, tags, Recents, Trash and Network.
- **Status bar:** the item count, the free space on the disk (right on external disks too) and, after a `|`, the size of the folder you are in.
- **Copying:** a card shows how much is done and the time left; **×** cancels and removes the half-copied file.
- **Right-click menu:** Quick Actions by file type (rotate, convert or resize images, make or combine PDFs, convert or shrink video, extract or convert audio), Get Info, Compress, Share and more.

<div align="center"><img src="docs/images/en/rename.png" alt="Rename 7 Items: the name lisbon, a dash and the first number 1, and a preview from IMG_2041.jpg to lisbon-1.jpg, clip-03.mov to lisbon-5.mov and so on" width="456"></div>

Two options, both off at first: **Finder in the Dock** opens Files when you click Finder in the Dock (hold ⌥ for the real Finder), and **Files instead of Finder** opens "Show in Finder" from other apps, and folders on the desktop, in Files.

## B-roll videos

<div align="center"><img src="docs/images/en/broll.gif" alt="Animation: the Create B-roll Video window with its transition cards playing, then the finished video with two animated titles, Film burn's warm light sweep, Seamless, Whip pan and Glitch, then the result in the editor with the effects library open" width="600"></div>

Select two or more pictures and videos in Files, right-click and choose **Create B-roll Video…**. Missing edits them into a short video with transitions, on your Mac, without the internet.

- **Transitions:** Dissolve, Film burn, Seamless, Whip pan, Zoom punch, Light leak, Flash, Glitch, Spin or Cut everywhere, or **Mixed**. Each card plays the transition live on your first two items.
- **Format and pace:** horizontal, vertical or square; Calm, Balanced or Quick.
- **The edit is automatic:** pictures slowly zoom or pan, and neighbours never move the same way. From each video Missing takes its best few seconds, the sharpest and liveliest part, and speeds up into and out of energetic transitions.
- **Then it is yours:** the result opens in the editor clip by clip. Click a transition marker to change it or its length; change a clip's speed, a picture's duration and motion; add and remove clips; **Reshuffle** for a new mix.
- **Layers:** add pictures, videos and titles on layers above the main track and sounds on layers below it; rows open as you add, or add an empty picture or audio row with **+**. Move, trim and split the items; they snap to edges and to the playhead. Every layer has its own volume, mute and hide, and so do the clips' own audio and the transition sounds. A row's menu moves it up or down or deletes it. Drag the divider under the picture to make the timeline taller; double-click it for automatic height.
- **Slip and full length:** with the slip tool (**Y**, or drag with **⌥**) a shortened clip keeps its place and length while you slide which part of the video it shows. **Full length** brings a clip back to its whole video in one step.
- **Clip settings:** select a clip, a layer item or a title and the panel on the right shows **Transform** (zoom, separate width and height, position, rotation, flip), **Cropping** (each edge and softness), **Composite** (blend mode for layers, opacity) and **Fit** (Automatic, Fill, Fit, Stretch; rounded corners). Titles have Transform and Composite. Type a value, or double-click a slider to reset it; on the picture, drag to move and drag a corner to scale.
- **Effects:** **Effects** opens a library of 68 effects in seven groups (Motion, Color, Light, Blur, Stylize, Distort, Retro), each card previewing itself; search by name. Add one with **+**, a double-click, or drag it onto a clip, a layer item or the picture. Up to six per clip, each with its own amount, switch and order; clips with effects show **fx**.
- **Titles:** 174 animated designs in three tabs: **Typography** (79), **Lower third** (62) and **Logo** (33), which animates your own picture (PNG, JPEG, HEIC, PDF or SVG). Search by name and point at a card to see it move. Pick one, then change its texts, font, size, colours and position.
- **Transition sounds:** 28 sounds in four groups (whooshes, hits, risers, textures). Each transition gets a matching one; pick another or none for a single transition, or turn them all down. **Sound › Sound effects** also puts one on an audio row.
- **Save** writes a new `B-roll.mp4` next to the first file. The originals are not touched.

<div align="center"><img src="docs/images/en/broll-editor.png" alt="The B-roll editor: the effects library on the left, a rotated picture-in-picture selected on the stage with its Transform settings on the right, an empty added row above two layers of titles and pictures, clips marked fx, a row of transition sounds and two audio layers" width="640"></div>

<div align="center"><img src="docs/images/en/broll-effects.png" alt="The Color group of the effects library beside a clip's settings: Transform open, Cropping, Composite and Fit folded, and three effects, Cool, Film Grain and Handheld, each with its switch and sliders" width="460"></div>

<div align="center"><img src="docs/images/en/broll-titles.png" alt="The title gallery on its Typography tab, with Lower third and Logo tabs and a search field: Big title, Stack, Typewriter, Word by word, Elegant, Frame, Neon, Glitch, Sticker, Quote, Highlight and Rising slab" width="640"></div>

It has its own switch under Files window in Settings › Features.

## Finder and Dock

<div align="center"><img src="docs/images/en/finder.gif" alt="Animation: ⌘Space while Finder is in front opens a search bar for the folder on screen" width="640"></div>

- **Search files:** with Finder in front, **⌘Space** opens a Spotlight-style bar that matches file names as you type, in the folder you are looking at. **Tab** widens it to the whole Mac. **Space** opens Quick Look, **⌘↩** shows the file in Finder, **⌘⌫** moves it to the Trash. Everywhere else ⌘Space is still Spotlight. Only file names are indexed, never contents.
- **Mouse buttons in Finder:** the side buttons go back and forward in folders.
- **Drag and drop to the Dock:** hold a file over an app in the Dock and the app comes to the front right away, so you can drop the file into its window.

## Mouse

**⌥ + scroll wheel zoom.** Hold **⌥** and turn the wheel to zoom like a two-finger pinch on the trackpad, in Google Chrome and in the Files window. Everywhere else, and on the trackpad and Magic Mouse, ⌥ + scroll does what it did before. It has its own switch and works with the Mouse feature off.

**Settings › Mouse**, for mice (trackpads and the Magic Mouse are left alone):

- **Scrolling:** smooth scrolling with step, speed gain and duration, or accelerated, by lines or by pixels. Keys that speed it up, turn it sideways or turn smoothing off while held.
- **Pointer:** turn off acceleration, or set acceleration and speed separately. When Missing quits, the pointer goes back to the system setting.
- **Buttons:** back and forward in every app, middle-button autoscroll, gestures, and any button or shortcut mapped to an action.
- **Per device, display and app:** each setting can apply to all mice, one mouse, one display or one app.
- **Import** your LinearMouse or Mos settings.

## System

### Keep awake

<div align="center"><img src="docs/images/en/awake.gif" alt="Animation: ⌘⇧< turns keep awake on, and a small cup with the time left appears under the notch" width="640"></div>

Keep the display on and the Mac awake: indefinitely, for 15 minutes to 5 hours, or for as long as an app you pick stays open. Start it from the menu bar panel or with **⌘⇧<**.

- Let the display turn off and keep only the Mac awake, for a download or a long job.
- Only while charging, stop when the battery gets low, start when Missing opens.
- By default, closing the lid still puts the Mac to sleep and keep awake does not resume afterwards. An optional setting keeps the Mac working with the lid closed (it asks for your administrator password once); it still sleeps when you unplug it, disconnect the external display, reach the time limit or run low on battery.

### Battery and charging profiles

Only on the 14-inch MacBook Pro with M4 Pro; on other Macs it does not appear. Unplugged: the 600-nit display preset, 60 Hz and Low Power Mode. Plugged in: 1600 nits (XDR), ProMotion and High Power Mode. It switches by itself, or by hand from the menu bar.

### Cleanup

<div align="center"><img src="docs/images/en/memory.gif" alt="Animation: Cleanup › Memory listing invented apps by memory use; one app grows and moves to the top, does not quit when asked, and is force quit after a confirmation" width="590"></div>

**Settings › Cleanup** has seven sections:

- **Status:** health score, CPU, memory, disks, network, battery, temperature and the busiest processes.
- **Memory:** the ten apps using the most memory right now, helper processes counted with their app, refreshed every two seconds. **Quit** asks an app to close; if it does not, **Force Quit…** appears and needs a second click. Missing, Finder and background apps cannot be quit from here.
- **Clean:** caches, logs and leftovers by group with their sizes; untick what should stay.
- **Uninstall:** pick an app to see every file that goes with it before you remove it.
- **Disk:** what takes up space, largest first, folder by folder, external disks too.
- **Projects:** build leftovers such as `node_modules`, `target` or `DerivedData`. Projects changed in the last 7 days are not listed.
- **Optimize:** rebuilds system caches and databases and repairs broken preference files. Mark a task **Protect** to skip it.

Everything you remove goes to the **Trash**, and Missing never empties it. Missing never asks for an administrator password: items that need one are shown and skipped. Apps installed with Homebrew are not uninstalled here (use `brew uninstall`). The first time you uninstall an app, macOS may ask whether Missing can control **System Events** and, on macOS 13 and 14, **Finder**. Cleanup runs the open-source Mole as a separate program; see [Third-party software](#third-party-software).

## The menu bar panel

<table>
<tr>
<td width="40%" align="center"><img src="docs/images/en/panel.gif" alt="Animation: the menu bar panel in its default layout with the volume row under the sound devices, then customized with quick tiles at the top, the display controls next and only two sound devices" width="300"></td>
<td width="60%" align="center"><img src="docs/images/en/menubar.png" alt="Settings › Menu Bar: sections (Sound output, Volume, Equalizer, Quick, Keep awake, External displays, Footer links) with move buttons and switches, which sound devices are shown, and a live preview of the panel" width="480"></td>
</tr>
</table>

Click the leaf in the menu bar for a glass panel with sound output, volume, equalizer, quick tiles, keep awake and external displays. **Settings › Menu Bar** decides what is in it:

- **Sections:** turn each one on or off and change the order.
- **Quick tiles:** pick from split screen, screenshot, record screen, scrolling capture, whole screen, window screenshot, Files, search files, Cleanup, keep awake, equalizer, next sound device, power profile, shortcuts, Mouse and Settings, in any order. Tiles show only their name.
- **Sound output:** show all connected devices, or only the ones you select. The device playing now is always shown.

A preview beside the settings shows the panel as you change it.

## Switch off what you do not use

<div align="center"><img src="docs/images/en/features.gif" alt="Animation: Settings › Features. Turning off Files window, Mouse, Keep awake and Cleanup removes their pages from the sidebar; then typing sound in the search field lists the matching settings" width="820"></div>

**Settings › Features** lists every feature with its own switch, grouped like the sidebar: Windows, Sound, Screen, Files, Finder & Dock, Mouse and System. A feature you turn off disappears from the sidebar, the menu bar panel, the Shortcuts page and the Permissions page; it asks for no permission and does not run. Turn it back on and its settings are as you left them. The **ⓘ** button beside each feature explains what it does, its shortcut and what it needs. A feature that builds on another one goes off and comes back with it: the Files tab switcher, Files instead of Finder, Finder in the Dock and B-roll video with the Files window; grouped view, always find windows and browser profiles with the window switchers; volume keys for display audio with External displays.

The **search field** at the top of the sidebar finds features and settings by name.

## Shortcuts

| Shortcut | Does |
|---|---|
| ⌘Tab · ⌥Tab | Switch windows · with previews |
| ⌘⇧ (tap ⇧) | Next sound output |
| ⌘< | Split screen |
| ⌘⇧< | Keep awake on or off |
| ⌘⇧3 · ⌘⇧4 · ⌘⇧5 · ⌘⇧6 | Display · area · recording · scrolling capture |
| ⌘Space (Finder in front) | Search files |
| ⌘Space (in Files) | Search the folder you are in |
| ⌘" (⌘` on US keyboards, in Files) | Switch tabs |
| Space (in Files) | Preview |
| S · I / O · ⌫ · ⌘S (in the editor) | Split · range start / end · delete · save |
| ⌥ + scroll wheel (Chrome, Files) | Zoom |
| Volume keys (sound through a monitor) | Monitor volume · ⌥⇧ for small steps |

<div align="center"><img src="docs/images/en/shortcuts.png" alt="Settings › Shortcuts: the window switcher group with its animated demo and one row per key" width="820"></div>

**Settings › Shortcuts** lists every shortcut of the features you have on, grouped by feature, with a short animation for the main ones. Right-click a row to **Change Shortcut…**, **Turn Off Shortcut** or **Restore Default Shortcut**. The capture keys, split screen, file search, keep awake and the Files tab switcher take any combination with ⌘ or ⌃; ⌘Tab and ⌥Tab can only be turned off; the sound output shortcut is ⌘⇧ or ⌘⇪. Keys used by macOS or by another Missing shortcut are refused. When Missing's shortcut moves or is turned off, macOS's own one (⌘⇧3, ⌘<, Spotlight's ⌘Space) works again.

## Move your settings to another Mac

**Settings › Transfer Settings › Export…** writes every setting to one file, `Missing Settings.missingsettings`. On the other Mac, **Import…** checks the file, asks once, applies it and reopens Missing; **Undo** goes back for 24 hours. Your home folder path is not written to the file (paths are stored as `~/…`); device, disk and folder names are. Open tabs, history, displays treated as off, launch at login and granted permissions stay on each Mac, and on a new Mac you pick your monitors' **This Mac** input again. The first page of setup can import such a file too.

## Permissions and privacy

<div align="center"><img src="docs/images/en/setup.png" alt="First-run setup: Welcome to Missing, the Windows and Sound features listed one by one with switches, the ⌘Tab switcher, Split screen, Audio device shortcut and Equalizer chosen, yellow marks on the ones that need Accessibility, an info button beside each, Import a settings file… and Continue" width="420"></div>

On first launch every feature is listed on its own, off until you choose it; a yellow mark shows the ones that need Accessibility, and the **ⓘ** button tells you exactly what each one needs. Missing then asks only for what your choices need, and a feature that is off asks for nothing: with no feature that needs Accessibility turned on, Missing never asks for it and installs no keyboard listener. Updating keeps your features as they were and asks nothing new. **Settings › General › Setup** runs the choice again. **Settings › Permissions** shows the permissions your features use:

- **Accessibility:** for the shortcuts, the volume keys, ⌥ + wheel zoom, and for switching, closing and placing windows.
- **Screen Recording:** for window previews, screenshots and recording.
- **Full Disk Access:** optional, for searching the whole disk.
- The equalizer and the leveler ask once for audio recording permission; nothing is recorded.

Nothing leaves your Mac. The only network requests are the update check and download from GitHub Releases, and automatic checks can be turned off. File search keeps an index of file names on this Mac only and never reads file contents. If Missing hangs, crashes or keeps the processor busy, it writes what it was doing to `~/Library/Logs/Missing` (**Settings › About › Show Logs**); those files stay on this Mac and hold no file or folder names.

## Install and update

```bash
curl -fsSL https://raw.githubusercontent.com/firewallstudio/Missing/main/install.sh | bash
```

The script downloads the latest release, installs it only if it is signed with the Missing certificate, and puts it in **Applications**. Or download `Missing.zip` (about 30 MB) from [Releases](https://github.com/firewallstudio/Missing/releases/latest) and drag `Missing.app` into **Applications**.

Missing updates itself from inside the app, always into `/Applications`, and only installs builds signed with its certificate. Only one Missing runs at a time.

Missing is not in Apple's paid developer program. If you downloaded the zip in a browser and macOS blocks it, open **System Settings › Privacy & Security** and click **Open Anyway**, or run `xattr -dr com.apple.quarantine /Applications/Missing.app`.

Every release is signed with the same certificate (`signing/Missing.pem`, "Missing Code Signing"), so macOS keeps your permissions across updates. Versions up to 4.3.22 were signed with `signing/AudioTab.pem`; moving from those to 4.3.23 or later needs one manual download, and macOS asks for Missing's permissions again once.

## Build from source

```bash
./build.sh             # build Missing.app for this Mac
./build.sh --install   # build and install to /Applications
./release.sh           # sign and publish the version in VERSION (needs the Missing Code Signing key)
```

`build.sh` compiles with `swiftc` from the Command Line Tools; no Xcode project is needed. Missing runs on macOS 13 or later.

## Third-party software

Missing includes [Mole](https://github.com/tw93/Mole) `V1.75.0` (commit `9c8d45c`), an open-source Mac cleaner licensed under the GNU General Public License v3.0. It is included unmodified and runs as a separate program; Missing's MIT licence does not cover it. Its files, licence and notes are in [`Vendor/mole/`](Vendor/mole/) in this repository (`LICENSE`, `VERSION`, `README.md`, `THIRD-PARTY.md`) and in `Missing.app/Contents/Resources/mole/` in the app. Its complete source, including the Go programs `analyze` and `status`, is at <https://github.com/tw93/Mole/tree/V1.75.0>. Missing is not affiliated with or endorsed by the Mole project.

The Mouse feature adapts techniques from LinearMouse (MIT); see [`docs/THIRD-PARTY-NOTICES.md`](docs/THIRD-PARTY-NOTICES.md).

The 28 transition sounds were rendered for Missing with [earshot](https://github.com/Leonxlnx/earshot) (MIT), an open-source tool that synthesizes sound effects in code; no audio files were copied from it, and earshot is not included in the app.

## Licence

Missing is released under the [MIT licence](LICENSE).

---

Is something still missing on your Mac? [Suggest it](https://github.com/firewallstudio/Missing/issues/new?template=feature_request.yml), or give a thumbs up to [the ideas](https://github.com/firewallstudio/Missing/issues?q=label%3Aidea) you want too.

From the same maker: [Missing Sound](https://github.com/firewallstudio/missing-sound) clones a voice and reads long texts aloud on your own computer.

<sub>The images are drawn from Missing's own interface with invented names and data.</sub>
