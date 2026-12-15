import SwiftUI
import WidgetKit

struct VocabDisplayWidget: Widget {
    let kind: String = "VocabDisplayWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: VocabTimelineProvider()) { entry in
            VocabWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Từ vựng tiếng Anh")
        .description("Hiển thị từ vựng tiếng Anh tự động đổi theo thời gian trên Màn hình chính (2x2, 2x4) và Màn hình khoá.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryRectangular,
            .accessoryInline
        ])
    }
}

@main
struct VocabWidgetBundle: WidgetBundle {
    var body: some Widget {
        VocabDisplayWidget()
    }
}
