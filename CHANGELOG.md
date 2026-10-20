# Changelog

## 2026-10-20 — 0.8.3

Fixes from the code review of 2026-10-20: all 23 findings, starting with the five ways to lose icons.

### Fixed

- **A missing `icons.meta.json` is never saved over.** When the file is gone but `collection/` has icons (moved, evicted to the cloud, still copying), nothing is saved or imported and the status line points at `backups/metadata`. The file is read again once it is back.
- **A library folder that is missing is not set up again.** A folder chosen in Settings that is not there (unplugged drive, moved folder) shows "Library folder not found" with Try Again and Choose Folder; imports wait.
- **Move to Trash that fails halfway puts every file back**, and so does one whose metadata save fails after the files went to the Trash.
- **Name Library and Rename with Apple Intelligence stop on a failed save.** The icon being renamed goes back under its old name, so files and metadata never disagree.
- **An Icon Composer save renders into a staging folder** and swaps in only when light and dark both worked; a failed dark pass keeps the current sets.
- **Undo reports its real result.** "Undone" only when it worked; Save and Import drop the older undo only once they changed something; a naming run clears it when it starts.
- **No safety copy, no change:** Trash, rename and naming runs stop when the metadata checkpoint cannot be written.
- **Hidden icons leave the selection** when a search or colour filter hides them.
- **Move to Trash is off for a multi-selection** in the menu, `⌘⌫` and the Inspector.
- **Export fails** when an Icon Composer icon is missing a dark size.
- **Name Library** renames only names with a generator's mark (export prefix, hash, size or date stamp, version tag).
- **Open in Icon Composer** hands an icon from before 0.5.0 its imported file from `done/`, or warns that rounded corners may show.
- **`⌘?`** is matched by character, so `⌘-` works on German keyboards.
- **A `.DS_Store` inside an `.icon` package** no longer counts as a save; the watcher takes the last `.icon` folder in a path.
- **Mono previews** prune only older files.
- **Colour search:** exact swatches also match lightness; icons not read yet stay in the results.

### Changed

- **Move to Trash asks first**, with Do not ask again.
- **A damaged or missing `icons.meta.json` offers the newest readable backup**; the damaged file is kept as `damaged.icons.meta.<stamp>.json`.
- **Name Library's confirmation lists the names** it will change.
- **VoiceOver:** grid tiles read their name (and Used / Icon Composer), Inspector actions their title.
- **`dmg` mode notarizes and staples the app** before packing it.
- **Docs:** `input/` is legacy; a rename keeps the export current; icons from before 0.5.0 keep their first saved crop as the original.

### New

- **What's new** sheet once after each update, and Help › What's New in iconzzz, from `docs/release-notes/<version>.md`.
- **Tests:** `swift test` in `native-swiftui/`, each on a throwaway library in a temporary folder.

## 2026-10-17 — 0.8.2

Fixes from the Argon code review of 2026-10-17, and a smaller library on disk.

### Fixed

- **A failed read of `icons.meta.json` can no longer wipe it.** If the file could not be read at launch, the next change used to save empty names, crops and collections over it. Now nothing is saved until the file has been read.
- **Renaming in the Name field only moves files**, as the guide says: the picture, its date and its place in the grid stay, an Icon Composer icon renames without Icon Composer installed, and `⌘Z` puts the old name back.
- **Rename with Apple Intelligence** saves after every icon, so quitting halfway leaves nothing under an old name.
- **A failed render keeps the icon's current sizes.** The new sizes are made beside the old ones and swapped in only when all of them worked.
- **A test library from the command line** that does not exist yet is created, instead of the real library opening. A build from a fresh copy of the code opens `~/Pictures/iconzzz`, not the code folder.
- **Two Icon Composer saves close together** both render.
- **An icon handed to Icon Composer but never saved there** keeps its crop controls, and its Save and Export work as before.
- **Export is made again** after a re-crop even when Finder has touched the export folder, and an Icon Composer icon's export always has its dark icon.
- **New Collection** is made only when you press Create: Cancel leaves nothing, and `⌘Z` removes the whole collection.
- **A name you are typing** stays when a background rename renames that icon.
- **Icons hidden by the grid** never show in the Inspector, and Rename with Apple Intelligence and `⌘C` only act on the icons you can see.
- **A late name suggestion** fills the Name field only if its icon is still selected.
- **Control-click** on a selected icon no longer leaves a click waiting.

### Changed

- **Each big picture is stored once.** The gallery image is now a second name for the 1024 size in the icon's set (a hard link), about 1.35 MB less per icon on disk and in Time Machine.
- **App ID `com.akakika.iconzzz`** (was `local.iconzzz`). macOS sees it as a new app: settings carried over once by hand, permissions asked again.
- **MIT license.**
- **README images** retaken on macOS 27: the real window in light and dark, and the app icon as Icon Composer renders it.
- **Build script:** `dmg` and `notarize` no longer quit the running app, a new `bundle` mode builds without launching, and notarizing uses the `kika-notary` profile.

## 2026-10-14 — 0.8.1

Fixes from the Argon code review of 2026-10-14 (15 items).

### Fixed

- **A test library could open the real one.** Every launch saved the library folder, and the saved folder beat `ICON_CROPPER_ROOT`, so after one launch a test run against a scratch library worked on the real library. The folder is now saved only when you pick one in Settings, and `ICON_CROPPER_ROOT` given on the command line always wins.
- **Open in Icon Composer** now hands over the artwork with the icon's crop and square corners (Icon Composer adds the mask), not the already-masked gallery image. Creating the `.icon` no longer re-renders the icon straight away: it changes only when you save in Icon Composer.
- **Names containing `_1024`** (like `icon_1024_v2`) load under their real name instead of a broken one.
- **A name starting with a dot** no longer hides the icon: leading dots are dropped.
- **A failed Save after a rename** no longer leaves the files and `icons.meta.json` out of step.
- **Undo after an import or a save** can no longer restore an old icon over a new one. Undoing a trash puts nothing back if the name is in use again; the old icon stays in the Trash.
- **Renames:** a change of case only (`vera` to `Vera`) works, and `Blue Leaf 2` can become `Blue Leaf` when that name is free.
- **Export:** a failed export no longer looks finished and blocks the next one, and changing the Mono › Tinted colour makes an Icon Composer icon's export out of date, so it can be exported again.
- **Originals** are found whatever the case of their file name, and replacing one never loses it if the copy fails.
- **Import errors** now show (which files failed), and a file that could not be imported is not left in `done/`.
- **Mark Used / Mark Active** is now in the Icon menu and the icon's right-click menu too, so it works with the inspector hidden.
- **Keys in other windows:** with the shortcut list open, Settings and alerts still get every key, and Copy, Paste, Select All and Undo in About and Settings act on that window, not on the icons.
- **A failed `.icon` creation** leaves nothing behind, so the icon keeps its crop controls.
- **Naming the whole library** with Apple Intelligence updates the grid after every rename, and no longer wipes a name you are typing.
- **Mono previews** of the same icon rendered at once no longer delete or corrupt each other.

## 2026-10-02 — 0.8.0

A standard Mac window, collections, and a full check of the app before release.

### Added

- **A standard Mac window.** A sidebar, the icon grid, and an inspector, with the system toolbar, drawn by macOS in system colours and Liquid Glass.
- **Sidebar.** Search on top; **Library** — Active, All Icons, Used, each with its count (`Cmd 1`, `Cmd 2`, `Cmd 3`); **Collections**; the colour slider and New Collection at the bottom. `Ctrl Cmd S` hides it.
- **Collections.** Your own groups of icons. New Collection (`Shift Cmd N`), then drag icons onto it — one icon, or a whole selection. Icon › Add to Collection and a new right-click menu on icons do the same. An icon can be in several; deleting a collection never touches icons; inside one, `Cmd Delete` takes icons out (they stay in the library). Rename, delete and reorder from the sidebar. Collections follow every rename, including Apple Intelligence bulk renames; trashing an icon takes it out and Undo puts it back where it was. Every change undoes with `Cmd Z`. Saved in `icons.meta.json` under `collections`.
- **Right-click an icon** for Add to Collection, Remove from collection, Open in Icon Composer, Export, Show in Finder, Copy and Move to Trash.
- **Inspector you can hide:** `Opt Cmd I`, View › Hide Inspector, or the button at the right of the toolbar. It stays as you left it.
- **Customizable toolbar:** right-click it or View › Customize Toolbar… to add Reload or the icon-size buttons.

### Changed

- **Default / Dark / Mono moved to the toolbar** as one switch, since it changes how every icon looks. The inspector keeps Mono's Tinted / Clear / Clear Dark row.
- **Search lives in the sidebar** instead of a strip under the toolbar; `Cmd F` opens the sidebar if it was hidden and puts the cursor there.
- **The colour slider lives at the bottom of the sidebar**, always there. `Esc` clears the colour, then the search. The Find by Colour toggle (`Opt Cmd F`) is gone; Find › Clear Colour Filter replaces it.
- **The icon count moved to the window subtitle**, under the title of what is showing. What the app just did shows there for a few seconds. The footer line is gone.
- Narrow windows fold the sidebar away below 980 points and the inspector below 760; they come back when the window widens.
- Switching the sidebar keeps the selected icon only when it is still on screen, so the inspector never shows an icon that is not in the grid.
- Keys that belong to the sidebar stay there: with the sidebar focused, the arrows move between its rows, not the icons.
- `icons.meta.json` keys this version does not know are kept when it saves.
- **Faster:** the colour index for the whole library builds in under half a second (it was about 9), search no longer rebuilds every icon's text on each keystroke, and the installed app is an optimized build.
- The sidebar row you were on comes back the next time you open iconzzz.

### Fixed

- Save (⌘S), Open in Icon Composer (⌘O), Reset Crop, Start Over and Return work while the inspector is hidden or folded away; Return opens the inspector and puts the cursor in the name field.
- ⌘Z right after renaming an icon with Save can no longer put back an older collections list under the old name.
- Actions on a selection (remove from collection, drag, Add to Collection) only touch the icons you can see, not selected icons a search is hiding.
- A narrow window no longer hides the inspector for good; widening it brings it back, and your own choice is kept.
- Messages that say something failed stay in the subtitle instead of vanishing after 5 seconds. A search or colour filter is named in the subtitle, so it is clear why icons are missing when the sidebar is folded.
- Clicking a toolbar button or outside the shortcut card no longer selects the icon scrolled underneath.
- One damaged collection entry in `icons.meta.json` no longer makes the whole library fail to load.
- **The icon's colours in the inspector are rounded squares**, bigger than the old dots (28 points), so the colours read at a glance. A narrow inspector shows the biggest ones only.

## 2026-09-23 — 0.7.1

### Changed

- **Clicking an icon feels instant.** Every click used to make each visible tile read and decode its 1024 px PNG again — about 75 ms, five frames. Images are now decoded once and kept in memory (0.4 ms a click), and the grid uses the 256 or 512 px file from the icon set instead of the 1024 one.
- **Icons select the moment you press**, as in Finder, not when you let go. ⌘-click and Shift-click work as before.

## 2026-09-23 — 0.7.0

### Added

- **A new app icon:** the Grid — four icon tiles, one in warm yellow — made in Icon Composer. It lives in the repo as `native-swiftui/Resources/AppIcon.icon` and `actool` compiles it, so the Dock shows the real Liquid Glass icon in Default, Dark and Tinted.
- **About iconzzz** with the icon, version, "Made by Kika", and three quiet symbol links: a globe for akakika.com, X and GitHub (from the ops manual's Social accounts page). A close-only window from the app menu, and a tab in Settings.
- **The library folder is a setting.** Settings › General › Change… opens another library, or sets up a new one in an empty folder, and restarts into it. Nothing is moved.
- **First launch sets up the library.** Missing folders are created on every launch; with no library chosen yet, iconzzz uses `~/Pictures/iconzzz`. A development build still finds the library it was built next to.

### Changed

- **Settings has five tabs:** General (library folder, naming on import), Library (folders and data), Appearance (light/dark, Mono tint), Icon Composer (status, documents, split), About.
- Paths inside the library show short (`collection`, `icons.meta.json`); the full path is in the tooltip.

## 2026-09-23 — 0.6.2

### Added

- **Mono › Tinted follows your Mac's tint.** The Tinted look in the preview, the grid and exports now uses the colour set in System Settings › Appearance › Icon & widget style (Graphite, Blue, Red…, or a picked colour), so it matches the Dock. Before, it was always Icon Composer's default purple. It updates when you come back from System Settings.
- **Settings › Appearance › Mono › Tinted** can pin Graphite or any colour instead, with a slider of the tints Icon Composer can make.

## 2026-09-23 — 0.6.1

### Added

- **Keyboard Shortcuts** in the Help menu (`Cmd ?`, or `Cmd /` without Shift): every key the app answers to, on one card over the window. Click outside it, press `Esc`, or press `Cmd ?` again to close.
- **Arrow keys** move between icons, and the grid scrolls to follow. `Return` edits the name, as in Finder.
- **`Esc`** closes the colour bar, then the search.
- **Copy and paste icons.** `Cmd C` copies the selected icons as picture and file, so they paste into Figma or Keynote as images and into Finder as files. `Cmd V` imports images from the clipboard. `Cmd A` selects every icon showing.
- **Copy colours:** a small copy button after the inspector's colour dots puts the hex codes on the clipboard, one per line. Also Edit › Copy Colours.

### Changed

- **Search opens in the strip under the toolbar**, where the colour bar is. With both open they sit side by side. The magnifier and the drop are toggle buttons that show when their filter is on.
- **Shortcuts follow Apple's standard ones** (Human Interface Guidelines › Keyboards). `Cmd I`, `Cmd E`, `Cmd O` and `Cmd P` mean Get Info, Use Selection for Find, Open and Print on the Mac, so: Import `Shift Cmd I` (as in Photos), Export `Shift Cmd E`, Open in Icon Composer `Cmd O`, Show in Finder `Shift Cmd R`, Copy Output Path `Opt Cmd C` (Finder's Copy as Pathname), Reset Crop `Opt Cmd R`, Find by Colour `Opt Cmd F`.
- Undo, Copy, Paste and Select All do the usual thing while you type in a field, and act on icons everywhere else. Redo works in fields again.
- Space, the arrows, Return and Esc leave sliders, the look picker, sheets and alerts alone.

## 2026-09-23 — 0.6.0

### Added

- **Search by colour.** The drop button in the toolbar (`Opt Cmd C`) opens a colour bar under it: one smooth slider, greys on the left for icons with no colour, then the colour circle. Dragging is a loose search — that colour and its neighbours, closest first. Blue finds 193 icons.
- **The icon's own colours in the inspector.** Up to five dots beside Save, look-alikes merged. Clicking one is an exact search: icons whose main colour is that one (62 for a clear blue). The bar shows "Exact"; touching the slider goes back to loose.
- **A thin footer line** under the grid: how many icons are showing on the left ("28 of 635 active icons"), what the app just did and the naming progress on the right.
- **View › Reload Library** (`Cmd R`).

### Changed

- **A calmer toolbar:** drop (colour), magnifier (search), plus (import). The search field only opens when the magnifier is pressed or on `Cmd F`, and folds back when cleared, on Escape, or when you pick an icon with it empty.
- The icon count and status messages left the toolbar's centre for the footer. The Refresh button is gone; the library reloads on its own and from View › Reload Library.
- Colours are measured once per icon in OKLab (a colour space where equal steps look equal) and cached in `~/Library/Caches/local.iconzzz/color-index.json`: 700 icons in about 6 seconds the first time, only changed icons after that.

## 2026-09-23 — 0.5.0

### Added

- **Non-destructive crop.** Every icon keeps an uncropped original in `originals/` and its own zoom, position and roundness in `icons.meta.json`. Save renders from the original each time, so nothing is baked in: the sliders keep their values after Save, reopening an icon brings its crop back, going back to no zoom restores the icon, and making the corners **less** round works (a corner pixel cut away at 0.30 is solid again at 0.12).
- **Icon › Start Over from Imported Original.** Crops from the file the icon was imported from, in `done/`, full frame — which brings back parts an older destructive save cut away. A draft until Save; selecting another icon drops it.

- `script/check-icon-json.py` checks `.icon` documents against the community `icon.json` schema from giginet/apple-icon-composer-skill (vendored, Apache-2.0), plus that every referenced asset exists. `--library` checks every document in `icon-composer/`. Both layouts iconzzz writes pass.

### Changed

- **The Mono row no longer jumps in.** Tinted · Clear · Clear Dark is always there, faded until Mono is on, so pressing Space into Mono moves nothing on the panel (measured: both rows at the same position in all three looks). Clicking a faded style switches to Mono in that style.
- **Mono looks right for split documents.** The plate layer now hides in `tinted` as well as `dark` — `tinted` is icon.json's name for Icon Composer's Mono, which drives both Tinted and Clear. Before, the whole original was tinted as one slab; now the subject stands on Icon Composer's own plate. Learned from peterpoliwoda/icon-composer-template and the giginet schema.
- New imports get their original as a hard link to the file in `done/`: no extra disk.
- Icons from before 0.5.0 get their original the first time they are saved: a copy of their current gallery image, taken just before the save overwrites it, so what is on screen does not change. No 900 MB copy up front.
- Reset Crop only resets the sliders; like every crop change it is kept by Save.
- `icons.meta.json` stores a full `crops` record per icon instead of a `roundness` override. Files written by 0.4 are read and converted; the old key is not written again.
- Renaming and trashing carry the original and the crop; Undo brings both back.

## 2026-09-23 — 0.4.0

### Added

- **Name the whole library** — **Icon › Name Library with Apple Intelligence…** looks at every icon. Machine-made names (`Img 1044`, `019 mj app vector var3 4d71db`, `ChatGPT Image …`, Midjourney exports) are replaced by what the artwork shows; names that carry a choice (`Vera Option 1`, `appAudit Minimal Option 5`, `akakika v1`, `mac os icon . github icon sitting on a shelf`) stay, because they record which project an icon was for. iconzzz's own app icon is exempt — the build script finds it by name. Stoppable, resumable, one `Cmd Z` puts every name back, and each run logs old → new in `backups/renames/`. Run on the live library: 479 renamed, 216 chosen names kept, 5 machine-made names left as they were because Apple Intelligence's safety filter would not describe the image.
- **Search** in the toolbar (`Cmd F`). Matches the name, every name an icon used to have, what Apple Intelligence sees in it, and the source file — so "blue curved" finds both Vera icons, and "Icon 15" still finds the icon now called Blue Curved V.
- **Metadata backups.** `icons.meta.json` is copied to `backups/metadata/` before it is overwritten: a rolling copy at most once a minute (newest 40), and a labelled checkpoint before every rename, trash or bulk run (newest 30), kept apart so a long run cannot push the "before" copy out.
- **Version and About.** `version.env` holds the version; the build number is the git commit count. **About iconzzz** shows the icon count, library path, whether Apple Intelligence and Icon Composer are usable, and the build.
- **Developer ID signing** with hardened runtime, so the signature stays the same across rebuilds, and a `notarize` mode in the build script.
- **Default / Dark / Mono**, as Icon Composer names its looks. `Space` steps through all three when an Icon Composer icon is selected and just flips Default and Dark for other icons; the View menu names the next look. Mono's versions — Tinted, Clear, Clear Dark — sit in a smaller second row, and Mono shows in the grid too. Replaces the Default / Tinted / Clear picker.
- **Tinted and clear styles** for Icon Composer icons — a Default / Tinted / Clear picker under the preview (light and dark still follow `Space`), and all six renditions exported as 1024 PNGs in `Renditions/`.
- **Subject and plate.** New Icon Composer documents lift the subject onto its own layer. Light mode shows the original artwork unchanged; in dark mode the plate hides and Icon Composer's fill takes over, so dark and tinted finally look different from light. Only used when Vision finds a real subject (5–85% of the icon); everything else stays one layer. Settings › Library › Icon Composer.

### Changed

- **Renaming moves files instead of re-rendering them.** Gallery image, output set (dark sizes included), export folder, Icon Composer document and every metadata key travel together; pixels are byte-identical afterwards and the modification date survives, so a renamed icon keeps its place in the grid. A failed move rolls the others back.
- Icon › Rename with Apple Intelligence uses the same move, and records the old name as a searchable alias.

### Fixed

- **Saving under another icon's name overwrote that icon.** The old save re-rendered straight into the existing folder. It now picks a free name (`Vera Option 1 2`) and says so.
- **Reloads could throw away unsaved metadata.** `reload()` re-read `icons.meta.json` from disk every time, so anything that triggered a reload mid-operation — the Icon Composer watcher firing on a moved `.icon`, for one — dropped changes that had not been written yet, and could leave metadata under names that no longer existed. It now re-reads only when the file changed outside the app. Caught in a rehearsal on a scratch library, before the real run.
- Four icons had output sets whose files still carried an older name (`Blue Butterfly 2` held `018 mj glass var2 7fedbf_*.png`), so their export failed with "Missing the 16px render". The files were renamed to match; logged in `backups/renames/output-repair.*.json`.
- **Icon Composer icons looked different in the preview.** The checkerboard that shows transparency was left unclipped behind them, so it showed through the corners and the glass rim; and four greyed-out sliders squeezed the preview about 30% smaller. They now show on the plain panel, the dead sliders and Reset Crop are hidden, both kinds of icon get the same space so the preview is the same size, and dragging no longer moves a preview that Save would ignore.
- The Icon Composer watcher re-rendered a document that had only been moved, bumping its date and sending it to the top of the grid. It now renders only when the document is newer than its renders.

## 2026-09-22

### Added

- **Icon Composer round trip.** **Icon › Open in Icon Composer** (`Shift Cmd I`) wraps the selected icon into `icon-composer/<name>.icon` and opens it. Save in Icon Composer and iconzzz re-renders it on the spot, light and dark, at all seven sizes — no refresh, no re-import. The grid and the crop preview then show whichever appearance the app is in, so the spacebar flips the artwork too, not just the chrome.
- Icons backed by a document export as the full set plus the `.icon` itself (what Xcode 26 and later want as the app-icon source) and an `AppIcon-Dark.icns` built from the dark renditions.
- Renaming an icon carries its `.icon` document with it; trashing one takes the document too, and Undo brings it back.
- **Apple Intelligence naming.** The on-device model looks at the artwork and names the icon from what it shows (`046 mj app d25719` -> `Golden Mask Figure`). Three ways in: imported icons are named automatically (Settings › Library › Naming, on by default, about a second per icon); the sparkles button beside the Name field fills the field without touching disk; **Icon › Rename with Apple Intelligence** (`Ctrl Cmd R`) renames the whole selection. Runs entirely on-device through FoundationModels — no image leaves the Mac — and falls back to the old file-name cleanup when Apple Intelligence is off or still downloading.
- `Cmd S` saves the crop, `Shift Cmd R` resets it, `Cmd I` imports, `Cmd Delete` trashes — all in the Icon and File menus.
- **View › Switch to Dark / Light** (`Opt Cmd L`) — the same toggle the spacebar does, now visible in the menu.

### Changed

- Default crop roundness is now Apple's icon-grid corner radius, `185.4 / 824 = 0.225` (was `220 / 824 = 0.267`). Verified by fitting the alpha masks of the macOS 27 system icons (Notes, Reminders, Maps, Music): body 0.80 of the canvas, best-fit continuous corner 0.218–0.221 of the body.
- Roundness is stored per icon in `icons.meta.json`. Changing it applies to that icon's save and to nothing else; the library default stays at Apple's value. The Round label shows a dot when an icon carries its own value.
- Menu bar merged: one **View** menu instead of two (SwiftUI's built-in near-empty one plus a custom one). Window tabbing is off, so Show Tab Bar / Show All Tabs and the Window-menu tab entries are gone. File lost New Window; Help lost its dead entry. Every icon action lives in the **Icon** menu, disabled when nothing is selected.
- Deployment target is macOS 26 (image attachments need 27 and are guarded).

### Removed

- The library search filter. The store filtered `visibleItems` on a `searchText` no view ever set — left over from the command palette that went in 2026-06. (Brought back properly in 0.4.0.)
- The root `.codex/environments/environment.toml`, whose Run action pointed at the root `script/` folder deleted in 2026-06.

### Fixed

- **The crop roundness no longer snaps back to default on save.** Saving reset the whole crop, roundness included, so a changed shape looked like it never took; selecting an icon did the same, so a saved roundness was never shown again. Pan and zoom still reset after a save — they are baked into the PNG — but roundness is not, so it stays.
- The renderer drew a **circular** corner while the preview drew a **continuous** one, so the exported PNG was never quite the shape on screen. Both are continuous now (verified: continuous fit error 0.0004 vs circular 0.0028 on a rendered icon).
- The spacebar light/dark toggle works in the installed app again; the typing guard is narrowed to editable field editors, so a space still types a space in the Name field.
- SwiftUI leaves a separator behind for every command group it emits, which gave File a double rule. Redundant separators are stripped before each menu is drawn.

## 2026-06-28

### Added

- Export the selected icon (`Cmd E`, Icon menu, or right-click) as a drop-in bundle: Xcode `AppIcon.appiconset` (+ `Contents.json`), macOS `AppIcon.iconset`, and a compiled `AppIcon.icns`. Exports go to `export/<name>/` (one folder per icon) and the path is copied to the clipboard; re-exporting overwrites that icon's folder.
- Icon actions (Export, Copy Path, Reveal, Mark Used, Move to Trash) are now visible buttons in the inspector under Save, not only in the right-click menu.
- `Space` toggles light/dark appearance (ignored while editing the Name field).
- `Cmd Z` undoes the last destructive change (restore from Trash, or revert a Used/Active toggle).
- Once an icon is exported, its action becomes **Copy Export Path** instead of a second export, until it's cropped again or renamed.

### Changed

- Renamed "Save Crop" to **Save**; it now also applies a Name-field change (renaming the icon's files) in the same step, and cleans up the old name's files.
- Auto-rename is now applied automatically on import only; the manual "Auto Rename" command/shortcut was removed (rename via the Name field + Save).

### Fixed

- Move Icon to Trash now also trashes the icon's `export/<name>/` folder (if any) so no stale export is left behind; the original in `done/` is still kept. Undo restores it too.
- Newly imported icons (especially batch imports) were alphabetized into the middle of the grid and hard to find. The grid now sorts active-first then newest-first, so fresh imports and recently-saved icons appear at the top.
- Crop export Y-axis was inverted: dragging an icon down in the preview saved it shifted up (Core Graphics bottom-left origin vs. SwiftUI top-left). Vertical crops now save where you place them.
- Preview "jumped" after Save Crop: the offset stayed active and was re-applied on top of the now-baked-in crop. Crop state resets to default after a successful save.
- App now retries loading the library when it becomes active if the first load was empty (e.g. the macOS Documents-access prompt was still pending), so granting access no longer leaves an empty grid.

### Changed

- Installed to `/Applications/iconzzz.app`; build script gained an `install` mode and embeds the library root via `LSEnvironment.ICON_CROPPER_ROOT` so the Finder-launched app finds its data.
- Menu bar cleaned up: a single **Icon** menu for actions and a standard **View** menu (replacing the confusing `Icon`/`Icons` pair).
- Library filter (Active/All/Used) moved into the View menu (`Cmd 1`/`Cmd 2`/`Cmd 3`); the sidebar was removed and the grid now fills the window.

### Removed

- The grid right-click context menu — all its actions now live as visible buttons in the inspector under Save (and in the Icon menu).
- The legacy Electron app entirely (`app.js`, `processor.js`, `index.js`, `imagemagick.js`, `desktop/`, `public/`, `package.json`, `package-lock.json`) and the stale root `script/`.
- Command palette, virtual folders, and favorites from the SwiftUI app, plus the now-dead notification wiring and `uniqued()` helper. The Swift app dropped from ~2,200 to ~1,400 lines.
- Housekeeping: orphaned Electron-era `assets/app-icon.png`, and stale `.gitignore` entries (node_modules, build/, release/, Playwright, screenshots).

## 2026-06-10

### Added

- Native SwiftUI app bundle named `iconzzz`.
- Bundle icon generation from `output/icon app v3 1024x1024 5c2936`.
- Responsive grid sizing with `Cmd +`, `Cmd -`, and `Cmd 0`.
- Folder creation from the sidebar and command palette.
- Multi-select icon dragging into folders.
- Drag-to-folder support for icons.
- Stronger folder drop-target highlighting during drag operations.
- Folder symbol selection from the rename sheet.
- Context menu actions for folders and icons.
- Native Settings window for library paths and appearance.

### Changed

- Native SwiftUI app is now the primary run target.
- Toolbar chrome was simplified by removing the visible title and divider line.
- Secondary actions moved toward right-click menus and Cmd-K.
- Adding or dropping icons into a folder now keeps the current collection view open.
- Project docs were reorganized around the native app.

### Fixed

- Settings crash caused by missing `IconLibraryStore` environment injection.
- Command palette visual noise and oversized default list styling.
- Drag implementation changed from SwiftUI transferable drag to explicit pasteboard-backed drag/drop.
- Save Crop now uses shared crop state so the inspector button and Cmd-K command both save reliably.
- Save Crop refreshes local thumbnail/preview images from disk after overwriting crop files.
- Save Crop now renders from the same collection image shown in the crop preview instead of a different original source file.
- Crop preview and export now use aspect-fill by default so icons fill the square without extra manual zoom.

### Removed

- Generated build artifacts and local test captures from the project folder.
- Stale app-local screenshots that should live in the workspace screenshots folder.
