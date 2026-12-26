import SwiftUI

struct WidgetNoDataView: View {
    let systemImage: String

    var body: some View {
        VStack(spacing: 8.0) {
            Image(systemName: systemImage)
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("Shared.IIDX.NoData")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
