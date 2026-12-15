import SwiftUI

struct VocabListView: View {
    @EnvironmentObject private var store: VocabStore
    var onOpenAdd: () -> Void

    @State private var searchText: String = ""
    @State private var selectedFilter: ListFilter = .all
    @State private var selectedWord: VocabWord?

    enum ListFilter: String, CaseIterable, Identifiable {
        case all = "Tất cả"
        case unmastered = "Chưa thuộc"
        case favorites = "Yêu thích"
        case b1 = "Cấp độ B1"
        case b2 = "Cấp độ B2"
        case c1 = "Cấp độ C1"
        case c2 = "Cấp độ C2"
        case custom = "Tự nhập"

        var id: String { rawValue }
    }

    private var filteredWords: [VocabWord] {
        store.words.filter { word in
            let matchesFilter: Bool
            switch selectedFilter {
            case .all: matchesFilter = true
            case .unmastered: matchesFilter = !word.isMastered
            case .favorites: matchesFilter = word.isFavorite
            case .b1: matchesFilter = word.level == .b1
            case .b2: matchesFilter = word.level == .b2
            case .c1: matchesFilter = word.level == .c1
            case .c2: matchesFilter = word.level == .c2
            case .custom: matchesFilter = word.level == .custom
            }

            guard matchesFilter else { return false }

            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if query.isEmpty { return true }
            return word.word.lowercased().contains(query)
                || word.meaning.lowercased().contains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                // Clean Hero Preview of the Active Widget Word
                Section {
                    CleanWidgetHeroCard(
                        word: store.currentWidgetWord,
                        settings: store.settings,
                        onSpeak: { store.speak(store.currentWidgetWord.word) },
                        onNext: { store.nextWordNow() }
                    )
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                // Minimalist Word List
                Section {
                    if filteredWords.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "text.book.closed")
                                .font(.title)
                                .foregroundColor(.secondary)
                            Text("Chưa có từ nào trong mục này")
                                .font(.subheadline.weight(.medium))
                                .foregroundColor(.secondary)
                            Button("Thêm từ vựng") {
                                onOpenAdd()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                    } else {
                        ForEach(filteredWords) { word in
                            MinimalVocabRow(
                                word: word,
                                isOnWidget: store.currentWidgetWord.id == word.id
                            )
                            .equatable()
                            .contentShape(Rectangle())
                            .onTapGesture {
                                selectedWord = word
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    store.toggleMastered(word)
                                } label: {
                                    Label(
                                        word.isMastered ? "Học lại" : "Đã thuộc",
                                        systemImage: word.isMastered ? "arrow.uturn.backward" : "checkmark"
                                    )
                                }
                                .tint(word.isMastered ? .orange : .green)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    store.deleteWord(word)
                                } label: {
                                    Label("Xoá", systemImage: "trash")
                                }
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("Kho từ (\(filteredWords.count))")
                        Spacer()
                        Menu {
                            ForEach(ListFilter.allCases) { filter in
                                Button {
                                    selectedFilter = filter
                                } label: {
                                    if selectedFilter == filter {
                                        Label(filter.rawValue, systemImage: "checkmark")
                                    } else {
                                        Text(filter.rawValue)
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(selectedFilter.rawValue)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption2)
                            }
                            .font(.caption.weight(.semibold))
                            .textCase(nil)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Từ vựng")
            .searchable(text: $searchText, prompt: "Tìm từ hoặc nghĩa...")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: onOpenAdd) {
                        Image(systemName: "plus")
                            .fontWeight(.semibold)
                    }
                }
            }
            .sheet(item: $selectedWord) { word in
                WordDetailSheet(
                    word: word,
                    isOnWidget: store.currentWidgetWord.id == word.id,
                    onSpeak: { store.speak($0) },
                    onPin: { store.pinToWidget($0) },
                    onSave: { store.updateWord($0) },
                    onDelete: { store.deleteWord($0) }
                )
            }
            .onChange(of: store.highlightedWordID) { newID in
                if let id = newID,
                   let match = store.words.first(where: { $0.id == id }) {
                    selectedWord = match
                    store.highlightedWordID = nil
                }
            }
        }
    }
}

private struct CleanWidgetHeroCard: View {
    let word: VocabWord
    let settings: WidgetSettings
    let onSpeak: () -> Void
    let onNext: () -> Void

    private var theme: WidgetTheme { settings.theme }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(word.level.rawValue) · \(settings.rotationInterval.title)")
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(theme.secondaryTextColor)

                Spacer()

                Button(action: onSpeak) {
                    Image(systemName: "speaker.wave.2")
                        .font(.caption.weight(.medium))
                        .foregroundColor(theme.wordColor.opacity(0.85))
                        .frame(width: 30, height: 30)
                        .background(Color.white.opacity(theme == .pureLight ? 0.55 : 0.10))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)

                Button(action: onNext) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                        Text("Đổi từ")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundColor(theme.wordColor)
                    .padding(.horizontal, 11)
                    .frame(height: 30)
                    .background(Color.white.opacity(theme == .pureLight ? 0.55 : 0.12))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(word.word)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(theme.wordColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                if !word.partOfSpeech.isEmpty {
                    Text("(\(word.partOfSpeech))")
                        .font(.subheadline)
                        .foregroundColor(theme.secondaryTextColor)
                }

                if settings.showPhonetic && !word.phonetic.isEmpty {
                    Text(word.phonetic)
                        .font(.caption)
                        .foregroundColor(theme.secondaryTextColor)
                        .lineLimit(1)
                }
            }

            Text(word.meaning)
                .font(.headline.weight(.bold))
                .foregroundColor(theme.meaningColor)

            if settings.showDetail && !word.detail.isEmpty {
                Text(word.detail)
                    .font(.footnote)
                    .foregroundColor(theme.detailColor)
                    .lineLimit(2)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: theme.backgroundGradient,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

private struct MinimalVocabRow: View, Equatable {
    let word: VocabWord
    let isOnWidget: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(word.word)
                        .font(.body.weight(.semibold))
                        .strikethrough(word.isMastered, color: .secondary)
                        .foregroundColor(word.isMastered ? .secondary : .primary)

                    if !word.partOfSpeech.isEmpty {
                        Text("(\(word.partOfSpeech))")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                Text(word.meaning)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            HStack(spacing: 8) {
                if word.isFavorite {
                    Image(systemName: "star.fill")
                        .font(.caption2)
                        .foregroundColor(.yellow)
                }

                if isOnWidget {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 7, height: 7)
                }

                Text(word.level.rawValue)
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(word.level.badgeColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(word.level.badgeColor.opacity(0.14))
                    .clipShape(Capsule())
            }
        }
        .padding(.vertical, 3)
    }
}

private struct WordDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: VocabWord
    let isOnWidget: Bool
    let onSpeak: (String) -> Void
    let onPin: (VocabWord) -> Void
    let onSave: (VocabWord) -> Void
    let onDelete: (VocabWord) -> Void

    init(
        word: VocabWord,
        isOnWidget: Bool,
        onSpeak: @escaping (String) -> Void,
        onPin: @escaping (VocabWord) -> Void,
        onSave: @escaping (VocabWord) -> Void,
        onDelete: @escaping (VocabWord) -> Void
    ) {
        self._draft = State(initialValue: word)
        self.isOnWidget = isOnWidget
        self.onSpeak = onSpeak
        self.onPin = onPin
        self.onSave = onSave
        self.onDelete = onDelete
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Button {
                            onSpeak(draft.word)
                        } label: {
                            Label("Phát âm", systemImage: "speaker.wave.2.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            onPin(draft)
                            dismiss()
                        } label: {
                            Label(isOnWidget ? "Đang hiện" : "Đưa lên Widget", systemImage: "pin.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                }

                Section("Nội dung") {
                    TextField("Từ tiếng Anh", text: $draft.word)
                        .autocorrectionDisabled()
                    TextField("Loại từ (vd: adj., n., v.)", text: $draft.partOfSpeech)
                        .autocorrectionDisabled()
                    TextField("Phiên âm IPA", text: $draft.phonetic)
                        .autocorrectionDisabled()
                    TextField("Nghĩa tiếng Việt", text: $draft.meaning)
                    TextField("Giải thích ngắn", text: $draft.detail, axis: .vertical)
                        .lineLimit(2...4)
                }

                Section {
                    Picker("Cấp độ", selection: $draft.level) {
                        ForEach(CEFRLevel.allCases) { level in
                            Text(level.displayTitle).tag(level)
                        }
                    }
                    Toggle("Yêu thích", isOn: $draft.isFavorite)
                    Toggle("Đã thuộc", isOn: $draft.isMastered)
                }

                Section {
                    Button(role: .destructive) {
                        onDelete(draft)
                        dismiss()
                    } label: {
                        Label("Xoá từ này", systemImage: "trash")
                    }
                }
            }
            .navigationTitle(draft.word)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        onSave(draft)
                        dismiss()
                    }
                    .disabled(draft.word.trimmingCharacters(in: .whitespaces).isEmpty || draft.meaning.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
