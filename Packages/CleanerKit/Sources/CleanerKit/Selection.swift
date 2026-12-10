import Foundation

/// Why a cleanup request was refused before anything moved.
public enum SelectionError: Error, Equatable, Sendable {
    case empty
    case tooMany(limit: Int)
    case repeatedID
    case unknownItem
    case overlapping
    case removesKeeper
}

public enum Selection {
    /// The most items one cleanup may move.
    public static let maximum = 1_000

    /// Turns the IDs the UI sent back into targets, refusing anything ambiguous.
    ///
    /// Every ID must be one the current scan produced, each path may be chosen once,
    /// no item may sit inside another chosen item, and a duplicate's kept file may not be chosen.
    public static func resolve(_ ids: [UUID], from available: [UUID: CleanupTarget]) throws(SelectionError) -> [CleanupTarget] {
        guard !ids.isEmpty else { throw .empty }
        guard ids.count <= maximum else { throw .tooMany(limit: maximum) }
        guard Set(ids).count == ids.count else { throw .repeatedID }

        var chosen: [CleanupTarget] = []
        for id in ids {
            guard let target = available[id] else { throw .unknownItem }
            chosen.append(target)
        }

        let paths = Set(chosen.map(\.path))
        guard paths.count == chosen.count,
              !chosen.contains(where: { PathSafety.hasAncestor(in: paths, $0.path) })
        else { throw .overlapping }

        for target in chosen {
            guard let keeper = target.keeper else { continue }
            if paths.contains(keeper.path) || PathSafety.hasAncestor(in: paths, keeper.path) {
                throw .removesKeeper
            }
        }
        return chosen
    }
}
