import SwiftUI

struct OnboardingView: View {

    var onContinue: () -> Void

    @AppStorage(wrappedValue: IIDXVersion.zinrai, "Global.IIDX.Version") private var iidxVersion: IIDXVersion
    private let pages = OnboardingPage.allCases
    @State private var currentPage: OnboardingPage?

    private var current: OnboardingPage { currentPage ?? pages[0] }
    private var isLastPage: Bool { current == pages.last }

    var body: some View {
        NavigationStack {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0.0) {
                    ForEach(pages) { page in
                        OnboardingPageView(page: page)
                            .containerRelativeFrame(.horizontal)
                            .id(page)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $currentPage)
            .scrollIndicators(.hidden)
            .clipped()
            .background {
                LinearGradient(
                    colors: [.accent.opacity(0.12), .clear],
                    startPoint: .top,
                    endPoint: .center
                )
                .ignoresSafeArea()
            }
            .safeAreaInset(edge: .bottom, spacing: 0.0) {
                VStack(spacing: 16.0) {
                    pageIndicator
                    continueButton
                }
                .padding()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarVisibility(.visible, for: .navigationBar)
            .toolbar {
                if !isLastPage {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Onboarding.Skip", action: onContinue)
                    }
                }
            }
        }
        .animation(.smooth.speed(2.0), value: current)
        .interactiveDismissDisabled()
        .presentationDragIndicator(.hidden)
        .onAppear {
            ExternalDataPrefetcher.shared.startIfNeeded(iidxVersion: iidxVersion)
        }
    }

    private var pageIndicator: some View {
        HStack(spacing: 4.0) {
            ForEach(pages) { page in
                Rectangle()
                    .fill(page == current ? AnyShapeStyle(.accent) : AnyShapeStyle(Color.hairline))
                    .frame(width: page == current ? 24.0 : 10.0, height: 3.0)
            }
        }
        .accessibilityHidden(true)
    }

    private var continueButton: some View {
        Button {
            if isLastPage {
                onContinue()
            } else if let index = pages.firstIndex(of: current) {
                withAnimation(.smooth) { currentPage = pages[index + 1] }
            }
        } label: {
            Text(isLastPage ? "Onboarding.Continue" : "Onboarding.Next")
                .fontWeight(.bold)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6.0)
        }
        .clipShape(.capsule)
        .tint(.accent)
        .buttonStyle(.glassProminent)
    }
}

extension OnboardingView {
    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    static func shouldShow(currentVersion: String, lastSeenVersion: String) -> Bool {
        guard let current = majorMinor(currentVersion) else { return false }
        guard let last = majorMinor(lastSeenVersion) else { return true }
        if current.major != last.major { return current.major > last.major }
        return current.minor > last.minor
    }

    static func majorMinor(_ version: String) -> (major: Int, minor: Int)? {
        let components = version.split(separator: ".")
        guard let major = components.first.flatMap({ Int($0) }) else { return nil }
        let minor = components.count > 1 ? (Int(components[1]) ?? 0) : 0
        return (major, minor)
    }
}
