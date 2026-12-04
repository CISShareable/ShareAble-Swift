import SwiftUI

/// Sheet for reporting a listing or a user (App Store Guideline 1.2).
/// After a report, offers to block the user too.
struct ReportSheet: View {
    let target: SafetyService.ReportTarget
    /// Shown in the "Block …" button after reporting.
    let username: String

    @Environment(\.dismiss) private var dismiss
    @State private var reason: SafetyService.ReportReason = .inappropriate
    @State private var details = ""
    @State private var isSending = false
    @State private var errorMessage: String?
    @State private var didSend = false

    private var title: LocalizedStringKey {
        if case .item = target { return "Report listing" }
        return "Report user"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Reason") {
                    Picker("Reason", selection: $reason) {
                        ForEach(SafetyService.ReportReason.allCases) { reason in
                            Text(verbatim: reason.label).tag(reason)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section {
                    TextField("Details (optional)", text: $details, axis: .vertical)
                        .lineLimit(3...6)
                } footer: {
                    Text("Reports are sent to the ShareAble team at CIS and reviewed within 24 hours. The person you report isn't told who reported them.")
                }

                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await send() }
                    } label: {
                        if isSending { ProgressView() } else { Text("Send") }
                    }
                    .disabled(isSending)
                }
            }
            .alert("Thanks for reporting", isPresented: $didSend) {
                Button("Block \(username)", role: .destructive) {
                    Task {
                        try? await SafetyService.shared.block(userId: target.targetUserId, username: username)
                        dismiss()
                    }
                }
                Button("Done", role: .cancel) { dismiss() }
            } message: {
                Text("You can also block this user so you no longer see their listings.")
            }
        }
    }

    private func send() async {
        isSending = true
        errorMessage = nil
        defer { isSending = false }
        do {
            try await SafetyService.shared.report(target, reason: reason, details: details)
            didSend = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// Settings › Blocked users: lists blocked users and lets you unblock them.
struct BlockedUsersView: View {
    @ObservedObject private var safety = SafetyService.shared

    var body: some View {
        List {
            if safety.blockedUsers.isEmpty {
                Text("You haven't blocked anyone.")
                    .foregroundStyle(.secondary)
            } else {
                Section {
                    ForEach(safety.blockedUsers) { user in
                        HStack {
                            Text(verbatim: user.username.isEmpty ? "—" : user.username)
                            Spacer()
                            Button("Unblock") {
                                Task { try? await safety.unblock(userId: user.id) }
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                } footer: {
                    Text("Blocked users' listings and profiles are hidden from you.")
                }
            }
        }
        .navigationTitle("Blocked users")
    }
}
