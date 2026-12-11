import CryptoKit
import Darwin
import Foundation

/// Identical files. The oldest is kept; the others are offered for cleanup.
public struct DuplicateGroup: Identifiable, Sendable {
    public var id: UUID { keeper.id }
    public var keeper: CleanupTarget
    public var copies: [CleanupTarget]
    /// What moving every copy would actually free. APFS clones share blocks, so they add nothing.
    public var reclaimable: Int64 { copies.reduce(0) { $0 + $1.bytes } }

    public init(keeper: CleanupTarget, copies: [CleanupTarget]) {
        self.keeper = keeper
        self.copies = copies
    }
}

extension DiskScanner {
    static let maxDuplicateCandidates = 50_000
    static let sampleBytes = 32 * 1024
    static let chunkBytes = 512 * 1024

    /// Finds identical files of 1 MB or more in a personal folder: same size, then a sample hash, then a full hash.
    public func duplicates(in path: String, activity: ScanActivity? = nil) throws -> ScanSection<DuplicateGroup> {
        let budget = ScanBudget(activity: activity)
        let walker = Walker(budget: budget)
        var bySize: [Int64: [CleanupTarget]] = [:]
        var count = 0
        try activity?.stage("Finding files of matching sizes")
        do {
            try personalFiles(in: path, walker) { entry, parent in
                let identity = entry.identity
                guard identity.linkCount == 1, identity.size >= Self.duplicateFileMinimum,
                      identity.allocatedBytes > 0 else { return }
                guard count < Self.maxDuplicateCandidates else { throw StopWalking() }
                bySize[identity.size, default: []].append(
                    target(entry, in: parent, kind: .duplicate, bytes: identity.allocatedBytes))
                count += 1
            }
        } catch is StopWalking {
            budget.limited = true
        }

        try activity?.stage("Comparing file samples")
        let samples = try matching(Array(bySize.values), sample: true, budget)
        try activity?.stage("Verifying exact copies")
        let exact = try matching(samples, sample: false, budget)

        var groups: [DuplicateGroup] = []
        for files in exact {
            let sorted = files.sorted { a, b in
                a.modified != b.modified ? a.modified < b.modified : a.path < b.path
            }
            let keeper = sorted[0]
            let copies = sorted.dropFirst().map { copy -> CleanupTarget in
                var copy = copy
                copy.keeper = keeper.file
                if let privateBytes = CloneInfo.read(copy.path).privateBytes {
                    copy = copy.withBytes(min(copy.bytes, max(0, privateBytes)))
                }
                return copy
            }.filter { $0.bytes > 0 }
            // A copy that is an APFS clone frees nothing, so it is not offered.
            if !copies.isEmpty { groups.append(DuplicateGroup(keeper: keeper, copies: copies)) }
        }
        groups.sort { $0.reclaimable > $1.reclaimable }
        return ScanSection(items: groups, budget: budget)
    }

    private struct StopWalking: Error {}

    private func matching(_ groups: [[CleanupTarget]], sample: Bool, _ budget: ScanBudget) throws -> [[CleanupTarget]] {
        var matches: [[CleanupTarget]] = []
        for group in groups where group.count > 1 {
            var byHash: [SHA256.Digest: [CleanupTarget]] = [:]
            for target in group {
                try Task.checkCancellation()
                budget.activity?.visiting(target.path)
                if let digest = try fingerprint(target, sample: sample, budget) {
                    byHash[digest, default: []].append(target)
                }
            }
            matches += byHash.values.filter { $0.count > 1 }
        }
        return matches
    }

    /// Hashes a file without following links, and only if it is still the file that was scanned.
    private func fingerprint(_ target: CleanupTarget, sample: Bool, _ budget: ScanBudget) throws -> SHA256.Digest? {
        guard PathSafety.realPath(target.path) == target.path else { return nil }
        let descriptor = open(target.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard descriptor >= 0 else {
            budget.skipped += 1
            return nil
        }
        defer { close(descriptor) }
        var info = stat()
        guard fstat(descriptor, &info) == 0 else { return nil }
        let before = FileIdentity(info)
        guard before.isRegularFile, before.isSameItem(as: target.file.identity) else { return nil }

        let size = Int(before.size)
        let ranges = sample
            ? [0..<min(size, Self.sampleBytes), max(0, size - Self.sampleBytes)..<size]
            : [0..<size]
        var hash = SHA256()
        var buffer = [UInt8](repeating: 0, count: sample ? Self.sampleBytes : Self.chunkBytes)
        for range in ranges {
            var offset = range.lowerBound
            while offset < range.upperBound {
                try Task.checkCancellation()
                let wanted = min(buffer.count, range.upperBound - offset)
                let read = buffer.withUnsafeMutableBytes { pread(descriptor, $0.baseAddress, wanted, off_t(offset)) }
                guard read > 0 else { return nil }
                hash.update(data: buffer[0..<read])
                offset += read
            }
        }
        guard fstat(descriptor, &info) == 0, FileIdentity(info).isSameItem(as: before) else { return nil }
        return hash.finalize()
    }
}

extension CleanupTarget {
    func withBytes(_ bytes: Int64) -> CleanupTarget {
        CleanupTarget(id: id, file: file, name: name, kind: kind, bytes: bytes, modified: modified,
                      ownerApp: ownerApp, keeper: keeper)
    }
}
