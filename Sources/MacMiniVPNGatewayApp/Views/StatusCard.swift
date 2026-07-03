import SwiftUI

struct StatusCard: View {
    var title: String
    var value: String?
    var systemImage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: systemImage)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(displayValue)
                .font(.title3)
                .fontWeight(.medium)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var displayValue: String {
        guard let value, !value.isEmpty else {
            return "Unknown"
        }
        return value
    }
}
