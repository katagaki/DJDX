import SwiftUI

struct NewEntryCountView: View {
    let count: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 4.0) {
            Text("\(count)")
                .fontWidth(.standard)
                .foregroundStyle(count == 0 ? .secondary : .primary)
                .scaledFont(size: 20.0, relativeTo: .title3) { .scoreline(size: $0) }
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
