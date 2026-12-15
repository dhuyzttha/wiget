import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: VocabStore
    @State private var showClearConfirm: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                // 1. Time-based Rotation (Priority)
                Section("Lịch đổi từ trên Widget") {
                    Picker("Đổi từ sau mỗi", selection: Binding(
                        get: { store.settings.rotationInterval },
                        set: { newVal in
                            store.updateSettings { $0.rotationInterval = newVal }
                        }
                    )) {
                        ForEach(RotationInterval.allCases) { interval in
                            Text(interval.title).tag(interval)
                        }
                    }

                    Picker("Hiển thị nhóm từ", selection: Binding(
                        get: { store.settings.filterMode },
                        set: { newVal in
                            store.updateSettings { $0.filterMode = newVal }
                        }
                    )) {
                        ForEach(WidgetFilterMode.allCases) { mode in
                            Text("\(mode.title) (\(store.count(for: mode)))").tag(mode)
                        }
                    }

                    Picker("Thứ tự", selection: Binding(
                        get: { store.settings.rotationOrder },
                        set: { newVal in
                            store.updateSettings { $0.rotationOrder = newVal }
                        }
                    )) {
                        ForEach(RotationOrder.allCases) { order in
                            Text(order.title).tag(order)
                        }
                    }

                    if store.activePoolCount == 0 {
                        Label("Nhóm \"\(store.settings.filterMode.title)\" hiện chưa có từ — Widget sẽ tạm hiển thị từ các nhóm khác.", systemImage: "info.circle")
                            .font(.caption)
                            .foregroundColor(.orange)
                    }
                }

                // 2. Clean Appearance Controls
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
                        set: { newVal in
                            store.updateSettings { $0.showPhonetic = newVal }
                        }
                    ))

                    Toggle("Hiển thị giải thích ngắn", isOn: Binding(
                        get: { store.settings.showDetail },
                        set: { newVal in
                            store.updateSettings { $0.showDetail = newVal }
                        }
                    ))
                }

                // 3. Unlock / Shortcuts Automation (Collapsed guide to keep UI clean)
                Section("Đổi từ khi mở khoá / mở App") {
                    Toggle("Đổi từ mỗi khi mở App", isOn: Binding(
                        get: { store.settings.rotateOnAppOpen },
                        set: { newVal in
                            store.updateSettings { $0.rotateOnAppOpen = newVal }
                        }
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

                // 4. Sync Status & Maintenance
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
                        Label("Đồng bộ lại Widget ngay", systemImage: "arrow.clockwise")
                    }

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
