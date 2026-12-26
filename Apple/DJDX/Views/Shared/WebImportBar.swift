import SwiftUI

struct WebImportBar: View {
    @Binding var importToDate: Date
    let action: () -> Void

    var body: some View {
        VStack(spacing: 16.0) {
            HStack(spacing: 8.0) {
                DatePicker("Calendar.Import.SelectDate",
                           selection: $importToDate,
                           in: ...Date.now,
                           displayedComponents: .date)
                .datePickerStyle(.compact)
            }
            Button(action: action) {
                VStack(spacing: 8.0) {
                    Image(systemName: "globe")
                        .font(.system(size: 24))
                        .frame(maxHeight: 30.0)
                    Text(.calendarImportFromWeb)
                        .fontWeight(.medium)
                        .font(.subheadline)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.accent)
                .foregroundStyle(.white)
                .adaptiveClipShape()
            }
        }
        .padding(12.0)
    }
}
