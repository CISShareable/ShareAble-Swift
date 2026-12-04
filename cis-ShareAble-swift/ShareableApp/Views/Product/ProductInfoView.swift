import SwiftUI
import Combine
import FirebaseAuth

/// Replaces product_info.html + product_info.js.
struct ProductInfoView: View {
    @EnvironmentObject var authService: AuthService
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel: ProductInfoViewModel
    @State private var showReport = false
    @State private var confirmDelete = false
    @State private var confirmBlock = false

    private var isOwner: Bool { viewModel.item.userId == authService.currentUser?.uid }

    init(item: DonationItem) {
        _viewModel = StateObject(wrappedValue: ProductInfoViewModel(item: item))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                AsyncImage(url: ImageURLPolicy.trustedURL(viewModel.item.itemImageUrl)) { image in
                    image.resizable()
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } placeholder: {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.gray.opacity(0.2))
                        .aspectRatio(1, contentMode: .fit)
                }
                .frame(maxWidth: .infinity, maxHeight: 300)

                Text(viewModel.item.name)
                    .font(.headline)

                Text(viewModel.item.quantity)
                    .font(.subheadline)

                if let yearLevelDisplay = viewModel.item.suggestedYearLevelDisplay {
                    Text(yearLevelDisplay)
                        .font(.caption.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.brandGreen.opacity(0.15))
                        .foregroundStyle(Color.brandGreenDark)
                        .clipShape(Capsule())
                }

                Text("Uploaded on \(viewModel.item.time)")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if !viewModel.item.userId.isEmpty, viewModel.item.userId != authService.currentUser?.uid {
                    NavigationLink {
                        AnotherProfileView(userId: viewModel.item.userId)
                    } label: {
                        Label("By \(viewModel.item.username)", systemImage: "person.crop.circle")
                            .font(.caption.bold())
                            .foregroundStyle(Color.brandGreenLight)
                    }
                } else {
                    Text("By \(viewModel.item.username)")
                        .font(.caption)
                        .foregroundStyle(Color.brandGreenLight)
                }

                Divider()

                actionArea
            }
            .padding()
        }
        .navigationTitle("Item")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if isOwner {
                        Button("Delete listing", systemImage: "trash", role: .destructive) {
                            confirmDelete = true
                        }
                    } else {
                        Button("Report listing", systemImage: "exclamationmark.bubble") {
                            showReport = true
                        }
                        Button("Block \(viewModel.item.username)", systemImage: "hand.raised") {
                            confirmBlock = true
                        }
                    }
                } label: {
                    Label("More", systemImage: "ellipsis")
                }
            }
        }
        .sheet(isPresented: $showReport) {
            if let id = viewModel.item.id {
                ReportSheet(target: .item(id: id, ownerId: viewModel.item.userId),
                            username: viewModel.item.username)
            }
        }
        .confirmationDialog("Delete this listing?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete listing", role: .destructive) {
                Task {
                    if await viewModel.deleteItem() { dismiss() }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes it for everyone, including anyone who has reserved it.")
        }
        .confirmationDialog("Block \(viewModel.item.username)?", isPresented: $confirmBlock, titleVisibility: .visible) {
            Button("Block", role: .destructive) {
                Task {
                    try? await SafetyService.shared.block(userId: viewModel.item.userId,
                                                          username: viewModel.item.username)
                    dismiss()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You won't see their listings or profile. You can unblock them in Settings.")
        }
        .task { await viewModel.refresh() }
        .refreshable { await viewModel.refresh() }
    }

    @ViewBuilder
    private var actionArea: some View {
        if let currentUserId = authService.currentUser?.uid {
            VStack(alignment: .leading, spacing: 12) {
                switch viewModel.item.viewerRole(currentUserId: currentUserId) {
                case .ownerSeesRating(let rating):
                    Text("This item was rated \(rating, specifier: "%.1f") / 5")
                        .foregroundStyle(Color.brandGreenDark)

                case .buyerSeesOwnRating(let rating):
                    Text("You rated this item \(rating) / 5")
                        .foregroundStyle(Color.brandGreenDark)

                case .ownerAwaitingReturn(let reservedByName):
                    Text("This item is reserved by \(reservedByName)")
                        .foregroundStyle(.red)
                    Button("Close item") {
                        Task { await viewModel.closeItem() }
                    }
                    .buttonStyle(.borderedProminent)

                case .buyerCanRate:
                    RatingPrompt(isSubmitting: viewModel.isWorking) { rating in
                        Task { await viewModel.submitRating(rating, raterUserId: currentUserId) }
                    }

                case .buyerCanCancelReserve:
                    Text("You have reserved this item.")
                        .foregroundStyle(Color.brandGreenDark)
                    Button("Cancel reserve") {
                        Task { await viewModel.cancelReservation() }
                    }
                    .buttonStyle(.bordered)

                case .ownerCanClose:
                    Button("Close item") {
                        Task { await viewModel.closeItem() }
                    }
                    .buttonStyle(.borderedProminent)

                case .reservedByOther:
                    Text("This item has already been reserved.")
                        .foregroundStyle(.orange)

                case .closed:
                    Text("This item is closed!")
                        .foregroundStyle(.red)

                case .buyerCanReserve:
                    Button("Reserve item") {
                        Task {
                            await viewModel.reserve(
                                userId: currentUserId,
                                username: authService.currentUserProfile?.username ?? ""
                            )
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }

                if let errorMessage = viewModel.errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            .disabled(viewModel.isWorking)
        }
    }
}

/// Tap a star (1–5), then Submit. Replaces an unlabeled slider that gave no
/// indication of the value being submitted.
struct RatingPrompt: View {
    var isSubmitting: Bool = false
    let onSubmit: (Int) -> Void
    @State private var rating = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Rate your experience")
                .font(.subheadline.bold())
            HStack(spacing: 8) {
                ForEach(1...5, id: \.self) { star in
                    Button {
                        rating = star
                    } label: {
                        Image(systemName: star <= rating ? "star.fill" : "star")
                            .font(.title2)
                            .foregroundStyle(star <= rating ? Color.yellow : Color.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("\(star) stars"))
                }
            }
            Button {
                onSubmit(rating)
            } label: {
                if isSubmitting { ProgressView() } else { Text("Submit rating") }
            }
            .buttonStyle(.borderedProminent)
            .disabled(rating == 0 || isSubmitting)
        }
    }
}

@MainActor
final class ProductInfoViewModel: ObservableObject {
    @Published var item: DonationItem
    @Published var errorMessage: String?
    @Published var isWorking = false

    init(item: DonationItem) {
        self.item = item
    }

    /// The item handed in from a list can be stale (e.g. the owner closed it
    /// after the list loaded), which showed the wrong buttons. Re-read it.
    func refresh() async {
        guard let id = item.id else { return }
        if let fresh = try? await ItemService.shared.fetchItem(id: id) {
            item = fresh
        }
    }

    private func perform(_ action: (String) async throws -> Void) async {
        guard let id = item.id else { return }
        errorMessage = nil
        isWorking = true
        defer { isWorking = false }
        do {
            try await action(id)
        } catch {
            errorMessage = error.localizedDescription
        }
        await refresh()
    }

    func reserve(userId: String, username: String) async {
        await perform { try await ItemService.shared.reserve(itemId: $0, byUserId: userId, reserverName: username) }
    }

    func cancelReservation() async {
        await perform { try await ItemService.shared.cancelReservation(itemId: $0) }
    }

    /// Returns true if the listing was deleted.
    func deleteItem() async -> Bool {
        errorMessage = nil
        isWorking = true
        defer { isWorking = false }
        do {
            try await ItemService.shared.deleteItem(item)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func closeItem() async {
        await perform { try await ItemService.shared.closeItem(itemId: $0) }
    }

    func submitRating(_ rating: Int, raterUserId: String) async {
        await perform { try await ItemService.shared.submitRating(itemId: $0, raterUserId: raterUserId, rating: rating) }
    }
}
