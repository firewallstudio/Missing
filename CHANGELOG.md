# Changelog

Also shown in the app: **Settings › Versions**.

## 4.10.10

- While dragging in Files, ⌘Tab opens Missing's panel again (the switch to macOS's from 4.10.9 is undone). Only while an app has locked the keyboard does macOS's switcher appear during a drag

## 4.10.9

- ⌘Tab opens while you drag something in Files: macOS's switcher appears during the drag so you can drop the file into another app; after the drop ⌘Tab is Missing's again

## 4.10.8

- ⌘Tab now opens even when an app locks the keyboard (secure input): Missing keeps ⌘Tab as a system hotkey. While the lock lasts, Tab, ⇧Tab, arrows, Esc and Return work in the panel
- Logs: secure input turning on and off, and which app holds it, are recorded

## 4.10.7

- Files context menu has zebra rows: every other row has a very light background

## 4.10.6

- The mini window is easy to move: drag it by its top edge, anywhere on an image, or anywhere on a video except the playback controls
- Files preview and mini window: pinch to zoom now works whenever the pointer is over the preview (the gesture was going to the Files window instead)

## 4.10.5

- Files preview: pinch to zoom in Word, Excel, presentation, text and PDF previews
- Files preview: new Mini Window button; images, videos, PDFs and documents open in a separate resizable window that stays on top (it doesn't fall behind other apps, and video keeps playing)
- New document editor: the pencil in the preview opens Word (docx, doc), RTF, ODT, plain text, CSV and Excel (xlsx) files for editing. In Excel files only the changed cells are written; formatting and other sheets are kept
- Files preview: after coming back from another app and clicking the preview, Space closes it again

## 4.10.4

- Monitors: on displays that only act on a command written twice brightness and volume are now read correctly and a single nudge of the slider is applied; the slider no longer sits at 50%
- Menu bar panel: new Cleanup section (disk usage and shortcuts to Clean, Memory, Uninstall, Disk). Turn it on in Settings › Menu Bar
- B-roll: eight new restrained transitions: Film Dissolve, Dip to Black, Focus Pull, Luma Fade, Soft Wipe, Glide Over, Light Veil, Curtain. "Mixed" now picks from these; harsh ones such as flash, glitch and spin are only used when you choose them
- B-roll: Luxe title pack: 8 typography, 3 lower-third and 1 logo design with fine serif titles, wide-tracked labels, hairlines and slow entrances; first in the gallery
- B-roll effects: the amount slider now works for Halftone; Ripple, Pulse and RGB Split are more visible
- Less CPU use at idle while the equalizer is on

## 4.10.3

- Files: a sidebar heading can be linked to a folder (right-click › Link to Folder…). Clicking the heading's name then opens that folder; the arrow and the rest of the row still fold it
- Files: sidebar headings can be given a color (right-click › Color)

## 4.10.2

- Files: dragging a tab no longer drags the whole window along, so tabs can be reordered, pulled out into their own window and dropped onto another Files window
- Files: previewing a PDF with more than one page shows its pages in a strip on the left; click a page to jump to it

## 4.10.1

- Files: drag a tab out of the tab bar to give it its own window, or onto another Files window's tab bar to move it there; the tab keeps its history and selection. A folder dropped on + opens in a new tab
- Files: the preview no longer disappears when you drag it to another display
- Diagnostic logs: when Missing hangs, crashes or keeps the processor busy for a while, it writes what it was doing to ~/Library/Logs/Missing, and notes at the next launch if the last run did not quit normally. The files stay on this Mac and hold no file or folder names. Settings › About › Show Logs opens the folder

## 4.10.0

- Setup redone: every feature is listed on its own and stays off until you choose it. Features that need Accessibility carry a yellow mark, and the info button beside each feature (also in Settings › Features) explains what it does and what it needs. The permissions step lists only what your choices need; the first page has Import a settings file…
- A feature that is off asks for nothing and runs nothing: with no feature that needs Accessibility turned on, Missing never asks for it and installs no keyboard listener. A feature you turn off in Settings › Features stops at once. After updating, your features stay as they were and nothing new is asked
- Right-click a row on the Shortcuts page: Change Shortcut…, Turn Off Shortcut, Turn On Shortcut, Restore Default Shortcut. Screenshots, split screen, file search, keep awake and the Files tab switcher can take new keys; ⌘Tab and ⌥Tab can be turned off; the sound output shortcut can be ⌘⇧ or ⌘⇪. macOS's own shortcut (such as ⌘⇧3) comes back when Missing's moves or is turned off; keys used by macOS or by another Missing shortcut are refused
- Settings › Transfer Settings: Export… writes every setting to one file, Import… on another Mac brings them in and reopens Missing, and Undo goes back for 24 hours. Your home folder path is not written to the file; device, disk and folder names are. Open tabs, history, displays treated as off and granted permissions stay on this Mac; on another Mac, pick your monitors' This Mac input again
- External displays: a display treated as off comes back by itself within a few seconds when you switch the monitor back to this Mac with its own buttons (if the monitor still answers the Mac); a display that does not come back is retried; if Missing quits unexpectedly, the displays are turned back on; a single odd reading no longer undoes Keep

## 4.9.0

- Missing Video: the video editor and the B-roll window open as their own app, with a Dock icon and a place in ⌘Tab, so the editor no longer disappears behind other windows. Quitting it, or logging out, with unsaved changes asks about each edited video first. If it can't start, the editor opens inside Missing as before
- Clip settings in the B-roll editor: Transform (zoom, width and height, position, rotation, flip), Cropping (four edges and softness), Composite (nine blend modes for layers, opacity) and Fit (Automatic, Fill, Fit, Stretch, rounded corners); titles get Transform and Composite. Type a value or double-click to reset; on the picture, drag to move and drag a corner to scale
- Effects: 68 video effects in seven groups (Motion, Color, Light, Blur, Stylize, Distort, Retro), from zooms, shake and 3D tilt to VHS, old film and glitch. Add one with +, a double-click or by dragging it onto a clip, a layer item or the picture; up to six per clip, each with its amount, on/off and order
- Titles: 174 designs in three tabs, Typography, Lower third and Logo; logo designs animate your own picture (PNG, JPEG, HEIC, PDF or SVG). Search by name and point at a card to see it move
- Timeline: add picture and audio rows with +, delete or reorder rows from the row menu; drag the divider under the picture to make the timeline taller or shorter (double-click for automatic)
- Film burn is now a clean, warm anamorphic light sweep
- 28 transition sounds in four groups (whooshes, hits, risers, textures), 19 of them new; add them to an audio row from the Sound menu too. An automatic transition sound no longer changes when you add or remove other clips
- Clip thumbnails show crop and flips; a split clip's effects carry on smoothly across the cut
- External displays: new per-display switch, Treat as off while on another input. When you switch the display to another input from the menu bar, the Mac treats it as unplugged a couple of seconds later, so the pointer and windows stay on your other displays; Bring back in the panel, or the Mac's own input, turns it back on. It asks first when it cannot tell another screen is visible, the last display is never turned off, and displays come back when Missing quits or starts and when the switch is turned off

## 4.8.0

- Layers in the B-roll editor: picture, video and title layers above the main track and audio layers below it; rows open as you add. Move, trim, split and delete items; they snap to edges and to the playhead
- Every layer has its own volume, mute and hide; the clips' own audio and the transition sounds have their own controls too
- Slip tool (Y, or drag with ⌥): a shortened clip keeps its place and length while you slide which part of the video it shows. Full length brings a clip back to its whole video in one step
- Titles: 14 ready-made animated designs (Big title, Stack, Lower third, Typewriter, Neon, Sticker…); pick one, then change its texts, font, size, colours and position
- Transitions get a sound automatically (whoosh, whip, burn, flash, glitch…); choose another sound or none for each transition
- Film burn replaces Burn: out-of-focus red and orange light flickering across the frame, like the end of a film roll
- Files preview: ⌥ + scroll wheel or a pinch zooms pictures and videos toward the pointer; scroll or drag to move around, double-click to go back
- Files: middle-click (or ⌘-click) a folder in the path bar to open it in a new tab next to the current one
- Video editor: dragging a clip with ⌥ now slips it; to reorder, drag it by the thin strip at its top

## 4.7.0

- B-roll video: select pictures and videos in Files, right-click › Create B-roll Video… and Missing edits a short video with transitions, all offline on your Mac
- Ten transitions or Mixed, with live previews (Burn, Seamless, Whip pan, Glitch, Light leak…), horizontal, vertical or square, and three paces; stills slowly zoom or pan, videos give their best few seconds and speed up into transitions
- The B-roll opens in the editor clip by clip: change a transition and its length, a clip's speed, a still's duration and motion, add or remove clips, reshuffle, turn clip audio on or off; Save writes B-roll.mp4 next to the first file
- Volume in the menu bar panel: a slider and a mute button for the output you hear; turn it on or off and reorder it in Settings › Menu Bar like the other sections
- When sound plays through a monitor over HDMI or DisplayPort, the keyboard's volume keys change the monitor's own volume, with a small on-screen indicator (⌥⇧ for small steps)
- ⌥ + scroll wheel zooms like a two-finger pinch in Google Chrome and in the Files window
- Files: ⌘Space opens file search in the current folder
- Files: rename two or more items at once as name-1, name-2, …, keeping extensions; ⌘Z undoes it in one step
- Files: the status bar shows free space correctly on external disks and the size of the current folder; the sidebar shows each disk's free space
- README: a B-roll section and new images

## 4.6.0

- External displays: remove inputs you never use and add an input the display didn't report (for example USB-C)
- A volume slider for each external display in the menu bar panel; per display choose Automatic, Always show or Don't show
- The equalizer and the volume leveler remember their settings for each output device, and can copy the setting from another device
- Cleanup › Memory shows live which apps use the most memory and can quit them, with Force Quit… if an app doesn't close
- The menu bar panel is customizable in Settings › Menu Bar: turn sections on or off and reorder them, pick the quick tiles and their order, show all sound devices or only the ones you select
- Quick tiles show only their name, without a description
- Every feature has its own switch in Settings › Features; a feature you turn off leaves nothing behind in Settings, the menu bar panel or the Shortcuts page
- New Settings categories: Quick Features is gone, the equalizer and the leveler are under Sound, and there's a new Finder & Dock page; a search field finds features and settings
- The Shortcuts page lists every shortcut of the features you have on, with animations
- The README is rewritten from scratch, with new animations

## 4.5.3

- The Have you tried this too? card on the About page now shows Missing Sound's own logo

## 4.5.2

- The About page now suggests Missing Sound, the maker's other app, with a Download button that opens it on GitHub

## 4.5.1

- The "This Mac" tag now always stays on the input the Mac is plugged into and no longer moves when you switch; if it's wrong, fix it with This Mac is on this input in the ⋯ menu
- The input the display is showing right now is shown separately: a small dot in Settings and the highlighted button in the menu bar panel. If it can't be read, nothing is marked instead of a guess
- When the display shows another input but stays connected to the Mac (usually over HDMI), the Mac's row gets a Switch back button
- The Mac's own input can no longer be marked as not working and hidden, and profiles left that way are repaired automatically. Try now judges the result from the input read just before sending, and resends the command once if the switch doesn't show
- Fresher state: the input is read again while Settings is open, when the panel opens, when displays change and after every switch (at most every 2 seconds)

## 4.5.0

- New: switch an external display's input from the menu bar. In Settings › Screen › External displays, press Identify inputs once: the Mac finds out by itself which inputs the display has (DisplayPort, HDMI, USB-C…) and which one it's on; you don't type anything
- Each display is remembered by its model and serial number: unplug it and plug it back in, and its inputs are still there, no need to identify it again
- Name an input (e.g. "PS5") and hide the ones you don't use; press Try to test one, and after the switch Missing asks whether it worked. Inputs you haven't tried can be used too
- Some LG and Samsung displays need a different command; if an input doesn't work, Try another way uses it
- It depends on the display: once it switches away, the Mac can no longer talk to it, so switch back with the display's own button or from the other device. Apple silicon only; doesn't work through DisplayLink docks

## 4.4.0

- New: Cleanup in Settings, a Mac cleaner with six sections: System status, Clean, Uninstall apps, Disk analysis, Project artifacts and Optimize
- Everything you remove goes to the Trash; Missing never empties the Trash by itself
- No administrator password is ever asked: items that need one are shown and skipped
- Powered by the open-source Mole 1.75.0 (GPL-3.0), included unmodified and run as a separate program
- The download grows from about 6 MB to about 14 MB
- The first time you uninstall an app, macOS may ask whether Missing can control System Events and Finder

## 4.3.29

- New: mark up photos right in the preview. Press the pencil button in its header to draw on the photo with a pen, highlighter, arrows, rectangles, ellipses and text, in seven colours and three thicknesses, with undo / redo
- Save over the original (the old file goes to the Trash) or as a new file next to it, at full resolution in the same format; the toolbar follows the Files theme
- While you mark up a photo, a click elsewhere in Files no longer throws the drawing away; closing the preview asks first
- Renaming a file selects only the name before the extension (photo.jpg → photo), in every view and theme
- The editor's save dialog is simpler: one line per option, the descriptions moved to tooltips

## 4.3.28

- New: a small audio / video editor in Files. Press the scissors in the preview (or right-click › Edit…) to cut, trim, split and reorder on a timeline with thumbnails and a waveform, and add other clips before or after
- Save over the original (the old file goes to the Trash), as a new file next to it, or export in another format: MP4 (H.264 / HEVC), MOV, M4A, WAV, AIFF, CAF; cuts in the same format are written without re-encoding
- The editor follows the Files theme, has undo / redo and keyboard shortcuts (Space, S, ⌫, I / O, arrows, ⌘S), and does nothing while closed

## 4.3.27

- Get Info fixed: the content no longer sits 32 pt too low with an empty strip above it, controls respond to the first click and are no longer mistaken for dragging the window, ⌘W closes it, and it resizes correctly when sections open and close; the same offset is fixed in the new folder, rename and confirmation dialogs
- Share is in Files' own design: the right-click Share item opens a themed submenu with AirDrop, Mail, Messages and the other services, and the preview's share button opens the same menu (the old item did nothing)
- The preview fits photos and videos to their own shape and fills the screen: no bars beside portrait media, rotated phone photos and videos come out the right way, and the header shrinks for narrow windows

## 4.3.26

- Files follows its theme everywhere: the right-click menu, Get Info, the new folder, rename and confirmation dialogs and Files Settings each have their own look in Missing, Finder, Windows and Glass
- New preview window in Files (Space): Missing's own design per theme instead of Quick Look, with the file's details, Open with, share and previous / next; it doesn't take focus, so one click on another file selects it and the preview follows
- Dragging files over a folder opens the folder and tints it in the theme's colour, in icon, list and column views and in the sidebar
- A single click works in Files while another app is in front (no extra click just to bring the window forward)

## 4.3.25

- New: Volume leveler. Raises quiet sound and lowers loud sound so everything from the computer plays at the level you pick (Settings › Quick Features, or the menu bar panel)
- Silence and pauses between sentences aren't boosted, sudden loud sounds are lowered without clipping; it shares the equalizer's audio path and uses next to no CPU

## 4.3.24

- ⌘Tab no longer stutters when switching to or from Chrome: Chrome's pop-up bubbles (like "Restore pages?") are no longer listed as windows
- Type to select in Files: typing "m", "mi", "mis" selects the first item whose name starts with it, in icon and list views
- Files' right-click menu now responds to the first click (it needed two)

## 4.3.23

- Missing is now signed with its own certificate (Missing Code Signing). Coming from 4.3.22 or earlier needs one manual download, and macOS asks for Missing's permissions (Accessibility, Screen Recording…) once more
- Everything from 4.3.22 below (4.3.22 itself was never published)

## 4.3.22

- Files has its own context menu: glass background, icons, shortcuts and submenus that open to the side
- Quick Actions by file type: rotate / convert / resize images, images to PDF, combine PDFs or turn pages into images, convert / shrink video, extract audio, convert audio
- Get Info (⌘I), Compress / Extract Here, Make Alias, Show Original, Show Package Contents, iCloud Download Now / Remove Download
- Trash and Network now open inside Files: the Trash can be emptied, and the Network page finds computers sharing files and connects to servers
- Recents in the sidebar, folder sizes in list view, folders that open when you hover while dragging, Recent Folders in the Dock menu
- All four themes follow the macOS light / dark setting

## 4.3.21

- In Files, dropping a file on a folder's icon did nothing (only its name worked); now it moves into the folder in icon, list and column views

## 4.3.20

- Only one Missing runs at a time: the copy in /Applications replaces one opened from elsewhere (Downloads, a project folder), and updates always install to /Applications
- Files instead of Finder (Settings › Files, off by default): "Show in Finder" in other apps and desktop folders open in Files

## 4.3.19

- Chrome's window still didn't show in ⌘Tab: windows that were wrongly filtered out earlier are now listed when they're on screen

## 4.3.18

- Chrome windows sometimes didn't show in ⌘Tab (when Chrome was too busy to answer macOS); browser windows on screen are now always listed

## 4.3.17

- New tabs in Files' Missing theme: all in one dark container, the selected tab raised

## 4.3.16

- In Files, the file under the pointer gets a light gray highlight (list, icon and column views)
- Sidebar headings in Files open and close instantly when clicked
- Reorder the Files sidebar sections: drag a heading, or right-click › Move Up / Move Down
- Your Files headings and folders in the ⌘Tab panel's sidebar; pick which ones to show in Settings
- Settings › Files › Sidebar layout: edit headings, their order and their folders from there too
- Eject external disks with the ⏏ button in the sidebar; it now shows on every external disk
- Optional: clicking Finder in the Dock opens Files (Settings › Files; ⌥-click opens the real Finder)

## 4.3.15

- In Files' icon view, pressing ⌘ or ⌥ while dragging a file dropped it; fixed
- Dropping in Files works like Finder: ⌘ always moves (it no longer copies), ⌥ always copies

## 4.3.14

- Pressing ⌘ or ⌥ while dragging a file from Files dropped it; Missing's shortcuts no longer hold up the drag

## 4.3.13

- Pressing ⌘Tab while dragging a file from Files cancelled the drag; now the panel opens and you can drop the file on an app's card

## 4.3.12

- Sidebar folders hide their subfolders by default; right-click › Subfolders to show to tick the ones you want
- Clicking the menu bar icon no longer brings the Files window to the front

## 4.3.11

- Downloads lists newest first, grouped under Today, Yesterday, days and months
- Every folder remembers its own sort order and grouping; new sort menu in the toolbar (Date Added included)
- Sidebar folders expand with an arrow to show their subfolders; sections can be collapsed
- Add your own headings to the sidebar and put any folders under them
- Image thumbnails on tab switcher cards

## 4.3.10

- The ⌘" tab switcher always opens in the exact center of the Files window; on a narrow window the cards wrap
- Tab switcher settings (Settings › Files): on / off, grid or list view, folder contents on cards
- A slim favorites column on the right of the tab switcher: click one to open it in a new tab in that window

## 4.3.9

- Files' ⌘" tab switcher didn't work on Turkish Q keyboards (the " key was misdetected); the key is now detected from the keyboard layout

## 4.3.8

- Switch tabs in Files with ⌘" (⌘` on US keyboards): cards like the ⌘Tab panel, ⇧ goes back, release ⌘ to switch
- Files is now a feature of its own in Settings: its own card in Features and its own page in the sidebar

## 4.3.7

- Copy / cross-disk move progress in Files: a card at the bottom right and the status bar show how much is done, how much is left and the time remaining; cancel from the card
- New folder now opens a Missing-style sheet to pick the name and a color
- Color dots in the right-click menu like Finder: they set a color tag, and colored folders are tinted that color

## 4.3.6

- In Files' icon view the left / right arrows continue onto the next / previous row (⇧ extends the selection)

## 4.3.5

- Icon size slider at the bottom right of Files' icon view (like Finder); pinch on the trackpad to zoom too
- In the Missing theme a selected icon gets a light red box around it instead of a red name
- Files Settings now uses Missing's dark glass design
- The menu bar panel now closes when you click a Missing window such as Files, or switch Spaces

## 4.3.4

- Column view in Files like Finder's (⌘3): a selected folder opens in a new column to the right, arrow keys move between columns
- Files Settings (⌘, while Files is in front): view for new windows, theme, hidden files and what the sidebar shows
- Right-click a sidebar item › Hide from Sidebar; tags can be hidden one by one or all at once. Missing Settings is now ⌥⌘,

## 4.3.3

- Locations in the Files sidebar like Finder's: cloud folders such as Google Drive, OneDrive and Dropbox, your home folder, AirDrop, Network and Trash
- Tags: Finder's tags appear with their colors; click one to list every file carrying that tag

## 4.3.2

- In Files, clicking the path bar turns it into a typeable address like in Windows (⌘L); Enter goes there, and a file path opens its folder with the file selected
- Right-click the path bar: Copy Path, Edit Path, Open in New Tab

## 4.3.1

- Opening ⌘Space search while Finder was in front also brought the Files window forward; now only the search opens
- New Dock icon for Files: a blue gradient like Finder's, with the Missing leaf in the middle

## 4.3.0

- New: Files. Missing's own file window that doesn't depend on Finder; it replaces the old Finder tabs strip
- Tabs (drag to reorder, middle-click to close, drop files on a tab to move them there), list and icon views with previews, Quick Look, rename, trash, copy and paste; all undoable with ⌘Z
- Four themes: Missing, Finder, Windows and Glass; Finder and Windows follow the system's light/dark mode
- The search box looks in this folder first, then in every subfolder through the ⌘Space search index
- A preview pane on the right you can show or hide (⇧⌘P), like in Windows Explorer
- Sidebar favorites stay in sync with Finder's sidebar both ways
- While the window is open, Missing shows in the Dock with a folder icon; Add to Dock in Settings pins it, and a click on the icon opens the window
- ⌘Space search and the Finder search box skipped files in subfolders on the first search in a folder that wasn't indexed yet; fixed

## 4.2.2

- In the window switcher, hovering a card no longer changes the selection; click it to switch to that window

## 4.2.1

- Quick equalizer in the menu panel: one-tap Flat, Bass, Treble, Voice and Night presets, a preamp slider and an on/off button

## 4.2.0

- New: Keep awake. Stops the display from turning off and the Mac from sleeping; indefinitely or for 15 minutes to 5 hours
- One choice in the menu panel: a duration, or for as long as an app you pick stays open; ⌘⇧< works too. While on, a cup shows in the menu bar and the time left under the notch
- Automatic rules: only while charging, turn off on low battery, start when Missing opens
- Turns itself off when the lid closes or the Mac sleeps, so it never stays on in a bag
- Optional: keep working with the lid closed. The Mac sleeps when unplugged, when the external display is disconnected, when the time limit is reached or when the battery gets low

## 4.1.4

- Display blackout (⌘⇧<) removed: it caused problems on some systems

## 4.1.3

- Simpler Mouse page: descriptions and tooltips removed, the pointer location setting is gone

## 4.1.2

- Fix: device-specific settings weren't applied to mice that don't report a serial number (most Bluetooth mice)
- Fix: in Turkish, the Mouse page didn't fit the window and shifted sideways

## 4.1.1

- Mouse now has its own page in Settings (Mouse in the sidebar)
- Fix: smooth scrolling and button settings didn't work while Missing was in the background
- Pointer settings apply without Accessibility permission too, and are written again after sleep
- Mouse imports settings from other mouse apps by itself the first time you turn it on

## 4.1.0

- New Mouse window: no separate mouse app needed (open it from the menu or Settings › Features)
- Smooth scrolling: step, speed gain and duration; trackpad-style scrolling; separate smoothing and reverse for vertical and horizontal
- Scrolling modes (accelerated, lines, pixels) that work with smoothing; keys that speed up, switch direction or turn off smoothing while held
- Pointer: turn off acceleration, separate acceleration and speed; returns to the system setting when Missing quits or crashes
- Buttons: universal back/forward, left↔right switch, click debouncing, middle-button autoscroll, gestures, button mappings and actions
- Every setting can apply to all mice, one device, one display or one app; settings from other mouse apps can be imported

## 4.0.0

- Missing 4.0: the features the Mac left out, now a complete set
- New Versions page: your version in a red box, the rest as cards; tap one for all its notes
- The selected card in ⌘Tab is highlighted in Missing red
- Settings reorganized: the equalizer moved to Quick Features, battery and charging profiles have their own page (14-inch MacBook Pro M4 Pro only)

## 3.0.8

- Battery and charging profiles: switching from the menu changes the power mode too (set up once in Settings › Screen)

## 3.0.7

- Equalizer: 10 bands and a preamp (dB) for system audio, with presets; no extra app needed (Settings › Sound, macOS 14.2+)

## 3.0.6

- MacBook Pro 14" M4 Pro: unplugged drops the display to 600 nits and 60 Hz with Low Power; plugged in returns to 1600 nits, ProMotion and High Power (Settings › Screen, button in the menu)
- Finder tabs use Finder's own bar material and no longer vanish on right-click
- Area and window screenshots now show the preview card in the bottom right too

## 3.0.5

- Typing in Finder's search box shows Missing's instant results right below it (↓↑ ↩ ⌘↩ Esc)
- Finder tabs stay put: they no longer vanish on right-click or reappear when switching apps; the colour is sampled correctly from Finder
- Choose folders for window screenshots and window recordings (Settings › Screen)

## 3.0.4

- Finder's search box and ⌘F open Missing's search too
- Videos no longer autoplay in the search preview; search stays open after closing Quick Look with Space
- Capture just a window: pick a single window for screenshots or recordings (⌘⇧5 palette)
- Split screen: fill zones with that screen's most recent windows automatically, or choose them yourself (Settings › Screen)
- Finder tabs: × always closes, the strip slides in from the top and matches Finder's colour

## 3.0.3

- File search: the selected result is previewed on the right; hover to preview, Space opens Quick Look like in Finder
- Delete right from search: ⌘⌫ or the trash button moves the file to the Trash and the row disappears at once
- The folder token sits next to the magnifier with the real folder icon; a shortcut bar runs along the bottom
- Windows-style Finder tabs: a set width that shrinks as you add more and scrolls when they don't fit (Quick Features)

## 3.0.2

- The Features panel now turns whole tabs on or off: Window Switcher, Sound, Screen, Quick Features. A tab you turn off leaves the sidebar and the menu bar panel, and nothing in it runs
- Turn a tab back on and its settings return as they were; every option inside a tab has its own switch

## 3.0.1

- Features panel: the main shortcuts (⌘Tab, sound, screenshots, split screen) with live previews in one place; anything you turn off disappears from Settings, the menu bar panel and the shortcut list
- Suggest a Feature: tell us what your Mac is missing on GitHub (Settings › Suggest a Feature)
- ⌘Tab: keys no longer wait while the window list is prepared; windows that don't fit scroll into view
- Notch island: your two most-used layouts sit right under the notch
- Full Disk Access is detected correctly; ⌘Space opens file search only while Finder is active

## 3.0.0

- AudioTab is now Missing: the features the Mac left out, in one app
- New settings: sidebar, collapsible cards, an on/off switch for every feature
- Quick Features: grouped view, Finder mouse buttons, Dock drag and drop, always find windows, file search and monitor blackout in one place
- Shortcuts page: every shortcut shows what it does with an animation
- File search looks like Spotlight and opens with ⌘Space only while Finder is in front
- New glass panel in the menu bar: sound output, quick actions, displays
- The notch tiling island now shows a live preview under the notch
- Drop a file on an app in the ⌘Tab panel to open it there (drop on a Finder window to move it into that folder)
- Features you turn off never ask for permissions; first launch asks what you'll use
