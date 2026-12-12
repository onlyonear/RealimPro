import SwiftUI

struct LickDraftListView: View {
    @ObservedObject var viewModel: LickEditorViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showClearAll = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button("New Draft") {
                        viewModel.newDraft()
                        dismiss()
                    }
                }

                if let message = viewModel.draftStoreErrorMessage {
                    Section {
                        Text(message)
                            .foregroundStyle(.red)
                    }
                }

                Section("Saved Drafts") {
                    if viewModel.drafts.isEmpty {
                        Text("No saved drafts yet.")
                            .foregroundStyle(.secondary)
                    }

                    ForEach(viewModel.drafts) { draft in
                        Button {
                            viewModel.open(draft)
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(draft.title.isEmpty ? "Untitled Lick" : draft.title)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Text(summary(for: draft))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if draft.id == viewModel.document.id {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.tint)
                                }
                            }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button("Delete", role: .destructive) {
                                viewModel.deleteDraft(id: draft.id)
                            }
                        }
                    }
                }

                if !viewModel.draftFailures.isEmpty {
                    Section("Unreadable Files") {
                        ForEach(viewModel.draftFailures, id: \.url) { failure in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(failure.url.lastPathComponent)
                                    .font(.caption.monospaced())
                                Text(LickEditorCopy.englishMessage(code: failure.code))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Drafts")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                if !viewModel.drafts.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        Button(role: .destructive) {
                            showClearAll = true
                        } label: {
                            Image(systemName: "trash")
                        }
                        .accessibilityLabel("Clear all drafts")
                    }
                }
            }
            .onAppear { viewModel.loadDrafts() }
            .confirmationDialog(
                "Clear All Drafts",
                isPresented: $showClearAll,
                titleVisibility: .visible
            ) {
                Button("Clear All Drafts", role: .destructive) {
                    viewModel.clearDrafts()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This deletes every saved draft. Saved Licks in the Collection are not affected.")
            }
        }
    }

    private func summary(for draft: LickEditorDocument) -> String {
        let eventCount = draft.score.measures.reduce(0) { $0 + $1.events.count }
        let updated = draft.updatedAt.formatted(date: .abbreviated, time: .shortened)
        return "\(draft.measureCount) bars · \(eventCount) events · \(updated)"
    }
}
