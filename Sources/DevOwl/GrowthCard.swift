import DevOwlCore
import SwiftUI

/// "What's eating your disk this week": new junk per tool.
struct GrowthCard: View {
    let model: DevOwlModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            if let growth = model.weekly, growth.scanCount >= 2 {
                if growth.topGrowers(minBytes: Growth.noticeableBytes).isEmpty {
                    Text("No new developer junk. Nice.").font(.callout)
                } else {
                    Text("+\(DiskUsage.format(growth.total)) of new dev junk")
                        .font(.callout.weight(.medium))
                    let top = Array(growth.topGrowers(minBytes: Growth.noticeableBytes).prefix(3))
                    let largest = top.first?.bytes ?? 1
                    ForEach(top, id: \.ruleID) { grower in
                        GrowerRow(name: model.ruleName(grower.ruleID), bytes: grower.bytes,
                                  fraction: Double(grower.bytes) / Double(max(largest, 1)))
                    }
                }
            } else {
                Text("DevOwl checks every 6 hours. Come back later to see what's eating your disk.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var title: String {
        guard let since = model.weekly?.since else { return "What's eating your disk" }
        if model.coversFullWeek { return "This week" }
        return "Since " + since.formatted(.relative(presentation: .named))
    }
}

private struct GrowerRow: View {
    let name: String
    let bytes: Int64
    let fraction: Double

    var body: some View {
        HStack(spacing: 8) {
            Text(name).font(.caption).lineLimit(1).frame(width: 140, alignment: .leading)
            GeometryReader { geo in
                Capsule()
                    .fill(.orange.gradient)
                    .frame(width: max(4, geo.size.width * fraction), height: 6)
                    .frame(maxHeight: .infinity, alignment: .center)
            }
            .frame(height: 12)
            Text("+" + DiskUsage.format(bytes))
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 70, alignment: .trailing)
        }
    }
}
