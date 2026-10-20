# Features

## Layout

- A standard Mac window: sidebar, grid, inspector, toolbar — drawn by macOS, in system colours, with Liquid Glass.
- **Sidebar:** search on top; **Library** — Active (`Cmd 1`), All Icons (`Cmd 2`), Used (`Cmd 3`), each with its count; **Collections**; the colour slider and New Collection at the bottom. Hide it with `Ctrl Cmd S`.
- **Toolbar:** Import, the Default / Dark / Mono switch, the inspector button. Customizable (right-click, or View › Customize Toolbar…): Reload and icon size can be added.
- **Inspector:** hide it with `Opt Cmd I` or the toolbar button; it stays as you left it.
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
- **Search** (`Cmd F`, the field at the top of the sidebar) by name, former names, what the icon shows, or source file.
- **Search by colour** (the slider at the bottom of the sidebar): loose colour search, and the inspector's colour chips (rounded squares) for an exact one. The copy button after the chips copies the colours as hex codes (also Edit › Copy Colours).
- `Esc` clears the colour, then the search.
- Keyboard: arrow keys move between icons, `Return` edits the name, `Cmd A` selects all, `Cmd C` copies the icon (picture and file), `Cmd V` imports pasted images. `Cmd ?` lists every shortcut.
- Every icon action lives in the **Icon** menu, the inspector, and the icon's right-click menu.
- Marking an icon "used" dims it in the grid and moves it between the Active and Used filters.

## Naming

- **Icon › Name Library with Apple Intelligence…** names the whole library from the artwork, on-device. Machine-made names are replaced; names that carry a choice stay, and every icon gets a searchable description. Stoppable, resumable, undoable in one `Cmd Z`.
- **Icon › Rename with Apple Intelligence** (`Ctrl Cmd R`) does the same for the selection; the sparkles button beside the Name field suggests a name without touching disk.
- Renames move files rather than re-rendering: pixels, dates and grid order stay put, and the old name stays searchable.
- iconzzz's old app icon (`icon app v3 …`) is never renamed by the library run.

## Import

- Bulk import through the toolbar + button (`Shift Cmd I`), the empty-state button, or by pasting (`Cmd V`).
- Drag-and-drop image import into the grid.
- Supported image types: PNG, JPG, JPEG, WebP, HEIC, TIFF.
- Imported images are copied into `done/`, rendered into `collection/`, and exported into `output/`.
- Imported icons are named by Apple Intelligence from what the artwork shows, on-device (Settings › General › Import). Falls back to cleaning up the file name when Apple Intelligence is unavailable; rename later via the Name field + Save.

## Crop And Export

- Draggable crop preview with center guide.
- Zoom, X/Y offset, and roundness controls.
- Roundness defaults to Apple's icon-grid corner radius (185.4/824 = 0.225) and is drawn as a continuous squircle in both the preview and the saved PNG.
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
- Mono › Tinted uses the Mac's own icon tint (System Settings › Appearance › Icon & widget style), or one pinned in Settings › Appearance.
- The look switch is in the toolbar. Under the preview, Mono has three versions — **Tinted**, **Clear**, **Clear Dark** — in a smaller row that is always there, faded until Mono is on, so nothing shifts when `Space` reaches Mono. Picking one from the faded row switches straight to Mono in that style.
- Requires Icon Composer to be installed. Without it the command is disabled and says why.

## Export (Drop Into A Project)

- Export the selected icon (`Shift Cmd E`, the Icon menu, or right-click) into `export/<name>/` — one folder per icon, kept organized in the library.
- Produces a ready-to-use bundle: an Xcode `AppIcon.appiconset` (with `Contents.json`) to drop into `Assets.xcassets`, a macOS `AppIcon.iconset`, and a compiled `AppIcon.icns`.
- Icon Composer icons also export the `.icon` document itself, `AppIcon-Dark.iconset` and `AppIcon-Dark.icns`, and all six renditions as 1024 PNGs in `Renditions/`.
- Copies the export folder path to the clipboard so you can paste it straight into a project.
- Once an icon is exported, the action becomes **Copy Export Path** (it won't re-export) until the icon is cropped again — keeping one current export per icon. A rename moves the export folder with the icon, so it stays current.

## Safety

- `icons.meta.json` is copied to `backups/metadata/` before every write (at most once a minute) and checkpointed before every rename, trash or bulk run.
- Each bulk naming run writes an old → new log to `backups/renames/`.

## Appearance & Undo

- `Space` steps Default → Dark → Mono (ignored while typing in a field).
- `Cmd Z` undoes the last destructive change — restoring a trashed icon, reverting a Used/Active toggle, or putting back every name from a rename batch (one level).

## Settings

- Native macOS Settings window with five tabs: General, Library, Appearance, Icon Composer, About.
- General: the library folder, changeable (opens another library or sets up a new one, then restarts), and naming on import.
- Library: every folder and data file with copy and show-in-Finder buttons; paths inside the library are shown short.
- Appearance: System, Light, Dark, and the Mono › Tinted colour.
- Icon Composer: installed or not, documents folder, subject/plate split.
- About (tab and window): the app icon, version, "Made by Kika", and symbol links to akakika.com, X and GitHub.
- First launch creates any missing library folders; with nothing chosen yet the library goes to `~/Pictures/iconzzz`.
- A chosen library folder that is missing (unplugged drive, moved folder) shows "Library folder not found" with Try Again and Choose Folder; nothing is created or imported there. A missing `icons.meta.json` while the gallery has icons blocks every save until the file is back.
- What's new: the release notes show once after each update, and from Help › What's New in iconzzz.
