import SwiftUI

struct StatusCard: View {
    var title: String
    var value: String?
    var systemImage: String
    var accent: Color = DashboardPalette.accent

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .foregroundStyle(accent)
                    .frame(width: 18)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(DashboardPalette.mutedText)
            }

            Text(displayValue)
                .font(.title3)
                .fontWeight(.medium)
                .foregroundStyle(DashboardPalette.text)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(13)
        .background(DashboardPalette.surface.opacity(0.86))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(accent.opacity(0.78))
                .frame(height: 3)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(DashboardPalette.line.opacity(0.38), lineWidth: 1)
        )
    }

    private var displayValue: String {
        guard let value, !value.isEmpty else {
            return "未知"
        }
        return value
    }
}
