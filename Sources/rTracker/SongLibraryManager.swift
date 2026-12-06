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

/// User-created playlist storing ordered module file paths.
struct SongPlaylist: Identifiable, Codable, Equatable, Hashable {
    let id: UUID
    var name: String
    var trackPaths: [String]

    init(id: UUID = UUID(), name: String, trackPaths: [String] = []) {
        self.id = id
        self.name = name
        self.trackPaths = trackPaths
    }
}

/// Manages local song library folders, persistent favorites, custom playlists,
/// fast background header indexing, and cached search/filtering.
@MainActor
final class SongLibraryManager: ObservableObject {
    static let shared = SongLibraryManager()

    @Published var libraryFolders: [String] = []
    @Published var tracks: [ModuleFileMetadata] = []
    @Published var favorites: Set<String> = []
    @Published var playlists: [SongPlaylist] = []
    @Published var isScanning: Bool = false
    @Published var lastScanStatus: String = ""

    // Active filter & sort state
    @Published var searchQuery: String = ""
    @Published var formatFilter: LibraryFormatFilter = .all
    @Published var selectedSubfolder: String? = nil
    @Published var selectedPlaylistID: UUID? = nil
    @Published var sortOrder: LibrarySortOrder = .title

    private let foldersDefaultsKey = "rTracker.libraryFolders"
    private let favoritesDefaultsKey = "rTracker.libraryFavorites"

    private var appSupportDir: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = appSupport.appendingPathComponent("rTracker", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var cacheFileURL: URL {
        appSupportDir.appendingPathComponent("library_index.json")
    }

    private var playlistsFileURL: URL {
        appSupportDir.appendingPathComponent("playlists.json")
    }

    init() {
        loadPreferences()
        loadCache()
        loadPlaylists()
    }

    // MARK: - Computed Views

    var uniqueSubfolders: [String] {
        let set = Set(tracks.map { $0.folderName }.filter { !$0.isEmpty })
        return set.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    var filteredTracks: [ModuleFileMetadata] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        // If a custom playlist is selected, preserve its track membership (and order when no search)
        let baseTracks: [ModuleFileMetadata]
        if let playlistID = selectedPlaylistID,
           let playlist = playlists.first(where: { $0.id == playlistID }) {
            let byPath = Dictionary(uniqueKeysWithValues: tracks.map { ($0.path, $0) })
            baseTracks = playlist.trackPaths.compactMap { byPath[$0] }
        } else {
            baseTracks = tracks.filter { item in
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
                return true
            }
        }

        let filtered = baseTracks.filter { item in
            if !q.isEmpty {
                let matchTitle = item.title.lowercased().contains(q)
                let matchFile = item.fileName.lowercased().contains(q)
                let matchFolder = item.folderName.lowercased().contains(q)
                let matchCredits = item.sampleCredits.contains { $0.lowercased().contains(q) }
                return matchTitle || matchFile || matchFolder || matchCredits
            }
            return true
        }

        // Keep manual playlist order when viewing a custom playlist
        if selectedPlaylistID != nil {
            return filtered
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

    // MARK: - Custom Playlists

    @discardableResult
    func createPlaylist(name: String, initialTrack: ModuleFileMetadata? = nil) -> SongPlaylist {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? "Playlist \(playlists.count + 1)" : trimmed
        let playlist = SongPlaylist(
            name: finalName,
            trackPaths: initialTrack.map { [$0.path] } ?? []
        )
        playlists.append(playlist)
        savePlaylists()
        return playlist
    }

    func deletePlaylist(id: UUID) {
        playlists.removeAll { $0.id == id }
        if selectedPlaylistID == id {
            selectedPlaylistID = nil
        }
        savePlaylists()
    }

    func addTrack(_ track: ModuleFileMetadata, toPlaylist id: UUID) {
        guard let idx = playlists.firstIndex(where: { $0.id == id }) else { return }
        if !playlists[idx].trackPaths.contains(track.path) {
            playlists[idx].trackPaths.append(track.path)
            savePlaylists()
        }
    }

    func removeTrack(_ track: ModuleFileMetadata, fromPlaylist id: UUID) {
        guard let idx = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[idx].trackPaths.removeAll { $0 == track.path }
        savePlaylists()
    }

    func playlistContains(_ track: ModuleFileMetadata, playlistID: UUID) -> Bool {
        playlists.first(where: { $0.id == playlistID })?.trackPaths.contains(track.path) ?? false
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

    private func loadPlaylists() {
        guard let data = try? Data(contentsOf: playlistsFileURL),
              let decoded = try? JSONDecoder().decode([SongPlaylist].self, from: data) else {
            return
        }
        playlists = decoded
    }

    private func savePlaylists() {
        if let data = try? JSONEncoder().encode(playlists) {
            try? data.write(to: playlistsFileURL)
        }
    }
}
