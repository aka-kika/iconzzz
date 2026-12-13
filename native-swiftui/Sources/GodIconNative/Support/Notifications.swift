import Foundation

extension Notification.Name {
    private static func name(_ suffix: String) -> Notification.Name {
        Notification.Name("GodIconNative.\(suffix)")
    }

    static let revealSelectedIcon = name("revealSelectedIcon")
    static let copySelectedIconPath = name("copySelectedIconPath")
    static let exportSelectedIcon = name("exportSelectedIcon")
    static let toggleAppearance = name("toggleAppearance")
    static let undoLastAction = name("undoLastAction")
    static let importImages = name("importImages")
    static let saveSelectedCrop = name("saveSelectedCrop")
    static let removeBackground = name("removeBackground")
    static let resetSelectedCrop = name("resetSelectedCrop")
    static let suggestSelectedName = name("suggestSelectedName")
    static let renameSelectedWithAI = name("renameSelectedWithAI")
    static let trashSelectedIcon = name("trashSelectedIcon")
    static let openInIconComposer = name("openInIconComposer")
    static let nameLibraryWithAI = name("nameLibraryWithAI")
    static let tagLibraryWithAI = name("tagLibraryWithAI")
    static let focusSearch = name("focusSearch")
    static let startOverFromOriginal = name("startOverFromOriginal")
    static let toggleInspector = name("toggleInspector")
    static let showWhatsNew = name("showWhatsNew")
    /// `object`: optional `[String]` of icon ids for the new collection.
    static let newCollection = name("newCollection")
    /// Asks for a tag for icons. `object`: optional `[String]` of icon ids;
    /// without it, the selection.
    static let addTag = name("addTag")
    static let renameCurrentCollection = name("renameCurrentCollection")
    /// ContentView → InspectorView, only while the inspector is showing.
    static let inspectorSave = name("inspectorSave")
    static let focusNameField = name("focusNameField")
    static let editName = name("editName")
    static let showShortcuts = name("showShortcuts")
    static let copySelectedColors = name("copySelectedColors")
}
