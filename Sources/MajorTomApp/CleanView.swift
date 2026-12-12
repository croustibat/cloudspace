import GroundControl
import MajorTomCore
import SwiftUI

/// Clean: each rule is a block sized by what it frees. Click a block to pick it; its corner button opens its items.
struct CleanView: View {
    @Environment(GroundControlModel.self) private var model
    let category: RuleCategory?
    let select: (SidebarSelection) -> Void
    // `--select-rule <id>` (dev aid for snapshots) opens a rule's items.
    @State private var openRuleID: String? = Snapshotter.argument("--select-rule")

    var body: some View {
        Group {
            if let id = openRuleID, let rule = model.rule(id: id) {
                VStack(alignment: .leading, spacing: 0) {
                    Button { openRuleID = nil } label: {
                        Label("All blocks", systemImage: "chevron.left").fontWeight(.semibold)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Sky.cyan)
                    .padding(.horizontal, 20)
                    .padding(.top, 14)
                    RuleDetailView(rule: rule).id(rule.id)
                }
            } else {
                board
            }
        }
        .onChange(of: category) { openRuleID = nil }
    }

    private var board: some View {
        let rules = model.rules(in: category)
        let found = rules.filter { model.reclaimable(ruleID: $0.id) > 0 }
        let visibleTotal = found.reduce(Int64(0)) { $0 + model.reclaimable(ruleID: $1.id) }
        // ponytail: past 8 blocks, or under 3 % each, rules drop to the list below, so every block stays readable.
        let big = Array(found.filter { model.reclaimable(ruleID: $0.id) * 100 >= visibleTotal * 3 }.prefix(8))
        var blocks = big.map { Block(rule: $0, bytes: model.reclaimable(ruleID: $0.id)) }
        if category == nil, model.staleStrippable > 0 {
            blocks.append(Block(staleProjects: model.staleProjects.count, bytes: model.staleStrippable))
            blocks.sort { $0.bytes > $1.bytes }
        }
        let rest = rules.filter { rule in !big.contains { $0.id == rule.id } }
        let plan = model.plan
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .lastTextBaseline) {
                    Text("Clean").font(.system(size: 44, weight: .light, design: .rounded))
                    Spacer()
                    ScanStatusLine().foregroundStyle(Sky.subtext)
                }
                HStack(alignment: .center, spacing: 24) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Sky.size(plan.estimatedBytes)).font(Sky.number(40)).monospacedDigit()
                        Text("picked, of \(Sky.size(model.totalReclaimable))").foregroundStyle(Sky.subtext)
                    }
                    .accessibilityElement(children: .combine)
                    HStack(spacing: 8) {
                        ForEach(Tier.allCases, id: \.self) { tier in
                            let bytes = found.filter { $0.tier == tier }.reduce(Int64(0)) { $0 + model.reclaimable(ruleID: $1.id) }
                            if bytes > 0 { TierChip(tier: tier, bytes: bytes) }
                        }
                    }
                    Spacer(minLength: 8)
                    Button(plan.isEmpty ? "Pick something" : "Review and clean…") { Task { await model.review() } }
                        .buttonStyle(BrightButtonStyle())
                        .disabled(plan.isEmpty)
                        .help("Nothing is removed before you confirm the review (⌘↩)")
                }
                if model.categories.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            FilterChip(title: "Everything", selected: category == nil) { select(.all) }
                            ForEach(model.categories, id: \.self) { c in
                                FilterChip(title: c.title, selected: category == c) { select(.category(c)) }
                            }
                        }
                    }
                }
                if blocks.isEmpty {
                    EmptyBoard(scanning: model.isScanning, noRules: rules.isEmpty)
                } else {
                    Text("Click a block to pick it. Bigger block, more space.").foregroundStyle(Sky.subtext)
                    BlockMap(blocks: blocks) { block in
                        if let id = block.ruleID { openRuleID = id } else { select(.projects) }
                    }
                    .containerRelativeFrame(.vertical) { height, _ in max(320, height - 380) }
                }
                if !rest.isEmpty {
                    RestList(rules: rest) { openRuleID = $0 }
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 24)
        }
        .scrollContentBackground(.hidden)
    }
}

private struct Block: Identifiable {
    let id: String
    let ruleID: String?
    let title: String
    let note: String
    let tier: Tier
    let bytes: Int64

    init(rule: Rule, bytes: Int64) {
        (id, ruleID, title, note, tier, self.bytes) = (rule.id, rule.id, rule.title, rule.regenCost, rule.tier, bytes)
    }

    init(staleProjects count: Int, bytes: Int64) {
        (id, ruleID, tier, self.bytes) = ("stale-projects", nil, .costsTime, bytes)
        title = "Build output of stale projects"
        note = "\(count) project\(count == 1 ? "" : "s") untouched for months. Reinstalled when you reopen one."
    }
}

private struct BlockMap: View {
    let blocks: [Block]
    let open: (Block) -> Void

    var body: some View {
        GeometryReader { geo in
            let sum = blocks.reduce(0.0) { $0 + Double($1.bytes) }
            // A floor keeps the smallest blocks readable (≥ ~100 pt a side); their label still says their real size.
            let rects = Treemap.layout(blocks.map { max(Double($0.bytes), sum * 0.10) },
                                       in: CGRect(origin: .zero, size: geo.size))
            ForEach(Array(zip(blocks, rects)), id: \.0.id) { block, rect in
                BlockTile(block: block, size: rect.size) { open(block) }
                    .frame(width: max(0, rect.width - 8), height: max(0, rect.height - 8))
                    .position(x: rect.midX, y: rect.midY)
            }
        }
    }
}

private struct BlockTile: View {
    @Environment(GroundControlModel.self) private var model
    let block: Block
    let size: CGSize
    let open: () -> Void

    var body: some View {
        let state = block.ruleID.map { model.checkState(ruleID: $0) } ?? CheckState.none
        let on = state == .all
        let color = block.tier.sky
        let sub = on ? Sky.ink.opacity(0.72) : Sky.subtext
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let compact = size.width < 150 || size.height < 110
        Button {
            if let id = block.ruleID { model.setAllChecked(!on, ruleID: id) } else { open() }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Circle().fill(on ? Sky.ink : color).frame(width: 7, height: 7)
                    if !compact { Text(state == .some ? "Partly picked" : block.tier.fate) }
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(sub)
                Text(block.title).font(.system(size: 13, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.85)
                Text(Sky.size(block.bytes)).font(Sky.number(compact ? 17 : 22)).monospacedDigit()
                if !compact, size.height > 130 {
                    Text(block.note).font(.system(size: 12)).foregroundStyle(sub).lineLimit(3)
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 14)
            .padding(.trailing, compact ? 12 : 30)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(on ? Sky.ink : Sky.text)
            .background(on ? color : color.opacity(state == .some ? 0.28 : 0.10), in: shape)
            .overlay(shape.strokeBorder(state == .none ? .white.opacity(0.1) : color,
                                        style: StrokeStyle(lineWidth: 1, dash: block.ruleID == nil ? [5, 4] : [])))
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .overlay(alignment: compact ? .bottomTrailing : .topTrailing) {
            Button(action: open) {
                Image(systemName: "chevron.right.circle.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(on ? Sky.ink.opacity(0.6) : Sky.subtext)
            }
            .buttonStyle(.plain)
            .padding(8)
            .help(block.ruleID == nil ? "Open stale projects" : "See what's inside")
            .accessibilityLabel(block.ruleID == nil ? "Open stale projects" : "See what's inside \(block.title)")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(block.title), \(Sky.size(block.bytes)), \(block.tier.fate)")
        .accessibilityValue(block.ruleID == nil ? "" : state == .all ? "Picked" : state == .some ? "Partly picked" : "Not picked")
        .help(block.ruleID == nil ? "Opens the stale projects" : on ? "Click to unpick" : "Click to pick everything in it")
    }
}

/// Small finds, report-only rules, commands and rules that found nothing: one line each, nothing found folded away.
private struct RestList: View {
    @Environment(GroundControlModel.self) private var model
    let rules: [Rule]
    let open: (String) -> Void
    @State private var showEmpty = false

    var body: some View {
        let (withFinds, empty) = rules.reduce(into: ([Rule](), [Rule]())) { parts, rule in
            let hasSomething = model.totalFound(ruleID: rule.id) > 0 || !model.actions(ruleID: rule.id).isEmpty
                || model.results[rule.id]?.error != nil || model.scanningRuleIDs.contains(rule.id)
            if hasSomething { parts.0.append(rule) } else { parts.1.append(rule) }
        }
        VStack(alignment: .leading, spacing: 4) {
            ForEach(withFinds) { RuleLine(rule: $0) { open($0) } }
            if !empty.isEmpty {
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { showEmpty.toggle() }
                } label: {
                    Label("Nothing found in \(empty.count) rule\(empty.count == 1 ? "" : "s")",
                          systemImage: showEmpty ? "chevron.down" : "chevron.right")
                        .foregroundStyle(Sky.subtext)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if showEmpty {
                    ForEach(empty) { RuleLine(rule: $0) { open($0) } }
                }
            }
        }
        .glassCard(padding: 16, radius: 20)
    }
}

private struct RuleLine: View {
    @Environment(GroundControlModel.self) private var model
    let rule: Rule
    let open: (String) -> Void

    var body: some View {
        let state = model.checkState(ruleID: rule.id)
        let cleanable = model.reclaimable(ruleID: rule.id) > 0
        HStack(spacing: 10) {
            Button { model.setAllChecked(state != .all, ruleID: rule.id) } label: {
                Image(systemName: state == .all ? "checkmark.circle.fill" : state == .some ? "minus.circle.fill" : "circle")
                    .font(.system(size: 16))
                    .foregroundStyle(cleanable ? rule.tier.sky : Sky.subtext.opacity(0.3))
            }
            .buttonStyle(.plain)
            .disabled(!cleanable)
            .accessibilityLabel(state == .all ? "Unpick \(rule.title)" : "Pick \(rule.title)")
            Button { open(rule.id) } label: {
                HStack(spacing: 10) {
                    Text(rule.title).lineLimit(1)
                    Text(rule.tier.fate).font(.caption).foregroundStyle(rule.tier.sky)
                    Spacer(minLength: 8)
                    status
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(Sky.subtext)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 5)
    }

    @ViewBuilder private var status: some View {
        let reclaimable = model.reclaimable(ruleID: rule.id)
        let found = model.totalFound(ruleID: rule.id)
        let actions = model.actions(ruleID: rule.id).count
        if model.scanningRuleIDs.contains(rule.id) {
            ProgressView().controlSize(.small)
        } else if let result = model.results[rule.id], result.error != nil {
            Label(result.deniedPaths.isEmpty ? "Couldn't read" : "Locked", systemImage: "lock.fill")
                .foregroundStyle(Sky.amber)
        } else if reclaimable > 0 {
            Text(Sky.size(reclaimable)).fontWeight(.semibold).monospacedDigit()
        } else if found > 0 {
            Text("\(Sky.size(found)) · shown only").foregroundStyle(Sky.subtext).monospacedDigit()
        } else if actions > 0 {
            Text("\(actions) command\(actions == 1 ? "" : "s")").foregroundStyle(Sky.subtext)
        } else {
            Text("—").foregroundStyle(Sky.subtext)
        }
    }
}

private struct TierChip: View {
    let tier: Tier
    let bytes: Int64

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(tier.sky).frame(width: 9, height: 9).accessibilityHidden(true)
            Text(tier.fate)
            Text(Sky.size(bytes)).fontWeight(.semibold).monospacedDigit()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        .help(tier.explanation)
    }
}

private struct FilterChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.white.opacity(selected ? 0.16 : 0.05), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(selected ? 0.22 : 0.08)))
                .foregroundStyle(selected ? Sky.text : Sky.subtext)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct EmptyBoard: View {
    let scanning: Bool
    let noRules: Bool

    var body: some View {
        VStack(spacing: 10) {
            if scanning {
                ProgressView()
                Text("Scanning…").foregroundStyle(Sky.subtext)
            } else {
                Image(systemName: "sparkles").font(.system(size: 34)).foregroundStyle(Sky.mint).accessibilityHidden(true)
                Text(noRules ? "Every rule here is turned off in Settings." : "Nothing to clean here.")
                    .foregroundStyle(Sky.subtext)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 220)
        .glassCard()
    }
}
