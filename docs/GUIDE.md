# iconzzz — the full guide

Everything the app does, in detail. The short version is the [README](../README.md).

`iconzzz` is a native SwiftUI app in `native-swiftui/`. It reads the existing icon-cropper library in place, so the generated icon data stays in the same folders:

- `collection/` - 1024px gallery PNGs.
- `output/` - generated icon sets, one folder per icon (plus `_dark` renditions for Icon Composer icons).
- `done/` - original imported source images.
- `input/` - kept for older libraries, whose first imports may still point here. Nothing watches it: import by dropping images on the window or with Import Images.
- `export/` - drop-in icon-set exports, one folder per icon.
- `icon-composer/` - `.icon` documents for icons edited in Icon Composer.
- `icons.meta.json` - icon names, source map, used/active state, per-icon crop, descriptions, former names, collections and tags.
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

The library folder is a setting (Settings › Library). On first launch iconzzz creates the folders it needs; with nothing chosen yet it uses `~/Pictures/iconzzz`. A development build finds the library it was built next to. A chosen folder that is gone (a drive not connected, a folder moved) is never set up again as an empty library: iconzzz says "Library folder not found" and lets you try again or choose it.

## Naming icons with Apple Intelligence

Imported icons are named from what the artwork actually shows — `046 mj app d25719` becomes `Golden Mask Figure`. It runs on-device through FoundationModels; no image leaves the Mac. Roughly a second per icon.

- **On import** — automatic. Turn it off in Settings › Library › Import.
- **Apple Intelligence button** beside the Name field — fills the field, touches nothing on disk until you press Save.
- **Icon › Rename with Apple Intelligence** (`Ctrl Cmd R`) — renames the whole selection, files included.

To name everything at once: **Icon › Name Library with Apple Intelligence…**. It replaces only names nobody chose — `Img 1044`, `019 mj app vector var3`, `ChatGPT Image …` — and leaves names like `Vera Option 1` or `appAudit Minimal Option 5` alone, because those say which project the icon was for. Every icon also gets a searchable description. Under a second an icon — the whole 700-icon library took 9½ minutes; you can stop it from the same menu and run it again later to carry on. One `Cmd Z` puts every name back.

Renames move files, they never re-render: the pixels stay identical and each icon keeps its place in the grid. The old name stays searchable.

When Apple Intelligence is off, still downloading, or unavailable, the app says so and falls back to cleaning up the file name.

## The window

A standard Mac window in three columns:

- **Sidebar** (left, `Ctrl Cmd S` to hide): the search field on top, then **Library** — Active, All Icons, Used, each with its count — then your **Collections**. The colour slider and **New Collection** sit at the bottom.
- **Grid** (middle): the icons. The title says what you are looking at; the subtitle says how many icons show, or what the app just did.
- **Inspector** (right, `Opt Cmd I` or the button at the window's top right to hide): the selected icon's crop, name, colours and actions.

In a narrow window the sidebar folds away below 980 points, and the inspector below 760; widen the window and they come back.

The top row holds the collection's name with its icon count, Import (+) and the **Default / Dark / Mono** switch; the sidebar and inspector buttons sit at its two ends and stay put when a panel closes. In a narrow window the switch folds into a small menu. Reload and icon size are in the View menu (`Cmd R`, `Cmd +`, `Cmd -`). The colours are the Design Ops Manual's Linen & Ink, light and dark; icons sit on a plain grey so their own colours stay true.

## Collections

A collection is your own group of icons — "Client Work", "Side Projects", "candidates for the dock". Make one with **New Collection** at the bottom of the sidebar (`Shift Cmd N`), name it, then drag icons onto it. Drag one icon, or select several first (`Cmd`-click, `Shift`-click) and drag any of them to bring them all. **Icon › Add to Collection** and the icon's right-click menu do the same.

- An icon can be in several collections. A collection only points at icons, so deleting a collection never touches them.
- Inside a collection, `Cmd Delete` takes the selected icons out of it — they stay in the library. To trash an icon from there, use `Opt Cmd Delete` or the inspector.
- Right-click a collection to rename or delete it; drag collections to reorder them.
- Renaming an icon (by hand or with Apple Intelligence) keeps it in its collections; trashing it takes it out, and Undo puts it back where it was.
- Every collection change can be undone with `Cmd Z`.

Collections are saved in `icons.meta.json` under `collections`, so the metadata backups cover them.

## Search

`Cmd F`, or the search field at the top of the sidebar. Type the way you would say it: `calm minimal icon`, `icon with bunny`. Words like "icon", "with" and "a" are left out, plurals count (`tulips` finds a tulip), and each word left must be found in the icon's name, a name it used to have, its tags, what Apple Intelligence sees in it, or the words of the file it came from. Close words count too, a little less: `bunny` finds an icon tagged rabbit, `plane` one tagged airplane. The best matches come first, and an icon whose name is exactly what you typed comes first of all. If no icon has every word, the icons with the most of them show.

Everything here runs on your Mac. Close words come from a short list of icon words in iconzzz and from Apple's own word list built into macOS; nothing is sent anywhere.

**Tags.** Under an icon's name in the inspector are its tags. Yours sit on a soft ground; tags from Apple Intelligence and words from the file name are plain grey words with no ground, so you can tell which are yours. Click **+ Tag** to add one (commas add several), hover over a tag and click × to take it off. A tag you take off stays off: no later run brings it back. Right-click a tag to search for it. For many icons at once, select them and choose **Add Tag…** from the right-click menu, the inspector or the Icon menu (`Opt Cmd T`).

Your own tags are enough for search to work well; Apple Intelligence is not needed. On a Mac with Apple Intelligence, **Icon › Tag Library with Apple Intelligence** tags every icon it has not looked at yet with what it shows, its style or mood, and its shape. It takes about 5 seconds an icon on an M1 Mac. The window's top line counts along; choose **Stop Tagging Library** to stop, and run it again later to carry on. Your own tags are never changed, and one `Cmd Z` takes the run's tags off again. New imports are not tagged on their own: the next run picks them up.

**By colour:** the colour slider sits at the bottom of the sidebar. Drag along it to see icons in that colour and the ones near it — greys on the left for icons with no colour. For an exact match, click one of the colour dots in the inspector: it shows only icons whose main colour is that one. The slider's knob wears a ring and the count line says "exact colour". The × or `Esc` clears it. The small copy button after the dots copies the icon's colours as hex codes, one per line.

Search, colour and the sidebar's choice all combine: a collection, searched for `leaf`, in green. With words in the search, the words decide the order and the colour only narrows it down.

## Icon Composer

**Icon › Open in Icon Composer** (`Cmd O`) wraps the selected icon into `icon-composer/<name>.icon` and opens it. Save there and iconzzz re-renders the icon immediately — light and dark, all seven sizes.

Icon Composer designs every icon in three looks — **Default**, **Dark** and **Mono** — and so does iconzzz. The switch is on the window's top row and changes how every icon looks. With an Icon Composer icon selected, `Space` steps Default → Dark → Mono → Default; the grid and the preview follow. Other icons have no Mono, so for them `Space` just flips Default and Dark.

When the icon has a clear subject, the new document gets two layers: the subject, and your original artwork as the plate. Light mode looks exactly like before. In dark mode the plate hides and Icon Composer's own fill takes over, so dark and tinted actually look different. Icons without a clear subject stay one layer. Toggle it in Settings › Icon Composer.

Under the preview of an Icon Composer icon sits Mono's row: **Tinted**, **Clear**, **Clear Dark**, as System Settings offers them — always there, faded until Mono is on, so the panel never jumps. Clicking one of them switches straight to Mono in that style.

Crop controls are disabled for these icons: the shape and the layers belong to Icon Composer, and **Save** re-renders from the document instead of re-cropping. Export adds the `.icon` document itself (what Xcode 26 and later want as the app-icon source), `AppIcon-Dark.iconset` and `AppIcon-Dark.icns`, and all six renditions as PNGs in `Renditions/`.

Needs Icon Composer installed. Without it the command is disabled and explains why.

## Crop shape

Roundness defaults to Apple's icon shape on macOS 26 and later — a continuous corner of `0.26` of the icon's width, measured from the icons macOS draws — in both the preview and the saved PNG. For an icon made for macOS 15 and earlier, click the left of the two small marks under the Round slider (or right-click the slider) for the older shape, `185.4 / 824 = 0.225`. The right mark goes back to the macOS 26 shape.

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
| `Opt Cmd T` | Add a tag to the selected icons |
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
| `Cmd Z` | Undo the last change, one level: a Trash, a Used/Active change, a collection or tag change, a Tag Library run, a rename |
| `Cmd 1` / `Cmd 2` / `Cmd 3` | Active / All / Used |
| `Cmd +` / `Cmd -` / `Cmd 0` | Grid icons larger / smaller / default |
| `Cmd R` | Reload the library |
| `Cmd ?` | This list, in the app |

Space, the arrows, Return and Esc only act on the library when you are not typing in a field. With the sidebar focused, the arrows move between its rows.

## Settings

- **General:** open at login, appearance (light, dark or system), show scroll bars.
- **Library:** where the library lives — **Change…** opens another library or starts a new one in an empty folder (iconzzz restarts; nothing is moved) — naming on import, and every folder and data file, with copy and show-in-Finder buttons.
- **Icon Composer:** whether it is installed, its documents folder, the subject/plate split, and the Mono › Tinted colour Icon Composer's Mono icons are previewed in.
- **About:** version, "Made by Kika", and links to akakika.com, X and GitHub. Also **iconzzz › About iconzzz**.

On first launch iconzzz creates any library folders that are missing. With no library chosen yet it uses `~/Pictures/iconzzz`.

## Backups

When `icons.meta.json` changes, a copy goes to `backups/metadata/` — at most one a minute — plus a labelled copy before every trash, rename, Name Library and Tag Library run. Tag and collection edits are covered by the once-a-minute copy. Each library naming run also writes an old → new list to `backups/renames/`. Settings › Library › Backups opens the folder.

## Project Docs

- [Features](../FEATURES.md)
- [Changelog](../CHANGELOG.md)
- [Project Structure](PROJECT_STRUCTURE.md)
