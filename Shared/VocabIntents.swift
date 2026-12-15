import AppIntents
import Foundation
import WidgetKit

/// Advances the displayed widget word immediately with zero network blocking
/// so tapping "Đổi từ" on the Home Screen widget responds instantaneously.
public struct NextVocabIntent: AppIntent {
    public static var title: LocalizedStringResource = "Đổi từ vựng tiếp theo"
    public static var description = IntentDescription("Chuyển sang từ vựng tiếp theo trên Widget Màn hình chính và Màn hình khoá.")
    public static var openAppWhenRun: Bool = false

    public init() {}

    public func perform() async throws -> some IntentResult {
        VocabStorage.shared.markLocalWidgetInteraction()
        _ = VocabStorage.shared.advanceToNextWord(reloadWidget: false)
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
            VocabStorage.shared.markLocalWidgetInteraction()
            VocabStorage.shared.toggleFavorite(wordID: uuid, reloadWidget: false)
        }
        return .result()
    }
}
