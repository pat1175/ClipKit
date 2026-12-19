import SwiftUI

struct ClipsManagementView: View {
    let store: ClipStore
    @Bindable var settings: AppSettings
    let images: ClipImages

    @State private var selection = Set<Int64>()
    @State private var pendingDeletion: PendingDeletion?

    private enum PendingDeletion: Identifiable {
        case selection, history
        var id: Self { self }
    }

    private var selectedClips: [Clip] { store.clips.filter { selection.contains($0.id) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            List(store.clips, selection: $selection) { clip in
                row(clip)
                    .contextMenu { contextMenu(for: clip) }
            }
            .listStyle(.bordered)
            .alternatingRowBackgrounds()
            .onDeleteCommand { requestDelete(.selection) }

            HStack {
                Text("\(store.clips.count) clips · \(ByteCountFormatter.string(fromByteCount: store.totalBytes, countStyle: .file)) on disk")
                    .foregroundStyle(.secondary)
                Spacer()
                Button(selectedClips.allSatisfy(\.pinned) && !selection.isEmpty ? "Unpin" : "Pin", action: togglePin)
                    .disabled(selection.isEmpty)
                Button("Delete") { requestDelete(.selection) }
                    .disabled(selection.isEmpty)
            }
            HStack {
                Toggle("Confirm before deleting", isOn: $settings.confirmBeforeDeleting)
                Spacer()
                Button("Delete All History…") { requestDelete(.history) }
                    .disabled(!store.clips.contains { !$0.pinned })
            }
        }
        .padding(20)
        .frame(width: 480, height: 460)
        .alert(alertTitle, isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
               presenting: pendingDeletion) { kind in
            Button("Delete", role: .destructive) { performDelete(kind) }
            Button("Cancel", role: .cancel) {}
        } message: { kind in
            Text(kind == .history ? "Pinned clips are kept. This cannot be undone." : "This cannot be undone.")
        }
    }

    private func row(_ clip: Clip) -> some View {
        HStack(spacing: 8) {
            Group {
                if let icon = images.icon(for: clip) {
                    Image(nsImage: icon)
                } else {
                    Image(systemName: clip.kind == .url ? "link" : "text.alignleft")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 30, height: 20)
            Text(clip.displayTitle)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer()
            if clip.pinned {
                Image(systemName: "pin.fill")
                    .foregroundStyle(.secondary)
                    .help("Pinned: shown at the top of the menu and never purged")
            }
        }
    }

    @ViewBuilder
    private func contextMenu(for clip: Clip) -> some View {
        let targets = selection.contains(clip.id) ? selection : [clip.id]
        Button(clip.pinned ? "Unpin" : "Pin") { store.setPinned(!clip.pinned, ids: targets) }
        Button("Delete") {
            selection = targets
            requestDelete(.selection)
        }
    }

    private var alertTitle: String {
        switch pendingDeletion {
        case .history: "Delete all clipboard history?"
        case .selection: selection.count == 1 ? "Delete this clip?" : "Delete \(selection.count) clips?"
        case nil: ""
        }
    }

    private func togglePin() {
        store.setPinned(!selectedClips.allSatisfy(\.pinned), ids: selection)
    }

    private func requestDelete(_ kind: PendingDeletion) {
        guard kind == .history || !selection.isEmpty else { return }
        if settings.confirmBeforeDeleting {
            pendingDeletion = kind
        } else {
            performDelete(kind)
        }
    }

    private func performDelete(_ kind: PendingDeletion) {
        switch kind {
        case .selection: store.delete(ids: selection)
        case .history: store.deleteHistory()
        }
        selection.removeAll()
    }
}
