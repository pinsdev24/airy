import AppKit
import CleanerKit
import SwiftUI

struct SpaceMapView: View {
    @Environment(AppModel.self) private var model
    @State private var trail: [SpaceNode] = []
    @State private var hovered: String?

    private var current: SpaceNode? { trail.last ?? model.report.spaceMap }
    private var scanning: Bool { model.runningJob?.isSpaceMap == true }

    var body: some View {
        Group {
            if scanning {
                SpaceMapScanning()
                    .transition(.opacity)
            } else if let root = model.report.spaceMap, let current {
                VStack(spacing: 0) {
                    ToolHeader(destination: .spaceMap,
                               subtitle: model.display(root.path) + (model.spaceMapDate.map { ", measured \($0.shortRelative)" } ?? "")) {
                        HStack(spacing: Theme.Space.l) {
                            HeaderTotal(bytes: root.bytes, caption: "in this folder")
                            HStack(spacing: Theme.Space.s) {
                                ChangeFolderButton(destination: .spaceMap, current: root.path) { .spaceMap($0) }
                                RescanButton(destination: .spaceMap, job: .spaceMap(root.path))
                            }
                        }
                    }
                    Breadcrumbs(root: root, trail: $trail)
                    Divider()
                    HStack(spacing: 0) {
                        Sunburst(node: current, canGoUp: !trail.isEmpty, hovered: $hovered, open: { open($0) }) {
                            withAnimation(Theme.spring) { _ = trail.popLast() }
                        }
                        .padding(Theme.Space.xl)
                        .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)
                        Divider()
                        SpaceList(node: current, hovered: $hovered, open: { open($0) })
                            .frame(width: 340)
                    }
                }
                .transition(.opacity)
            } else {
                ToolIntro(destination: .spaceMap,
                          points: ["Every folder in your home folder, sized on disk",
                                   "Click any ring to step inside, or open it in Finder",
                                   "Hover any folder to see the share it takes"],
                          action: "Map Home Folder", run: { model.scan(.spaceMap(model.home)) },
                          secondary: (title: "Choose Folder…", run: {
                              if let folder = model.chooseFolder(startingAt: model.home) { model.scan(.spaceMap(folder)) }
                          }),
                          disabled: model.runningJob != nil)
                    .transition(.opacity)
            }
        }
        .animation(Theme.spring, value: scanning)
        .navigationTitle(Destination.spaceMap.title)
        .onChange(of: model.report.spaceMap?.path) { trail = [] }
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
            withAnimation(Theme.spring) { trail.append(node) }
        }
    }
}

// MARK: - Scanning

private struct SpaceMapScanning: View {
    @Environment(AppModel.self) private var model
    private let tint = Destination.spaceMap.tint

    var body: some View {
        ZStack {
            RadialGradient(colors: [tint.opacity(0.14), .clear], center: .center, startRadius: 40, endRadius: 460)
                .ignoresSafeArea()
            VStack(spacing: Theme.Space.l) {
                ZStack {
                    SunburstSkeleton()
                        .frame(width: 330, height: 330)
                    VStack(spacing: 2) {
                        Text(model.progress.entries.formatted())
                            .font(Theme.display(30, .bold)).monospacedDigit()
                            .contentTransition(.numericText())
                        Text("items measured").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text(model.progress.phase).font(Theme.display(22))
                Text(model.progress.location.isEmpty ? " " : model.display(model.progress.location))
                    .font(.caption.monospaced()).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
                    .padding(.horizontal, Theme.Space.m).padding(.vertical, 5)
                    .background(.quaternary.opacity(0.5), in: .capsule)
                    .frame(maxWidth: 520)
                Button("Stop Scan") { model.stopScan() }
                    .buttonStyle(PillButtonStyle(tint: tint, prominent: false))
                    .padding(.top, Theme.Space.s)
            }
            .padding(Theme.Space.hero)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A sunburst taking shape: placeholder rings that light up as a sweep passes over them.
struct SunburstSkeleton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Piece {
        let start: Double, end: Double, ring: Int, hue: Int
    }

    private static let pieces: [Piece] = {
        var seed: UInt64 = 0xa1e5_9ace
        func next() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 11) / Double(1 << 53)
        }
        let weights = (0..<9).map { _ in 0.3 + pow(next(), 1.6) * 2 }
        let total = weights.reduce(0, +)
        var pieces: [Piece] = []
        var angle = 0.0
        for (index, weight) in weights.enumerated() {
            let sweep = weight / total
            pieces.append(Piece(start: angle, end: angle + sweep, ring: 0, hue: index))
            var inner = angle
            let parts = 1 + Int(next() * 4)
            for _ in 0..<parts {
                let part = sweep / Double(parts) * (0.55 + next() * 0.45)
                pieces.append(Piece(start: inner, end: inner + part, ring: 1, hue: index))
                inner += sweep / Double(parts)
            }
            angle += sweep
        }
        return pieces
    }()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                let side = Double(min(size.width, size.height))
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radii: [(Double, Double)] = [(side * 0.20, side * 0.34), (side * 0.355, side * 0.49)]
                let sweep = (time / 2.6).truncatingRemainder(dividingBy: 1)
                for piece in Self.pieces {
                    var behind = sweep - (piece.start + piece.end) / 2
                    if behind < 0 { behind += 1 }
                    let glow = reduceMotion ? 0.5 : max(0, 1 - behind * 2.2)
                    let (inner, outer) = radii[piece.ring]
                    let path = Sunburst.arc(center: center, inner: inner, outer: outer, from: piece.start, to: piece.end)
                    context.fill(path, with: .color(spaceColor(piece.hue, depth: piece.ring).opacity(0.14 + 0.66 * glow)))
                    context.stroke(path, with: .color(Color(nsColor: .windowBackgroundColor)), lineWidth: 2)
                }
                if !reduceMotion {
                    let angle = Angle.degrees(sweep * 360 - 90)
                    var line = Path()
                    line.move(to: CGPoint(x: center.x + cos(angle.radians) * radii[0].0, y: center.y + sin(angle.radians) * radii[0].0))
                    line.addLine(to: CGPoint(x: center.x + cos(angle.radians) * radii[1].1, y: center.y + sin(angle.radians) * radii[1].1))
                    context.stroke(line, with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Map

private struct Breadcrumbs: View {
    @Environment(AppModel.self) private var model
    let root: SpaceNode
    @Binding var trail: [SpaceNode]

    var body: some View {
        HStack(spacing: 6) {
            Button {
                withAnimation(Theme.spring) { _ = trail.popLast() }
            } label: {
                Image(systemName: "chevron.backward").font(.callout.weight(.semibold)).frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .foregroundStyle(trail.isEmpty ? .tertiary : .primary)
            .disabled(trail.isEmpty)
            .help("Up one folder")
            crumb(model.display(root.path), symbol: "house.fill", isLast: trail.isEmpty) {
                withAnimation(Theme.spring) { trail = [] }
            }
            ForEach(Array(trail.enumerated()), id: \.element.id) { index, node in
                Image(systemName: "chevron.compact.right").foregroundStyle(.tertiary)
                crumb(node.name, symbol: "folder.fill", isLast: index == trail.count - 1) {
                    withAnimation(Theme.spring) { trail.removeSubrange((index + 1)...) }
                }
            }
            Spacer()
            Text("Click a ring to step inside. Files open in Finder.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, Theme.Space.xl)
        .padding(.vertical, Theme.Space.s)
    }

    private func crumb(_ title: String, symbol: String, isLast: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.callout.weight(isLast ? .semibold : .regular))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(isLast ? Destination.spaceMap.tint.opacity(0.12) : .clear, in: .capsule)
        }
        .buttonStyle(.plain)
        .foregroundStyle(isLast ? Destination.spaceMap.tint : .secondary)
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
    let canGoUp: Bool
    @Binding var hovered: String?
    let open: (SpaceNode) -> Void
    let goUp: () -> Void

    struct Segment {
        let node: SpaceNode
        let start: Double
        let end: Double
        let ring: Int
        let color: Color
        let parent: String
    }

    private var segments: [Segment] {
        guard node.bytes > 0 else { return [] }
        var result: [Segment] = []
        var angle = 0.0
        let total = Double(node.bytes)
        for (index, child) in node.children.enumerated() {
            let sweep = Double(child.bytes) / total
            guard sweep > 0.002 else { angle += sweep; continue }
            result.append(Segment(node: child, start: angle, end: angle + sweep, ring: 0, color: spaceColor(index),
                                  parent: child.path))
            var inner = angle
            for grandchild in child.children {
                let part = Double(grandchild.bytes) / total
                if part > 0.002 {
                    result.append(Segment(node: grandchild, start: inner, end: inner + part, ring: 1,
                                          color: spaceColor(index, depth: 1), parent: child.path))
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
            let radii: [(Double, Double)] = [(size * 0.20, size * 0.34), (size * 0.355, size * 0.49)]
            let all = segments
            let focus = all.first { $0.node.path == hovered }
            ZStack {
                Canvas { context, _ in
                    for segment in all {
                        let (inner, outer) = radii[segment.ring]
                        let path = Self.arc(center: center, inner: inner, outer: outer, from: segment.start, to: segment.end)
                        let lit = focus == nil || focus?.node.path == segment.node.path || focus?.node.path == segment.parent
                        context.fill(path, with: .color(segment.color.opacity(lit ? 1 : 0.35)))
                        context.stroke(path, with: .color(Color(nsColor: .windowBackgroundColor)), lineWidth: 2)
                    }
                }
                let shown = focus?.node ?? node
                VStack(spacing: 3) {
                    Image(systemName: shown.isDirectory ? "folder.fill" : "doc.fill")
                        .font(.title3).foregroundStyle(focus?.color ?? Destination.spaceMap.tint)
                    Text(shown.name).font(.headline).lineLimit(2).multilineTextAlignment(.center)
                    Text(shown.bytes.sizeText).font(Theme.display(24)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6)
                    if focus != nil, node.bytes > 0 {
                        Text("\(Self.percent(shown.bytes, of: node.bytes)) of \(node.name)")
                            .font(.caption).foregroundStyle(.secondary)
                    } else if canGoUp {
                        Label("Click to go up", systemImage: "arrow.up.circle")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(width: CGFloat(radii[0].0 * 1.6))
                .position(center)
            }
            .contentShape(.rect)
            .onContinuousHover { phase in
                switch phase {
                case .active(let point): hovered = Self.hit(point, center: center, radii: radii, in: all)?.node.path
                case .ended: hovered = nil
                }
            }
            .onTapGesture { point in
                let dx = Double(point.x - center.x), dy = Double(point.y - center.y)
                if (dx * dx + dy * dy).squareRoot() < radii[0].0 {
                    if canGoUp { goUp() }
                } else if let segment = Self.hit(point, center: center, radii: radii, in: all) {
                    open(segment.node)
                }
            }
            .animation(.easeOut(duration: 0.15), value: hovered)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    static func percent(_ part: Int64, of whole: Int64) -> String {
        (Double(part) / Double(max(whole, 1))).formatted(.percent.precision(.fractionLength(0...1)))
    }

    static func arc(center: CGPoint, inner: Double, outer: Double, from start: Double, to end: Double) -> Path {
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

/// The folder's children as rows with a share bar.
private struct SpaceList: View {
    @Environment(AppModel.self) private var model
    let node: SpaceNode
    @Binding var hovered: String?
    let open: (SpaceNode) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("In \(node.name)").font(.headline)
                Spacer()
                Text(counted(node.children.count, "item")).font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.m)
            Divider()
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(node.children.enumerated()), id: \.element.id) { index, child in
                        row(child, color: spaceColor(index))
                    }
                    if node.otherBytes > 0 {
                        HStack(spacing: Theme.Space.m) {
                            RoundedRectangle(cornerRadius: 3).fill(.quaternary).frame(width: 10, height: 10)
                            Text("Everything else").foregroundStyle(.secondary)
                            Spacer()
                            Text(node.otherBytes.sizeText).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .font(.callout)
                        .padding(.horizontal, Theme.Space.m)
                        .padding(.vertical, Theme.Space.s)
                    }
                }
                .padding(Theme.Space.s)
            }
        }
        .background(.background.secondary)
    }

    private func row(_ child: SpaceNode, color: Color) -> some View {
        let share = node.bytes > 0 ? Double(child.bytes) / Double(node.bytes) : 0
        let lit = hovered == child.path
        return Button {
            open(child)
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: Theme.Space.s) {
                    RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 10, height: 10)
                    FileIcon(path: child.path, size: 18)
                    Text(child.name).font(.callout).lineLimit(1)
                    Spacer(minLength: Theme.Space.s)
                    Text(Sunburst.percent(child.bytes, of: node.bytes))
                        .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    Text(child.bytes.sizeText).font(.callout.weight(.medium)).monospacedDigit()
                        .frame(width: 70, alignment: .trailing)
                    Image(systemName: child.isDirectory ? "chevron.right" : "arrow.up.forward.app")
                        .font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
                        .frame(width: 12)
                }
                GeometryReader { bar in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.quaternary.opacity(0.6))
                        Capsule().fill(color.gradient).frame(width: max(3, bar.size.width * share))
                    }
                }
                .frame(height: 4)
                .padding(.leading, 18)
            }
            .padding(.horizontal, Theme.Space.m)
            .padding(.vertical, 7)
            .background(lit ? color.opacity(0.14) : .clear, in: .rect(cornerRadius: Theme.Radius.small, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in hovered = inside ? child.path : (hovered == child.path ? nil : hovered) }
        .help(child.isDirectory ? (child.isTruncated ? "Map this folder" : "Open this folder") : "Show in Finder")
        .contextMenu {
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: child.path)])
            }
        }
    }
}
