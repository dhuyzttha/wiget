import SwiftUI
import UniformTypeIdentifiers

struct AddVocabView: View {
    @EnvironmentObject private var store: VocabStore

    enum AddMode: String, CaseIterable, Identifiable {
        case cefr = "Kho B1–C2"
        case manual = "Nhập tay"
        case txtFile = "File .txt"

        var id: String { rawValue }
    }

    @State private var mode: AddMode = .cefr

    // CEFR Online & Curated state
    @State private var selectedLevel: CEFRLevel = .b2
    @State private var batchSize: Int = 30
    @State private var isLoadingOnline: Bool = false
    @State private var progressCurrent: Int = 0
    @State private var progressTotal: Int = 0
    @State private var currentFetchingWord: String = ""
    @State private var onlineError: String?

    // Single-word lookup
    @State private var lookupQuery: String = ""
    @State private var isLookingUp: Bool = false
    @State private var lookedUpWord: VocabWord?

    // Manual input state
    @State private var manualText: String = ""
    @State private var manualLevel: CEFRLevel = .custom
    @State private var isEnrichingManual: Bool = false
    @State private var enrichProgressText: String = ""

    // File .txt & URL state
    @State private var showFileImporter: Bool = false
    @State private var fileLevel: CEFRLevel = .custom
    @State private var isEnrichingFile: Bool = false
    @State private var fileMessage: String?
    @State private var fileError: String?
    @State private var remoteURLText: String = ""
    @State private var isDownloadingURL: Bool = false

    private var livePreview: VocabParseResult {
        VocabParser.parse(text: manualText, defaultLevel: manualLevel)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Chế độ thêm từ", selection: $mode) {
                    ForEach(AddMode.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                switch mode {
                case .cefr:
                    cefrSection
                case .manual:
                    manualSection
                case .txtFile:
                    fileSection
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Thêm từ")
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.plainText, .utf8PlainText, .text],
                allowsMultipleSelection: false
            ) { result in
                handleFileImport(result)
            }
        }
    }

    // MARK: - Mode 1: CEFR B1–C2 (Oxford 5000 + Octanove CEFR-J)

    private var cefrSection: some View {
        let curatedPack = VocabStorage.shared.loadBundledCEFRWords(level: selectedLevel)
        let ownedCount = store.count(for: selectedLevel)

        return Form {
            Section {
                HStack(spacing: 8) {
                    ForEach(CEFRLevel.onlineLevels) { level in
                        let isSelected = selectedLevel == level
                        Button {
                            selectedLevel = level
                            onlineError = nil
                        } label: {
                            VStack(spacing: 2) {
                                Text(level.rawValue)
                                    .font(.headline)
                                Text("\(store.count(for: level)) từ")
                                    .font(.caption2)
                                    .opacity(0.85)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(isSelected ? level.badgeColor : Color(uiColor: .secondarySystemFill))
                            .foregroundColor(isSelected ? .white : .primary)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                .listRowBackground(Color.clear)
            } header: {
                Text("Chọn trình độ")
            }

            Section {
                Button {
                    _ = store.addWords(curatedPack)
                } label: {
                    Label("Nạp nhanh bộ chuẩn \(selectedLevel.rawValue) (\(curatedPack.count) từ)", systemImage: "bolt.fill")
                        .font(.subheadline.weight(.semibold))
                }

                Picker("Số từ tải online mỗi lượt", selection: $batchSize) {
                    Text("15 từ").tag(15)
                    Text("30 từ").tag(30)
                    Text("50 từ").tag(50)
                    Text("80 từ").tag(80)
                }

                Button {
                    Task { await loadOnlineWords() }
                } label: {
                    if isLoadingOnline {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Đang tải \(progressCurrent)/\(progressTotal): \(currentFetchingWord)...")
                                .font(.subheadline)
                        }
                    } else {
                        Label("Tải \(batchSize) từ \(selectedLevel.rawValue) chuẩn Oxford / CEFR-J", systemImage: "icloud.and.arrow.down")
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .disabled(isLoadingOnline)

                if isLoadingOnline && progressTotal > 0 {
                    ProgressView(value: Double(progressCurrent), total: Double(progressTotal))
                        .tint(selectedLevel.badgeColor)
                }

                if let err = onlineError {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(.red)
                }
            } header: {
                Text("\(selectedLevel.displayTitle) · Đang có \(ownedCount) từ")
            } footer: {
                Text("Nguồn học thuật uy tín: Oxford 5000 (B1–C1) & Octanove CEFR-J (C1–C2) với hơn 5.000 từ. 100% từ tải về đều có phiên âm IPA, ví dụ/cách dùng và tự động xoá từ trùng.")
            }

            Section("Tra nhanh 1 từ bất kỳ") {
                HStack {
                    TextField("Gõ từ tiếng Anh (vd: Eloquent)", text: $lookupQuery)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .onSubmit { Task { await runSingleLookup() } }

                    Button {
                        Task { await runSingleLookup() }
                    } label: {
                        if isLookingUp {
                            ProgressView()
                        } else {
                            Text("Tra")
                        }
                    }
                    .disabled(lookupQuery.trimmingCharacters(in: .whitespaces).isEmpty || isLookingUp)
                }

                if let found = lookedUpWord {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text(found.formattedHeadword)
                                .font(.headline)
                            if !found.phonetic.isEmpty {
                                Text(found.phonetic)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        Text(found.meaning)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.accentColor)
                        if !found.detail.isEmpty {
                            Text(found.detail)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Button("Thêm vào kho") {
                            _ = store.addWords([found])
                            lookedUpWord = nil
                            lookupQuery = ""
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .padding(.top, 4)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    // MARK: - Mode 2: Manual Input (Auto-enriches missing IPA & Usage)

    private var manualSection: some View {
        Form {
            Section {
                Picker("Nhãn cấp độ", selection: $manualLevel) {
                    ForEach(CEFRLevel.allCases) { level in
                        Text(level.displayTitle).tag(level)
                    }
                }

                TextEditor(text: $manualText)
                    .frame(minHeight: 150)
                    .font(.system(.callout, design: .monospaced))
                    .overlay(alignment: .topLeading) {
                        if manualText.isEmpty {
                            Text("Eloquent (adj.) : Hùng biện\nResilient (adj.) : Kiên cường - Mau phục hồi\nUbiquitous (adj.) : Có mặt khắp nơi")
                                .font(.system(.footnote, design: .monospaced))
                                .foregroundColor(.secondary.opacity(0.55))
                                .padding(.top, 8)
                                .padding(.leading, 5)
                                .allowsHitTesting(false)
                        }
                    }
            } header: {
                Text("Nhập 1 hoặc nhiều dòng")
            } footer: {
                Text("Cú pháp: Từ vựng ( loại từ ) : nghĩa của từ. Nếu thiếu phiên âm IPA hoặc cách dùng, hệ thống sẽ tự tra Oxford/Từ điển để bổ sung trước khi lưu.")
            }

            Section {
                if !livePreview.words.isEmpty {
                    Label("Nhận diện hợp lệ: \(livePreview.words.count) từ", systemImage: "checkmark.circle.fill")
                        .font(.subheadline)
                        .foregroundColor(.green)
                }

                Button {
                    Task { await saveManualWordsWithEnrichment() }
                } label: {
                    if isEnrichingManual {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text(enrichProgressText.isEmpty ? "Đang bổ sung phiên âm & cách dùng..." : enrichProgressText)
                                .font(.subheadline)
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        Text("Lưu vào kho & cập nhật Widget")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                }
                .disabled(livePreview.words.isEmpty || isEnrichingManual)
            }
        }
    }

    // MARK: - Mode 3: .txt File & URL (Auto-enriches missing IPA & Usage)

    private var fileSection: some View {
        Form {
            Section {
                Picker("Gắn nhãn khi nhập", selection: $fileLevel) {
                    ForEach(CEFRLevel.allCases) { level in
                        Text(level.displayTitle).tag(level)
                    }
                }

                Button {
                    showFileImporter = true
                } label: {
                    if isEnrichingFile {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text(enrichProgressText.isEmpty ? "Đang bổ sung phiên âm & cách dùng..." : enrichProgressText)
                                .font(.subheadline)
                        }
                    } else {
                        Label("Chọn file .txt từ iPhone (Files)", systemImage: "doc.text.fill")
                            .font(.headline)
                    }
                }
                .disabled(isEnrichingFile)

                if let msg = fileMessage {
                    Text(msg)
                        .font(.caption)
                        .foregroundColor(.green)
                }
                if let err = fileError {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(.red)
                }
            } header: {
                Text("Nhập file .txt")
            } footer: {
                Text("Mỗi dòng theo mẫu: Từ vựng ( loại từ ) : nghĩa của từ. App tự bổ sung phiên âm IPA & ví dụ cách dùng cho các từ còn thiếu.")
            }

            Section("Tải file .txt từ đường link") {
                TextField("https://.../vocab.txt", text: $remoteURLText)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                Button {
                    Task { await loadFromRemoteURL() }
                } label: {
                    if isDownloadingURL {
                        HStack {
                            ProgressView()
                            Text("Đang tải & bổ sung phiên âm...")
                        }
                    } else {
                        Label("Tải & nhập từ link", systemImage: "link")
                    }
                }
                .disabled(remoteURLText.trimmingCharacters(in: .whitespaces).isEmpty || isDownloadingURL)
            }

            if !store.words.isEmpty {
                Section("Sao lưu") {
                    ShareLink(
                        item: store.exportTxtContent(),
                        preview: SharePreview("vocab_export.txt", image: Image(systemName: "doc.text"))
                    ) {
                        Label("Xuất kho từ ra file .txt (\(store.words.count) từ)", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
    }

    // MARK: - Actions

    private func loadOnlineWords() async {
        isLoadingOnline = true
        onlineError = nil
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
            _ = store.addWords(loaded)
        } catch {
            onlineError = error.localizedDescription
        }

        isLoadingOnline = false
    }

    private func runSingleLookup() async {
        let query = lookupQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        isLookingUp = true
        onlineError = nil
        lookedUpWord = nil

        do {
            lookedUpWord = try await OnlineVocabService.shared.lookupWordOnline(query, level: selectedLevel)
        } catch {
            onlineError = error.localizedDescription
        }
        isLookingUp = false
    }

    private func saveManualWordsWithEnrichment() async {
        let parsed = livePreview.words
        guard !parsed.isEmpty else { return }

        isEnrichingManual = true
        enrichProgressText = "Đang bổ sung phiên âm & cách dùng..."

        let enriched = await OnlineVocabService.shared.enrichMissingPhoneticAndUsage(for: parsed) { done, total, word in
            Task { @MainActor in
                self.enrichProgressText = "Đang tra IPA (\(done)/\(total)): \(word)..."
            }
        }

        let added = store.addWords(enriched)
        if added > 0 {
            manualText = ""
        }
        isEnrichingManual = false
        enrichProgressText = ""
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        fileMessage = nil
        fileError = nil

        switch result {
        case .failure(let error):
            fileError = "Không mở được file: \(error.localizedDescription)"
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed { url.stopAccessingSecurityScopedResource() }
            }

            do {
                let data = try Data(contentsOf: url)
                guard let content = String(data: data, encoding: .utf8)
                    ?? String(data: data, encoding: .utf16)
                    ?? String(data: data, encoding: .isoLatin1) else {
                    fileError = "File cần lưu ở định dạng UTF-8."
                    return
                }
                let parsed = VocabParser.parse(text: content, defaultLevel: fileLevel)
                if parsed.words.isEmpty {
                    fileError = "Không tìm thấy dòng hợp lệ dạng `Từ vựng (loại từ) : nghĩa`."
                    return
                }

                let fileName = url.lastPathComponent
                Task {
                    isEnrichingFile = true
                    enrichProgressText = "Đang tra phiên âm & cách dùng..."
                    let enriched = await OnlineVocabService.shared.enrichMissingPhoneticAndUsage(for: parsed.words) { done, total, word in
                        Task { @MainActor in
                            self.enrichProgressText = "Đang tra IPA (\(done)/\(total)): \(word)..."
                        }
                    }
                    let added = store.addWords(enriched)
                    fileMessage = "Đã nhập \(added) từ mới kèm phiên âm & cách dùng từ \(fileName)."
                    isEnrichingFile = false
                    enrichProgressText = ""
                }
            } catch {
                fileError = "Lỗi đọc file: \(error.localizedDescription)"
            }
        }
    }

    private func loadFromRemoteURL() async {
        isDownloadingURL = true
        fileError = nil
        fileMessage = nil
        do {
            let parsed = try await OnlineVocabService.shared.fetchFromTxtURL(remoteURLText, defaultLevel: fileLevel)
            let enriched = await OnlineVocabService.shared.enrichMissingPhoneticAndUsage(for: parsed.words)
            let added = store.addWords(enriched)
            fileMessage = "Đã tải và nhập \(added) từ mới kèm phiên âm & cách dùng."
            remoteURLText = ""
        } catch {
            fileError = error.localizedDescription
        }
        isDownloadingURL = false
    }
}
