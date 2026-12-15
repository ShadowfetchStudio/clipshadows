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

    private func choose(_ item: MomentIndex.Hit) {
        store.jump(to: item)
        dismiss()
    }

    private func command(_ action: Selector) -> Bool {
        switch action {
        case #selector(NSResponder.moveDown(_:)): cursor = min(cursor + 1, max(0, results.count - 1))
        case #selector(NSResponder.moveUp(_:)): cursor = max(0, cursor - 1)
        case #selector(NSResponder.insertNewline(_:)):
            if results.indices.contains(cursor) { choose(results[cursor]) }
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
                Text("\(results.count) \(results.count == 1 ? "result" : "results")")
                    .foregroundStyle(.secondary).monospacedDigit()
            }
            FilterField(prompt: "Markers, clips and captions", text: $query, request: $focus, command: command)
                .controlSize(.large)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(results, id: \.id) { item in
                            result(item, selected: results.indices.contains(cursor) && results[cursor].id == item.id)
                                .id(item.id)
                        }
                    }
                }
                .frame(height: 264)
                .overlay {
                    if results.isEmpty {
                        ContentUnavailableView("No Matches", systemImage: "magnifyingglass",
                            description: Text("Try a shorter name or a phrase from a caption."))
                    }
                }
                .onChange(of: cursor) { _, i in
                    if results.indices.contains(i) { proxy.scrollTo(results[i].id) }
                }
                .onChange(of: query) { _, _ in
                    if let first = results.first { proxy.scrollTo(first.id, anchor: .top) }
                }
            }
            Divider()
            HStack {
                Text("↑ ↓ to select").foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Go to Frame") {
                    if results.indices.contains(cursor) { choose(results[cursor]) }
                }
                .keyboardShortcut(.defaultAction).disabled(results.isEmpty)
            }
        }
        .padding(18).frame(width: 510)
        .onAppear {
            index = MomentIndex(project)
            filter(query)
        }
        .onChange(of: query) { _, text in filter(text) }
    }

    private func filter(_ text: String) {
        results = index?.matches(text) ?? []
        cursor = 0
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
                Text(title).lineLimit(1).truncationMode(.middle)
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
        .accessibilityLabel("\(kind), \(title), \(time)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help("\(kind) · \(title)")
    }
}
