import Foundation

extension Library {
    // MARK: storage

    public struct StorageUsage: Sendable {
        public var downloads: Int64
        public var cache: Int64
        public init(downloads: Int64, cache: Int64) { self.downloads = downloads; self.cache = cache }
    }

    /// Cache split by where it lives, so Settings can say what clearing will free.
    public struct CacheUsage: Sendable {
        public var pages: Int64      // page and cover images fetched from sources
        public var comics: Int64     // CBZ/ZIP chapters unpacked for reading
        public var engine: Int64     // the extension engine's own page and thumbnail cache
        public var total: Int64 { pages + comics + engine }
    }

    public nonisolated static func cacheUsage() -> CacheUsage {
        let fm = FileManager.default
        var pages: Int64 = 0, comics: Int64 = 0
        for u in (try? fm.contentsOfDirectory(at: Paths.cache, includingPropertiesForKeys: nil)) ?? [] {
            if u.lastPathComponent.hasPrefix("x-") { comics += size(of: u) } else { pages += size(of: u) }
        }
        return CacheUsage(pages: pages, comics: comics, engine: ExtensionEngine.cacheSize())
    }

    /// Apply the user's cache size cap (call at launch and when it changes).
    public func applyCacheLimit() { DiskCache.shared.setLimit(max(settings.cacheLimitMB, 64) * (1 << 20)) }

    public func storageUsage() -> StorageUsage {
        StorageUsage(downloads: Self.size(of: Paths.downloads), cache: Self.size(of: Paths.cache) + ExtensionEngine.cacheSize())
    }

    public nonisolated static func size(of dir: URL) -> Int64 {
        guard let en = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) else { return 0 }
        var total: Int64 = 0
        for case let u as URL in en {
            if let v = try? u.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]), v.isRegularFile == true { total += Int64(v.fileSize ?? 0) }
        }
        return total
    }

    public func clearCache() {
        let fm = FileManager.default
        for u in (try? fm.contentsOfDirectory(at: Paths.cache, includingPropertiesForKeys: nil)) ?? [] { try? fm.removeItem(at: u) }
        ExtensionEngine.clearEngineCaches(includingNetwork: engine.state != .running)
        DiskCache.shared.clear()
    }

    public func clearAllDownloads() {
        cancelDownloads()
        for e in entries { try? FileManager.default.removeItem(at: downloadDir(seriesID: e.id)) }
        for i in entries.indices { for j in entries[i].chapters.indices { entries[i].chapters[j].downloaded = false } }
        scheduleSave()
    }
}
