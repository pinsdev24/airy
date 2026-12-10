import AppKit
import CleanerKit
import SwiftUI

/// A rounded square in a tool's tint with its symbol, like a small app icon.
struct IconTile: View {
    let symbol: String
    let tint: LinearGradient
    var size: CGFloat = 28

    init(_ destination: Destination, size: CGFloat = 28) {
        symbol = destination.symbol
        tint = destination.tintGradient
        self.size = size
    }

    init(symbol: String, tint: LinearGradient, size: CGFloat = 28) {
        self.symbol = symbol
        self.tint = tint
        self.size = size
    }

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(tint)
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                    .strokeBorder(.white.opacity(0.25), lineWidth: 0.5)
            }
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.15), radius: 1, y: 0.5)
            }
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(size > 40 ? 0.18 : 0.08), radius: size > 40 ? 8 : 2, y: size > 40 ? 4 : 1)
    }
}

/// A file or app icon from Finder.
struct FileIcon: View {
    let path: String
    var size: CGFloat = 28

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: path))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}

/// A small coloured label, used for item kinds and states.
struct Chip: View {
    let text: String
    var tint: Color = .secondary

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(tint.opacity(0.12), in: .capsule)
    }
}

/// The main action of a screen: a filled capsule in the screen's tint.
struct PillButtonStyle: ButtonStyle {
    var tint: Color = Theme.skyMid
    var prominent = true
    var compact = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? .callout.weight(.semibold) : .body.weight(.semibold))
            .padding(.horizontal, compact ? 12 : 18)
            .padding(.vertical, compact ? 5 : 8)
            .foregroundStyle(prominent ? .white : tint)
            .background {
                Capsule().fill(prominent ? AnyShapeStyle(tint.gradient) : AnyShapeStyle(tint.opacity(0.14)))
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A frosted card. On the sky backgrounds it reads as glass.
struct Card<Content: View>: View {
    var padding: CGFloat = Theme.Space.l
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(padding)
            .background(.regularMaterial, in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .strokeBorder(.primary.opacity(0.06), lineWidth: 1)
            }
    }
}

/// A three-state checkbox: on, off, or some of a group.
struct GroupCheckbox: View {
    enum Mark { case on, off, mixed }
    let state: Mark
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            Image(systemName: state == .on ? "checkmark.square.fill" : state == .mixed ? "minus.square.fill" : "square")
                .font(.system(size: 15))
                .foregroundStyle(state == .off ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(state == .on ? "Selected" : state == .mixed ? "Partly selected" : "Not selected")
    }
}

/// Glass bubbles drifting upward. Faster while a scan runs; still when Reduce Motion is on.
struct BubbleField: View {
    var count = 26
    var speed: Double = 1
    var color: Color = .white
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Bubble {
        let x: Double, size: Double, rate: Double, phase: Double, sway: Double
    }

    private let bubbles: [Bubble] = {
        var seed: UInt64 = 0x5eed_a1e7
        func next() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 11) / Double(1 << 53)
        }
        return (0..<48).map { _ in
            Bubble(x: next(), size: 6 + pow(next(), 2.2) * 46, rate: 0.025 + next() * 0.05,
                   phase: next(), sway: 6 + next() * 18)
        }
    }()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 12 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                let width = Double(size.width), height = Double(size.height)
                for bubble in bubbles.prefix(count) {
                    let progress = (bubble.phase + time * bubble.rate * speed).truncatingRemainder(dividingBy: 1)
                    let y = height + bubble.size - progress * (height + bubble.size * 2)
                    let x = bubble.x * width + sin(time * 0.6 + bubble.phase * 9) * bubble.sway
                    let rect = CGRect(x: x - bubble.size / 2, y: y - bubble.size / 2, width: bubble.size, height: bubble.size)
                    let fade = min(1, progress * 4) * min(1, (1 - progress) * 3)
                    context.opacity = 0.55 * fade
                    context.fill(Path(ellipseIn: rect), with: .radialGradient(
                        Gradient(colors: [color.opacity(0.35), color.opacity(0.06), color.opacity(0.3)]),
                        center: CGPoint(x: rect.midX - bubble.size * 0.15, y: rect.midY - bubble.size * 0.18),
                        startRadius: 0, endRadius: bubble.size * 0.62))
                    context.stroke(Path(ellipseIn: rect), with: .color(color.opacity(0.45)), lineWidth: 0.8)
                    let glint = CGRect(x: rect.minX + bubble.size * 0.22, y: rect.minY + bubble.size * 0.2,
                                       width: bubble.size * 0.26, height: bubble.size * 0.14)
                    context.fill(Path(ellipseIn: glint), with: .color(.white.opacity(0.8)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The header of every tool screen: icon, title and description, with the total and the scan control on the right.
struct ToolHeader<Trailing: View>: View {
    let destination: Destination
    var subtitle: String?
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Space.l) {
            IconTile(destination, size: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(destination.title).font(Theme.display(24))
                Text(subtitle ?? destination.summary)
                    .font(.callout).foregroundStyle(.secondary)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Theme.Space.xl)
            trailing
        }
        .padding(.horizontal, Theme.Space.xl)
        .padding(.vertical, Theme.Space.l)
        .background {
            LinearGradient(colors: [destination.tint.opacity(0.18), destination.tint.opacity(0.0)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .top)
        }
    }
}

/// A big total for the header: "12.4 GB" over a caption.
struct HeaderTotal: View {
    let bytes: Int64
    let caption: String

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(bytes.sizeText).font(Theme.display(30)).monospacedDigit()
                .contentTransition(.numericText())
            Text(caption).font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// What a tool shows before its first scan: what it looks at, and one button.
struct ToolIntro: View {
    let destination: Destination
    let points: [String]
    let action: String
    let run: () -> Void
    var secondary: (title: String, run: () -> Void)?
    var disabled = false

    var body: some View {
        VStack(spacing: Theme.Space.xl) {
            Spacer(minLength: 0)
            ZStack {
                Circle().fill(destination.tint.opacity(0.10)).frame(width: 168, height: 168)
                Circle().fill(destination.tint.opacity(0.10)).frame(width: 124, height: 124)
                IconTile(destination, size: 84)
            }
            VStack(spacing: Theme.Space.s) {
                Text(destination.title).font(Theme.display(28))
                Text(destination.summary).font(.body).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 460)
            }
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                ForEach(points, id: \.self) { point in
                    Label {
                        Text(point).foregroundStyle(.secondary)
                    } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(destination.tint)
                    }
                }
            }
            .font(.callout)
            HStack(spacing: Theme.Space.m) {
                Button(action: run) {
                    Text(action).frame(minWidth: 150)
                }
                .buttonStyle(PillButtonStyle(tint: destination.tint))
                if let secondary {
                    Button(secondary.title, action: secondary.run)
                        .buttonStyle(PillButtonStyle(tint: destination.tint, prominent: false))
                }
            }
            .disabled(disabled)
            Spacer(minLength: 0)
        }
        .padding(Theme.Space.hero)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The progress screen of a tool's own scan: a sweeping ring with the count, the phase and the place.
struct ScanProgressPanel: View {
    @Environment(AppModel.self) private var model
    let destination: Destination

    var body: some View {
        ZStack {
            RadialGradient(colors: [destination.tint.opacity(0.16), .clear], center: .center,
                           startRadius: 20, endRadius: 420)
                .ignoresSafeArea()
            BubbleField(count: 20, speed: 1.8, color: destination.tint).opacity(0.7)
                .ignoresSafeArea()
            VStack(spacing: Theme.Space.l) {
                ZStack {
                    Circle().fill(.background).shadow(color: destination.tint.opacity(0.25), radius: 24)
                    Circle().stroke(destination.tint.opacity(0.14), lineWidth: 10)
                    SweepRing(tint: destination.tint, lineWidth: 10)
                    VStack(spacing: 4) {
                        IconTile(destination, size: 38)
                        Text(model.progress.entries.formatted()).font(Theme.display(26)).monospacedDigit()
                            .contentTransition(.numericText())
                        Text("items checked").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 176, height: 176)
                .padding(.bottom, Theme.Space.s)
                Text(model.progress.phase).font(Theme.display(22))
                    .contentTransition(.opacity)
                    .animation(.easeInOut, value: model.progress.phase)
                Text(model.progress.location.isEmpty ? " " : model.display(model.progress.location))
                    .font(.caption.monospaced()).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
                    .padding(.horizontal, Theme.Space.m).padding(.vertical, 5)
                    .background(.quaternary.opacity(0.5), in: .capsule)
                    .frame(maxWidth: 520)
                Button("Stop Scan") { model.stopScan() }
                    .buttonStyle(PillButtonStyle(tint: destination.tint, prominent: false))
                    .padding(.top, Theme.Space.s)
            }
            .padding(Theme.Space.hero)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// An arc that sweeps around a circle while work is under way.
struct SweepRing: View {
    let tint: Color
    var lineWidth: CGFloat = 8
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let turn = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6
            Circle()
                .trim(from: 0, to: 0.28)
                .stroke(AngularGradient(colors: [tint.opacity(0), tint], center: .center,
                                        startAngle: .degrees(0), endAngle: .degrees(100)),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(reduceMotion ? 0 : turn * 360))
        }
    }
}

/// A dismissible note at the top of a screen, after a cleanup or when something went wrong.
struct Banner: View {
    enum Style { case success, warning, info }
    let style: Style
    let text: String
    var action: (title: String, run: () -> Void)?
    var dismiss: (() -> Void)?

    private var tint: Color {
        switch style {
        case .success: Theme.safe
        case .warning: Theme.caution
        case .info: Theme.skyMid
        }
    }

    private var symbol: String {
        switch style {
        case .success: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .info: "info.circle.fill"
        }
    }

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: symbol).foregroundStyle(tint).font(.title3)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Theme.Space.s)
            if let action {
                Button(action.title, action: action.run).buttonStyle(PillButtonStyle(tint: tint, prominent: false))
            }
            if let dismiss {
                Button(action: dismiss) { Image(systemName: "xmark").font(.caption.weight(.bold)) }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .accessibilityLabel("Dismiss")
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
        .background(tint.opacity(0.10), in: .rect(cornerRadius: Theme.Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(tint.opacity(0.25))
        }
    }
}

/// The main call to action on the sky: a white capsule with deep blue type.
struct HeroButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .padding(.horizontal, 24)
            .padding(.vertical, 11)
            .foregroundStyle(Theme.skyDeep)
            .background(.white, in: .capsule)
            .shadow(color: .black.opacity(0.18), radius: 10, y: 5)
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.5)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A secondary action on the sky: a frosted capsule with white type.
struct GlassButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .foregroundStyle(.white)
            .glass(cornerRadius: 100)
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Rings that drift outward from the scan button, like ripples in the air.
struct PulseRings: View {
    var color: Color = .white
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0.5 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                let side = min(size.width, size.height)
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                for ring in 0..<3 {
                    let progress = (time / 3.2 + Double(ring) / 3).truncatingRemainder(dividingBy: 1)
                    let radius = side / 2 * (0.66 + 0.34 * progress)
                    let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                    context.opacity = (1 - progress) * 0.45
                    context.stroke(Path(ellipseIn: rect), with: .color(color), lineWidth: 1.2)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A thin bar for how full the disk is.
struct StorageBar: View {
    let fraction: Double
    var height: CGFloat = 6
    var track: Color = .primary.opacity(0.1)

    private var fill: LinearGradient {
        let warm = fraction > 0.9
        return LinearGradient(colors: warm ? [Theme.caution, Color(red: 0.93, green: 0.36, blue: 0.36)]
                                           : [Theme.skyTop, Theme.skyMid],
                              startPoint: .leading, endPoint: .trailing)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(fill).frame(width: max(height, geometry.size.width * fraction))
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityLabel("Disk \(Int(fraction * 100)) percent full")
    }
}
