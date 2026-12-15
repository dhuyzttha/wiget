import SwiftUI

struct VocabListView: View {
    @EnvironmentObject private var store: VocabStore
    var onOpenImport: () -> Void

    @State private var searchText: String = ""
    @State private var selectedFilter: ListFilter = .all
    @State private var editingWord: VocabWord?

    enum ListFilter: String, CaseIterable, Identifiable {
        case all = "Tất cả"
        case unmastered = "Chưa thuộc"
        case favorites = "Yêu thích"
        case b1 = "B1"
        case b2 = "B2"
        case c1 = "C1"
        case c2 = "C2"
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

            if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return true
            }
            let query = searchText.lowercased()
            return word.word.lowercased().contains(query)
                || word.meaning.lowercased().contains(query)
                || word.detail.lowercased().contains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LiveWidgetCardPreview(
                        word: store.currentWidgetWord,
                        settings: store.settings,
                        onSpeak: { store.speak(store.currentWidgetWord.word) },
                        onFavorite: { store.toggleFavorite(store.currentWidgetWord) },
                        onNext: { store.nextWordNow() }
                    )
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                } header: {
                    HStack {
                        Text("Đang hiển thị trên Widget")
                        Spacer()
                        Text("Đổi mỗi \(store.settings.rotationInterval.title)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(ListFilter.allCases) { filter in
                                Button {
                                    selectedFilter = filter
                                } label: {
                                    Text(filter.rawValue)
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(
                                            selectedFilter == filter
                                                ? Color.accentColor
                                                : Color(uiColor: .secondarySystemFill)
                                        )
                                        .foregroundColor(selectedFilter == filter ? .black : .primary)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                Section {
                    if filteredWords.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "text.book.closed")
                                .font(.largeTitle)
                                .foregroundColor(.secondary)
                            Text("Chưa có từ vựng nào")
                                .font(.headline)
                            Text("Nhập file .txt, gõ trực tiếp hoặc tải bộ từ B1–C2 ngay.")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                            Button("Thêm từ vựng") {
                                onOpenImport()
                            }
                            .buttonStyle(.borderedProminent)
                            .padding(.top, 4)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                    } else {
                        ForEach(filteredWords) { word in
                            VocabRowView(
                                word: word,
                                isOnWidget: store.currentWidgetWord.id == word.id,
                                onSpeak: { store.speak(word.word) },
                                onPin: { store.pinToWidget(word) }
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                editingWord = word
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    store.toggleMastered(word)
                                } label: {
                                    Label(
                                        word.isMastered ? "Học lại" : "Đã thuộc",
                                        systemImage: word.isMastered ? "arrow.uturn.backward" : "checkmark.circle.fill"
                                    )
                                }
                                .tint(word.isMastered ? .orange : .green)

                                Button {
                                    store.toggleFavorite(word)
                                } label: {
                                    Label("Yêu thích", systemImage: word.isFavorite ? "star.slash" : "star.fill")
                                }
                                .tint(.yellow)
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
                    Text("Kho từ của bạn (\(filteredWords.count)/\(store.words.count))")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("VocabWidget")
            .searchable(text: $searchText, prompt: "Tìm từ tiếng Anh hoặc nghĩa tiếng Việt")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        onOpenImport()
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                    }
                }
            }
            .sheet(item: $editingWord) { word in
                EditWordSheet(word: word) { updated in
                    store.updateWord(updated)
                }
            }
            .onChange(of: store.highlightedWordID) { newID in
                if let id = newID,
                   let match = store.words.first(where: { $0.id == id }) {
                    editingWord = match
                    store.highlightedWordID = nil
                }
            }
        }
    }
}

private struct LiveWidgetCardPreview: View {
    let word: VocabWord
    let settings: WidgetSettings
    let onSpeak: () -> Void
    let onFavorite: () -> Void
    let onNext: () -> Void

    private var theme: WidgetTheme { settings.theme }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(word.level.rawValue)
                    .font(.caption2.bold())
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(word.level.badgeColor)
                    .clipShape(Capsule())

                if settings.showPhonetic && !word.phonetic.isEmpty {
                    Text(word.phonetic)
                        .font(.caption)
                        .foregroundColor(theme.secondaryTextColor)
                }

                Spacer()

                Button(action: onSpeak) {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.caption)
                        .foregroundColor(theme.wordColor.opacity(0.9))
                        .frame(width: 30, height: 30)
                        .background(Color.white.opacity(theme == .pureLight ? 0.6 : 0.12))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)

                Button(action: onFavorite) {
                    Image(systemName: word.isFavorite ? "star.fill" : "star")
                        .font(.caption)
                        .foregroundColor(word.isFavorite ? .yellow : theme.secondaryTextColor)
                        .frame(width: 30, height: 30)
                        .background(Color.white.opacity(theme == .pureLight ? 0.6 : 0.12))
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
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(Color.white.opacity(theme == .pureLight ? 0.6 : 0.14))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(word.word)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(theme.wordColor)
                if !word.partOfSpeech.isEmpty {
                    Text("(\(word.partOfSpeech))")
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(theme.secondaryTextColor)
                }
            }

            Text(word.meaning)
                .font(.headline.bold())
                .foregroundColor(theme.meaningColor)

            if settings.showDetail && !word.detail.isEmpty {
                Text(word.detail)
                    .font(.subheadline)
                    .foregroundColor(theme.detailColor)
                    .lineLimit(3)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: theme.backgroundGradient,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 5)
    }
}

private struct VocabRowView: View {
    let word: VocabWord
    let isOnWidget: Bool
    let onSpeak: () -> Void
    let onPin: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(word.word)
                        .font(.headline)
                        .strikethrough(word.isMastered, color: .secondary)
                        .foregroundColor(word.isMastered ? .secondary : .primary)

                    if !word.partOfSpeech.isEmpty {
                        Text("(\(word.partOfSpeech))")
                            .font(.caption.weight(.medium))
                            .foregroundColor(.secondary)
                    }

                    Text(word.level.rawValue)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(word.level.badgeColor)
                        .clipShape(Capsule())

                    if word.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.caption2)
                            .foregroundColor(.yellow)
                    }

                    if isOnWidget {
                        Image(systemName: "rectangle.grid.2x2.fill")
                            .font(.caption2)
                            .foregroundColor(.accentColor)
                    }
                }

                Text(word.meaning)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.accentColor)

                if !word.detail.isEmpty {
                    Text(word.detail)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 4)

            VStack(spacing: 10) {
                Button(action: onSpeak) {
                    Image(systemName: "speaker.wave.2")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)

                Button(action: onPin) {
                    Image(systemName: isOnWidget ? "pin.fill" : "pin")
                        .font(.subheadline)
                        .foregroundColor(isOnWidget ? .accentColor : .secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 2)
        }
        .padding(.vertical, 4)
    }
}

private struct EditWordSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: VocabWord
    let onSave: (VocabWord) -> Void

    init(word: VocabWord, onSave: @escaping (VocabWord) -> Void) {
        self._draft = State(initialValue: word)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin từ vựng") {
                    TextField("Từ tiếng Anh", text: $draft.word)
                        .autocorrectionDisabled()
                    TextField("Loại từ (vd: adj., n., v.)", text: $draft.partOfSpeech)
                        .autocorrectionDisabled()
                    TextField("Phiên âm IPA (tuỳ chọn)", text: $draft.phonetic)
                        .autocorrectionDisabled()
                    TextField("Nghĩa tiếng Việt", text: $draft.meaning)
                    TextField("Giải thích / Ví dụ (tuỳ chọn)", text: $draft.detail, axis: .vertical)
                        .lineLimit(2...4)
                }

                Section("Phân loại & Trạng thái") {
                    Picker("Cấp độ", selection: $draft.level) {
                        ForEach(CEFRLevel.allCases) { level in
                            Text(level.displayTitle).tag(level)
                        }
                    }
                    Toggle("Yêu thích", isOn: $draft.isFavorite)
                    Toggle("Đã thuộc", isOn: $draft.isMastered)
                }
            }
            .navigationTitle("Chỉnh sửa từ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Huỷ") { dismiss() }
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
