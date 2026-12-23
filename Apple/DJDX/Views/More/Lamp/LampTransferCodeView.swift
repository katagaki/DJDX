import CoreImage.CIFilterBuiltins
import SwiftUI

struct LampTransferCodeView: View {

    @Environment(\.dismiss) private var dismiss

    let identity: LampIdentity
    @State private var previousBrightness: CGFloat?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24.0) {
                    if let code = Self.code(for: identity.transferCode) {
                        Image(decorative: code, scale: 1.0)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .padding(20.0)
                            .background(.white, in: .rect(cornerRadius: 20.0))
                            .frame(maxWidth: 300.0)
                            .accessibilityElement()
                            .accessibilityLabel("Lamp.Send.Code")
                    }
                    VStack(spacing: 4.0) {
                        Text("Lamp.ContributorID")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(verbatim: identity.contributorID)
                            .font(.footnote.monospaced())
                    }
                    Text("Lamp.Send.Hint")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(24.0)
            }
            .navigationTitle("Lamp.Send")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        .onAppear {
            guard let screen = currentScreen else { return }
            previousBrightness = screen.brightness
            screen.brightness = 1.0
        }
        .onDisappear {
            if let previousBrightness { currentScreen?.brightness = previousBrightness }
        }
    }

    private var currentScreen: UIScreen? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }.first
    }

    static func code(for text: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let image = filter.outputImage else { return nil }
        return CIContext().createCGImage(image, from: image.extent)
    }
}
