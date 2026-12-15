import AppKit
import CoreImage
import SwiftUI

struct LibraryPane: View {
    @EnvironmentObject private var store: EditorStore
    @State private var search = ""
    @State private var replacement = ""
    @State private var showReplace = false
    @FocusState private var searchFocused: Bool

    private var media: [MediaAsset] { store.project.mediaPool.filter { matches($0.name) } }
    private func matches(_ text: String) -> Bool { search.isEmpty || text.localizedCaseInsensitiveContains(search) }

    var body: some View {
        VStack(spacing: 0) {
            switch store.page {
            case .edit:
                HStack(spacing: 8) {
                    Picker("Library", selection: $store.showIndex) {
                        Text("Media").tag(false)
                        Text("Index").tag(true)
                    }
                    .pickerStyle(.segmented).labelsHidden()
                    if !store.showIndex {
                        IconButton("Import into library", "plus") { store.presentImportMediaPanel(addToTimeline: false) }
                            .disabled(store.isImporting)
                    } else {
                        IconButton("Add marker", "bookmark") { store.addMarker() }.disabled(!store.hasTimeline)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 40)
                if store.showIndex { indexList } else { mediaList }
            case .color:
                LooksBrowser(filter: search)
            case .captions:
                transcript
            }
        }
        .searchable(text: $search, placement: .sidebar, prompt: searchPrompt)
        .searchFocused($searchFocused)
        .onChange(of: store.findRequest) { _, _ in searchFocused = true }
        .onChange(of: store.page) { _, _ in search = ""; showReplace = false }
        .onChange(of: store.showIndex) { _, _ in search = "" }
    }

    private var searchPrompt: String {
        switch store.page {
        case .edit: store.showIndex ? "Find edits or markers" : "Search media"
        case .color: "Find looks"
        case .captions: "Find caption text"
        }
    }

    @ViewBuilder
    private var mediaList: some View {
        if store.project.mediaPool.isEmpty {
            ContentUnavailableView {
                Label("No Media Yet", systemImage: "photo.on.rectangle")
            } description: {
                Text("Drop movies, photos or audio here, or import them.")
            } actions: {
                Button("Import Media…") { store.presentImportMediaPanel(addToTimeline: false) }
                    .disabled(store.isImporting)
            }
        } else if media.isEmpty {
            ContentUnavailableView.search(text: search)
        } else {
            List {
                ForEach(media) { asset in
                    MediaRow(asset: asset)
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            Divider()
            HStack {
                Text("\(media.count) \(media.count == 1 ? "item" : "items")")
                Spacer()
                Text("\(media.reduce(0) { $0 + $1.duration }.durationText)")
            }.font(.caption).foregroundStyle(.secondary).padding(.horizontal, 15).frame(height: 28)
        }
    }

    private var indexList: some View {
        List {
            Section("Markers") {
                if store.project.markers.isEmpty {
                    Text("Press M to mark a frame.").font(.callout).foregroundStyle(.secondary)
                }
                ForEach(store.project.markers.filter { matches($0.name) }) { marker in
                    HStack {
                        IconButton("Go to \(marker.name)", "bookmark.fill", size: 12) { store.seek(to: marker.time) }
                        TextField("Marker", text: Binding(get: {
                            store.project.markers.first { $0.id == marker.id }?.name ?? marker.name
                        }, set: { text in
                            store.edit("Rename Marker", merge: marker.id.uuidString, preview: false) { project in
                                if let i = project.markers.firstIndex(where: { $0.id == marker.id }) {
                                    project.markers[i].name = text
                                }
                            }
                        })).textFieldStyle(.plain)
                        Text(marker.time.durationText).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .contextMenu {
                        Button("Go to Marker") { store.seek(to: marker.time) }
                        Button("Remove Marker", role: .destructive) {
                            store.edit("Remove Marker", preview: false) { $0.markers.removeAll { $0.id == marker.id } }
                        }
                    }
                }
            }
            Section("Clips") {
                ForEach(store.project.clips.filter { matches($0.name) }.sorted { $0.timelineStart < $1.timelineStart }) { clip in
                    Button { store.focus(clip, at: clip.timelineStart) } label: {
                        HStack(spacing: 8) {
                            Text(clip.track.code).font(.caption.monospaced().bold()).foregroundStyle(clip.track.color)
                            Text(clip.name).lineLimit(1)
                            Spacer(minLength: 0)
                            Text(clip.timelineStart.durationText).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
        }.listStyle(.sidebar).scrollContentBackground(.hidden)
    }

    private var transcript: some View {
        VStack(spacing: 0) {
            PaneTitle("Transcript") {
                IconButton("Find and replace", "arrow.triangle.2.circlepath") { showReplace.toggle() }
                    .disabled(store.project.captions.isEmpty)
                IconButton("Import subtitles (⇧⌘I)", "square.and.arrow.down") { store.presentSubtitlePanel() }
                IconButton("Add caption (⌘T)", "plus") { store.insertCaption() }
            }
            if store.project.captions.isEmpty {
                LibraryPlaceholder(symbol: "captions.bubble", title: "No captions",
                                   detail: "Transcribe a clip, type a caption or import SRT or WebVTT.")
                Button("Import Subtitles…") { store.presentSubtitlePanel() }.padding(.bottom, 14)
            } else {
                if showReplace {
                    HStack {
                        TextField("Replace “\(search)” with", text: $replacement)
                        Button("Replace All") { store.replaceCaptionText(search, with: replacement) }
                            .disabled(search.isEmpty)
                            .help(search.isEmpty ? "Type the text to find in the search field first" : "Replace every match")
                    }
                    .controlSize(.small).padding(.horizontal, 12).padding(.bottom, 8)
                }
                ScrollViewReader { scroll in
                    List {
                        ForEach(store.project.captions.filter { matches($0.text) }) { cue in
                            Button { store.focus(cue) } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(store.clock(cue.startTime)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                    Text(cue.text).lineLimit(3).multilineTextAlignment(.leading)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(7)
                                .background(store.selectedCaptionId == cue.id ? Color.accentColor.opacity(0.16) : .clear,
                                            in: RoundedRectangle(cornerRadius: 6))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Delete Caption", role: .destructive) { store.deleteCaption(cue) }
                            }
                            .id(cue.id)
                        }
                    }
                    .listStyle(.sidebar).scrollContentBackground(.hidden)
                    .onChange(of: store.selectedCaptionId) { _, id in if let id { scroll.scrollTo(id) } }
                }
            }
            Divider()
            HStack {
                Button("Transcribe…") { store.sheet = .transcribe }
                    .disabled(store.transcriptionClip == nil || store.busy)
                    .help(store.transcriptionClip.map { "Transcribe “\($0.name)” on this Mac" } ?? "Select a clip with sound")
                Spacer()
                Menu("Export") {
                    ForEach(SubtitleFile.Format.allCases) { format in
                        Button("\(format.name)…") { store.exportSRTSubtitles(format: format) }
                    }
                }.fixedSize().disabled(store.project.captions.isEmpty)
            }.controlSize(.small).padding(12)
        }
    }
}

struct LibraryPlaceholder: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        ContentUnavailableView(title, systemImage: symbol, description: Text(detail))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct MediaRow: View {
    @EnvironmentObject private var store: EditorStore
    let asset: MediaAsset
    @State private var offline = false

    var body: some View {
        HStack(spacing: 9) {
            if offline {
                Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange).frame(width: 56, height: 38)
            } else {
                Thumbnail(asset: asset, directory: store.mediaDir)
                    .frame(width: 58, height: 38).clipShape(RoundedRectangle(cornerRadius: 5))
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(asset.name).font(.callout.weight(.medium)).lineLimit(1).truncationMode(.middle)
                ViewThatFits(in: .horizontal) {
                    Text(offline ? "Offline · Relink" : asset.detail).fixedSize()
                    Text(offline ? "Offline" : asset.duration.durationText)
                }
                .font(.caption.monospacedDigit()).lineLimit(1).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if offline {
                IconButton("Relink \(asset.name)", "link") { store.presentRelinkPanel(asset) }
            } else {
                IconButton("Append \(asset.name) to the timeline", "plus.circle", size: 16) { add(nil) }
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { if offline { store.presentRelinkPanel(asset) } else { add(nil) } }
        .contextMenu {
            if !offline {
                if asset.kind == .audio {
                    Button("Append to Voice") { add(.audioVoice) }
                    Button("Append to Music") { add(.audioMusic) }
                } else {
                    Button("Append to Video") { add(.videoMain) }
                    Button("Add Picture in Picture at Playhead") { add(.videoOverlay) }
                    if asset.hasAudio { Button("Append Audio Only") { add(.audioVoice) } }
                }
                Divider()
                Button("Show in Finder") {
                    if let file = store.resolveMediaURL(for: asset.id) { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                }
            }
            Button("Relink Media…") { store.presentRelinkPanel(asset) }
            if !store.project.clips.contains(where: { $0.mediaId == asset.id }) {
                Button("Remove from Project") {
                    store.edit("Remove from Project", preview: false) { $0.mediaPool.removeAll { $0.id == asset.id } }
                }
            }
        }
        .task(id: asset.relativePath) {
            guard let url = store.resolveMediaURL(for: asset.id) else { offline = true; return }
            offline = await Task.detached(priority: .utility) { !FileManager.default.isReadableFile(atPath: url.path) }.value
        }
        .help("\(asset.name) · \(asset.detail)\nDouble-click to append or use the shortcut menu for more options.")
    }

    private func add(_ track: TrackKind?) {
        store.appendToTimeline(media: asset, trackOverride: track)
        if let clip = store.selectedClip { store.seek(to: clip.timelineStart) }
    }
}

struct Thumbnail: View {
    let asset: MediaAsset
    let directory: URL
    var time: Double = 0
    var look: ColorLookPreset?
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            if let image {
                GeometryReader { proxy in
                    Image(decorative: image, scale: 1).resizable().scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height).clipped()
                }
            } else {
                Image(systemName: asset.kind == .audio ? "waveform" : "film")
                    .font(.title3).foregroundStyle(.secondary)
            }
        }
        .task(id: "\(asset.relativePath)-\(time)-\(look?.id ?? "")") {
            image = nil
            guard asset.kind != .audio, let url = ProjectLocation.mediaURL(asset.relativePath, in: directory) else { return }
            // Decoding and grading run in the MediaPreviews actor, never on the main thread.
            guard let thumbnail = try? await MediaPreviews.shared.thumbnail(for: asset, url: url, at: time, look: look),
                  !Task.isCancelled else { return }
            image = thumbnail
        }
        .accessibilityHidden(true)
    }
}

struct LooksBrowser: View {
    @EnvironmentObject private var store: EditorStore
    var filter = ""
    private var media: MediaAsset? {
        if let id = store.selectedClip?.mediaId, let asset = store.media(for: id), asset.kind != .audio { return asset }
        return store.project.mediaPool.first { $0.kind != .audio }
    }

    var body: some View {
        VStack(spacing: 0) {
            PaneTitle("Looks")
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 10)], spacing: 14) {
                    ForEach(ColorLookPreset.allCases.filter { filter.isEmpty || $0.title.localizedCaseInsensitiveContains(filter) }) { look in
                        Button {
                            if store.gradeMaster { store.edit("Apply Look") { $0.masterGrade = look.grade } }
                            else { store.selectedClip?.grade = look.grade }
                        } label: {
                            VStack(spacing: 5) {
                                Group {
                                    if let media {
                                        Thumbnail(asset: media, directory: store.mediaDir, look: look)
                                    } else {
                                        Image(systemName: "photo").frame(maxWidth: .infinity, maxHeight: .infinity)
                                            .background(.quaternary)
                                    }
                                }
                                .aspectRatio(1.65, contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 7))
                                .overlay {
                                    let grade = store.gradeMaster ? store.project.masterGrade : store.selectedClip?.grade
                                    if grade == look.grade {
                                        RoundedRectangle(cornerRadius: 7).strokeBorder(.tint, lineWidth: 2)
                                    }
                                }
                                Text(look.title).font(.caption)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(!store.gradeMaster && store.selectedClip?.track.isVideo != true)
                    }
                }.padding(.horizontal, 12).padding(.bottom, 12)
            }
        }
    }
}
