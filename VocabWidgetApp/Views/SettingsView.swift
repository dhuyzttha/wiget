import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: VocabStore
    @State private var showClearConfirm: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                // MARK: - 1. Time-based Rotation (Priority)
                Section {
                    Picker("Tự động đổi từ sau mỗi", selection: Binding(
                        get: { store.settings.rotationInterval },
                        set: { newVal in
                            store.updateSettings { $0.rotationInterval = newVal }
                        }
                    )) {
                        ForEach(RotationInterval.allCases) { interval in
                            Text(interval.title).tag(interval)
                        }
                    }

                    Picker("Thứ tự hiển thị", selection: Binding(
                        get: { store.settings.rotationOrder },
                        set: { newVal in
                            store.updateSettings { $0.rotationOrder = newVal }
                        }
                    )) {
                        ForEach(RotationOrder.allCases) { order in
                            Text(order.title).tag(order)
                        }
                    }

                    Picker("Nguồn từ cho Widget", selection: Binding(
                        get: { store.settings.filterMode },
                        set: { newVal in
                            store.updateSettings { $0.filterMode = newVal }
                        }
                    )) {
                        ForEach(WidgetFilterMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }

                    Button {
                        store.nextWordNow()
                    } label: {
                        Label("Đổi sang từ tiếp theo ngay", systemImage: "arrow.triangle.2.circlepath")
                    }
                } header: {
                    Text("Đổi từ theo thời gian (Ưu tiên)")
                } footer: {
                    Text("WidgetKit tự lập lịch sẵn 24 mốc thời gian liên tiếp cho cả Màn hình chính (2x2, 2x4) và Màn hình khoá mà không tốn pin. Đang có \(store.activePoolCount) từ trong bộ lọc hiện tại.")
                }

                // MARK: - 2. Rotate on Unlock / App Open + Shortcuts Guide
                Section {
                    Toggle("Đổi từ mỗi khi mở ứng dụng", isOn: Binding(
                        get: { store.settings.rotateOnAppOpen },
                        set: { newVal in
                            store.updateSettings { $0.rotateOnAppOpen = newVal }
                        }
                    ))

                    VStack(alignment: .leading, spacing: 6) {
                        Label("Mẹo tự đổi từ khi mở khoá / mở app bất kỳ", systemImage: "sparkles")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.accentColor)
                        Text("Do giới hạn bảo mật của iOS, ứng dụng không thể tự chạy nền ngay khoảnh khắc mở Face ID. Tuy nhiên VocabWidget đã tích hợp sẵn lệnh cho Apple Phím tắt (Shortcuts):")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text("1. Mở app Phím tắt (Shortcuts) → tab Tự động hoá → bấm +")
                            .font(.caption)
                        Text("2. Chọn sự kiện (vd: Khi mở ứng dụng Zalo/Facebook/Safari hoặc Khi thức dậy) → chọn Chạy ngay lập tức.")
                            .font(.caption)
                        Text("3. Chọn hành động: VocabWidget → \"Đổi từ vựng tiếp theo\".")
                            .font(.caption)
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Đổi từ sau khi mở khoá / Phím tắt iOS")
                }

                // MARK: - 3. Widget Appearance & Live Previews
                Section {
                    Picker("Chủ đề màu Widget", selection: Binding(
                        get: { store.settings.theme },
                        set: { newVal in
                            store.updateSettings { $0.theme = newVal }
                        }
                    )) {
                        ForEach(WidgetTheme.allCases) { theme in
                            Text(theme.title).tag(theme)
                        }
                    }

                    Toggle("Hiển thị phiên âm IPA", isOn: Binding(
                        get: { store.settings.showPhonetic },
                        set: { newVal in
                            store.updateSettings { $0.showPhonetic = newVal }
                        }
                    ))

                    Toggle("Hiển thị câu giải thích", isOn: Binding(
                        get: { store.settings.showDetail },
                        set: { newVal in
                            store.updateSettings { $0.showDetail = newVal }
                        }
                    ))

                    WidgetGalleryPreviewRow(
                        word: store.currentWidgetWord,
                        settings: store.settings
                    )
                    .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
                } header: {
                    Text("Giao diện & Xem trước Widget")
                }

                // MARK: - 4. How to Add Widgets
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("• Màn hình chính (2x2 hoặc 2x4): Nhấn giữ khoảng trống trên màn hình → bấm Sửa (+) → tìm \"VocabWidget\" → chọn cỡ Nhỏ (2x2) hoặc Vừa (2x4).")
                            .font(.caption)
                        Text("• Màn hình khoá: Nhấn giữ màn hình khoá → Tuỳ chỉnh → Màn hình khoá → bấm vào khung Widget dưới đồng hồ → chọn \"VocabWidget\".")
                            .font(.caption)
                    }
                    .foregroundColor(.secondary)
                    .padding(.vertical, 4)
                } header: {
                    Text("Hướng dẫn đưa ra màn hình")
                }

                // MARK: - 5. Sync Diagnostics & Danger Zone
                Section {
                    HStack {
                        Text("App Group đồng bộ")
                        Spacer()
                        Text(AppGroupHelper.containerURL != nil ? "Đã kết nối" : "Chế độ cục bộ")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(AppGroupHelper.containerURL != nil ? .green : .orange)
                    }
                    HStack {
                        Text("Mã Group")
                        Spacer()
                        Text(AppGroupHelper.resolvedGroupID)
                            .font(.caption2.monospaced())
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Button(role: .destructive) {
                        showClearConfirm = true
                    } label: {
                        Label("Xoá toàn bộ từ vựng", systemImage: "trash")
                    }
                } header: {
                    Text("Hệ thống & Dữ liệu")
                }
            }
            .navigationTitle("Cài đặt Widget")
            .confirmationDialog(
                "Xoá tất cả \(store.words.count) từ vựng?",
                isPresented: $showClearConfirm,
                titleVisibility: .visible
            ) {
                Button("Xoá toàn bộ", role: .destructive) {
                    store.clearAllWords()
                }
                Button("Huỷ", role: .cancel) {}
            }
        }
    }
}

private struct WidgetGalleryPreviewRow: View {
    let word: VocabWord
    let settings: WidgetSettings
    private var theme: WidgetTheme { settings.theme }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Xem trước: 2x2 & Màn hình khoá")
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)

            HStack(spacing: 12) {
                // 2x2 Preview
                VStack(alignment: .leading, spacing: 4) {
                    Text(word.level.rawValue)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(word.level.badgeColor)
                        .clipShape(Capsule())
                    Spacer()
                    Text(word.word)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundColor(theme.wordColor)
                        .lineLimit(1)
                    if !word.partOfSpeech.isEmpty {
                        Text("(\(word.partOfSpeech))")
                            .font(.system(size: 10))
                            .foregroundColor(theme.secondaryTextColor)
                    }
                    Text(word.meaning)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(theme.meaningColor)
                        .lineLimit(2)
                }
                .padding(12)
                .frame(width: 132, height: 132, alignment: .topLeading)
                .background(
                    LinearGradient(
                        colors: theme.backgroundGradient,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                // Lock Screen Preview
                VStack(alignment: .leading, spacing: 3) {
                    Text("Màn hình khoá")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(.white.opacity(0.6))
                    Spacer(minLength: 4)
                    Text(word.formattedHeadword)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(word.meaning)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.92))
                        .lineLimit(1)
                    if settings.showDetail && !word.detail.isEmpty {
                        Text(word.detail)
                            .font(.system(size: 10))
                            .foregroundColor(.white.opacity(0.75))
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .frame(maxWidth: .infinity, minHeight: 132, maxHeight: 132, alignment: .topLeading)
                .background(
                    LinearGradient(
                        colors: [Color(red: 0.05, green: 0.07, blue: 0.12), Color(red: 0.12, green: 0.16, blue: 0.28)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
    }
}
