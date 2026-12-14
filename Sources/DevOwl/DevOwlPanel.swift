import DevOwlCore
import SwiftUI

struct DevOwlPanel: View {
    let model: DevOwlModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            if model.isOnboarded {
                GrowthCard(model: model)
                Divider()
                content
            } else {
                WelcomeView { model.completeOnboarding() }
            }
            Divider()
            footer
        }
        .frame(width: 400)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(model.freeSpace.map(DiskUsage.format) ?? "—")
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(model.isLowOnSpace ? .orange : .primary)
                Text("free").font(.title3).foregroundStyle(.secondary)
                if model.isLowOnSpace {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .help("Running low on disk space")
                }
            }
            if !model.results.isEmpty {
                Text(model.reclaimable > 0
                     ? "DevOwl can free up \(DiskUsage.format(model.reclaimable)) more"
                     : "No developer junk to clean")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
    }

    @ViewBuilder
    private var content: some View {
        if model.results.isEmpty {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Scanning your Mac…").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 120)
        } else {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(model.visibleResults + model.unavailableResults) { result in
                        RuleRow(model: model, result: result)
                        if model.expanded.contains(result.id) {
                            VStack(spacing: 0) {
                                ForEach(result.items, id: \.url) { item in
                                    ItemRow(model: model, result: result, item: item)
                                }
                            }
                            .padding(.bottom, 8)
                        }
                    }
                    if model.cleanRuleCount > 0 {
                        Label("\(model.cleanRuleCount) other checks: nothing to clean", systemImage: "checkmark.circle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14)
                            .frame(height: 32)
                    }
                }
                .padding(.vertical, 4)
            }
            // A ScrollView inside a MenuBarExtra window collapses to zero height
            // unless it's given one explicitly.
            .frame(height: model.listHeight)
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let message = model.message {
                Text(message).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if let last = model.lastScan {
                    Text("Scanned \(last, format: .relative(presentation: .named))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if model.isOnboarded {
                    Button {
                        Task { await model.scan() }
                    } label: {
                        if model.isScanning { ProgressView().controlSize(.small) } else { Text("Rescan") }
                    }
                    .disabled(model.isScanning)
                }
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(12)
    }
}

struct WelcomeView: View {
    let onStart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Hi, I'm DevOwl 🦉").font(.headline)
            Text("I find developer junk (build caches, stale node_modules, package caches, Docker leftovers) and clean it only when you say so.")
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 8) {
                point("lock.shield", "Your documents, photos and source code are never touched. Only known tool caches and build output.")
                point("hand.raised", "Nothing is removed without asking you first.")
                point("folder", "macOS may ask once for access to Desktop, Documents and Downloads. That's where I look for old projects.")
                point("network.slash", "Everything stays on your Mac. No account, no tracking.")
            }
            .font(.callout)
            Button(action: onStart) {
                Text("Scan my Mac").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(14)
    }

    private func point(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 18)
        }
    }
}

struct RuleRow: View {
    static let height: CGFloat = 46
    let model: DevOwlModel
    let result: RuleResult

    private var isEmpty: Bool { result.status != .ok || result.bytes == 0 }
    private var isExpanded: Bool { model.expanded.contains(result.id) }
    private var selectedBytes: Int64 { model.selectedBytes(result) }

    var body: some View {
        HStack(spacing: 8) {
            if model.isSelectable(result) {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: 12)
            } else {
                Color.clear.frame(width: 12)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(result.rule.name).font(.callout.weight(.medium))
                    if result.rule.safety == .caution && !isEmpty {
                        Image(systemName: "exclamationmark.circle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .help("Review before cleaning: \(result.rule.summary)")
                    }
                }
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if !isEmpty {
                Text(DiskUsage.format(selectedBytes)).font(.callout).monospacedDigit()
                if model.busyRules.contains(result.id) {
                    ProgressView().controlSize(.small).frame(width: 52)
                } else {
                    Button("Clean") { Task { await model.clean(result) } }
                        .controlSize(.small)
                        .disabled(selectedBytes == 0)
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: Self.height)
        .opacity(isEmpty ? 0.45 : 1)
        .contentShape(Rectangle())
        .onTapGesture {
            if model.isSelectable(result) {
                withAnimation(.snappy(duration: 0.2)) { model.toggleExpanded(result) }
            }
        }
        .contextMenu {
            if !result.items.isEmpty { Button("Show in Finder") { model.reveal(result) } }
        }
        .help(result.rule.summary)
    }

    private var subtitle: String {
        switch result.status {
        case .notApplicable(let why), .unavailable(let why): return why
        case .ok:
            var parts = [result.rule.group]
            let count = result.items.count
            if count > 1 {
                let selected = model.selectedItems(result).count
                parts.append(model.isSelectable(result) && selected != count ? "\(selected) of \(count) selected" : "\(count) items")
            }
            if let growth = model.weekly?.addedByRule[result.id], growth > 50_000_000 {
                parts.append("+\(DiskUsage.format(growth)) \(model.coversFullWeek ? "this week" : "new")")
            }
            return parts.joined(separator: " · ")
        }
    }
}

struct ItemRow: View {
    static let height: CGFloat = 26
    let model: DevOwlModel
    let result: RuleResult
    let item: ScanItem

    var body: some View {
        HStack(spacing: 8) {
            Toggle("", isOn: Binding(
                get: { model.isSelected(item, in: result) },
                set: { _ in model.toggle(item, in: result) }
            ))
            .toggleStyle(.checkbox)
            .labelsHidden()
            .controlSize(.small)
            Text(label)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.head)
                .help(DevOwlModel.displayPath(item.url))
            Spacer()
            if let date = item.lastModified {
                Text(date, format: .relative(presentation: .named))
                    .font(.caption2)
                    .foregroundStyle(model.isRecentlyUsed(item) ? AnyShapeStyle(.orange) : AnyShapeStyle(.tertiary))
                    .help(model.isRecentlyUsed(item) ? "Used recently. Cleaning it means your tools re-download or rebuild it." : "")
            }
            Text(DiskUsage.format(item.bytes))
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 64, alignment: .trailing)
        }
        .padding(.leading, 32)
        .padding(.trailing, 14)
        .frame(height: Self.height)
        .contextMenu { Button("Show in Finder") { model.reveal(item) } }
    }

    /// Projects read best by their folder name ("my-app/node_modules"); caches by item name.
    private var label: String {
        if case .projectArtifacts = result.rule.target {
            let parent = item.url.deletingLastPathComponent()
            return DevOwlModel.displayPath(parent)
        }
        return item.url.lastPathComponent
    }
}
