import Combine
import Foundation
import Sparkle

/// New versions, through Sparkle.
///
/// Every update is signed with Airy's EdDSA key and the feed itself is signed too (see Info.plist:
/// SUVerifyUpdateBeforeExtraction and SURequireSignedFeed), so a download that was tampered with is refused
/// before it is unpacked. Sparkle asks before it checks automatically. Debug builds, and builds without the public key, never contact the feed.
@MainActor @Observable
final class Updates {
    @ObservationIgnored private let controller: SPUStandardUpdaterController
    @ObservationIgnored private var observation: AnyCancellable?
    private(set) var canCheck = false

    init() {
        #if DEBUG
        let start = false
        #else
        // A build from source without the signing key has no way to verify updates, so it does not look for them.
        let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? ""
        let start = !key.isEmpty
        #endif
        controller = SPUStandardUpdaterController(startingUpdater: start, updaterDelegate: nil, userDriverDelegate: nil)
        observation = controller.updater.publisher(for: \.canCheckForUpdates).sink { [weak self] value in
            Task { @MainActor in self?.canCheck = value }
        }
    }

    func check() { controller.checkForUpdates(nil) }
}
