import Foundation
import AppKit
import TrackerCore

enum LibraryFormatFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case favorites = "Favorites"
    case mod = "MOD"
    case med = "MED"
    case xm = "XM"
    case s3m = "S3M"

    var id: String { rawValue }
}

enum LibrarySortOrder: String, CaseIterable, Identifiable {
    case title = "Title"
    case folder = "Folder"
    case format = "Format"
    case size = "Size"

    var id: String { rawValue }
}

/// Manages local song library folders, persistent favorites, fast background header indexing,
/// and cached search/filtering across thousands of Amiga modules.
@MainActor
final class SongLibraryManager: ObservableObject {
    static let shared = SongLibraryManager()

    @Published var libraryFolders: [String] = []
    @Published var tracks: [ModuleFileMetadata] = []
    @Published var favorites: Set<String> = []
    @Published var isScanning: Bool = false
    @Published var lastScanStatus: String = ""

    // Active filter & sort state
    @Published var searchQuery: String = ""
    @Published var formatFilter: LibraryFormatFilter = .all
    @Published var selectedSubfolder: String? = nil
    @Published var sortOrder: LibrarySortOrder = .title

    private let foldersDefaultsKey = "rTracker.libraryFolders"
    private let favoritesDefaultsKey = "rTracker.libraryFavorites"

    private var cacheFileURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = appSupport.appendingPathComponent("rTracker", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("library_index.json")
    }

    init() {
        loadPreferences()
        loadCache()
    }

    // MARK: - Computed Views

    var uniqueSubfolders: [String] {
        let set = Set(tracks.map { $0.folderName }.filter { !$0.isEmpty })
        return set.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    var filteredTracks: [ModuleFileMetadata] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let filtered = tracks.filter { item in
            switch formatFilter {
            case .all: break
            case .favorites:
                if !favorites.contains(item.path) { return false }
            case .mod:
                if item.format != "MOD" { return false }
            case .med:
                if item.format != "MED" { return false }
            case .xm:
                if item.format != "XM" { return false }
            case .s3m:
                if item.format != "S3M" { return false }
            }

            if let sub = selectedSubfolder, item.folderName != sub {
                return false
            }

            if !q.isEmpty {
                let matchTitle = item.title.lowercased().contains(q)
                let matchFile = item.fileName.lowercased().contains(q)
                let matchFolder = item.folderName.lowercased().contains(q)
                let matchCredits = item.sampleCredits.contains { $0.lowercased().contains(q) }
                if !(matchTitle || matchFile || matchFolder || matchCredits) {
                    return false
                }
            }
            return true
        }

        return filtered.sorted { a, b in
            switch sortOrder {
            case .title:
                return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
            case .folder:
                if a.folderName.caseInsensitiveCompare(b.folderName) == .orderedSame {
                    return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
                }
                return a.folderName.localizedCaseInsensitiveCompare(b.folderName) == .orderedAscending
            case .format:
                if a.format == b.format {
                    return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
                }
                return a.format < b.format
            case .size:
                return a.fileSizeBytes > b.fileSizeBytes
            }
        }
    }

    func count(for filter: LibraryFormatFilter) -> Int {
        switch filter {
        case .all: return tracks.count
        case .favorites: return tracks.filter { favorites.contains($0.path) }.count
        case .mod: return tracks.filter { $0.format == "MOD" }.count
        case .med: return tracks.filter { $0.format == "MED" }.count
        case .xm: return tracks.filter { $0.format == "XM" }.count
        case .s3m: return tracks.filter { $0.format == "S3M" }.count
        }
    }

    // MARK: - Folder & Favorite Management

    func addFolderPanel() {
        let panel = NSOpenPanel()
        panel.title = "Add Module Library Folder"
        panel.message = "Choose a folder containing .mod, .med, .xm, or .s3m files."
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }

        var changed = false
        for url in panel.urls {
            let path = url.path
            if !libraryFolders.contains(path) {
                libraryFolders.append(path)
                changed = true
            }
        }
        if changed {
            savePreferences()
            rescanAllFolders()
        }
    }

    func removeFolder(_ path: String) {
        libraryFolders.removeAll { $0 == path }
        savePreferences()
        rescanAllFolders()
    }

    func toggleFavorite(_ track: ModuleFileMetadata) {
        if favorites.contains(track.path) {
            favorites.remove(track.path)
        } else {
            favorites.insert(track.path)
        }
        savePreferences()
    }

    func isFavorite(_ track: ModuleFileMetadata) -> Bool {
        favorites.contains(track.path)
    }

    // MARK: - Background Header Scanning

    func rescanAllFolders() {
        let folders = libraryFolders
        guard !folders.isEmpty else {
            tracks = []
            lastScanStatus = "No library folders added yet"
            saveCache()
            return
        }

        isScanning = true
        lastScanStatus = "Scanning \(folders.count) folder\(folders.count == 1 ? "" : "s")..."
        let startTime = Date()

        Task.detached(priority: .userInitiated) {
            var seen = Set<String>()
            var indexed: [ModuleFileMetadata] = []
            for path in folders {
                let url = URL(fileURLWithPath: path)
                let found = ModuleHeaderScanner.scanDirectory(url)
                for item in found where !seen.contains(item.path) {
                    seen.insert(item.path)
                    indexed.append(item)
                }
            }
            let finalIndexed = indexed
            let elapsed = Date().timeIntervalSince(startTime)

            await MainActor.run { [weak self] in
                guard let self else { return }
                self.tracks = finalIndexed
                self.isScanning = false
                self.lastScanStatus = String(format: "Indexed %d modules in %.2fs", finalIndexed.count, elapsed)
                self.saveCache()
            }
        }
    }

    // MARK: - Persistence

    private func loadPreferences() {
        libraryFolders = UserDefaults.standard.stringArray(forKey: foldersDefaultsKey) ?? []
        let favArray = UserDefaults.standard.stringArray(forKey: favoritesDefaultsKey) ?? []
        favorites = Set(favArray)
    }

    private func savePreferences() {
        UserDefaults.standard.set(libraryFolders, forKey: foldersDefaultsKey)
        UserDefaults.standard.set(Array(favorites), forKey: favoritesDefaultsKey)
    }

    private func loadCache() {
        guard let data = try? Data(contentsOf: cacheFileURL),
              let decoded = try? JSONDecoder().decode([ModuleFileMetadata].self, from: data) else {
            return
        }
        tracks = decoded
        if !decoded.isEmpty {
            lastScanStatus = "\(decoded.count) modules cached"
        }
    }

    private func saveCache() {
        if let data = try? JSONEncoder().encode(tracks) {
            try? data.write(to: cacheFileURL)
        }
    }
}
