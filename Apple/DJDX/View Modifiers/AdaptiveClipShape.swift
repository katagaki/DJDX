import SwiftUI

extension View {
    func adaptiveClipShape() -> some View {
        clipShape(.rect(cornerRadius: 12.0))
    }
}
