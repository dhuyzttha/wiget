import Foundation
import SwiftUI

public enum CEFRLevel: String, Codable, CaseIterable, Identifiable, Hashable {
    case b1 = "B1"
    case b2 = "B2"
    case c1 = "C1"
    case c2 = "C2"
    case custom = "Tự nhập"

    public var id: String { rawValue }

    public var displayTitle: String {
        switch self {
        case .b1: return "B1 · Trung cấp"
        case .b2: return "B2 · Trên trung cấp"
        case .c1: return "C1 · Cao cấp"
        case .c2: return "C2 · Thành thạo"
        case .custom: return "Tự nhập"
        }
    }

    public var badgeColor: Color {
        switch self {
        case .b1: return Color(red: 0.20, green: 0.72, blue: 0.56)
        case .b2: return Color(red: 0.25, green: 0.58, blue: 0.96)
        case .c1: return Color(red: 0.68, green: 0.42, blue: 0.96)
        case .c2: return Color(red: 0.96, green: 0.76, blue: 0.22)
        case .custom: return Color(red: 0.95, green: 0.52, blue: 0.32)
        }
    }

    public static var onlineLevels: [CEFRLevel] {
        [.b1, .b2, .c1, .c2]
    }
}

public struct VocabWord: Codable, Identifiable, Equatable, Hashable {
    public var id: UUID
    public var word: String
    public var partOfSpeech: String
    public var meaning: String
    public var detail: String
    public var phonetic: String
    public var level: CEFRLevel
    public var isFavorite: Bool
    public var isMastered: Bool
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        word: String,
        partOfSpeech: String = "",
        meaning: String,
        detail: String = "",
        phonetic: String = "",
        level: CEFRLevel = .custom,
        isFavorite: Bool = false,
        isMastered: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.word = word.trimmingCharacters(in: .whitespacesAndNewlines)
        self.partOfSpeech = partOfSpeech.trimmingCharacters(in: .whitespacesAndNewlines)
        self.meaning = meaning.trimmingCharacters(in: .whitespacesAndNewlines)
        self.detail = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        self.phonetic = phonetic.trimmingCharacters(in: .whitespacesAndNewlines)
        self.level = level
        self.isFavorite = isFavorite
        self.isMastered = isMastered
        self.createdAt = createdAt
    }

    public var formattedHeadword: String {
        if partOfSpeech.isEmpty {
            return word
        }
        let cleaned = partOfSpeech
            .trimmingCharacters(in: CharacterSet(charactersIn: "() "))
        return "\(word) (\(cleaned))"
    }

    public var normalizedKey: String {
        word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

public enum RotationInterval: Int, Codable, CaseIterable, Identifiable {
    case min5 = 5
    case min15 = 15
    case min30 = 30
    case hour1 = 60
    case hour2 = 120
    case hour4 = 240
    case hour6 = 360
    case hour12 = 720
    case day1 = 1440

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .min5: return "5 phút"
        case .min15: return "15 phút"
        case .min30: return "30 phút"
        case .hour1: return "1 giờ"
        case .hour2: return "2 giờ"
        case .hour4: return "4 giờ"
        case .hour6: return "6 giờ"
        case .hour12: return "12 giờ"
        case .day1: return "Mỗi ngày (24h)"
        }
    }
}

public enum RotationOrder: String, Codable, CaseIterable, Identifiable {
    case random = "random"
    case sequential = "sequential"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .random: return "Ngẫu nhiên"
        case .sequential: return "Tuần tự"
        }
    }
}

public enum WidgetFilterMode: String, Codable, CaseIterable, Identifiable {
    case unmastered = "unmastered"
    case all = "all"
    case favorites = "favorites"
    case b1 = "B1"
    case b2 = "B2"
    case c1 = "C1"
    case c2 = "C2"
    case custom = "Tự nhập"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .unmastered: return "Từ chưa thuộc"
        case .all: return "Tất cả từ"
        case .favorites: return "Chỉ từ yêu thích"
        case .b1: return "Chỉ cấp độ B1"
        case .b2: return "Chỉ cấp độ B2"
        case .c1: return "Chỉ cấp độ C1"
        case .c2: return "Chỉ cấp độ C2"
        case .custom: return "Chỉ từ tự nhập"
        }
    }
}

public enum WidgetTheme: String, Codable, CaseIterable, Identifiable {
    case midnightGold = "midnightGold"
    case slateGlass = "slateGlass"
    case oceanBlue = "oceanBlue"
    case emeraldDark = "emeraldDark"
    case pureLight = "pureLight"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .midnightGold: return "Đêm vàng (Mặc định)"
        case .slateGlass: return "Xám kính iOS"
        case .oceanBlue: return "Xanh đại dương"
        case .emeraldDark: return "Xanh lục bảo"
        case .pureLight: return "Sáng tối giản"
        }
    }

    public var backgroundGradient: [Color] {
        switch self {
        case .midnightGold:
            return [Color(red: 0.06, green: 0.08, blue: 0.14), Color(red: 0.11, green: 0.14, blue: 0.24)]
        case .slateGlass:
            return [Color(red: 0.14, green: 0.15, blue: 0.18), Color(red: 0.20, green: 0.22, blue: 0.27)]
        case .oceanBlue:
            return [Color(red: 0.05, green: 0.14, blue: 0.27), Color(red: 0.08, green: 0.26, blue: 0.44)]
        case .emeraldDark:
            return [Color(red: 0.05, green: 0.18, blue: 0.16), Color(red: 0.07, green: 0.28, blue: 0.24)]
        case .pureLight:
            return [Color(red: 0.97, green: 0.97, blue: 0.98), Color(red: 0.92, green: 0.93, blue: 0.96)]
        }
    }

    public var wordColor: Color {
        self == .pureLight ? Color(red: 0.08, green: 0.10, blue: 0.16) : .white
    }

    public var meaningColor: Color {
        switch self {
        case .midnightGold:
            return Color(red: 0.98, green: 0.80, blue: 0.24)
        case .slateGlass:
            return Color(red: 0.52, green: 0.82, blue: 1.0)
        case .oceanBlue:
            return Color(red: 0.48, green: 0.88, blue: 0.98)
        case .emeraldDark:
            return Color(red: 0.44, green: 0.95, blue: 0.72)
        case .pureLight:
            return Color(red: 0.80, green: 0.48, blue: 0.04)
        }
    }

    public var detailColor: Color {
        self == .pureLight
            ? Color(red: 0.28, green: 0.31, blue: 0.38)
            : Color.white.opacity(0.82)
    }

    public var secondaryTextColor: Color {
        self == .pureLight
            ? Color(red: 0.45, green: 0.48, blue: 0.55)
            : Color.white.opacity(0.58)
    }
}

public struct WidgetSettings: Codable, Equatable {
    public var intervalMinutes: Int
    public var rotationOrder: RotationOrder
    public var filterMode: WidgetFilterMode
    public var theme: WidgetTheme
    public var rotateOnAppOpen: Bool
    public var showPhonetic: Bool
    public var showDetail: Bool
    public var currentWordID: UUID?
    public var manualSeed: Int
    public var lastRotatedAt: Date

    public init(
        intervalMinutes: Int = RotationInterval.min30.rawValue,
        rotationOrder: RotationOrder = .random,
        filterMode: WidgetFilterMode = .unmastered,
        theme: WidgetTheme = .midnightGold,
        rotateOnAppOpen: Bool = false,
        showPhonetic: Bool = true,
        showDetail: Bool = true,
        currentWordID: UUID? = nil,
        manualSeed: Int = 0,
        lastRotatedAt: Date = Date()
    ) {
        self.intervalMinutes = intervalMinutes
        self.rotationOrder = rotationOrder
        self.filterMode = filterMode
        self.theme = theme
        self.rotateOnAppOpen = rotateOnAppOpen
        self.showPhonetic = showPhonetic
        self.showDetail = showDetail
        self.currentWordID = currentWordID
        self.manualSeed = manualSeed
        self.lastRotatedAt = lastRotatedAt
    }

    public var rotationInterval: RotationInterval {
        get { RotationInterval(rawValue: intervalMinutes) ?? .min30 }
        set { intervalMinutes = newValue.rawValue }
    }
}

public struct BundledVocabRecord: Codable {
    public let word: String
    public let partOfSpeech: String
    public let phonetic: String
    public let meaning: String
    public let detail: String
    public let level: String
}
