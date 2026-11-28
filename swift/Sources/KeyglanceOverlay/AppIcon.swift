import SwiftUI

/// The Raycast extension icon, rendered with `--icon`.
struct AppIcon: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 112, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color(hex: 0x7B6CFF), Color(hex: 0x3FB8FF)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
            RoundedRectangle(cornerRadius: 112, style: .continuous)
                .fill(RadialGradient(colors: [Color.white.opacity(0.35), .clear], center: .topLeading, startRadius: 0, endRadius: 420))

            VStack(spacing: 18) {
                HStack(spacing: 18) { cap("K", 0xFF8FA3); cap("G", 0x8AB8FF) }
                HStack(spacing: 18) { cap("⌥", 0x7EE0B5, small: true); cap("⇧", 0xFFC46B, small: true) }
            }
        }
        .padding(16)
    }

    private func cap(_ text: String, _ tint: UInt32, small: Bool = false) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 38, style: .continuous)
                .fill(LinearGradient(colors: [Color.white.opacity(0.95), Color.white.opacity(0.78)], startPoint: .top, endPoint: .bottom))
                .shadow(color: Color.black.opacity(0.25), radius: 14, y: 10)
            Text(text)
                .font(.system(size: small ? 72 : 96, weight: .semibold, design: .rounded))
                .foregroundColor(Color(hex: 0x24233A))
            VStack {
                Spacer()
                Capsule().fill(Color(hex: tint)).frame(width: 56, height: 9).padding(.bottom, 18)
            }
        }
        .frame(width: 170, height: 170)
    }
}
