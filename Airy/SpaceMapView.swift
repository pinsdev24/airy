import AppKit
import CleanerKit
import SwiftUI

struct SpaceMapView: View {
    @Environment(AppModel.self) private var model
    @State private var trail: [SpaceNode] = []
    @State private var hovered: String?

    private var current: SpaceNode? { trail.last ?? model.report.spaceMap }

    var body: some View {
        Group {
            if let current {
                HStack(spacing: 0) {
                    VStack(spacing: 12) {
                        Breadcrumbs(root: model.report.spaceMap, trail: $trail)
                        Sunburst(node: current, hovered: $hovered) { open($0) }
                            .padding(24)
                    }
                    .frame(minWidth: 340, maxWidth: .infinity)
                    Divider()
                    SpaceList(node: current, hovered: $hovered) { open($0) }
                        .frame(width: 320)
                }
            } else if model.runningJob.map(isSpaceMap) == true {
                ProgressView(model.progress.phase).padding()
            } else {
                ContentUnavailableView {
                    Label(Destination.spaceMap.title, systemImage: Destination.spaceMap.symbol)
                } description: {
                    Text(Destination.spaceMap.summary)
                } actions: {
                    Button("Map My Home Folder") { model.scan(.spaceMap(model.home)) }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.runningJob != nil)
                }
            }
        }
        .navigationTitle(Destination.spaceMap.title)
        .navigationSubtitle(current.map { model.display($0.path) } ?? "")
        .toolbar {
            ToolbarItem {
                FolderScanControl(current: model.report.spaceMap?.path) { .spaceMap($0) }
            }
        }
        .onChange(of: model.report.spaceMap?.path) { trail = [] }
    }

    private func isSpaceMap(_ job: AppModel.Job) -> Bool {
        if case .spaceMap = job { return true }
        return false
    }

    /// Steps into a folder; when the map stops above it, maps that folder afresh.
    private func open(_ node: SpaceNode) {
        guard node.isDirectory else {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: node.path)])
            return
        }
        if node.isTruncated {
            model.scan(.spaceMap(node.path))
        } else if !node.children.isEmpty {
            trail.append(node)
        }
    }
}

private struct Breadcrumbs: View {
    @Environment(AppModel.self) private var model
    let root: SpaceNode?
    @Binding var trail: [SpaceNode]

    var body: some View {
        HStack(spacing: 4) {
            if let root {
                Button(model.display(root.path)) { trail = [] }.buttonStyle(.link)
                ForEach(Array(trail.enumerated()), id: \.element.id) { index, node in
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    Button(node.name) { trail.removeSubrange((index + 1)...) }.buttonStyle(.link)
                }
            }
            Spacer()
            if !trail.isEmpty {
                Button("Back", systemImage: "chevron.backward") { trail.removeLast() }
            }
        }
        .padding([.horizontal, .top], 16)
    }
}

/// Colour for the n-th child: an even walk around the hue wheel, starting at Airy blue.
func spaceColor(_ index: Int, depth: Int = 0) -> Color {
    let hue = (0.58 + Double(index) * 0.137).truncatingRemainder(dividingBy: 1)
    return Color(hue: hue, saturation: depth == 0 ? 0.62 : 0.42, brightness: depth == 0 ? 0.92 : 0.98)
}

/// Two rings: the folder's children, and their children outside them.
private struct Sunburst: View {
    let node: SpaceNode
    @Binding var hovered: String?
    let open: (SpaceNode) -> Void

    private struct Segment {
        let node: SpaceNode
        let start: Double
        let end: Double
        let ring: Int
        let color: Color
    }

    private var segments: [Segment] {
        guard node.bytes > 0 else { return [] }
        var result: [Segment] = []
        var angle = 0.0
        let total = Double(node.bytes)
        for (index, child) in node.children.enumerated() {
            let sweep = Double(child.bytes) / total
            guard sweep > 0.002 else { angle += sweep; continue }
            result.append(Segment(node: child, start: angle, end: angle + sweep, ring: 0, color: spaceColor(index)))
            var inner = angle
            for grandchild in child.children {
                let part = Double(grandchild.bytes) / total
                if part > 0.002 {
                    result.append(Segment(node: grandchild, start: inner, end: inner + part, ring: 1,
                                          color: spaceColor(index, depth: 1)))
                }
                inner += part
            }
            angle += sweep
        }
        return result
    }

    var body: some View {
        GeometryReader { geometry in
            let size = Double(min(geometry.size.width, geometry.size.height))
            let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
            let radii: [(Double, Double)] = [(size * 0.18, size * 0.33), (size * 0.34, size * 0.49)]
            let all = segments
            ZStack {
                Canvas { context, _ in
                    for segment in all {
                        let (inner, outer) = radii[segment.ring]
                        let path = Self.arc(center: center, inner: inner, outer: outer, from: segment.start, to: segment.end)
                        let highlighted = hovered == segment.node.path
                        context.fill(path, with: .color(segment.color.opacity(highlighted ? 1 : 0.85)))
                        context.stroke(path, with: .color(Color(nsColor: .windowBackgroundColor)), lineWidth: 1.5)
                    }
                }
                VStack(spacing: 2) {
                    let focus = all.first { $0.node.path == hovered }?.node ?? node
                    Text(focus.name).font(.headline).lineLimit(1)
                    Text(focus.bytes.formatted(.byteCount(style: .file)))
                        .font(.system(.title2, design: .rounded).weight(.semibold))
                }
                .frame(width: CGFloat(radii[0].0 * 1.7))
            }
            .contentShape(.rect)
            .onContinuousHover { phase in
                switch phase {
                case .active(let point): hovered = Self.hit(point, center: center, radii: radii, in: all)?.node.path
                case .ended: hovered = nil
                }
            }
            .onTapGesture { point in
                if let segment = Self.hit(point, center: center, radii: radii, in: all) { open(segment.node) }
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private static func arc(center: CGPoint, inner: Double, outer: Double, from start: Double, to end: Double) -> Path {
        let a = Angle.degrees(start * 360 - 90), b = Angle.degrees(end * 360 - 90)
        var path = Path()
        path.addArc(center: center, radius: CGFloat(outer), startAngle: a, endAngle: b, clockwise: false)
        path.addArc(center: center, radius: CGFloat(inner), startAngle: b, endAngle: a, clockwise: true)
        path.closeSubpath()
        return path
    }

    private static func hit(_ point: CGPoint, center: CGPoint, radii: [(Double, Double)], in segments: [Segment]) -> Segment? {
        let dx = Double(point.x - center.x), dy = Double(point.y - center.y)
        let distance = (dx * dx + dy * dy).squareRoot()
        guard let ring = radii.firstIndex(where: { distance >= $0.0 && distance <= $0.1 }) else { return nil }
        var fraction = (atan2(dy, dx) + .pi / 2) / (2 * .pi)
        if fraction < 0 { fraction += 1 }
        return segments.first { $0.ring == ring && fraction >= $0.start && fraction < $0.end }
    }
}

/// The folder's children as rows with a size bar.
private struct SpaceList: View {
    @Environment(AppModel.self) private var model
    let node: SpaceNode
    @Binding var hovered: String?
    let open: (SpaceNode) -> Void

    var body: some View {
        List {
            Section("\(node.name), \(node.bytes.formatted(.byteCount(style: .file)))") {
                ForEach(Array(node.children.enumerated()), id: \.element.id) { index, child in
                    row(child, color: spaceColor(index))
                }
                if node.otherBytes > 0 {
                    HStack {
                        Text("Everything else").foregroundStyle(.secondary)
                        Spacer()
                        Text(node.otherBytes.formatted(.byteCount(style: .file))).monospacedDigit()
                    }
                }
            }
        }
    }

    private func row(_ child: SpaceNode, color: Color) -> some View {
        let share = node.bytes > 0 ? Double(child.bytes) / Double(node.bytes) : 0
        return Button {
            open(child)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Image(systemName: child.isDirectory ? "folder.fill" : "doc").foregroundStyle(color)
                    Text(child.name).lineLimit(1)
                    Spacer()
                    Text(child.bytes.formatted(.byteCount(style: .file))).monospacedDigit().foregroundStyle(.secondary)
                }
                GeometryReader { bar in
                    Capsule().fill(color.opacity(0.8)).frame(width: max(2, bar.size.width * share))
                }
                .frame(height: 4)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRowBackground(hovered == child.path ? Color.accentColor.opacity(0.12) : Color.clear)
        .onHover { inside in hovered = inside ? child.path : (hovered == child.path ? nil : hovered) }
        .contextMenu {
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: child.path)])
            }
        }
    }
}
