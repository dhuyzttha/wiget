import SwiftUI

struct OnlineCEFRView: View {
    @EnvironmentObject private var store: VocabStore

    @State private var selectedLevel: CEFRLevel = .b2
    @State private var batchSize: Int = 15
    @State private var isLoadingOnline: Bool = false
    @State private var progressCurrent: Int = 0
    @State private var progressTotal: Int = 0
    @State private var currentFetchingWord: String = ""
    @State private var fetchedPreviewWords: [VocabWord] = []
    @State private var errorMessage: String?

    // Remote .txt URL import
    @State private var remoteURLText: String = ""
    @State private var isDownloadingURL: Bool = false

    private var curatedPackForSelectedLevel: [VocabWord] {
        VocabStorage.shared.loadBundledCEFRWords(level: selectedLevel)
    }

    private var alreadyOwnedCountForLevel: Int {
        store.words.filter { $0.level == selectedLevel }.count
    }

    var body: some View {
        NavigationStack {
            List {
                // MARK: - Level Picker Cards
                Section {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(CEFRLevel.onlineLevels) { level in
                            let isSelected = selectedLevel == level
                            let owned = store.words.filter { $0.level == level }.count
                            Button {
                                selectedLevel = level
                                fetchedPreviewWords = []
                                errorMessage = nil
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(level.rawValue)
                                            .font(.title2.bold())
                                        Spacer()
                                        if isSelected {
                                            Image(systemName: "checkmark.circle.fill")
                                        }
                                    }
                                    Text(levelSubtitle(level))
                                        .font(.caption)
                                        .opacity(0.9)
                                    Text("Đã có \(owned) từ")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(Color.black.opacity(0.22))
                                        .clipShape(Capsule())
                                }
                                .foregroundColor(.white)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    level.badgeColor.opacity(isSelected ? 1.0 : 0.45)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(isSelected ? Color.white : Color.clear, lineWidth: 2)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .listRowBackground(Color.clear)
                } header: {
                    Text("Chọn trình độ từ vựng (CEFR)")
                }

                // MARK: - 1-Tap Curated Standard Pack
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Bộ chuẩn \(selectedLevel.rawValue) biên soạn sẵn (\(curatedPackForSelectedLevel.count) từ)")
                            .font(.headline)
                        Text("Gồm đầy đủ từ loại, phiên âm IPA, nghĩa tiếng Việt ngắn gọn và câu giải thích rõ ràng, nạp ngay vào App chỉ với 1 chạm.")
                            .font(.caption)
                            .foregroundColor(.secondary)

                        Button {
                            _ = store.addWords(curatedPackForSelectedLevel)
                        } label: {
                            Label("Nhập ngay bộ chuẩn \(selectedLevel.rawValue) vào App", systemImage: "bolt.fill")
                                .fontWeight(.semibold)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(selectedLevel.badgeColor)
                        .padding(.top, 2)
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Nạp nhanh bộ chuẩn")
                }

                // MARK: - Online Live Search & Import
                Section {
                    Picker("Số từ tải mỗi lượt", selection: $batchSize) {
                        Text("10 từ").tag(10)
                        Text("15 từ").tag(15)
                        Text("25 từ").tag(25)
                        Text("40 từ").tag(40)
                    }
                    .pickerStyle(.segmented)

                    Button {
                        Task { await loadOnlineWords() }
                    } label: {
                        HStack {
                            if isLoadingOnline {
                                ProgressView()
                                    .padding(.trailing, 4)
                                Text("Đang tìm & dịch \(progressCurrent)/\(progressTotal): \(currentFetchingWord)...")
                            } else {
                                Image(systemName: "icloud.and.arrow.down.fill")
                                Text("Tự tìm & tải \(batchSize) từ \(selectedLevel.rawValue) trên mạng")
                                    .fontWeight(.semibold)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isLoadingOnline)

                    if isLoadingOnline && progressTotal > 0 {
                        ProgressView(value: Double(progressCurrent), total: Double(progressTotal))
                            .tint(selectedLevel.badgeColor)
                    }

                    if let error = errorMessage {
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.red)
                    }

                    if !fetchedPreviewWords.isEmpty {
                        HStack {
                            Text("Đã tải \(fetchedPreviewWords.count) từ mới từ mạng")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.green)
                            Spacer()
                            Button("Nhập tất cả") {
                                _ = store.addWords(fetchedPreviewWords)
                                fetchedPreviewWords = []
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }

                        ForEach(fetchedPreviewWords) { item in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(item.formattedHeadword)
                                        .font(.subheadline.bold())
                                    if !item.phonetic.isEmpty {
                                        Text(item.phonetic)
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                    }
                                }
                                Text(item.meaning)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(.accentColor)
                                if !item.detail.isEmpty {
                                    Text(item.detail)
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                        .lineLimit(2)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                } header: {
                    Text("Tự tìm kiếm & tải trực tuyến")
                } footer: {
                    Text("Hệ thống tự chọn từ \(selectedLevel.rawValue) chưa có trong máy, tra từ điển lấy loại từ + phiên âm IPA và dịch nghĩa tiếng Việt tự động.")
                }

                // MARK: - Load .txt Directly from URL
                Section {
                    TextField("https://.../vocab.txt", text: $remoteURLText)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button {
                        Task { await loadFromRemoteURL() }
                    } label: {
                        HStack {
                            if isDownloadingURL {
                                ProgressView().padding(.trailing, 4)
                                Text("Đang tải file từ link...")
                            } else {
                                Image(systemName: "link.badge.plus")
                                Text("Tải & nhập từ link .txt")
                            }
                        }
                    }
                    .disabled(remoteURLText.trimmingCharacters(in: .whitespaces).isEmpty || isDownloadingURL)
                } header: {
                    Text("Tải bộ từ từ link .txt trên mạng")
                } footer: {
                    Text("Hỗ trợ link raw .txt (GitHub Raw, Pastebin...) theo định dạng `Từ vựng (loại từ) : nghĩa`.")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Kho từ B1–C2")
        }
    }

    private func levelSubtitle(_ level: CEFRLevel) -> String {
        switch level {
        case .b1: return "Trung cấp · Giao tiếp"
        case .b2: return "Trên trung cấp · IELTS 6.0"
        case .c1: return "Cao cấp · IELTS 7.5"
        case .c2: return "Thành thạo · Học thuật"
        case .custom: return "Tự nhập"
        }
    }

    private func loadOnlineWords() async {
        isLoadingOnline = true
        errorMessage = nil
        fetchedPreviewWords = []
        progressCurrent = 0
        progressTotal = batchSize
        currentFetchingWord = ""

        let existingKeys = Set(store.words.map { $0.normalizedKey })

        do {
            let loaded = try await OnlineVocabService.shared.fetchOnlineBatch(
                level: selectedLevel,
                count: batchSize,
                existingKeys: existingKeys
            ) { current, total, word in
                Task { @MainActor in
                    self.progressCurrent = current
                    self.progressTotal = total
                    self.currentFetchingWord = word
                }
            }

            // Directly import into app AND show preview / confirmation
            let addedCount = store.addWords(loaded)
            if addedCount > 0 {
                fetchedPreviewWords = []
            } else {
                fetchedPreviewWords = loaded
            }
        } catch {
            errorMessage = error.localizedDescription
        }

        isLoadingOnline = false
    }

    private func loadFromRemoteURL() async {
        isDownloadingURL = true
        errorMessage = nil
        do {
            let parsed = try await OnlineVocabService.shared.fetchFromTxtURL(remoteURLText, defaultLevel: selectedLevel)
            _ = store.addWords(parsed.words)
            remoteURLText = ""
        } catch {
            errorMessage = error.localizedDescription
        }
        isDownloadingURL = false
    }
}
