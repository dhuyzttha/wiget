import SwiftUI
import UniformTypeIdentifiers

struct ImportVocabView: View {
    @EnvironmentObject private var store: VocabStore

    @State private var manualText: String = ""
    @State private var selectedLevel: CEFRLevel = .custom
    @State private var showFileImporter: Bool = false
    @State private var fileImportStatus: String?
    @State private var fileImportError: String?

    // Single-word online lookup
    @State private var lookupQuery: String = ""
    @State private var isLookingUp: Bool = false
    @State private var lookupError: String?
    @State private var lookedUpWord: VocabWord?

    private var livePreview: VocabParseResult {
        VocabParser.parse(text: manualText, defaultLevel: selectedLevel)
    }

    var body: some View {
        NavigationStack {
            Form {
                // MARK: - 1. Direct Manual Input
                Section {
                    Picker("Gắn nhãn cấp độ", selection: $selectedLevel) {
                        ForEach(CEFRLevel.allCases) { level in
                            Text(level.displayTitle).tag(level)
                        }
                    }

                    TextEditor(text: $manualText)
                        .frame(minHeight: 130)
                        .font(.system(.body, design: .monospaced))
                        .overlay(alignment: .topLeading) {
                            if manualText.isEmpty {
                                Text("Eloquent (adj.) : Hùng biện - Diễn đạt lưu loát\nResilient (adj.) : Kiên cường\nUbiquitous (adj.) : Có mặt khắp nơi")
                                    .font(.system(.footnote, design: .monospaced))
                                    .foregroundColor(.secondary.opacity(0.6))
                                    .padding(.top, 8)
                                    .padding(.leading, 5)
                                    .allowsHitTesting(false)
                            }
                        }

                    if !livePreview.words.isEmpty {
                        HStack {
                            Label("Nhận diện hợp lệ: \(livePreview.words.count) từ", systemImage: "checkmark.circle.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.green)
                            Spacer()
                            if !livePreview.skippedLines.isEmpty {
                                Text("Bỏ qua \(livePreview.skippedLines.count) dòng")
                                    .font(.caption)
                                    .foregroundColor(.orange)
                            }
                        }
                    }

                    HStack {
                        Button("Điền mẫu") {
                            manualText = """
                            Eloquent (adj.) : Hùng biện - Diễn đạt lưu loát, cuốn hút và đầy sức thuyết phục.
                            Serendipity (n.) : Cơ duyên bất ngờ - Sự tình cờ may mắn khám phá điều tuyệt vời.
                            Pragmatic (adj.) : Thực tế - Giải quyết vấn đề dựa trên tính khả thi.
                            """
                        }
                        .buttonStyle(.bordered)

                        Spacer()

                        Button {
                            let added = store.addWords(livePreview.words)
                            if added > 0 {
                                manualText = ""
                            }
                        } label: {
                            Label("Lưu vào App", systemImage: "tray.and.arrow.down.fill")
                                .fontWeight(.semibold)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(livePreview.words.isEmpty)
                    }
                } header: {
                    Text("Nhập trực tiếp")
                } footer: {
                    Text("Định dạng chuẩn: Từ vựng ( loại từ ) : nghĩa của từ. Có thể thêm giải thích sau dấu \"-\" hoặc \"|\". Hỗ trợ nhập nhiều dòng cùng lúc.")
                }

                // MARK: - 2. Import / Export .txt File
                Section {
                    Button {
                        showFileImporter = true
                    } label: {
                        Label("Chọn file .txt từ Tệp (Files)", systemImage: "doc.text.fill")
                            .font(.headline)
                    }

                    if let status = fileImportStatus {
                        Text(status)
                            .font(.caption)
                            .foregroundColor(.green)
                    }
                    if let error = fileImportError {
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.red)
                    }

                    if !store.words.isEmpty {
                        ShareLink(
                            item: store.exportTxtContent(),
                            preview: SharePreview("vocab_export.txt", image: Image(systemName: "doc.text"))
                        ) {
                            Label("Xuất kho từ hiện tại ra file .txt (\(store.words.count) từ)", systemImage: "square.and.arrow.up")
                        }
                    }
                } header: {
                    Text("Nhập / Xuất file .txt")
                } footer: {
                    Text("Mỗi dòng trong file .txt viết theo mẫu: Từ vựng (loại từ) : nghĩa của từ")
                }

                // MARK: - 3. Quick Online Single-Word Lookup
                Section {
                    HStack {
                        TextField("Nhập 1 từ tiếng Anh (vd: Eloquent)", text: $lookupQuery)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                            .onSubmit {
                                Task { await runSingleLookup() }
                            }

                        Button {
                            Task { await runSingleLookup() }
                        } label: {
                            if isLookingUp {
                                ProgressView()
                            } else {
                                Text("Tra")
                                    .fontWeight(.semibold)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(lookupQuery.trimmingCharacters(in: .whitespaces).isEmpty || isLookingUp)
                    }

                    if let error = lookupError {
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.red)
                    }

                    if let found = lookedUpWord {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(found.formattedHeadword)
                                    .font(.headline)
                                if !found.phonetic.isEmpty {
                                    Text(found.phonetic)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Button {
                                    store.speak(found.word)
                                } label: {
                                    Image(systemName: "speaker.wave.2.fill")
                                }
                            }
                            Text(found.meaning)
                                .font(.subheadline.bold())
                                .foregroundColor(.accentColor)
                            if !found.detail.isEmpty {
                                Text(found.detail)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Button {
                                _ = store.addWords([found])
                                lookedUpWord = nil
                                lookupQuery = ""
                            } label: {
                                Label("Thêm từ này vào kho", systemImage: "plus.circle.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .padding(.top, 4)
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    Text("Tra nhanh 1 từ trên mạng")
                }
            }
            .navigationTitle("Nhập từ vựng")
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.plainText, .utf8PlainText, .text],
                allowsMultipleSelection: false
            ) { result in
                handleFileImport(result)
            }
        }
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        fileImportStatus = nil
        fileImportError = nil

        switch result {
        case .failure(let error):
            fileImportError = "Không thể mở file: \(error.localizedDescription)"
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
                    fileImportError = "Không đọc được mã ký tự của file (hãy lưu định dạng UTF-8)."
                    return
                }
                let parsed = VocabParser.parse(text: content, defaultLevel: selectedLevel)
                if parsed.words.isEmpty {
                    fileImportError = "Không tìm thấy dòng nào đúng định dạng `Từ vựng (loại từ) : nghĩa`."
                    return
                }
                let added = store.addWords(parsed.words)
                fileImportStatus = "Đã nhập thành công \(added) từ mới từ \(url.lastPathComponent) (tổng đọc được \(parsed.words.count) từ)."
            } catch {
                fileImportError = "Lỗi đọc file: \(error.localizedDescription)"
            }
        }
    }

    private func runSingleLookup() async {
        let query = lookupQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        isLookingUp = true
        lookupError = nil
        lookedUpWord = nil

        do {
            let word = try await OnlineVocabService.shared.lookupWordOnline(query, level: selectedLevel)
            lookedUpWord = word
        } catch {
            lookupError = error.localizedDescription
        }

        isLookingUp = false
    }
}
