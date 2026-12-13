# Project Structure

## Source

- `native-swiftui/` - the native macOS app (the only app).
- `native-swiftui/Sources/GodIconNative/` - SwiftUI source (App, Models, Views, Services, Support). The module keeps its original name; the product and the bundle are `iconzzz`.
- `native-swiftui/script/build_and_run.sh` - build, bundle, sign, install, launch, make the release DMG, notarize.
- `native-swiftui/script/check-icon-json.py` (+ `vendor/`) - checks `.icon` documents against the community schema.
- `native-swiftui/script/make_dmg_background.swift` - draws the DMG window background.
- `native-swiftui/Resources/AppIcon.png` - the app icon, one 1024 picture; the build scales it whole to the 824 body for every size.
- `native-swiftui/Resources/dmg/` - the DMG background.
- `native-swiftui/version.env` - the app version; the build number comes from git.
- Root docs: `README.md`, `FEATURES.md`, `CHANGELOG.md`, `LICENSE`, `llms.txt`, and `docs/` (guide, project structure, images).

## Data

- `collection/` - 1024px gallery images.
- `output/` - full generated icon sets, one folder per icon.
- `done/` - original imported files.
- `input/` - legacy: older imports may still point here; nothing watches it.
- `export/` - drop-in icon-set exports, one folder per icon (`AppIcon.appiconset`, `AppIcon.iconset`, `AppIcon.icns`; Icon Composer icons add the `.icon` document, `AppIcon-Dark.iconset` and `AppIcon-Dark.icns`).
- `icon-composer/` - `.icon` documents, one per icon handed to Icon Composer. Watched with FSEvents; a save re-renders the icon.
- `originals/` - the uncropped picture each icon is cropped from. Hard links into `done/` for imports; a copy of the gallery image for icons from before 0.5.0, made on their first save.
- `icons.meta.json` - library metadata (names, sources, used/active state, per-icon crop, descriptions, former names, collections, tags).
- `backups/metadata/` - copies of `icons.meta.json` taken before it is overwritten.
- `backups/renames/` - one old → new log per library naming run.

## Generated / Local Only

- `native-swiftui/.build/`
- `native-swiftui/dist/`
- `/Applications/iconzzz.app` (installed bundle, outside the repo)
- `~/Library/Caches/com.akakika.iconzzz/renditions/` - tinted/clear previews, safe to delete
- `~/Library/Caches/com.akakika.iconzzz/color-index.json` - each icon's colours for colour search, safe to delete (rebuilt in under a second)

## Not In Git

Git tracks source and docs only. The library — `collection/`, `output/`, `done/`, `input/`, `export/`, `icon-composer/`, `originals/`, `backups/` and `icons.meta.json` — is gitignored and lives only on this Mac and in Time Machine.
