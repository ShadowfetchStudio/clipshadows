import AppKit
import SwiftUI

struct MarkerNameSheet: View {
    @EnvironmentObject private var store: EditorStore
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    let draft: MarkerDraft
    @State private var title: String

    init(draft: MarkerDraft) {
        self.draft = draft
        _title = State(initialValue: draft.existing?.name ?? "")
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Label(draft.existing == nil ? "New Marker" : "Rename Marker", systemImage: "bookmark")
                    .font(.headline)
                Spacer()
                Text(store.clock(draft.time)).monospacedDigit().foregroundStyle(.secondary)
            }
            TextField("Marker name", text: $title).focused($focused)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(draft.existing == nil ? "Add Marker" : "Rename") {
                    store.commitMarker(draft, name: title)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20).frame(width: 380)
        .onAppear { focused = true }
    }
}

struct MomentSearchSheet: View {
    @EnvironmentObject private var store: EditorStore
    @Environment(\.dismiss) private var dismiss
    let project: ClipProject
    @State private var index: MomentIndex?
    @State private var query = ""
    @State private var focus = true
    @State private var results: [MomentIndex.Hit] = []
    @State private var cursor = 0
    @State private var displayedQuery: String?
    @State private var pendingReturn: String?

    init(project: ClipProject, query: String = "") {
        self.project = project
        _query = State(initialValue: query)
    }

    private var ready: Bool { displayedQuery == query }
    private var visible: [MomentIndex.Hit] { ready ? results : [] }

    private var selectedHit: MomentIndex.Hit? {
        visible.indices.contains(cursor) ? visible[cursor] : nil
    }

    private func mark(_ item: MomentIndex.Hit) {
        guard ready else { return }
        store.markMoment(item)
        dismiss()
    }

    private func choose(_ item: MomentIndex.Hit) {
        guard ready else { return }
        store.jump(to: item)
        dismiss()
    }

    private func command(_ action: Selector) -> Bool {
        switch action {
        case #selector(NSResponder.moveDown(_:)): cursor = min(cursor + 1, max(0, results.count - 1))
        case #selector(NSResponder.moveUp(_:)): cursor = max(0, cursor - 1)
        case #selector(NSResponder.insertNewline(_:)):
            if !ready { pendingReturn = query }
            else if results.indices.contains(cursor) { choose(results[cursor]) }
        case #selector(NSResponder.cancelOperation(_:)): dismiss()
        default: return false
        }
        return true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Find in Timeline").font(.headline)
                Spacer()
                Text(ready ? "\(results.count) \(results.count == 1 ? "result" : "results")" : "Searching…")
                    .foregroundStyle(.secondary).monospacedDigit()
            }
            FilterField(prompt: "Markers, clips and captions", text: $query, request: $focus, command: command)
                .controlSize(.large)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(visible, id: \.id) { item in
                            result(item, selected: results.indices.contains(cursor) && results[cursor].id == item.id)
                                .id(item.id)
                        }
                    }
                }
                .frame(height: 264)
                .overlay {
                    if !ready {
                        ProgressView().controlSize(.small).accessibilityLabel("Searching timeline")
                    } else if results.isEmpty {
                        ContentUnavailableView("No Matches", systemImage: "magnifyingglass",
                            description: Text("Try a shorter name or a phrase from a caption."))
                    }
                }
                .onChange(of: cursor) { _, i in
                    if results.indices.contains(i) { proxy.scrollTo(results[i].id) }
                }
                .onChange(of: displayedQuery) { _, _ in
                    if let first = results.first { proxy.scrollTo(first.id, anchor: .top) }
                }
            }
            Divider()
            HStack {
                Text("↑ ↓").foregroundStyle(.secondary)
                    .help("Use Up and Down Arrow to select a result")
                    .accessibilityLabel("Use Up and Down Arrow to select a result")
                Text(selectedHit?.spanDescription ?? "Select a result")
                    .font(.callout.monospacedDigit()).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Mark Range") {
                    if let selectedHit { mark(selectedHit) }
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(selectedHit?.canMark != true)
                .help("Mark the clip, caption or span to the next marker or project end (⌘R)")
                Button("Go to Frame") {
                    if results.indices.contains(cursor) { choose(results[cursor]) }
                }
                .keyboardShortcut(.defaultAction).disabled(visible.isEmpty)
            }
        }
        .padding(18).frame(width: 510)
        .task {
            // The sheet owns one immutable snapshot. Typing during preparation
            // should not restart indexing.
            index = try? await MomentIndex.prepare(project)
        }
        .onChange(of: query) { _, value in
            if pendingReturn != value { pendingReturn = nil }
            cursor = 0
        }
        .task(id: index == nil ? nil : query) {
            let requested = query
            // Both operations can only throw cancellation. A superseded task
            // must never navigate or replace the newer results.
            guard let index, let hits = try? await index.search(requested),
                  !Task.isCancelled, requested == query else { return }
            results = hits
            displayedQuery = requested
            cursor = 0
            if pendingReturn == requested {
                pendingReturn = nil
                if let first = hits.first { choose(first) }
            }
        }
    }

    private func result(_ item: MomentIndex.Hit, selected: Bool) -> some View {
        let (kind, symbol) = switch item.id.source {
        case .marker: ("Marker", "bookmark")
        case .clip: ("Clip", "film")
        case .caption: ("Caption", "captions.bubble")
        }
        let time = store.clock(item.time)
        let title = item.title.isEmpty ? "Untitled \(kind)" : item.title
        return Button { choose(item) } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol).frame(width: 20)
                Text(MomentIndex.excerpt(title, matching: query)).lineLimit(1)
                    .truncationMode(query.isEmpty ? .middle : .tail)
                Spacer(minLength: 4)
                Text(time).monospacedDigit().foregroundStyle(.secondary)
                Image(systemName: "return").opacity(selected ? 1 : 0)
            }
            .padding(.horizontal, 10).frame(height: 36)
            .background(selected ? Color(nsColor: .unemphasizedSelectedContentBackgroundColor) : .clear,
                        in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(kind), \(title), \(time), \(item.spanDescription)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help("\(kind) · \(title)")
        .contextMenu {
            Button(item.id.source == .marker ? "Mark to Next Marker or End" : "Mark \(kind) Range") {
                mark(item)
            }.disabled(!item.canMark)
        }
    }
}
