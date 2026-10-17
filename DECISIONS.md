# Decisions

## The Window Follows Apple's Layout (0.8.0)

Sidebar, content, inspector, system toolbar — the frame every Mac app has, so nothing about the window needs learning. The icons are the content; Apple's rules for everything around them. Choices inside that:

- **Default / Dark / Mono is in the toolbar,** not the sidebar or inspector: it changes how every icon looks, not which icons show — a view control, like Finder's view switcher.
- **Search is in the sidebar,** because a search field in a customizable toolbar crashes AppKit when Customize Toolbar opens.
- **⌘1/2/3 keep their old meanings** (Active, All, Used), so the sidebar lists Active first: the rows read in shortcut order and her muscle memory stays.
- **Collections hold ids, not icons,** in the same metadata file the backups already cover. An icon in several collections is one icon; deleting a collection is always safe.
- **Inside a collection ⌘⌫ removes from the collection**, as in Photos' albums; trashing from there needs ⌥⌘⌫ or the inspector, so a habit can't trash an icon by accident.

## Native SwiftUI Is The Only App

The project builds and runs `iconzzz` from `native-swiftui/`.

The legacy Electron implementation (`app.js`, `processor.js`, `desktop/`, `public/`, etc.) was removed in 2026-06 — it duplicated the whole app and was no longer used. There is now a single native macOS surface, with zero external dependencies.

## Keep The Existing Library Format

The native app reads the current folders directly:

- `collection/`
- `output/`
- `done/`
- `input/`
- `icons.meta.json`

This avoids migration risk and keeps existing generated assets usable. `icons.meta.json` tracks names, sources, used/active state, and per-icon roundness; the old `favorites`/`folders` keys are ignored on load and dropped on the next metadata write. Every key decodes leniently, so a file written by an older build still loads.

## App Icon Source

The app icon is the Icon Composer document `native-swiftui/Resources/AppIcon.icon` (the Grid, since 0.7.0). The build compiles it with `actool` into `Assets.car` and `AppIcon.icns`, so the Dock gets the real Liquid Glass icon in Default, Dark and Tinted. Edit it in Icon Composer and rebuild. The old icon (`output/icon app v3 1024x1024 5c2936`) stays in the library and is never renamed by the library run.

## Destructive Actions Use Trash

Deleting an icon moves generated files to macOS Trash and removes metadata references.

## Scope: Crop + Library, Nothing More

The app was deliberately stripped back to its core value — crop an image into a macOS icon set and browse the resulting library. The command palette, virtual folders, and favorites were removed in 2026-06 because the real data barely used them and they added a large parallel surface. The remaining organization is the used/active distinction, which the data actually used.

## Menus, Not A Sidebar (superseded in 0.8.0)

Replaced by "The Window Follows Apple's Layout" above: the library's views and collections now sit in a sidebar, and ⌘1/2/3 pick its rows. The one-View-menu part below still holds.

Browsing and cropping are the focus. The library filter (Active/All/Used) lives in the **View** menu (`Cmd 1`/`Cmd 2`/`Cmd 3`) and every icon command lives in the **Icon** menu, so the window itself is just the grid and inspector.

There is one **View** menu, not two. SwiftUI adds its own, so the app's items go into it with `CommandGroup` rather than a second `CommandMenu`, and window tabbing is off — one library, one window, no tab entries cluttering View and Window.

## Roundness Belongs To The Icon, Not The Library

The default is Apple's icon-grid corner radius, `185.4 / 824 = 0.225`, verified by fitting the alpha masks of the macOS 27 system icons rather than trusting a remembered number.

A changed roundness is stored per icon and applies to that icon's save only. The library default never moves. (Since 0.5.0 roundness is part of each icon's full crop — see Non-Destructive Crop.)

Both the preview and the renderer draw a **continuous** corner. They disagreed before — the preview drew a squircle and the export drew a circular corner — so the saved file was never quite the shape on screen.

## Naming Runs On-Device

Icon naming uses Apple Intelligence through FoundationModels with an image attachment. No image leaves the Mac, there is no API key, and there is no network dependency.

It degrades rather than fails: when Apple Intelligence is off, still downloading, or the Mac has no vision-capable model, the app says which and falls back to the old file-name cleanup. That fallback is why the deterministic rename code stays.

## Icon Composer Owns Its Icons

An icon with an `icon-composer/<name>.icon` document is rendered by `ictool`, not by the crop renderer. Crop controls are disabled for it and **Save** re-renders from the document.

This is not a preference. The crop renderer clears the output folder and re-masks the artwork, which would both wipe the dark renditions and mask an already-masked render.

Rendering uses the `ictool` bundled inside Icon Composer.app. The copy in `/usr/bin` is an older build that rejects `--export-image`, so it is deliberately not used as a fallback. That makes the feature dependent on a tool Apple does not document; if it moves, this feature breaks and nothing else does.

## Only Machine-Made Names Get Replaced

Bulk naming replaces a name only when nothing a person chose survives stripping the generator noise — camera-roll numbers, Midjourney job names, ChatGPT/Gemini export stamps, size stamps, hashes. "Vera Option 1" and "mac os icon . github icon sitting on a shelf" look messy but record which project an icon was made for; a description of the artwork ("Blue Curved Letter") would erase that. Those keep their names and get the description as a searchable extra.

The classifier is a word list plus a few patterns (`RenameSuggestionService.isMachineGenerated`), prototyped in Python against all 701 real names and checked to match exactly after the port.

## Renaming Moves, It Never Re-Renders

A rename is a set of file moves plus metadata key moves. Re-rendering would change nothing visible but would bump every file's date, and the grid sorts newest first — a 485-icon run would have reshuffled the whole library into rename order.

## The App's Metadata Is The Truth While It Runs

`reload()` re-reads `icons.meta.json` only if something outside the app changed it. Operations that move files save metadata straight after each move. Before this, a reload triggered mid-operation could discard unsaved changes and leave keys under names that no longer existed.

## Split Layers Only When Vision Is Believable

Vision's subject lifting fails often on icon art: of 11 real icons, 5 found no subject and 3 lifted the whole plate. So a split is used only when the subject covers 5–85% of the icon, and the plate layer is always the full original artwork — light mode is never worse than before the split.

The plate hides in `dark` and in `tinted`. icon.json has four appearance names — `base`, `light`, `dark`, `tinted` — and `tinted` is Icon Composer's Mono, which renders both Tinted and Clear. There is no `mono` key; a document using one fails the schema.

## Signing Identity

The build signs with the Developer ID Application identity on this Mac and falls back to ad-hoc when there is none. The two usable certificates expire 2027-02-01; a third, valid to 2031, has no private key on this Mac and cannot sign. Notarization reads credentials from a notarytool keychain profile that is created by hand — the build script never handles the password.

## Colour Search: Loose From The Slider, Exact From The Icon

The slider is always loose — a colour and its neighbours, closest first — because dragging is exploring. Exact only starts from a colour dot in the inspector, where the colour is picked from a real icon rather than guessed on a bar. Loose looks at every colour in an icon; exact only at its main accent, so a blue slider finds 193 icons and a clear blue dot 62.

Colours are compared in OKLab/OKLCH, where equal distances look equally different; in plain RGB, blue-to-purple and green-to-yellow would need different tolerances. Greys get their own zone at the start of the slider, since a grey has no hue to sit on the circle.

## The Library Folder Is A Setting, Switched By Restart

The library used to be wherever the build said. For any Mac but this one that is nowhere, so the folder is now a saved setting with a first-launch default (`~/Pictures/iconzzz` — icons are pictures). Switching restarts the app rather than swapping the store's folders live: every path in the store derives from the root, and a restart guarantees nothing old is still open. Switching never moves files; an empty folder becomes a new library.

## Shortcuts Follow The Mac's Own

Where Apple's guidelines give a key a meaning, iconzzz uses it for that or not at all: `Cmd I` is Get Info, `Cmd E` Use Selection for Find, `Cmd P` Print, `Cmd O` Open, `Cmd ?` Help. So Import took Photos' `Shift Cmd I`, Copy Path took Finder's `Opt Cmd C`, Open in Icon Composer took `Cmd O` (it is an Open), and `Cmd ?` opens the shortcut list — the help this app has. `Cmd C` / `Cmd V` / `Cmd A` act on icons the way they act on files in Finder.

## Non-Destructive Crop

Save renders from an uncropped original with the icon's stored crop, never from the previous result. The gallery image is output, not source.

Where the original comes from is the delicate part:

- **New imports:** the imported file in `done/`, hard-linked into `originals/`. No extra disk, and `done/` files are never modified.
- **Icons from before 0.5.0:** their current gallery image, copied the first time they are saved, just before that save overwrites it. Using the `done/` file instead would have changed what 700 existing icons look like — their crops were never recorded. Copying all 700 up front would have cost about 900 MB for icons that may never be touched again.
- **Start Over from Imported Original** is the explicit way back to the `done/` file for an old icon. It is a draft until Save, because switching the original without saving would leave the stored crop pointing at the wrong picture.

Reset Crop became a draft too, for the same reason: nothing about a crop is final until Save.
