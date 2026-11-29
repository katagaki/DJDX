import SwiftUI

struct IIDXClearTypeDetailRow: View {
    var title: String
    var value: String

    init(_ title: String, value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        HStack {
            Text(title)
                .cardLabel()
                .foregroundStyle(.secondary)
            Spacer()
            IIDXMetallicText.clearType(value)
                .playline(.caption)
        }
    }
}
