import AppIntents
import Foundation
import WidgetKit

/// Advances the displayed widget word immediately.
/// Works on iOS 17+ interactive Home Screen widgets and inside the Apple Shortcuts app.
public struct NextVocabIntent: AppIntent {
    public static var title: LocalizedStringResource = "Đổi từ vựng tiếp theo"
    public static var description = IntentDescription("Chuyển sang từ vựng tiếp theo trên Widget Màn hình chính và Màn hình khoá.")
    public static var openAppWhenRun: Bool = false

    public init() {}

    public func perform() async throws -> some IntentResult {
        let storage = VocabStorage.shared
        _ = storage.advanceToNextWord()
        if !storage.hasLocalSharedChannel {
            let settings = storage.loadSettings()
            let pool = storage.filteredWords(from: storage.loadWords(), settings: settings)
            _ = await CloudWidgetSync.shared.pushSnapshot(settings: settings, activeWords: pool)
        }
        return .result()
    }
}

public struct ToggleFavoriteVocabIntent: AppIntent {
    public static var title: LocalizedStringResource = "Yêu thích từ hiện tại"
    public static var description = IntentDescription("Đánh dấu hoặc bỏ đánh dấu yêu thích cho từ vựng trên Widget.")
    public static var openAppWhenRun: Bool = false

    @Parameter(title: "Word ID")
    public var wordIDString: String

    public init() {}

    public init(wordID: UUID) {
        self.wordIDString = wordID.uuidString
    }

    public func perform() async throws -> some IntentResult {
        if let uuid = UUID(uuidString: wordIDString) {
            let storage = VocabStorage.shared
            storage.toggleFavorite(wordID: uuid)
            if !storage.hasLocalSharedChannel {
                let settings = storage.loadSettings()
                let pool = storage.filteredWords(from: storage.loadWords(), settings: settings)
                _ = await CloudWidgetSync.shared.pushSnapshot(settings: settings, activeWords: pool)
            }
        }
        return .result()
    }
}
