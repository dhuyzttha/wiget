import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: VocabStore
    @State private var showClearConfirm: Bool = false
    @State private var isEnrichingMissing: Bool = false

    private let levelColumns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var body: some View {
        NavigationStack {
            Form {
                // 1. Multi-select categories / levels for Widget
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Chọn loại từ hiển thị (chọn nhiều)")
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            Button("Tất cả") {
                                store.updateSettings { $0.selectedLevels = CEFRLevel.allCases }
                            }
                            .font(.caption.weight(.semibold))
                            .buttonStyle(.plain)
                            .foregroundColor(.accentColor)
                        }

                        LazyVGrid(columns: levelColumns, spacing: 8) {
                            ForEach(CEFRLevel.allCases) { level in
                                let isOn = store.settings.selectedLevels.contains(level)
                                let count = store.count(for: level)
                                Button {
                                    store.toggleLevelSelection(level)
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                                            .font(.caption)
                                        Text("\(level.rawValue) (\(count))")
                                            .font(.caption.weight(.semibold))
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.8)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .padding(.horizontal, 6)
                                    .background(isOn ? level.badgeColor : Color(uiColor: .secondarySystemFill))
                                    .foregroundColor(isOn ? .white : .primary)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.vertical, 4)

                    Toggle("Ẩn từ đã thuộc", isOn: Binding(
                        get: { store.settings.onlyUnmastered },
                        set: { newVal in store.updateSettings { $0.onlyUnmastered = newVal } }
                    ))

                    Toggle("Chỉ hiện từ yêu thích", isOn: Binding(
                        get: { store.settings.onlyFavorites },
                        set: { newVal in store.updateSettings { $0.onlyFavorites = newVal } }
                    ))
                } header: {
                    Text("Nguồn từ trên Widget")
                } footer: {
                    if store.activePoolCount == 0 {
                        Text("Nhóm đã chọn (\(store.settings.selectedLevelsSummary)) hiện có 0 từ. Hãy thêm từ ở tab Thêm từ.")
                            .foregroundColor(.orange)
                    } else {
                        Text("Đang xoay vòng \(store.activePoolCount) từ thuộc: \(store.settings.selectedLevelsSummary).")
                    }
                }

                // 2. Time-based Rotation
                Section("Lịch đổi từ") {
                    Picker("Đổi từ sau mỗi", selection: Binding(
                        get: { store.settings.rotationInterval },
                        set: { newVal in store.updateSettings { $0.rotationInterval = newVal } }
                    )) {
                        ForEach(RotationInterval.allCases) { interval in
                            Text(interval.title).tag(interval)
                        }
                    }

                    Picker("Thứ tự", selection: Binding(
                        get: { store.settings.rotationOrder },
                        set: { newVal in store.updateSettings { $0.rotationOrder = newVal } }
                    )) {
                        ForEach(RotationOrder.allCases) { order in
                            Text(order.title).tag(order)
                        }
                    }
                }

                // 3. Appearance
                Section("Giao diện Widget") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Màu nền")
                            .font(.subheadline)

                        HStack(spacing: 14) {
                            ForEach(WidgetTheme.allCases) { theme in
                                let isSelected = store.settings.theme == theme
                                Button {
                                    store.updateSettings { $0.theme = theme }
                                } label: {
                                    ZStack {
                                        Circle()
                                            .fill(
                                                LinearGradient(
                                                    colors: theme.backgroundGradient,
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                )
                                            )
                                            .frame(width: 38, height: 38)
                                            .overlay(
                                                Circle()
                                                    .stroke(theme.meaningColor, lineWidth: isSelected ? 3 : 1)
                                            )

                                        if isSelected {
                                            Image(systemName: "checkmark")
                                                .font(.caption.bold())
                                                .foregroundColor(theme == .pureLight ? .black : .white)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.vertical, 4)

                    Toggle("Hiển thị phiên âm IPA", isOn: Binding(
                        get: { store.settings.showPhonetic },
                        set: { newVal in store.updateSettings { $0.showPhonetic = newVal } }
                    ))

                    Toggle("Hiển thị giải thích ngắn", isOn: Binding(
                        get: { store.settings.showDetail },
                        set: { newVal in store.updateSettings { $0.showDetail = newVal } }
                    ))
                }

                // 4. Unlock / Shortcuts
                Section("Đổi từ khi mở khoá / mở App") {
                    Toggle("Đổi từ mỗi khi mở App", isOn: Binding(
                        get: { store.settings.rotateOnAppOpen },
                        set: { newVal in store.updateSettings { $0.rotateOnAppOpen = newVal } }
                    ))

                    DisclosureGroup("Cách tự đổi bằng Phím tắt iOS") {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("1. Mở app Phím tắt (Shortcuts) → Tự động hoá → bấm +.")
                            Text("2. Chọn sự kiện (vd: Khi mở Zalo/Safari hoặc Khi thức dậy) → Chạy ngay lập tức.")
                            Text("3. Chọn VocabWidget → \"Đổi từ vựng tiếp theo\".")
                        }
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.vertical, 4)
                    }
                }

                // 5. Sync & Maintenance
                Section("Đồng bộ & Dữ liệu") {
                    HStack {
                        Text("Kết nối Widget")
                        Spacer()
                        HStack(spacing: 5) {
                            Circle()
                                .fill(store.syncStatus.isSynced ? Color.green : Color.orange)
                                .frame(width: 8, height: 8)
                            Text(store.syncStatus.label)
                                .font(.caption.weight(.medium))
                                .foregroundColor(store.syncStatus.isSynced ? .green : .orange)
                        }
                    }

                    Button {
                        store.forceSyncWidgetNow()
                    } label: {
                        Label("Đồng bộ Widget ngay", systemImage: "arrow.clockwise")
                    }

                    Button {
                        store.removeDuplicatesNow()
                    } label: {
                        Label("Dọn từ trùng lặp", systemImage: "sparkles")
                    }

                    Button {
                        Task {
                            isEnrichingMissing = true
                            _ = await store.enrichExistingMissingWords()
                            isEnrichingMissing = false
                        }
                    } label: {
                        if isEnrichingMissing {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text("Đang bổ sung phiên âm & cách dùng...")
                            }
                        } else {
                            Label("Bổ sung phiên âm & cách dùng còn thiếu", systemImage: "waveform")
                        }
                    }
                    .disabled(isEnrichingMissing)

                    DisclosureGroup("Hướng dẫn thêm Widget ra màn hình") {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("• Màn hình chính (2x2 hoặc 2x4): Nhấn giữ màn hình → bấm Sửa (+) → tìm VocabWidget.")
                            Text("• Màn hình khoá: Nhấn giữ màn hình khoá → Tuỳ chỉnh → bấm khung Widget dưới đồng hồ → chọn VocabWidget.")
                        }
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.vertical, 4)
                    }

                    Button(role: .destructive) {
                        showClearConfirm = true
                    } label: {
                        Label("Xoá toàn bộ từ vựng", systemImage: "trash")
                    }
                }
            }
            .navigationTitle("Widget")
            .confirmationDialog(
                "Xoá toàn bộ \(store.words.count) từ vựng?",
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
