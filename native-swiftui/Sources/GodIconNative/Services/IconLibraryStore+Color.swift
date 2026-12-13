import Foundation

extension IconLibraryStore {

    /// Brings every icon's colour profile up to date. Only icons that are new
    /// or changed since the cache was written are analysed, off the main
    /// thread; the rest come straight from the cache.
    func refreshColorIndex() {
        // The 256 px file of the icon set is plenty for a 48×48 analysis and
        // decodes far faster than the 1024 gallery image.
        let wanted = items.map { item in
            (id: item.id, url: item.gridImageURL(pixels: 256, isDark: false), revision: item.imageRevision)
        }
        let key = wanted.map { "\($0.id)\u{1F}\($0.revision)" }
        if key == colorIndexDoneKey { return }
        if key == colorIndexRunningKey, colorIndexTask != nil { return }
        colorIndexTask?.cancel()
        colorIndexRunningKey = key
        colorIndexTask = Task { [weak self] in
            let profiles = await Task.detached(priority: .utility) { () -> [String: [ColorSwatch]] in
                var cache = ColorIndex.loadCache()
                var result: [String: [ColorSwatch]] = [:]
                var missing: [(id: String, url: URL, revision: String)] = []
                for icon in wanted {
                    if let entry = cache[icon.id], entry.revision == icon.revision {
                        result[icon.id] = entry.swatches
                    } else {
                        missing.append(icon)
                    }
                }
                // New or changed icons, measured on every core at once: the
                // first run over 700 icons drops from about 9 s to 2.
                var changed = !missing.isEmpty
                if changed {
                    let urls = missing.map(\.url)
                    let measured = SwatchResults(count: urls.count)
                    DispatchQueue.concurrentPerform(iterations: urls.count) { index in
                        measured.set(index, ColorIndex.analyse(urls[index]))
                    }
                    for (index, icon) in missing.enumerated() {
                        let swatches = measured.get(index)
                        cache[icon.id] = .init(revision: icon.revision, swatches: swatches)
                        result[icon.id] = swatches
                    }
                }
                // Forget icons that are gone, so the cache doesn't grow forever.
                let live = Set(wanted.map(\.id))
                if cache.keys.contains(where: { !live.contains($0) }) {
                    cache = cache.filter { live.contains($0.key) }
                    changed = true
                }
                if changed { ColorIndex.saveCache(cache) }
                return result
            }.value
            guard let self, !Task.isCancelled else { return }
            self.colorIndexDoneKey = key
            self.colorIndexRunningKey = nil
            self.colorIndexTask = nil
            // Publishing the same profiles again would redraw every tile.
            guard profiles != self.colorProfiles else { return }
            self.colorProfiles = profiles
        }
    }

    /// Search for icons whose main colour is exactly this swatch — what a click
    /// on a colour in the inspector does.
    func searchExactly(_ swatch: ColorSwatch) {
        colorQuery = .precise(swatch)
    }
}

/// One slot per icon, filled from several threads at once.
private final class SwatchResults: @unchecked Sendable {
    private var slots: [[ColorSwatch]]
    private let lock = NSLock()

    init(count: Int) { slots = Array(repeating: [], count: count) }

    func set(_ index: Int, _ swatches: [ColorSwatch]) {
        lock.withLock { slots[index] = swatches }
    }

    func get(_ index: Int) -> [ColorSwatch] {
        lock.withLock { slots[index] }
    }
}
