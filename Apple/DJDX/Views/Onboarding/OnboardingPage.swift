import SwiftUI

enum OnboardingPage: String, Identifiable, CaseIterable {
    case before
    case after
    case share
    case data

    var id: Self { self }

    var games: [Game] {
        switch self {
        case .before, .data: [.iidxArcade, .soundVoltex, .danceDanceRevolution]
        case .after, .share: [.iidxArcade, .soundVoltex, .danceDanceRevolution, .polarisChord]
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .before: "Onboarding.Before.Title"
        case .after: "Onboarding.After.Title"
        case .share: "Onboarding.Share.Title"
        case .data: "Onboarding.Data.Title"
        }
    }

    var blurb: LocalizedStringKey {
        switch self {
        case .before: "Onboarding.Before.Blurb"
        case .after: "Onboarding.After.Blurb"
        case .share: "Onboarding.Share.Blurb"
        case .data: "Onboarding.Data.Blurb"
        }
    }
}

struct OnboardingPageView: View {

    let page: OnboardingPage

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 0.0) {
                Text(page.title)
                    .font(.largeTitle)
                    .fontWeight(.black)
                    .padding(.top, 12.0)
                Text(page.blurb)
                    .foregroundStyle(.secondary)
                    .padding(.top, 8.0)
                HStack(spacing: 12.0) {
                    ForEach(page.games) { game in
                        HStack(spacing: 4.0) {
                            if let iconResource = game.iconResource {
                                Image(iconResource)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 16.0, height: 16.0)
                            }
                            Text(verbatim: game.shortName)
                                .font(.playline(size: 11.0))
                        }
                    }
                }
                .foregroundStyle(.secondary)
                .accessibilityElement(children: .combine)
                .padding(.top, 12.0)
                preview
                    .padding(.top, 28.0)
                    .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                        content
                            .opacity(phase.isIdentity ? 1.0 : 0.0)
                            .offset(x: phase.value * 48.0)
                    }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18.0)
            .padding(.bottom, 12.0)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private var preview: some View {
        switch page {
        case .before: OnboardingBeforePreview()
        case .after: OnboardingAfterPreview()
        case .share: OnboardingSharePreview()
        case .data: OnboardingDataPreview()
        }
    }
}
