import Foundation

/// Lightweight indexed metadata for a tracker module file, extracted by reading only the file header.
public struct ModuleFileMetadata: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String { path }
    public let path: String
    public let fileName: String
    public let folderName: String
    public let title: String
    public let format: String       // "MOD", "MED", "XM", "S3M"
    public let formatTag: String    // "M.K.", "8CHN", "ST15", "MMD1", "XM", "S3M"
    public let channelCount: Int
    public let fileSizeBytes: Int
    public let sampleCredits: [String]

    public init(
        path: String,
        fileName: String,
        folderName: String,
        title: String,
        format: String,
        formatTag: String,
        channelCount: Int,
        fileSizeBytes: Int,
        sampleCredits: [String] = []
    ) {
        self.path = path
        self.fileName = fileName
        self.folderName = folderName
        self.title = title
        self.format = format
        self.formatTag = formatTag
        self.channelCount = channelCount
        self.fileSizeBytes = fileSizeBytes
        self.sampleCredits = sampleCredits
    }

    public var url: URL { URL(fileURLWithPath: path) }
}

/// Fast header-only scanner for indexing large collections of Amiga .mod, .med, .xm, and .s3m files.
public enum ModuleHeaderScanner {
    private static let supportedExtensions: Set<String> = [
        "mod", "med", "mmd0", "mmd1", "xm", "s3m"
    ]

    /// Returns true if the filename looks like a tracker module (including classic Amiga `mod.*` / `med.*` prefixes).
    public static func isLikelyModuleFile(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        if supportedExtensions.contains(ext) {
            return true
        }
        let lowerName = url.lastPathComponent.lowercased()
        if lowerName.hasPrefix("mod.") || lowerName.hasPrefix("med.") {
            return true
        }
        return false
    }

    /// Recursively scan a directory and return header metadata for all valid tracker modules.
    public static func scanDirectory(_ rootURL: URL) -> [ModuleFileMetadata] {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            return []
        }

        var results: [ModuleFileMetadata] = []
        for case let fileURL as URL in enumerator {
            guard isLikelyModuleFile(fileURL) else { continue }
            guard let vals = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  vals.isRegularFile == true else { continue }
            let fileSize = vals.fileSize ?? 0
            guard fileSize >= 600 else { continue }
            if let meta = inspect(url: fileURL, fileSize: fileSize) {
                results.append(meta)
            }
        }
        return results
    }

    /// Inspect only the first ~1.1 KB of a module file to extract title, format, channels, and sample credits.
    public static func inspect(url: URL, fileSize: Int? = nil) -> ModuleFileMetadata? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        let size: Int
        if let fileSize {
            size = fileSize
        } else {
            size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        }
        guard size >= 600 else { return nil }

        let headerData = (try? handle.read(upToCount: 1084)) ?? Data()
        guard headerData.count >= 60 else { return nil }

        let fileName = url.lastPathComponent
        let folderName = url.deletingLastPathComponent().lastPathComponent
        let fallbackTitle = cleanFallbackTitle(from: fileName)

        // 1. OctaMED (MMD0 / MMD1)
        if headerData.count >= 52 {
            let head = String(bytes: headerData[0..<4], encoding: .ascii)
            if head == "MMD0" || head == "MMD1" {
                return ModuleFileMetadata(
                    path: url.path,
                    fileName: fileName,
                    folderName: folderName,
                    title: fallbackTitle,
                    format: "MED",
                    formatTag: head ?? "MED",
                    channelCount: 4,
                    fileSizeBytes: size
                )
            }
        }

        // 2. FastTracker II (.xm)
        if headerData.count >= 72,
           String(bytes: headerData[0..<17], encoding: .ascii) == "Extended Module: " {
            let title = readAscii(headerData, offset: 17, length: 20)
            let rawCh = Int(UInt16(headerData[68]) | (UInt16(headerData[69]) << 8))
            return ModuleFileMetadata(
                path: url.path,
                fileName: fileName,
                folderName: folderName,
                title: title.isEmpty ? fallbackTitle : title,
                format: "XM",
                formatTag: "XM",
                channelCount: max(4, min(16, rawCh)),
                fileSizeBytes: size
            )
        }

        // 3. Scream Tracker 3 (.s3m)
        if headerData.count >= 96,
           String(bytes: headerData[44..<48], encoding: .ascii) == "SCRM" {
            let title = readAscii(headerData, offset: 0, length: 28)
            var activeCh = 0
            for ch in 0..<32 where headerData[64 + ch] < 16 { activeCh += 1 }
            return ModuleFileMetadata(
                path: url.path,
                fileName: fileName,
                folderName: folderName,
                title: title.isEmpty ? fallbackTitle : title,
                format: "S3M",
                formatTag: "S3M",
                channelCount: max(4, min(16, activeCh)),
                fileSizeBytes: size
            )
        }

        // 4. Classic Amiga .mod (31-sample with signature at 1080, or 15-sample Soundtracker)
        let title = readAscii(headerData, offset: 0, length: 20)
        var tagStr = "ST15"
        var chCount = 4
        var sampleSlots = 15

        if headerData.count >= 1084 {
            let sig = String(bytes: headerData[1080..<1084], encoding: .ascii) ?? ""
            if let detected = detectModTag(sig) {
                tagStr = detected.tag
                chCount = detected.channels
                sampleSlots = 31
            } else {
                // Verify 15-sample Soundtracker sanity
                let songLen = Int(headerData[470])
                guard songLen >= 1 && songLen <= 128 else { return nil }
                for i in 0..<15 {
                    if headerData[20 + i * 30 + 25] > 64 { return nil }
                }
            }
        }

        var credits: [String] = []
        credits.reserveCapacity(sampleSlots)
        for i in 0..<sampleSlots {
            let base = 20 + i * 30
            guard base + 22 <= headerData.count else { break }
            let name = readAscii(headerData, offset: base, length: 22)
            if !name.isEmpty {
                credits.append(name)
            }
        }

        return ModuleFileMetadata(
            path: url.path,
            fileName: fileName,
            folderName: folderName,
            title: title.isEmpty ? fallbackTitle : title,
            format: "MOD",
            formatTag: tagStr,
            channelCount: chCount,
            fileSizeBytes: size,
            sampleCredits: credits
        )
    }

    private static func detectModTag(_ sig: String) -> (tag: String, channels: Int)? {
        switch sig {
        case "M.K.", "M!K!", "M&K!", "N.T.", "FEST", "FLT4", "4CHN", "TDZ4":
            return (sig, 4)
        case "6CHN", "TDZ6":
            return (sig, 6)
        case "8CHN", "TDZ8", "FLT8", "CD81", "OCTA", "OKTA":
            return (sig, 8)
        case "10CH": return (sig, 10)
        case "12CH": return (sig, 12)
        case "16CH": return (sig, 16)
        default:
            if sig.hasSuffix("CHN"), let ch = Int(sig.prefix(1)), ch >= 2 && ch <= 9 {
                return (sig, ch)
            }
            if sig.hasSuffix("CH"), let ch = Int(sig.prefix(2)), ch >= 10 && ch <= 16 {
                return (sig, ch)
            }
            return nil
        }
    }

    private static func readAscii(_ data: Data, offset: Int, length: Int) -> String {
        guard offset < data.count else { return "" }
        let end = min(data.count, offset + length)
        var bytes: [UInt8] = []
        for i in offset..<end {
            let b = data[i]
            if b == 0 { break }
            bytes.append((b >= 32 && b <= 126) ? b : 32)
        }
        return (String(bytes: bytes, encoding: .ascii) ?? "").trimmingCharacters(in: .whitespaces)
    }

    private static func cleanFallbackTitle(from fileName: String) -> String {
        var name = fileName
        let lower = name.lowercased()
        if lower.hasPrefix("mod.") || lower.hasPrefix("med.") {
            name = String(name.dropFirst(4))
        } else if let dot = name.lastIndex(of: ".") {
            name = String(name[..<dot])
        }
        return name.replacingOccurrences(of: "_", with: " ").trimmingCharacters(in: .whitespaces)
    }
}
