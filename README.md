<div align="center">

<img src="docs/images/iconzzz-app-icon-black-glass-square-2.png" width="160" alt="iconzzz: the app icon, a glossy rounded square in pastel blue, yellow and pink, held in four crop corners on a dark charcoal tile">

# iconzzz

**A native macOS app for cropping, naming and organizing app icons — on-device, with Icon Composer built in.**

![macOS 26+](https://img.shields.io/badge/macOS-26%2B-000000?style=for-the-badge&logo=apple&logoColor=white)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?style=for-the-badge&logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-native-0A84FF?style=for-the-badge&logo=swift&logoColor=white)
![Apple silicon](https://img.shields.io/badge/Apple%20silicon-arm64-555555?style=for-the-badge)

[Download](https://github.com/aka-kika/iconzzz/releases/latest) · [Features](#features) · [FAQ](#faq) · [Full guide](docs/GUIDE.md)

</div>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/iconzzz-main-window-v090-dark.png">
  <img src="docs/images/iconzzz-main-window-v090-light.png" width="1180" alt="iconzzz: the main window in warm paper colours: the title Active and the count 22 icons; a sidebar with search, Active, All Icons, Used and two collections; a grid of 22 app icons with an airplane icon selected; and an inspector headed Atlas Travel with the Apple Intelligence button, a large cropped preview, Zoom, X, Y and Round sliders, the tags client, airplane, travel, minimal, calm and round, Save and the icon's actions">
</picture>

## What is iconzzz?

iconzzz is a Mac app for people who make a lot of app icons. Drop in images and it crops each one to Apple's icon shape, names it after what it shows using Apple Intelligence, and keeps a searchable library with every size ready to export. Icons can go round-trip through Apple's Icon Composer, so each one exists in the three looks macOS uses: **Default**, **Dark** and **Mono**. Everything runs on your Mac; no image is uploaded anywhere.

## Features

<!-- GIF: import → auto-crop → auto-name -->

**Crop to Apple's shape**
- Drag, zoom and round each icon in a live preview drawn as Apple's continuous squircle.
- Roundness starts at Apple's icon shape on macOS 26 and later, measured from the icons macOS draws, and can be changed per icon. The older macOS 15 shape is one click away.
- Non-destructive: every icon keeps its original, so any crop can be redone, even months later. Icons imported before 0.5.0 keep their first saved crop as the original; Start Over from Imported Original goes back to the full imported file while it is still in `done/`.

**Named by Apple Intelligence**
- Imported icons show at once and are then named after what they show — `046 mj app d25719` becomes `Golden Mask Figure`. A small mark sits on each icon still waiting for its name.
- Runs on-device through Apple's Foundation Models, in about a second per icon.
- Rename a whole library in one go. Names you chose yourself are kept, and one Undo puts everything back.

**Find anything**
- Search the way you would say it — `calm minimal icon`, `icon with bunny` — across names, former names, tags and what an icon shows. Close words count (`bunny` finds rabbit), the best matches come first, and it all runs on your Mac.
- Tag icons yourself, one or a whole selection at once, or let Apple Intelligence tag the library on a Mac that has it. A tag you remove stays removed.
- Search by colour: a slider for "this colour and anything near it", or click one of an icon's own colours for an exact match.
- Collections: your own groups of icons in the sidebar. Drag icons onto one; an icon can be in several.

<!-- GIF: colour search slider -->

**Work on many icons at once**
- Select many the Finder way: `⇧`-click for a range, `⌘`-click to add or take one away, drag a box over the grid, or `⌘A` for all. Click empty space to clear.
- Drag the selection onto a collection in the sidebar, or onto the **+** under the sidebar to start a collection with those icons.
- Drag icons out of the app, to Finder, the Desktop or a chat: a copy of each picture lands there, named after the icon. The library does not change.
- Move them all to the Trash with one question that says how many; one `⌘Z` brings them all back.
- The inspector shows how many are selected and only what works on all of them: add to a collection, new collection, add a tag, rename with Apple Intelligence (on a Mac that has it), mark used, copy, show in Finder, and move to the Trash.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/iconzzz-select-many-v090-dark.png">
  <img src="docs/images/iconzzz-select-many-v090-light.png" width="1180" alt="iconzzz: seven icons selected in the grid, each with a soft blue-grey ring, and 7 selected in the count line; the inspector is headed 7 Icons Selected, shows four of them, and lists Add to Collection, New Collection from Selection, Add Tag, Rename with Apple Intelligence, Mark Used, Copy, Show in Finder and Move to Trash">
</picture>

**See it large**
- Press `Space`: the selected icon fills the window's height, with its name, the Zoom, X, Y and Round sliders, Save and Close in one column beside it. `Space` or `Esc` closes, `Return` saves.
- Turn on Apple's icon grid over the crop with **View › Show Icon Grid** (`⌥⌘G`).
- **Remove Background** cuts the subject out on your Mac. The cut shows at once; Save keeps it, `⌘Z` drops it.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/iconzzz-large-view-dark.png">
  <img src="docs/images/iconzzz-large-view-light.png" width="1180" alt="iconzzz: the large view: a blue airplane icon as large as the window is tall, and beside it the name Atlas Travel, the Zoom, X, Y and Round sliders, a Save button and a Close button">
</picture>

**Icon Composer, both ways**
- Open any icon in Icon Composer as a `.icon` document. Save it there and iconzzz renders it back into the library.
- See every icon in Default, Dark and Mono: click the look symbol beside the sidebar button, or press `⌥⌘L`, to step through them.
- Mono › Tinted follows the tint set on your Mac, so previews match your Dock.
- Clear subjects are split onto their own layer automatically, so the Dark and Mono looks actually differ from Default.

<!-- SCREENSHOT: the same icon in Default, Dark, Tinted, Clear -->

**Ready to ship**
- Every icon exports as a drop-in set: an Xcode `AppIcon.appiconset`, a macOS `AppIcon.iconset` and `AppIcon.icns` — and for Icon Composer icons the `.icon` document, a Dark `.icns` and all six renditions.
- Copy an icon with `⌘C` and paste it straight into Figma, Keynote or Finder.

**Built like a Mac app**
- A calm Mac window: sidebar, grid and a hideable inspector under one clean top row, in soft Linen & Ink colours, light and dark.
- Standard Mac shortcuts, full keyboard navigation, one step of `⌘Z` for every change, and a shortcut list on `⌘?`.

## Install

1. Download the latest `iconzzz-<version>.dmg` from [Releases](https://github.com/aka-kika/iconzzz/releases/latest).
2. Open it and drag **iconzzz** into **Applications**.
3. Open iconzzz from Applications. It is signed and notarized by Apple, so it opens without warnings.

**Requirements:** macOS 26 or later on Apple silicon. Naming with Apple Intelligence needs macOS 27 with Apple Intelligence turned on. The Icon Composer features need [Icon Composer](https://developer.apple.com/icon-composer/), a free download from Apple.

## Getting started

1. **First launch** creates your library in `~/Pictures/iconzzz`. Choose another folder, or an existing library, in **Settings › Library**.
2. **Import:** drop images on the window, paste them with `⌘V`, press `⇧⌘I`, or use the **+** under the sidebar. PNG, JPEG, WebP, HEIC and TIFF all work.
3. **Crop:** select an icon, set Zoom, X, Y and Round in the inspector, press `⌘S`.
4. **Organize:** select icons and press `⌥⌘N` for a new collection with them, or drag them onto a collection in the sidebar.
5. **Export:** press `⇧⌘E` for a ready-to-use icon set.

The window is a standard Mac layout: the **sidebar** on the left (search, your library views with counts, collections, the colour slider), the **icon grid** in the middle, and the **inspector** on the right (crop, name, colours, actions). The top row holds the sidebar button and the look symbol (Default, Dark, Mono) beside the window buttons, the collection's name with its icon count, and, over the inspector, the selected icon's name with the Apple Intelligence button and the inspector button. The sidebar and inspector buttons stay in place when a panel closes.

| Key | Action |
|---|---|
| `⌘F` | Search |
| `⇧⌘N` | New collection |
| `⌃⌘S` / `⌥⌘I` | Show or hide the sidebar / inspector |
| Arrow keys, `Return` | Move between icons, edit the name |
| `⇧`-click, `⌘`-click, `⌘A` | Select a range, add or take away one, select all |
| `⌥⌘N` | New collection with the selected icons |
| `⌫` | Move the selected icons to the Trash (asks first); in a collection, take them out of it |
| `Space` | See the selected icon large, with its sliders |
| `⌥⌘L` | Step through Default, Dark and Mono |
| `⌥⌘G` | Show Apple's icon grid over the crop |
| `⌘S` | Save the crop |
| `⌘O` | Open in Icon Composer |
| `⇧⌘E` | Export the icon set |
| `⌘?` | Every shortcut |

The [full guide](docs/GUIDE.md) covers every feature in detail.

## FAQ

### What does iconzzz do?
iconzzz is a macOS app that turns images into app icons and keeps them in a library. It crops each image to Apple's icon shape, names it with on-device Apple Intelligence, lets you search by name, meaning or colour, and exports complete icon sets. It also works with Apple's Icon Composer for Liquid Glass icons in Default, Dark and Mono.

### Does iconzzz upload my images?
No. Cropping, naming, colour analysis and rendering all happen on your Mac. Apple Intelligence naming uses Apple's on-device Foundation Models.

### Do I need Icon Composer?
Only for the Icon Composer features: `.icon` documents, the Dark and Mono looks, and Liquid Glass renders. Cropping, naming, search and export work without it.

### Which Macs does it run on?
Macs with Apple silicon running macOS 26 or later. Apple Intelligence naming needs macOS 27 with Apple Intelligence on; without it, names come from the file names instead.

### Where are my icons stored?
In one ordinary folder, `~/Pictures/iconzzz` unless you choose another. Inside it: the icons, every size, the originals, and a single file with names, crops, tags and collections. The app copies that file to a backups folder when it changes (at most once a minute) and keeps a labelled copy from before every trash, rename and library-wide run.

### Can I use it with icons I already have?
Yes. Import any number of images at once. Old machine-made names (`Img 1044`, `ChatGPT Image …`) can be replaced in one pass with **Icon › Name Library with Apple Intelligence**.

### How do collections work?
A collection is your own group of icons, shown in the sidebar. Make one with `⇧⌘N` and drag icons onto it, one at a time or a whole selection. An icon can be in several collections, and deleting a collection never deletes icons. Inside a collection `⌘⌫` only takes icons out of it. Collections follow renames, and every change can be undone with `⌘Z`.

### How does colour search work?
Each icon's main colours are measured once, in OKLab — a colour space where equal steps look equally different — and cached. The slider finds a colour and its neighbours, closest first. Clicking one of an icon's colour dots finds icons whose main colour is exactly that one.

## Build from source

Needs macOS 26 or later and Xcode 26 or later. No other dependencies.

```sh
git clone https://github.com/aka-kika/iconzzz.git
cd iconzzz/native-swiftui
./script/build_and_run.sh          # build and open a debug build
./script/build_and_run.sh install  # optimized build, copied to /Applications
```

The script builds with Swift Package Manager, makes the app icon from the one picture `Resources/AppIcon.png`, and signs with the first Developer ID certificate on your Mac, or ad-hoc when there is none. `./script/build_and_run.sh bundle` builds `dist/iconzzz.app` without opening it.

**A release** (`./script/build_and_run.sh dmg`) is an optimized build packed into `dist/iconzzz-<version>.dmg` with [create-dmg](https://github.com/create-dmg/create-dmg) (`brew install create-dmg`). It is notarized when a notarytool profile exists; store one once with `xcrun notarytool store-credentials <name> --apple-id <your Apple ID> --team-id <your team ID>` and pass it as `NOTARY_PROFILE=<name>`. The version is in `native-swiftui/version.env`; [CHANGELOG.md](CHANGELOG.md) lists what changed.

## License

[MIT](LICENSE). The app icon and the screenshots are © 2026 Kika.

## Made by

<div align="center">

**Made by Kika** · [akakika.com](https://akakika.com) · [X](https://x.com/akakikaaa) · [GitHub](https://github.com/aka-kika)

© 2026 Kika · [MIT License](LICENSE)

</div>
