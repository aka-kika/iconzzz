<div align="center">

<img src="docs/images/app-icon.png" width="160" alt="iconzzz app icon: four rounded icon tiles on a blue-violet Liquid Glass background, one tile in warm yellow">

# iconzzz

**A native macOS app for cropping, naming and organizing app icons — on-device, with Icon Composer built in.**

![macOS 26+](https://img.shields.io/badge/macOS-26%2B-000000?style=for-the-badge&logo=apple&logoColor=white)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?style=for-the-badge&logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-native-0A84FF?style=for-the-badge&logo=swift&logoColor=white)
![Apple silicon](https://img.shields.io/badge/Apple%20silicon-arm64-555555?style=for-the-badge)

[Download](https://github.com/aka-kika/iconzzz/releases/latest) · [Features](#features) · [FAQ](#faq) · [Full guide](docs/GUIDE.md)

</div>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/main-window-dark.png">
  <img src="docs/images/main-window-light.png" alt="iconzzz main window: a sidebar with Active, All Icons, Used and Collections, a grid of app icons, and an inspector with the crop controls">
</picture>

## What is iconzzz?

iconzzz is a Mac app for people who make a lot of app icons. Drop in images and it crops each one to Apple's icon shape, names it after what it shows using Apple Intelligence, and keeps a searchable library with every size ready to export. Icons can go round-trip through Apple's Icon Composer, so each one exists in the three looks macOS uses: **Default**, **Dark** and **Mono**. Everything runs on your Mac; no image is uploaded anywhere.

## Features

<!-- GIF: import → auto-crop → auto-name -->

**Crop to Apple's shape**
- Drag, zoom and round each icon in a live preview drawn as Apple's continuous squircle.
- Roundness starts at Apple's icon-grid radius (185.4 / 824) and can be changed per icon.
- Non-destructive: every icon keeps its original, so any crop can be redone, even months later. Icons imported before 0.5.0 keep their first saved crop as the original; Start Over from Imported Original goes back to the full imported file while it is still in `done/`.

**Named by Apple Intelligence**
- Imported icons are named after what they show — `046 mj app d25719` becomes `Golden Mask Figure`.
- Runs on-device through Apple's Foundation Models, in about a second per icon.
- Rename a whole library in one go. Names you chose yourself are kept, and one Undo puts everything back.

**Find anything**
- Search by name, by any name an icon used to have, or by what it shows — `blue feather` finds the feathers.
- Search by colour: a slider for "this colour and anything near it", or click one of an icon's own colours for an exact match.
- Collections: your own groups of icons in the sidebar. Drag icons onto one; an icon can be in several.

<!-- GIF: colour search slider -->

**Icon Composer, both ways**
- Open any icon in Icon Composer as a `.icon` document. Save it there and iconzzz renders it back into the library.
- See every icon in Default, Dark and Mono. Press `Space` to step through them.
- Mono › Tinted follows the tint set on your Mac, so previews match your Dock.
- Clear subjects are split onto their own layer automatically, so the Dark and Mono looks actually differ from Default.

<!-- SCREENSHOT: the same icon in Default, Dark, Tinted, Clear -->

**Ready to ship**
- Every icon exports as a drop-in set: an Xcode `AppIcon.appiconset`, a macOS `AppIcon.iconset` and `AppIcon.icns` — and for Icon Composer icons the `.icon` document, a Dark `.icns` and all six renditions.
- Copy an icon with `⌘C` and paste it straight into Figma, Keynote or Finder.

**Built like a Mac app**
- A standard Mac window: sidebar, customizable toolbar, hideable inspector, Liquid Glass, system colours.
- Standard Mac shortcuts, full keyboard navigation, and a shortcut list on `⌘?`.

## Install

1. Download the latest `iconzzz-<version>.dmg` from [Releases](https://github.com/aka-kika/iconzzz/releases/latest).
2. Open it and drag **iconzzz** into **Applications**.
3. Open iconzzz from Applications. It is signed and notarized by Apple, so it opens without warnings.

**Requirements:** macOS 26 or later on Apple silicon. Naming with Apple Intelligence needs macOS 27 with Apple Intelligence turned on. The Icon Composer features need [Icon Composer](https://developer.apple.com/icon-composer/), a free download from Apple.

## Getting started

1. **First launch** creates your library in `~/Pictures/iconzzz`. Choose another folder, or an existing library, in **Settings › General**.
2. **Import:** drop images on the window, paste them with `⌘V`, or press `⇧⌘I`. PNG, JPEG, WebP, HEIC and TIFF all work.
3. **Crop:** select an icon, adjust zoom and position in the inspector, press `⌘S`.
4. **Organize:** press `⇧⌘N` for a new collection, then drag icons onto it in the sidebar.
5. **Export:** press `⇧⌘E` for a ready-to-use icon set.

The window is a standard Mac layout: the **sidebar** on the left (search, your library views with counts, collections, the colour slider), the **icon grid** in the middle, and the **inspector** on the right (crop, name, colours, actions). The toolbar holds Import, the Default / Dark / Mono switch and the inspector button; right-click it to customize.

| Key | Action |
|---|---|
| `⌘F` | Search |
| `⇧⌘N` | New collection |
| `⌃⌘S` / `⌥⌘I` | Show or hide the sidebar / inspector |
| Arrow keys, `Return` | Move between icons, edit the name |
| `Space` | Step through Default, Dark and Mono |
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
In one ordinary folder, `~/Pictures/iconzzz` unless you choose another. Inside it: the icons, every size, the originals, and a single file with names and crops, which the app backs up automatically — before every rename, trash or bulk change.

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

The script builds with Swift Package Manager, compiles the app icon from `Resources/AppIcon.icon` with `actool`, and signs with the first Developer ID certificate on your Mac, or ad-hoc when there is none. `./script/build_and_run.sh bundle` builds `dist/iconzzz.app` without opening it.

**A release** (`./script/build_and_run.sh dmg`) is an optimized build packed into `dist/iconzzz-<version>.dmg` with [create-dmg](https://github.com/create-dmg/create-dmg) (`brew install create-dmg`). It is notarized when a notarytool profile exists; store one once with `xcrun notarytool store-credentials <name> --apple-id <your Apple ID> --team-id <your team ID>` and pass it as `NOTARY_PROFILE=<name>`. The version is in `native-swiftui/version.env`; [CHANGELOG.md](CHANGELOG.md) lists what changed.

## License

[MIT](LICENSE). The app icon and the screenshots are © 2026 Kika.

## Made by

<div align="center">

**Made by Kika** · [akakika.com](https://akakika.com) · [X](https://x.com/akakikaaa) · [GitHub](https://github.com/aka-kika)

© 2026 Kika · [MIT License](LICENSE)

</div>
