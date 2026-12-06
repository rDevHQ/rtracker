import SwiftUI
import TrackerCore

/// Full-window DeliTracker / HippoPlayer-inspired Song Library & Jukebox Mode.
struct LibraryView: View {
    @ObservedObject var vm: TrackerViewModel
    @ObservedObject var library: SongLibraryManager

    var body: some View {
        HStack(spacing: 10) {
            // Left: Collections, Formats & Indexed Folders
            LibrarySidebar(library: library)
                .frame(width: 230)

            // Center: Search, Jukebox Controls & Indexed Track List
            LibraryTrackListPane(vm: vm, library: library)
                .frame(minWidth: 460, maxWidth: .infinity)

            // Right: Now Playing Scopes & Classic Amiga Sample Credits
            LibraryNowPlayingPane(vm: vm)
                .frame(width: 340)
        }
        .padding(10)
        .background(StudioTheme.windowBg)
    }
}

// MARK: - Left Sidebar: Collections & Folders

private struct LibrarySidebar: View {
    @ObservedObject var library: SongLibraryManager
    @State private var showNewPlaylistPopover = false
    @State private var newPlaylistName = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("LIBRARY")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textSecondary)
                Spacer()
                if library.isScanning {
                    ProgressView()
                        .controlSize(.mini)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(StudioTheme.elevatedBg.opacity(0.65))

            Divider().overlay(StudioTheme.border)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Format / Collection Filters
                    VStack(alignment: .leading, spacing: 2) {
                        Text("COLLECTIONS")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(StudioTheme.textMuted)
                            .padding(.horizontal, 8)
                            .padding(.bottom, 3)

                        ForEach(LibraryFormatFilter.allCases) { filter in
                            let isSelected = library.formatFilter == filter && library.selectedSubfolder == nil && library.selectedPlaylistID == nil
                            Button {
                                library.formatFilter = filter
                                library.selectedSubfolder = nil
                                library.selectedPlaylistID = nil
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: icon(for: filter))
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(filter == .favorites ? StudioTheme.amber : (isSelected ? StudioTheme.cyan : StudioTheme.textSecondary))
                                        .frame(width: 14)
                                    Text(filter.rawValue)
                                        .font(.system(size: 11.5, weight: isSelected ? .bold : .medium, design: .monospaced))
                                        .foregroundStyle(isSelected ? StudioTheme.textPrimary : StudioTheme.textSecondary)
                                    Spacer()
                                    Text("\(library.count(for: filter))")
                                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(StudioTheme.textMuted)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(isSelected ? StudioTheme.cyan.opacity(0.15) : Color.clear)
                                .cornerRadius(5)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Custom Playlists (Spotify-style)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text("PLAYLISTS")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(StudioTheme.textMuted)
                            Spacer()
                            Button {
                                newPlaylistName = ""
                                showNewPlaylistPopover = true
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(StudioTheme.cyan)
                                    .frame(width: 18, height: 16)
                                    .background(StudioTheme.cyan.opacity(0.14))
                                    .cornerRadius(3)
                            }
                            .buttonStyle(.plain)
                            .help("Create a new custom playlist")
                            .popover(isPresented: $showNewPlaylistPopover, arrowEdge: .trailing) {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("NEW PLAYLIST")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundStyle(StudioTheme.cyan)
                                    TextField("e.g. Amiga Classics", text: $newPlaylistName)
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 12, design: .monospaced))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 5)
                                        .background(StudioTheme.insetBg)
                                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(StudioTheme.border, lineWidth: 1))
                                        .cornerRadius(5)
                                        .onSubmit {
                                            let created = library.createPlaylist(name: newPlaylistName)
                                            library.selectedPlaylistID = created.id
                                            library.selectedSubfolder = nil
                                            showNewPlaylistPopover = false
                                        }
                                    HStack {
                                        Spacer()
                                        Button("Create") {
                                            let created = library.createPlaylist(name: newPlaylistName)
                                            library.selectedPlaylistID = created.id
                                            library.selectedSubfolder = nil
                                            showNewPlaylistPopover = false
                                        }
                                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.black)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(StudioTheme.cyan)
                                        .cornerRadius(5)
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(10)
                                .frame(width: 220)
                                .background(StudioTheme.panelBg)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.bottom, 3)

                        if library.playlists.isEmpty {
                            Text("Right-click any track to add")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(StudioTheme.textMuted.opacity(0.75))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                        } else {
                            ForEach(library.playlists) { playlist in
                                let isSelected = library.selectedPlaylistID == playlist.id
                                Button {
                                    library.selectedPlaylistID = isSelected ? nil : playlist.id
                                    library.selectedSubfolder = nil
                                } label: {
                                    HStack(spacing: 7) {
                                        Image(systemName: "text.badge.plus")
                                            .font(.system(size: 10))
                                            .foregroundStyle(isSelected ? StudioTheme.emerald : StudioTheme.textMuted)
                                        Text(playlist.name)
                                            .font(.system(size: 11, weight: isSelected ? .bold : .regular, design: .monospaced))
                                            .foregroundStyle(isSelected ? StudioTheme.textPrimary : StudioTheme.textSecondary)
                                            .lineLimit(1)
                                        Spacer()
                                        Text("\(playlist.trackPaths.count)")
                                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(StudioTheme.textMuted)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(isSelected ? StudioTheme.emerald.opacity(0.15) : Color.clear)
                                    .cornerRadius(4)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Delete Playlist", role: .destructive) {
                                        library.deletePlaylist(id: playlist.id)
                                    }
                                }
                            }
                        }
                    }

                    // Indexed Subfolders (Composers / Packs)
                    if !library.uniqueSubfolders.isEmpty {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("FOLDERS / ARTISTS")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(StudioTheme.textMuted)
                                .padding(.horizontal, 8)
                                .padding(.bottom, 3)

                            ForEach(library.uniqueSubfolders, id: \.self) { folder in
                                let isSelected = library.selectedSubfolder == folder
                                Button {
                                    library.selectedSubfolder = isSelected ? nil : folder
                                    library.selectedPlaylistID = nil
                                } label: {
                                    HStack(spacing: 7) {
                                        Image(systemName: "folder.fill")
                                            .font(.system(size: 10))
                                            .foregroundStyle(isSelected ? StudioTheme.amber : StudioTheme.textMuted)
                                        Text(folder)
                                            .font(.system(size: 11, weight: isSelected ? .semibold : .regular, design: .monospaced))
                                            .foregroundStyle(isSelected ? StudioTheme.textPrimary : StudioTheme.textSecondary)
                                            .lineLimit(1)
                                        Spacer()
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(isSelected ? StudioTheme.amber.opacity(0.14) : Color.clear)
                                    .cornerRadius(4)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Configured Root Library Folders
                    if !library.libraryFolders.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("INDEXED ROOTS")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(StudioTheme.textMuted)
                                .padding(.horizontal, 8)

                            ForEach(library.libraryFolders, id: \.self) { path in
                                HStack(spacing: 6) {
                                    Text(URL(fileURLWithPath: path).lastPathComponent)
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(StudioTheme.textSecondary)
                                        .lineLimit(1)
                                        .help(path)
                                    Spacer()
                                    Button {
                                        library.removeFolder(path)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 8.5, weight: .bold))
                                            .foregroundStyle(StudioTheme.textMuted)
                                    }
                                    .buttonStyle(.plain)
                                    .help("Remove folder from library")
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                            }
                        }
                    }
                }
                .padding(8)
            }
            .background(StudioTheme.insetBg)

            Divider().overlay(StudioTheme.border)

            // Bottom Actions: Add Folder + Rescan
            HStack(spacing: 6) {
                Button {
                    library.addFolderPanel()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "folder.badge.plus")
                            .font(.system(size: 10.5))
                        Text("ADD FOLDER")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(StudioTheme.cyan)
                    .cornerRadius(5)
                }
                .buttonStyle(.plain)

                Button {
                    library.rescanAllFolders()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(StudioTheme.textPrimary)
                        .frame(width: 28, height: 26)
                        .background(StudioTheme.elevatedBg)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(StudioTheme.border, lineWidth: 1))
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)
                .help("Rescan all library folders")
                .disabled(library.isScanning || library.libraryFolders.isEmpty)
            }
            .padding(8)
            .background(StudioTheme.panelBg)
        }
        .background(StudioTheme.panelBg)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(StudioTheme.border, lineWidth: 1))
        .cornerRadius(8)
    }

    private func icon(for filter: LibraryFormatFilter) -> String {
        switch filter {
        case .all: return "music.note.list"
        case .favorites: return "star.fill"
        case .mod, .med, .xm, .s3m: return "waveform"
        }
    }
}

// MARK: - Center Pane: Search, Jukebox Bar & Track Table

private struct LibraryTrackListPane: View {
    @ObservedObject var vm: TrackerViewModel
    @ObservedObject var library: SongLibraryManager

    var body: some View {
        let items = library.filteredTracks

        VStack(spacing: 0) {
            // Search & Jukebox Control Toolbar
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(StudioTheme.textMuted)
                    TextField("Search title, folder, filename, or Amiga sample credits...", text: $library.searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(StudioTheme.textPrimary)
                    if !library.searchQuery.isEmpty {
                        Button { library.searchQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(StudioTheme.textMuted)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(StudioTheme.insetBg)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(StudioTheme.border, lineWidth: 1))
                .cornerRadius(6)

                Picker("", selection: $library.sortOrder) {
                    ForEach(LibrarySortOrder.allCases) { order in
                        Text("Sort: \(order.rawValue)").tag(order)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 112)

                Divider().frame(height: 18).overlay(StudioTheme.border)

                // Jukebox Transport (Prev / Next / Shuffle / Auto-Next)
                HStack(spacing: 4) {
                    JukeboxIconButton(systemName: "backward.end.fill", active: false, help: "Previous Track") {
                        vm.playPreviousLibraryTrack()
                    }
                    JukeboxIconButton(systemName: "forward.end.fill", active: false, help: "Next Track") {
                        vm.playNextLibraryTrack()
                    }
                    JukeboxIconButton(systemName: "shuffle", active: vm.shuffleLibrary, help: "Shuffle Playback") {
                        vm.shuffleLibrary.toggle()
                    }
                    Button {
                        vm.autoAdvanceLibrary.toggle()
                    } label: {
                        Text("AUTO-NEXT")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(vm.autoAdvanceLibrary ? .black : StudioTheme.textSecondary)
                            .padding(.horizontal, 7)
                            .frame(height: 24)
                            .background(vm.autoAdvanceLibrary ? StudioTheme.emerald : StudioTheme.insetBg)
                            .overlay(RoundedRectangle(cornerRadius: 5).stroke(vm.autoAdvanceLibrary ? StudioTheme.emerald : StudioTheme.border, lineWidth: 1))
                            .cornerRadius(5)
                    }
                    .buttonStyle(.plain)
                    .help("Automatically advance to the next module when a song finishes")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(StudioTheme.elevatedBg.opacity(0.65))

            Divider().overlay(StudioTheme.border)

            if library.libraryFolders.isEmpty {
                // Empty onboarding state
                VStack(spacing: 12) {
                    Image(systemName: "music.note.house.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(StudioTheme.cyan.opacity(0.75))
                    Text("Build Your Amiga Module Library")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(StudioTheme.textPrimary)
                    Text("Point rTracker at any local folder of .mod, .med, .xm, or .s3m files.\nHeaders are indexed in milliseconds — including classic mod.* filenames and sample credits.")
                        .font(.system(size: 12))
                        .foregroundStyle(StudioTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                    Button {
                        library.addFolderPanel()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "folder.badge.plus")
                            Text("CHOOSE LIBRARY FOLDER")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                        }
                        .foregroundStyle(.black)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(StudioTheme.cyan)
                        .cornerRadius(7)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(StudioTheme.insetBg)
            } else {
                // Table Header
                HStack(spacing: 10) {
                    Text("")
                        .frame(width: 22)
                    Text("TITLE")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("FOLDER / ARTIST")
                        .frame(width: 150, alignment: .leading)
                    Text("FORMAT")
                        .frame(width: 82, alignment: .leading)
                    Text("SIZE")
                        .frame(width: 62, alignment: .trailing)
                }
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(StudioTheme.textMuted)
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
                .background(StudioTheme.panelBg)

                Divider().overlay(StudioTheme.subtleBorder)

                // Track Rows
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(items) { track in
                            LibraryTrackRow(
                                track: track,
                                library: library,
                                isPlayingNow: vm.currentLibraryEntryID == track.id && vm.isPlaying,
                                isLoaded: vm.currentLibraryEntryID == track.id,
                                isFavorite: library.isFavorite(track),
                                onToggleFavorite: { library.toggleFavorite(track) },
                                onPlay: { vm.playLibraryEntry(track) },
                                onPlayNext: { vm.enqueueTrack(track, playNext: true) },
                                onAddToQueue: { vm.enqueueTrack(track, playNext: false) },
                                onOpenInTracker: {
                                    vm.playLibraryEntry(track)
                                    vm.workspaceMode = .tracker
                                }
                            )
                        }
                    }
                    .padding(6)
                }
                .background(StudioTheme.insetBg)

                Divider().overlay(StudioTheme.border)

                // Footer count
                HStack {
                    Text("\(items.count) of \(library.tracks.count) tracks")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textSecondary)
                    Spacer()
                    Text(library.lastScanStatus)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(StudioTheme.textMuted)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(StudioTheme.panelBg)
            }
        }
        .background(StudioTheme.panelBg)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(StudioTheme.border, lineWidth: 1))
        .cornerRadius(8)
    }
}

private struct LibraryTrackRow: View {
    let track: ModuleFileMetadata
    @ObservedObject var library: SongLibraryManager
    let isPlayingNow: Bool
    let isLoaded: Bool
    let isFavorite: Bool
    let onToggleFavorite: () -> Void
    let onPlay: () -> Void
    let onPlayNext: () -> Void
    let onAddToQueue: () -> Void
    let onOpenInTracker: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onToggleFavorite) {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .font(.system(size: 11))
                    .foregroundStyle(isFavorite ? StudioTheme.amber : StudioTheme.textMuted.opacity(0.6))
                    .frame(width: 22)
            }
            .buttonStyle(.plain)

            HStack(spacing: 6) {
                if isPlayingNow {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(StudioTheme.cyan)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(track.title)
                        .font(.system(size: 12, weight: isLoaded ? .bold : .medium, design: .monospaced))
                        .foregroundStyle(isLoaded ? StudioTheme.cyan : StudioTheme.textPrimary)
                        .lineLimit(1)
                    if track.fileName.lowercased() != track.title.lowercased() {
                        Text(track.fileName)
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(StudioTheme.textMuted)
                            .lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(track.folderName)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(StudioTheme.textSecondary)
                .lineLimit(1)
                .frame(width: 150, alignment: .leading)

            HStack(spacing: 4) {
                Text(track.format)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(formatColor(track.format))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(formatColor(track.format).opacity(0.14))
                    .cornerRadius(3)
                Text("\(track.channelCount)CH")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textMuted)
            }
            .frame(width: 82, alignment: .leading)

            Text(formatBytes(track.fileSizeBytes))
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(StudioTheme.textSecondary)
                .frame(width: 62, alignment: .trailing)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(isLoaded ? StudioTheme.cyan.opacity(0.12) : Color.clear)
        .overlay(
            RoundedRectangle(cornerRadius: 5)
                .stroke(isLoaded ? StudioTheme.cyan.opacity(0.32) : Color.clear, lineWidth: 1)
        )
        .cornerRadius(5)
        .contentShape(Rectangle())
        .onTapGesture {
            onPlay()
        }
        .contextMenu {
            Button("Play Now", action: onPlay)
            Button("Play Next", action: onPlayNext)
            Button("Add to Queue", action: onAddToQueue)
            Button("Open in Tracker Editor", action: onOpenInTracker)
            Divider()
            Button(isFavorite ? "Remove from Favorites" : "Add to Favorites", action: onToggleFavorite)

            Menu("Add to Playlist") {
                ForEach(library.playlists) { playlist in
                    let alreadyIn = library.playlistContains(track, playlistID: playlist.id)
                    Button {
                        library.addTrack(track, toPlaylist: playlist.id)
                    } label: {
                        if alreadyIn {
                            Label(playlist.name, systemImage: "checkmark")
                        } else {
                            Text(playlist.name)
                        }
                    }
                }
                if !library.playlists.isEmpty {
                    Divider()
                }
                Button("New Playlist with Track...") {
                    _ = library.createPlaylist(name: "Playlist \(library.playlists.count + 1)", initialTrack: track)
                }
            }

            if let activePlaylistID = library.selectedPlaylistID {
                Button("Remove from Playlist", role: .destructive) {
                    library.removeTrack(track, fromPlaylist: activePlaylistID)
                }
            }

            Divider()
            Button("Reveal in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([track.url])
            }
        }
    }

    private func formatColor(_ fmt: String) -> Color {
        switch fmt {
        case "MOD": return StudioTheme.cyan
        case "MED": return StudioTheme.amber
        case "XM":  return StudioTheme.violet
        case "S3M": return StudioTheme.emerald
        default:    return StudioTheme.textSecondary
        }
    }

    private func formatBytes(_ bytes: Int) -> String {
        if bytes >= 1_048_576 {
            return String(format: "%.1f MB", Double(bytes) / 1_048_576.0)
        }
        return "\(max(1, bytes / 1024)) KB"
    }
}

// MARK: - Right Pane: Now Playing, Live Scopes & Classic Amiga Sample Credits

private struct LibraryNowPlayingPane: View {
    @ObservedObject var vm: TrackerViewModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("NOW PLAYING")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textSecondary)
                Spacer()
                Button {
                    vm.workspaceMode = .tracker
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 9.5))
                        Text("EDIT IN TRACKER")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(StudioTheme.amber)
                    .cornerRadius(4)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(StudioTheme.elevatedBg.opacity(0.65))

            Divider().overlay(StudioTheme.border)

            // Song Metadata Header
            VStack(alignment: .leading, spacing: 6) {
                Text(vm.module.title.isEmpty ? "Untitled" : vm.module.title)
                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textPrimary)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    Text(vm.module.formatTag.rawValue)
                        .foregroundStyle(StudioTheme.cyan)
                    Text("·").foregroundStyle(StudioTheme.textMuted)
                    Text("\(vm.module.channelCount) CH")
                        .foregroundStyle(StudioTheme.textSecondary)
                    Text("·").foregroundStyle(StudioTheme.textMuted)
                    Text("\(vm.liveBPM) BPM")
                        .foregroundStyle(StudioTheme.emerald)
                    Spacer()
                    Text("\(vm.formattedElapsedTime) / \(vm.formattedTotalTime)")
                        .foregroundStyle(StudioTheme.amber)
                }
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))

                // Compact Live Paula Scopes (up to 4 or 8 channels)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    ForEach(0..<min(8, vm.module.channelCount), id: \.self) { ch in
                        let scope = ch < vm.channelScopes.count ? vm.channelScopes[ch] : []
                        Canvas { context, size in
                            let midY = size.height / 2
                            var base = Path()
                            base.move(to: CGPoint(x: 0, y: midY))
                            base.addLine(to: CGPoint(x: size.width, y: midY))
                            context.stroke(base, with: .color(.white.opacity(0.08)), lineWidth: 1)

                            guard scope.count > 1 else { return }
                            var path = Path()
                            let stepX = size.width / CGFloat(scope.count - 1)
                            for (i, s) in scope.enumerated() {
                                let x = CGFloat(i) * stepX
                                let y = midY - CGFloat(max(-1.0, min(1.0, s))) * (size.height * 0.44)
                                if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                                else { path.addLine(to: CGPoint(x: x, y: y)) }
                            }
                            context.stroke(path, with: .color(StudioTheme.cyan), lineWidth: 1.4)
                        }
                        .frame(height: 34)
                        .background(StudioTheme.insetBg)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(StudioTheme.subtleBorder, lineWidth: 1))
                        .cornerRadius(4)
                    }
                }
                .padding(.top, 4)
            }
            .padding(10)
            .background(StudioTheme.panelBg)

            Divider().overlay(StudioTheme.border)

            // Up Next / Play Queue (shown whenever tracks are queued)
            if !vm.playQueue.isEmpty {
                VStack(spacing: 0) {
                    HStack {
                        Text("UP NEXT QUEUE (\(vm.playQueue.count))")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(StudioTheme.cyan)
                        Spacer()
                        Button("CLEAR") {
                            vm.clearQueue()
                        }
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.coral)
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(StudioTheme.insetBg)

                    ScrollView {
                        LazyVStack(spacing: 1) {
                            ForEach(Array(vm.playQueue.enumerated()), id: \.offset) { idx, item in
                                HStack(spacing: 6) {
                                    Text("\(idx + 1).")
                                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                        .foregroundStyle(StudioTheme.textMuted)
                                        .frame(width: 18, alignment: .leading)
                                    Text(item.title)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(StudioTheme.textPrimary)
                                        .lineLimit(1)
                                    Spacer()
                                    Button {
                                        vm.removeFromQueue(at: idx)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 8.5, weight: .bold))
                                            .foregroundStyle(StudioTheme.textMuted)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 3)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    let picked = vm.playQueue.remove(at: idx)
                                    vm.playLibraryEntry(picked)
                                }
                            }
                        }
                        .padding(.vertical, 3)
                    }
                    .frame(maxHeight: 110)
                    .background(StudioTheme.insetBg)
                }

                Divider().overlay(StudioTheme.border)
            }

            // Classic Amiga Sample Text / Composer Credits
            HStack {
                Text("AMIGA SAMPLE CREDITS (1–31)")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textMuted)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(StudioTheme.insetBg)

            Divider().overlay(StudioTheme.subtleBorder)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(vm.module.samples) { sample in
                        HStack(spacing: 8) {
                            Text(String(format: "%02X", sample.id))
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(sample.name.isEmpty ? StudioTheme.textMuted : StudioTheme.amber)
                                .frame(width: 20, alignment: .leading)
                            Text(sample.name.isEmpty ? "—" : sample.name)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(sample.name.isEmpty ? StudioTheme.textMuted.opacity(0.45) : StudioTheme.textPrimary)
                                .lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 2.5)
                    }
                }
                .padding(.vertical, 6)
            }
            .background(StudioTheme.insetBg)
        }
        .background(StudioTheme.panelBg)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(StudioTheme.border, lineWidth: 1))
        .cornerRadius(8)
    }
}

private struct JukeboxIconButton: View {
    let systemName: String
    let active: Bool
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(active ? .black : StudioTheme.textPrimary)
                .frame(width: 26, height: 24)
                .background(active ? StudioTheme.cyan : StudioTheme.insetBg)
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(active ? StudioTheme.cyan : StudioTheme.border, lineWidth: 1))
                .cornerRadius(5)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
