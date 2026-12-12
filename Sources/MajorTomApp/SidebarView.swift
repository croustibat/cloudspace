import GroundControl
import MajorTomCore
import SwiftUI

struct SidebarView: View {
    @Environment(GroundControlModel.self) private var model
    @Binding var selection: SidebarSelection?

    var body: some View {
        let current = selection ?? .space
        let cloud = model.destinationIsICloud || model.destinationCheck == .notSet
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(systemName: "icloud.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(LinearGradient(colors: [.white, Sky.cyan], startPoint: .top, endPoint: .bottom))
                    .accessibilityHidden(true)
                Text("CloudSpace").font(.system(size: 18, weight: .semibold, design: .rounded))
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 16)

            NavRow(title: "Space", systemImage: "chart.pie.fill", colors: [Sky.mint, Color(hex: 0x2BB5A0)],
                   selected: current == .space) { selection = .space }
            NavRow(title: "Clean", systemImage: "sparkles", colors: [Color(hex: 0xFFD27A), Color(hex: 0xFF8A6B)],
                   value: model.hasScanned ? ByteFormat.string(model.totalReclaimable) : nil, busy: model.isScanning,
                   selected: current == .all) { selection = .all }
            // ponytail: categories and hibernation stay reachable as sub-rows until the Clean screen gets its blocks.
            ForEach(model.categories, id: \.self) { category in
                SubRow(title: category.title, bytes: model.reclaimable(category: category),
                       selected: current == .category(category)) { selection = .category(category) }
            }
            SubRow(title: "Stale projects", bytes: model.staleStrippable, selected: current == .projects) {
                selection = .projects
            }
            NavRow(title: cloud ? "Move to iCloud" : "Move to NAS", systemImage: "icloud.and.arrow.up.fill",
                   colors: [Color(hex: 0x9BE7FF), Color(hex: 0x4C7DFF)],
                   value: model.offloadCandidateTotal > 0 ? ByteFormat.string(model.offloadCandidateTotal) : nil,
                   busy: model.isScanningOffloadCandidates, selected: current == .offload) { selection = .offload }
            NavRow(title: cloud ? "In iCloud" : "On the NAS", systemImage: "icloud.fill",
                   colors: [Color(hex: 0xE3F6FF), Sky.cyan],
                   value: model.offloadRecords.isEmpty ? nil : "\(model.offloadRecords.count)",
                   selected: current == .offloaded) { selection = .offloaded }
            NavRow(title: "History", systemImage: "chart.line.uptrend.xyaxis", colors: [Sky.violet, Color(hex: 0x7B5CFF)],
                   selected: current == .history) { selection = .history }
            Spacer(minLength: 16)
            DestinationCard()
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 14)
        .foregroundStyle(Sky.text)
    }
}

private struct NavRow: View {
    let title: String
    let systemImage: String
    let colors: [Color]
    var value: String? = nil
    var busy = false
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                GlyphTile(systemImage: systemImage, colors: colors)
                Text(title).font(.system(size: 14, weight: .medium)).lineLimit(1)
                Spacer(minLength: 4)
                if busy {
                    ProgressView().controlSize(.mini)
                } else if let value {
                    Text(value).monospacedDigit().foregroundStyle(Sky.subtext)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
            .background(selected ? .white.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(selected ? 0.16 : 0)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct SubRow: View {
    let title: String
    let bytes: Int64
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer(minLength: 4)
                Text(bytes > 0 ? ByteFormat.string(bytes) : "—").monospacedDigit()
            }
            .font(.system(size: 12))
            .foregroundStyle(selected ? Sky.text : Sky.subtext)
            .padding(.leading, 52)
            .padding(.trailing, 10)
            .padding(.vertical, 3)
            .contentShape(Rectangle())
            .background(selected ? .white.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct DestinationCard: View {
    @Environment(GroundControlModel.self) private var model

    var body: some View {
        let check = model.destinationCheck
        VStack(alignment: .leading, spacing: 4) {
            Text("DESTINATION").font(.system(size: 10, weight: .semibold)).kerning(0.6).foregroundStyle(Sky.subtext)
            Text(check == .notSet ? "Not chosen yet" : model.destinationName + (model.offloadDestination.map { " › " + $0.lastPathComponent } ?? ""))
                .fontWeight(.semibold)
                .lineLimit(2)
            HStack(spacing: 6) {
                Circle().fill(check.isReady ? Sky.mint : Sky.amber).frame(width: 7, height: 7)
                    .shadow(color: check.isReady ? Sky.mint : Sky.amber, radius: 4)
                Text(check.isReady ? "Ready" : "Not available").foregroundStyle(check.isReady ? Sky.mint : Sky.amber)
            }
            .help(check.message)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.09)))
    }
}

extension RuleCategory {
    var symbol: String {
        switch self {
        case .xcode: "hammer"
        case .android: "smartphone"
        case .javascript: "curlybraces"
        case .packageManagers: "shippingbox"
        case .ides: "chevron.left.forwardslash.chevron.right"
        case .containers: "cube"
        case .system: "gearshape"
        case .projects: "folder"
        case .files: "doc"
        }
    }
}

extension Tier {
    var color: Color {
        switch self {
        case .safe: .green
        case .costsTime: .orange
        case .review: .red
        }
    }

    var title: String {
        switch self {
        case .safe: "Safe"
        case .costsTime: "Costs time"
        case .review: "Review"
        }
    }

    var explanation: String {
        switch self {
        case .safe: "Comes back by itself; nothing for you to do."
        case .costsTime: "Works again after a re-download or rebuild you'll notice."
        case .review: "Your data, or not automatically recoverable."
        }
    }
}

struct TierBadge: View {
    let tier: Tier

    var body: some View {
        Text(tier.title)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .foregroundStyle(tier.color)
            .background(tier.color.opacity(0.14), in: Capsule())
            .help(tier.explanation)
    }
}
