import AppIntents
import SwiftUI
import WidgetKit

struct VocabWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: VocabWidgetEntry

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                SmallHomeWidgetView(entry: entry)
            case .systemMedium:
                MediumHomeWidgetView(entry: entry)
            case .accessoryRectangular:
                LockScreenRectangularView(entry: entry)
            case .accessoryInline:
                LockScreenInlineView(entry: entry)
            default:
                SmallHomeWidgetView(entry: entry)
            }
        }
        .applyWidgetBackground(family: family, theme: entry.settings.theme)
    }
}

// MARK: - 2x2 Home Screen Widget (systemSmall)

private struct SmallHomeWidgetView: View {
    let entry: VocabWidgetEntry
    private var theme: WidgetTheme { entry.settings.theme }
    private var word: VocabWord { entry.word }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 6) {
                Text(word.level.rawValue)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(word.level.badgeColor.opacity(0.92))
                    .clipShape(Capsule())

                Spacer(minLength: 4)

                if #available(iOS 17.0, *) {
                    Button(intent: NextVocabIntent()) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(theme.wordColor.opacity(0.9))
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(theme == .pureLight ? 0.72 : 0.14))
                            .clipShape(Circle())
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer(minLength: 1)

            VStack(alignment: .leading, spacing: 2) {
                Text(word.word)
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundColor(theme.wordColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)

                HStack(spacing: 4) {
                    if !word.partOfSpeech.isEmpty {
                        Text("(\(word.partOfSpeech))")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(theme.secondaryTextColor)
                    }
                    if entry.settings.showPhonetic && !word.phonetic.isEmpty {
                        Text(word.phonetic)
                            .font(.system(size: 10, weight: .regular))
                            .foregroundColor(theme.secondaryTextColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                }
            }

            Text(word.meaning)
                .font(.system(size: 13.5, weight: .bold))
                .foregroundColor(theme.meaningColor)
                .lineLimit(2)
                .minimumScaleFactor(0.8)

            if entry.settings.showDetail && !word.detail.isEmpty {
                Text(word.detail)
                    .font(.system(size: 10.5, weight: .regular))
                    .foregroundColor(theme.detailColor)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(URL(string: "vocabwidget://word/\(word.id.uuidString)"))
    }
}

// MARK: - 2x4 Home Screen Widget (systemMedium)

private struct MediumHomeWidgetView: View {
    let entry: VocabWidgetEntry
    private var theme: WidgetTheme { entry.settings.theme }
    private var word: VocabWord { entry.word }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 8) {
                Text(word.level.rawValue)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(word.level.badgeColor.opacity(0.92))
                    .clipShape(Capsule())

                if entry.settings.showPhonetic && !word.phonetic.isEmpty {
                    Text(word.phonetic)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundColor(theme.secondaryTextColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                Spacer(minLength: 6)

                if #available(iOS 17.0, *) {
                    HStack(spacing: 8) {
                        Button(intent: ToggleFavoriteVocabIntent(wordID: word.id)) {
                            Image(systemName: word.isFavorite ? "star.fill" : "star")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(word.isFavorite ? Color.yellow : theme.secondaryTextColor)
                                .frame(width: 34, height: 34)
                                .background(Color.white.opacity(theme == .pureLight ? 0.72 : 0.12))
                                .clipShape(Circle())
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Button(intent: NextVocabIntent()) {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 12, weight: .bold))
                                Text("Đổi từ")
                                    .font(.system(size: 12, weight: .bold))
                            }
                            .foregroundColor(theme.wordColor)
                            .padding(.horizontal, 12)
                            .frame(height: 34)
                            .background(Color.white.opacity(theme == .pureLight ? 0.75 : 0.16))
                            .clipShape(Capsule())
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(word.word)
                    .font(.system(size: 23, weight: .bold, design: .rounded))
                    .foregroundColor(theme.wordColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                if !word.partOfSpeech.isEmpty {
                    Text("(\(word.partOfSpeech))")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(theme.secondaryTextColor)
                }
            }

            Text(word.meaning)
                .font(.system(size: 15.5, weight: .bold))
                .foregroundColor(theme.meaningColor)
                .lineLimit(1)
                .minimumScaleFactor(0.85)

            if entry.settings.showDetail && !word.detail.isEmpty {
                Text(word.detail)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundColor(theme.detailColor)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(URL(string: "vocabwidget://word/\(word.id.uuidString)"))
    }
}

// MARK: - Lock Screen Rectangular Widget

private struct LockScreenRectangularView: View {
    let entry: VocabWidgetEntry
    private var word: VocabWord { entry.word }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(word.formattedHeadword)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(word.meaning)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .widgetAccentable()

            if entry.settings.showDetail && !word.detail.isEmpty {
                Text(word.detail)
                    .font(.system(size: 11, weight: .regular))
                    .opacity(0.85)
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(URL(string: "vocabwidget://word/\(word.id.uuidString)"))
    }
}

// MARK: - Lock Screen Inline Widget (Above Clock)

private struct LockScreenInlineView: View {
    let entry: VocabWidgetEntry
    private var word: VocabWord { entry.word }

    var body: some View {
        Text("\(word.formattedHeadword) · \(word.meaning)")
            .lineLimit(1)
            .widgetURL(URL(string: "vocabwidget://word/\(word.id.uuidString)"))
    }
}

// MARK: - iOS 16 & iOS 17+ Background Compatibility

private extension View {
    @ViewBuilder
    func applyWidgetBackground(family: WidgetFamily, theme: WidgetTheme) -> some View {
        let isLockScreen = (family == .accessoryRectangular || family == .accessoryInline || family == .accessoryCircular)

        if #available(iOS 17.0, *) {
            if isLockScreen {
                self.containerBackground(for: .widget) {
                    Color.clear
                }
            } else {
                self.containerBackground(for: .widget) {
                    LinearGradient(
                        colors: theme.backgroundGradient,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
        } else {
            if isLockScreen {
                self
            } else {
                self
                    .padding(14)
                    .background(
                        LinearGradient(
                            colors: theme.backgroundGradient,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
        }
    }
}
