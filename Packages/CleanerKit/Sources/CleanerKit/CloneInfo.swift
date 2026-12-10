import Darwin

/// How much of a file is its own on APFS. A clone shares its blocks with the original,
/// so moving it to the Trash frees only its private bytes.
struct CloneInfo: Equatable {
    var privateBytes: Int64?
    var cloneID: UInt64?

    static func read(_ path: String) -> CloneInfo {
        var request = attrlist()
        request.bitmapcount = u_short(truncatingIfNeeded: ATTR_BIT_MAP_COUNT)
        request.commonattr = attrgroup_t(truncatingIfNeeded: ATTR_CMN_RETURNED_ATTRS)
        request.forkattr = attrgroup_t(truncatingIfNeeded: ATTR_CMNEXT_PRIVATESIZE) | attrgroup_t(truncatingIfNeeded: ATTR_CMNEXT_CLONEID)
        let options = UInt32(truncatingIfNeeded: FSOPT_ATTR_CMN_EXTENDED) | UInt32(truncatingIfNeeded: FSOPT_NOFOLLOW)

        var buffer = [UInt8](repeating: 0, count: 64)
        let status = buffer.withUnsafeMutableBytes { raw in
            getattrlist(path, &request, raw.baseAddress, raw.count, options)
        }
        guard status == 0 else { return CloneInfo() }

        return buffer.withUnsafeBytes { raw in
            var offset = MemoryLayout<UInt32>.size  // total length
            let returned = raw.loadUnaligned(fromByteOffset: offset, as: attribute_set_t.self)
            offset += MemoryLayout<attribute_set_t>.size
            var info = CloneInfo()
            // Attributes follow in ascending bit order: private size (0x8), then clone ID (0x100).
            if returned.forkattr & attrgroup_t(truncatingIfNeeded: ATTR_CMNEXT_PRIVATESIZE) != 0 {
                info.privateBytes = raw.loadUnaligned(fromByteOffset: offset, as: Int64.self)
                offset += MemoryLayout<Int64>.size
            }
            if returned.forkattr & attrgroup_t(truncatingIfNeeded: ATTR_CMNEXT_CLONEID) != 0 {
                info.cloneID = raw.loadUnaligned(fromByteOffset: offset, as: UInt64.self)
            }
            return info
        }
    }
}
