import SwiftUI

struct SectionListHeaderModifier: ViewModifier {
    func body(content: Content) -> some View {
        HStack(spacing: 10.0) {
            content
                .sectionHeaderTitle()
                .foregroundStyle(Color.primary)
            Rectangle()
                .fill(Color.hairline)
                .frame(height: 1.0)
        }
        .padding(.top, 14.0)
        .padding(.bottom, 6.0)
    }
}

struct SectionListHeader: View {
    let text: String

    var body: some View {
        Text(LocalizedStringKey(text))
            .sectionListHeader()
    }
}

struct TitledSection<Content: View>: View {
    let title: LocalizedStringKey
    let content: Content

    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        Section {
            content
        } header: {
            Text(title)
                .sectionListHeader()
        }
        .clearSection()
    }
}

extension View {
    func sectionListHeader() -> some View {
        modifier(SectionListHeaderModifier())
    }

    func sectionStyle() -> some View {
        listSectionSeparator(.hidden)
    }

    func clearSection() -> some View {
        listSectionSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}
