# iconzzz — the full guide

Everything the app does, in detail. The short version is the [README](../README.md).

`iconzzz` is a native SwiftUI app in `native-swiftui/`. It reads the existing icon-cropper library in place, so the generated icon data stays in the same folders:

- `collection/` - 1024px gallery PNGs.
- `output/` - generated icon sets, one folder per icon (plus `_dark` renditions for Icon Composer icons).
- `done/` - original imported source images.
- `input/` - kept for older libraries, whose first imports may still point here. Nothing watches it: import by dropping images on the window or with Import Images.
- `export/` - drop-in icon-set exports, one folder per icon.
- `icon-composer/` - `.icon` documents for icons edited in Icon Composer.
- `icons.meta.json` - icon names, source map, used/active state, per-icon roundness, descriptions, and former names.
- `originals/` - the uncropped picture each icon is cropped from (not in git).
- `backups/` - metadata copies and rename logs written by the app (not in git).

Requires macOS 26 or later. Apple Intelligence naming needs macOS 27.

## Run

Build, bundle, and launch from `native-swiftui/`:

```sh
cd native-swiftui && ./script/build_and_run.sh
```

Install into `/Applications` (so it shows in Spotlight/Launchpad) and launch:

```sh
cd native-swiftui && ./script/build_and_run.sh install
```

Verify a launch without installing:

```sh
cd native-swiftui && ./script/build_and_run.sh --verify
```

Release disk image — an optimized build, signed, notarized and stapled (see [Build from source](../README.md#build-from-source)):

```sh
cd native-swiftui && ./script/build_and_run.sh dmg
```

The build signs with the Developer ID certificate on this Mac, so the signature stays the same across rebuilds. The version lives in `native-swiftui/version.env`; the build number is the git commit count.

The script builds a local app bundle at `native-swiftui/dist/iconzzz.app`. The app icon is the Icon Composer document `native-swiftui/Resources/AppIcon.icon`; the build compiles it with `actool`, so the Dock gets the Liquid Glass icon in Default, Dark and Tinted.

The library folder is a setting (Settings › General). On first launch iconzzz creates the folders it needs; with nothing chosen yet it uses `~/Pictures/iconzzz`. A development build finds the library it was built next to. A chosen folder that is gone (a drive not connected, a folder moved) is never set up again as an empty library: iconzzz says "Library folder not found" and lets you try again or choose it.

## Naming icons with Apple Intelligence

Imported icons are named from what the artwork actually shows — `046 mj app d25719` becomes `Golden Mask Figure`. It runs on-device through FoundationModels; no image leaves the Mac. Roughly a second per icon.

- **On import** — automatic. Turn it off in Settings › General › Import.
- **Sparkles button** beside the Name field — fills the field, touches nothing on disk until you press Save.
- **Icon › Rename with Apple Intelligence** (`Ctrl Cmd R`) — renames the whole selection, files included.

To name everything at once: **Icon › Name Library with Apple Intelligence…**. It replaces only names nobody chose — `Img 1044`, `019 mj app vector var3`, `ChatGPT Image …` — and leaves names like `Vera Option 1` or `appAudit Minimal Option 5` alone, because those say which project the icon was for. Every icon also gets a searchable description. Under a second an icon — the whole 700-icon library took 9½ minutes; you can stop it from the same menu and run it again later to carry on. One `Cmd Z` puts every name back.

Renames move files, they never re-render: the pixels stay identical and each icon keeps its place in the grid. The old name stays searchable.

When Apple Intelligence is off, still downloading, or unavailable, the app says so and falls back to cleaning up the file name.

## The window

A standard Mac window in three columns:

- **Sidebar** (left, `Ctrl Cmd S` to hide): the search field on top, then **Library** — Active, All Icons, Used, each with its count — then your **Collections**. The colour slider and **New Collection** sit at the bottom.
- **Grid** (middle): the icons. The title says what you are looking at; the subtitle says how many icons show, or what the app just did.
- **Inspector** (right, `Opt Cmd I` or the button at the right of the toolbar to hide): the selected icon's crop, name, colours and actions.

In a narrow window the sidebar folds away below 980 points, and the inspector below 760; widen the window and they come back.

The toolbar holds Import, the **Default / Dark / Mono** switch, and the inspector button. Right-click it (or View › Customize Toolbar…) to add Reload or the icon-size buttons, or to move things around.

## Collections

A collection is your own group of icons — "Vera", "akakika", "candidates for the dock". Make one with **New Collection** at the bottom of the sidebar (`Shift Cmd N`), name it, then drag icons onto it. Drag one icon, or select several first (`Cmd`-click, `Shift`-click) and drag any of them to bring them all. **Icon › Add to Collection** and the icon's right-click menu do the same.

- An icon can be in several collections. A collection only points at icons, so deleting a collection never touches them.
- Inside a collection, `Cmd Delete` takes the selected icons out of it — they stay in the library. To trash an icon from there, use `Opt Cmd Delete` or the inspector.
- Right-click a collection to rename or delete it; drag collections to reorder them.
- Renaming an icon (by hand or with Apple Intelligence) keeps it in its collections; trashing it takes it out, and Undo puts it back where it was.
- Every collection change can be undone with `Cmd Z`.

Collections are saved in `icons.meta.json` under `collections`, so the metadata backups cover them.

## Search

`Cmd F`, or the search field at the top of the sidebar. It matches an icon's name, every name it used to have, what Apple Intelligence sees in it, and the file it came from. Type `blue feather` and you get the feather icons, whatever they are called.

**By colour:** the colour slider sits at the bottom of the sidebar. Drag along it to see icons in that colour and the ones near it — greys on the left for icons with no colour. For an exact match, click one of the colour dots in the inspector: it shows only icons whose main colour is that one, and "Exact" shows above the slider. The × or `Esc` clears it. The small copy button after the dots copies the icon's colours as hex codes, one per line.

Search, colour and the sidebar's choice all combine: a collection, searched for `leaf`, in green.

## Icon Composer

**Icon › Open in Icon Composer** (`Cmd O`) wraps the selected icon into `icon-composer/<name>.icon` and opens it. Save there and iconzzz re-renders the icon immediately — light and dark, all seven sizes.

Icon Composer designs every icon in three looks — **Default**, **Dark** and **Mono** — and so does iconzzz. The switch is in the toolbar and changes how every icon looks. With an Icon Composer icon selected, `Space` steps Default → Dark → Mono → Default; the grid and the preview follow. Other icons have no Mono, so for them `Space` just flips Default and Dark.

When the icon has a clear subject, the new document gets two layers: the subject, and your original artwork as the plate. Light mode looks exactly like before. In dark mode the plate hides and Icon Composer's own fill takes over, so dark and tinted actually look different. Icons without a clear subject stay one layer. Toggle it in Settings › Icon Composer.

Under the preview of an Icon Composer icon sits Mono's row: **Tinted**, **Clear**, **Clear Dark**, as System Settings offers them — always there, faded until Mono is on, so the panel never jumps. Clicking one of them switches straight to Mono in that style.

Crop controls are disabled for these icons: the shape and the layers belong to Icon Composer, and **Save** re-renders from the document instead of re-cropping. Export adds the `.icon` document itself (what Xcode 26 and later want as the app-icon source), `AppIcon-Dark.iconset` and `AppIcon-Dark.icns`, and all six renditions as PNGs in `Renditions/`.

Needs Icon Composer installed. Without it the command is disabled and explains why.

## Crop shape

Roundness defaults to Apple's icon-grid corner radius — `185.4 / 824 = 0.225` — drawn as a continuous squircle in both the preview and the saved PNG.

Changing it applies to that icon alone; the library default never moves. The Round label shows a dot when an icon carries its own value.

## Cropping is non-destructive

Each icon keeps its uncropped picture in `originals/`, and its zoom, position and roundness are saved with it. **Save** rebuilds the icon from the original every time, so nothing is baked in:

- the sliders keep their values after Save, and come back when you reopen the icon,
- going back to no zoom gives you the original again,
- corners can be made less round again.

New imports use the file in `done/` as their original (a hard link, so no extra disk). Icons from before this get their current picture as the original the first time you save them. If an old save cut something away, **Icon › Start Over from Imported Original** crops from the imported file instead, full frame; press Save to keep it.

## Shortcuts

`Cmd ?` (or `Cmd /`) shows them all in the app; click outside or press `Esc` to close. They follow Apple's standard ones, so they match Finder and Photos.

| Key | Action |
|---|---|
| `Space` | Next look: Default → Dark → Mono for Icon Composer icons, Default ↔ Dark for the rest (also `Opt Cmd L`) |
| Arrow keys | Move between icons |
| `Return` | Edit the name (`Return` again saves) |
| `Esc` | Clear the colour, then the search |
| `Cmd F` | Search |
| `Shift Cmd N` | New collection |
| `Ctrl Cmd S` | Show or hide the sidebar |
| `Opt Cmd I` | Show or hide the inspector |
| `Cmd A` | Select all icons showing |
| `Cmd C` | Copy the icon — pastes as a picture in Figma or Keynote, as a file in Finder |
| `Opt Cmd C` | Copy the output folder's path |
| `Cmd V` | Paste images to import them |
| `Shift Cmd I` | Import images |
| `Cmd S` | Save the crop |
| `Opt Cmd R` | Reset the crop |
| `Ctrl Cmd N` | Suggest a name with Apple Intelligence |
| `Ctrl Cmd R` | Rename the selection with Apple Intelligence |
| `Cmd O` | Open in Icon Composer |
| `Shift Cmd E` | Export the selected icon to `export/<name>/` |
| `Shift Cmd R` | Show the output folder in Finder |
| `Cmd Delete` | Move the icon to Trash — inside a collection, remove it from the collection (`Opt Cmd Delete` trashes) |
| `Cmd Z` | Undo the last Trash, Used/Active change or rename |
| `Cmd 1` / `Cmd 2` / `Cmd 3` | Active / All / Used |
| `Cmd +` / `Cmd -` / `Cmd 0` | Grid icons larger / smaller / default |
| `Cmd R` | Reload the library |
| `Cmd ?` | This list, in the app |

Space, the arrows, Return and Esc only act on the library when you are not typing in a field. With the sidebar focused, the arrows move between its rows.

## Settings

- **General:** where the library lives — **Change…** opens another library or starts a new one in an empty folder (iconzzz restarts; nothing is moved) — and naming on import.
- **Library:** every folder and data file, with copy and show-in-Finder buttons.
- **Appearance:** light, dark or system, and the Mono › Tinted colour.
- **Icon Composer:** whether it is installed, its documents folder, the subject/plate split.
- **About:** version, "Made by Kika", and links to akakika.com, X and GitHub. Also **iconzzz › About iconzzz**.

On first launch iconzzz creates any library folders that are missing. With no library chosen yet it uses `~/Pictures/iconzzz`.

## Backups

Before `icons.meta.json` is overwritten, a copy goes to `backups/metadata/` — at most one a minute, plus a labelled checkpoint before every rename, trash or bulk run. Each library naming run also writes an old → new list to `backups/renames/`. Settings › Library › Backups opens the folder.

## Project Docs

- [Features](../FEATURES.md)
- [Changelog](../CHANGELOG.md)
- [Decisions](../DECISIONS.md)
- [Project Structure](PROJECT_STRUCTURE.md)
