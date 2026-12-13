# Features

## Layout

- A calm Mac window by the Design Ops Manual: sidebar, grid and inspector under one top row, in Linen & Ink colours (light and dark); icons sit on a neutral grey.
- **Sidebar:** search on top; **Library** — Active (`Cmd 1`), All Icons (`Cmd 2`), Used (`Cmd 3`), each with its count; **Collections**; the colour slider and New Collection at the bottom. Hide it with `Ctrl Cmd S`.
- **Top row:** the collection's name and count, Import (+), the Default / Dark / Mono switch (a menu when narrow); the sidebar and inspector buttons stay put. Reload and icon size live in the View menu.
- **Inspector:** hide it with `Opt Cmd I` or its button at the top right; it stays as you left it. Drag its left edge to resize it (260–420).
- The title says what is showing; the subtitle says how many icons, or what the app just did.
- Narrow windows fold the sidebar away below 980 points and the inspector below 760; they come back when the window widens.

## Collections

- Your own groups of icons, in the sidebar. New Collection (`Shift Cmd N`), then drag icons onto it — one, or a whole selection. Also Icon › Add to Collection and the icon's right-click menu.
- An icon can be in several; deleting a collection never touches icons.
- In a collection `Cmd Delete` removes icons from it (they stay in the library); `Opt Cmd Delete` trashes.
- Rename, delete (right-click) and reorder (drag) collections. Every change undoes with `Cmd Z`.
- Collections follow renames, including Apple Intelligence bulk renames; trashing an icon takes it out, and Undo puts it back in place.
- Saved in `icons.meta.json` under `collections`, so the metadata backups cover them.

## Icon Library

- Reads the existing `collection/`, `output/`, `done/`, and `icons.meta.json` data in place.
- Grid sorts active icons first, then newest first, so freshly imported or just-saved icons appear at the top.
- **Search** (`Cmd F`, the field at the top of the sidebar) reads a sentence: filler words ("icon", "with") drop out, plurals count, and each word must be found in the name, former names, tags, what the icon shows, or the file name's words; when no icon has every word, the icons with the most of them show. Close words count at half weight (a list of icon words, then Apple's on-device word vectors, kept tight and only for words the library has). Ranked: an exact name first. No network.
- **Tags:** chips under the name in the inspector (hers in the ink, Apple Intelligence's and file-name words muted), + Tag to add, × on hover to remove (a removed tag stays removed), right-click to search for one. **Add Tag…** for a selection (right-click, inspector, Icon menu, `Opt Cmd T`).
- **Icon › Tag Library with Apple Intelligence:** subject, style or mood, and shape for every icon no run has looked at; progress on the top line, Stop, carries on later, never touches her tags, one `Cmd Z`. Asks first, with how many icons and about how long. Hidden on a Mac that can never run Apple Intelligence; where it is off or still downloading, it stays and says why when used.
- **Search by colour** (the slider at the bottom of the sidebar): loose colour search, and the inspector's colour chips (rounded squares) for an exact one. The copy button after the chips copies the colours as hex codes (also Edit › Copy Colours).
- `Esc` clears the colour, then the search.
- Keyboard: arrow keys move between icons, `Return` edits the name, `Cmd A` selects all, `Cmd C` copies the icon (picture and file), `Cmd V` imports pasted images. `Cmd ?` lists every shortcut.
- Every icon action lives in the **Icon** menu, the inspector, and the icon's right-click menu.
- Marking an icon "used" dims it in the grid and moves it between the Active and Used filters.

## Naming

- **Icon › Name Library with Apple Intelligence…** names the whole library from the artwork, on-device. Machine-made names are replaced; names that carry a choice stay, and every icon gets a searchable description. Stoppable, resumable, undoable in one `Cmd Z`.
- **Icon › Rename with Apple Intelligence** (`Ctrl Cmd R`) does the same for the selection; the Apple Intelligence button beside the Name field suggests a name without touching disk.
- Renames move files rather than re-rendering: pixels, dates and grid order stay put, and the old name stays searchable.
- To keep a machine-made name through a library run, rename it once by hand: a name you typed counts as chosen.

## Import

- Bulk import through the + button on the top row (`Shift Cmd I`), the empty-state button, or by pasting (`Cmd V`).
- Drag-and-drop image import into the grid.
- Supported image types: PNG, JPG, JPEG, WebP, HEIC, TIFF.
- Imported images are copied into `done/` and rendered into `collection/` and `output/`; `export/` is only for Export Icon Set.
- Imported icons are named by Apple Intelligence from what the artwork shows, on-device (Settings › Library › Import). Falls back to cleaning up the file name when Apple Intelligence is unavailable; rename later via the Name field + Save.

## Crop And Export

- Draggable crop preview with center guide.
- Zoom, X/Y offset, and roundness controls.
- Roundness defaults to Apple's icon shape on macOS 26 and later (0.26, continuous corners, measured from the system's own icons), in both the preview and the saved PNG. The macOS 15 shape (185.4/824 = 0.225) is a second stop: a tick under the Round slider and its right-click menu.
- **Non-destructive:** each icon keeps an uncropped original in `originals/` and its own zoom, position and roundness. Save renders from the original every time, so a crop can be reopened and changed, the sliders keep their values after Save, and corners can be made less round again. The library default roundness never moves.
- **Reset Crop** puts the sliders back to the defaults; Save keeps it.
- **Icon › Start Over from Imported Original** crops from the file in `done/` the icon was imported from, bringing back parts an older save cut away.
- The preview shows the original with the crop applied — exactly what Save will render.
- **Save** writes 1024, 512, 256, 128, 64, 32, and 16px outputs, and applies a Name-field change in the same step (renaming the icon's files).

## Icon Composer

- **Icon › Open in Icon Composer** (`Cmd O`) creates `icon-composer/<name>.icon` from the icon's artwork and opens it. The artwork goes in with the icon's crop but square corners, because Icon Composer applies the squircle mask and the glass treatment itself. The icon here does not change until you save in Icon Composer.
- Saving in Icon Composer re-renders the icon here automatically, light and dark, at all seven sizes. A file watcher on `icon-composer/` picks up the save; rendering runs through the `ictool` that ships inside Icon Composer.
- Three looks, named as Icon Composer names them: **Default**, **Dark** and **Mono**. `Space` steps through all three when an Icon Composer icon is selected (Default → Dark → Mono → Default), and the grid and preview follow. Other icons have no Mono, so for them `Space` just flips Default and Dark.
- Crop controls are disabled for these icons — the shape and the layers belong to Icon Composer. **Save** re-renders from the document instead of re-cropping.
- New documents lift the subject onto its own layer when Vision finds one (5–85% of the icon). Light mode shows the original artwork; in dark mode the plate hides and a fill sampled from its colour takes over, so dark and tinted look genuinely different. Other icons stay one layer. Toggle in Settings › Icon Composer.
- Mono › Tinted uses the Mac's own icon tint (System Settings › Appearance › Icon & widget style), or one pinned in Settings › Icon Composer.
- The look switch is on the window's title row. Under the preview, Mono has three versions — **Tinted**, **Clear**, **Clear Dark** — in a smaller row that is always there, faded until Mono is on, so nothing shifts when `Space` reaches Mono. Picking one from the faded row switches straight to Mono in that style.
- Requires Icon Composer to be installed. Without it the command is disabled and says why.

## Export (Drop Into A Project)

- Export the selected icon (`Shift Cmd E`, the Icon menu, or right-click) into `export/<name>/` — one folder per icon, kept organized in the library.
- Produces a ready-to-use bundle: an Xcode `AppIcon.appiconset` (with `Contents.json`) to drop into `Assets.xcassets`, a macOS `AppIcon.iconset`, and a compiled `AppIcon.icns`.
- Icon Composer icons also export the `.icon` document itself, `AppIcon-Dark.iconset` and `AppIcon-Dark.icns`, and all six renditions as 1024 PNGs in `Renditions/`.
- Copies the export folder path to the clipboard so you can paste it straight into a project.
- Once an icon is exported, the action becomes **Copy Export Path** (it won't re-export) until the icon is cropped again — keeping one current export per icon. A rename moves the export folder with the icon, so it stays current.

## Safety

- `icons.meta.json` is copied to `backups/metadata/` when it changes (at most once a minute), and a labelled copy is kept from before every trash, rename, Name Library and Tag Library run.
- Each bulk naming run writes an old → new log to `backups/renames/`.

## Appearance & Undo

- `Space` steps Default → Dark → Mono (ignored while typing in a field).
- `Cmd Z` undoes the last change, one level: a trash, a Used/Active change, a collection change, a tag added or taken off, a Tag Library run's tags, or every name from a rename batch.

## Settings

- Native macOS Settings window with four tabs: General, Library, Icon Composer, About.
- General: open at login, appearance (System, Light, Dark), show scroll bars.
- Library: the library folder, changeable (opens another library or sets up a new one, then restarts), naming on import, and every folder and data file with copy and show-in-Finder buttons; paths inside the library are shown short.
- Icon Composer: installed or not, documents folder, subject/plate split, and the Mono › Tinted colour.
- About (tab and window): the app icon, version, "Made by Kika", and symbol links to akakika.com, X and GitHub.
- First launch creates any missing library folders; with nothing chosen yet the library goes to `~/Pictures/iconzzz`.
- A chosen library folder that is missing (unplugged drive, moved folder) shows "Library folder not found" with Try Again and Choose Folder; nothing is created or imported there. A missing `icons.meta.json` while the gallery has icons blocks every save until the file is back.
- What's new: the release notes show once after each update, and from Help › What's New in iconzzz.
