import CleanerKit
import SwiftUI

/// Airy's visual language: sky and glass. One place for colour, type, spacing and motion.
enum Theme {
    // Sky by day, deep blue by night. Matches the app icon.
    static let skyTop = Color(red: 0.65, green: 0.87, blue: 1.00)
    static let skyMid = Color(red: 0.29, green: 0.65, blue: 0.96)
    static let skyDeep = Color(red: 0.11, green: 0.37, blue: 0.84)
    static let nightTop = Color(red: 0.13, green: 0.25, blue: 0.47)
    static let nightMid = Color(red: 0.07, green: 0.14, blue: 0.33)
    static let nightDeep = Color(red: 0.03, green: 0.06, blue: 0.17)

    static func sky(_ scheme: ColorScheme) -> LinearGradient {
        let colors = scheme == .dark ? [nightTop, nightMid, nightDeep] : [skyTop, skyMid, skyDeep]
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }

    /// The home screen's sky: deep enough that white type reads well on it, in light and dark.
    static func homeSky(_ scheme: ColorScheme) -> some View {
        let colors = scheme == .dark
            ? [nightTop, nightMid, nightDeep]
            : [Color(red: 0.30, green: 0.62, blue: 0.97), Color(red: 0.15, green: 0.43, blue: 0.89), Color(red: 0.08, green: 0.23, blue: 0.62)]
        return ZStack {
            LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [.white.opacity(scheme == .dark ? 0.10 : 0.22), .clear],
                           center: UnitPoint(x: 0.5, y: 0.34), startRadius: 10, endRadius: 420)
        }
    }

    static let safe = Color(red: 0.20, green: 0.74, blue: 0.53)
    static let caution = Color(red: 0.96, green: 0.62, blue: 0.22)

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
        static let hero: CGFloat = 48
    }

    enum Radius {
        static let small: CGFloat = 8
        static let card: CGFloat = 14
        static let large: CGFloat = 22
    }

    /// Big figures and titles use SF Rounded, like the wordmark.
    static func display(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    static let spring = Animation.spring(response: 0.45, dampingFraction: 0.85)
}

extension View {
    /// Frosted glass for content placed on the sky. Drawn rather than blurred, so it looks the same
    /// with Reduce Transparency on and on Macs without a capable GPU.
    func glass(cornerRadius: CGFloat = Theme.Radius.card) -> some View {
        background {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.09)],
                                     startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.10), radius: 14, y: 6)
        }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.08)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1)
            }
    }
}

extension Destination {
    /// Each tool has its own tint, used on its icon, header and buttons.
    var tint: Color {
        switch self {
        case .smartScan: Theme.skyMid
        case .junk: Color(red: 0.13, green: 0.70, blue: 0.64)
        case .large: Color(red: 0.95, green: 0.58, blue: 0.20)
        case .duplicates: Color(red: 0.55, green: 0.42, blue: 0.96)
        case .uninstaller: Color(red: 0.93, green: 0.36, blue: 0.47)
        case .spaceMap: Color(red: 0.36, green: 0.42, blue: 1.00)
        case .history: Color(red: 0.42, green: 0.55, blue: 0.66)
        }
    }

    var tintGradient: LinearGradient {
        LinearGradient(colors: [tint.mix(with: .white, by: 0.25), tint, tint.mix(with: .black, by: 0.18)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

extension ItemKind {
    var symbol: String {
        switch self {
        case .cache: "internaldrive"
        case .log: "doc.text"
        case .build: "hammer"
        case .installer: "shippingbox"
        case .large: "doc.zipper"
        case .duplicate: "square.on.square"
        case .app: "app"
        case .preference: "slider.horizontal.3"
        case .state: "macwindow"
        case .web: "globe"
        case .support: "folder"
        case .container: "cube"
        case .script: "applescript"
        }
    }
}

extension Int64 {
    /// "1.2 GB", or "Nothing" for zero.
    var sizeText: String { self > 0 ? formatted(.byteCount(style: .file)) : "Nothing" }
}

extension Date {
    var shortRelative: String { formatted(.relative(presentation: .named)) }
}

/// "3 items", "1 item".
func counted(_ count: Int, _ noun: String, plural: String? = nil) -> String {
    "\(count.formatted()) \(count == 1 ? noun : plural ?? noun + "s")"
}
