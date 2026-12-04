import SwiftUI
import FirebaseAuth

/// Replaces another_profile.html + another_profile.js — a read-only view of
/// someone else's profile, their listings, and their completed reservations.
struct AnotherProfileView: View {
    let userId: String

    @State private var user: AppUser?
    @State private var listings: [DonationItem] = []
    @State private var reservations: [DonationItem] = []
    @State private var isLoading = true
    @State private var showReport = false
    @State private var confirmBlock = false
    @ObservedObject private var safety = SafetyService.shared

    private var isBlocked: Bool { safety.isBlocked(userId) }

    var body: some View {
        Group {
            if isLoading {
                ProgressView()
            } else if isBlocked {
                ContentUnavailableView {
                    Label("You blocked this user", systemImage: "hand.raised")
                } description: {
                    Text("Their listings and profile are hidden from you.")
                } actions: {
                    Button("Unblock") {
                        Task { try? await safety.unblock(userId: userId); await load() }
                    }
                    .buttonStyle(.bordered)
                }
            } else if let user {
                List {
                    Section {
                        VStack(spacing: 8) {
                            AsyncImage(url: ImageURLPolicy.trustedURL(user.profileImageUrl)) { image in
                                image.resizable().aspectRatio(contentMode: .fill)
                            } placeholder: {
                                Image(systemName: "person.crop.circle.fill")
                                    .resizable()
                                    .foregroundStyle(.secondary)
                            }
                            .frame(width: 72, height: 72)
                            .clipShape(Circle())
                            .padding(.top, 8)

                            Text(user.username)
                                .font(.title3.bold())
                                .foregroundStyle(Color.brandGreenDark)
                            if let rating = ItemService.averageRating(of: listings) {
                                Text("Rating: \(rating, specifier: "%.1f")")
                                    .font(.caption)
                                    .foregroundStyle(Color.brandGreenDark)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.brandGreen.opacity(0.12))
                    }

                    Section("Listings") {
                        if listings.isEmpty {
                            Text("No items listed yet").foregroundStyle(.secondary)
                        } else {
                            ForEach(listings) { item in
                                NavigationLink {
                                    ProductInfoView(item: item)
                                } label: {
                                    ItemRow(item: item)
                                }
                            }
                        }
                    }

                    Section("Reservations") {
                        if reservations.isEmpty {
                            Text("No completed reservations yet").foregroundStyle(.secondary)
                        } else {
                            ForEach(reservations) { item in
                                NavigationLink {
                                    ProductInfoView(item: item)
                                } label: {
                                    ItemRow(item: item)
                                }
                            }
                        }
                    }
                }
                // Destination-style links (not NavigationLink(value:)): this view
                // is pushed from Search, whose stack only registers
                // item-binding destinations, so value links here had no
                // matching .navigationDestination and tapping did nothing.
                // Closure links work from any stack this view is pushed onto.
            } else {
                ContentUnavailableView("User not found", systemImage: "person.slash")
            }
        }
        .navigationTitle(user?.username ?? String(appLocalized: "Profile"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if userId != AuthService.shared.currentUser?.uid, !isBlocked, user != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Report user", systemImage: "exclamationmark.bubble") {
                            showReport = true
                        }
                        Button("Block user", systemImage: "hand.raised", role: .destructive) {
                            confirmBlock = true
                        }
                    } label: {
                        Label("More", systemImage: "ellipsis")
                    }
                }
            }
        }
        .sheet(isPresented: $showReport) {
            ReportSheet(target: .user(id: userId), username: user?.username ?? "")
        }
        .confirmationDialog("Block \(user?.username ?? "")?", isPresented: $confirmBlock, titleVisibility: .visible) {
            Button("Block", role: .destructive) {
                Task { try? await safety.block(userId: userId, username: user?.username ?? "") }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You won't see their listings or profile. You can unblock them in Settings.")
        }
        .task { await load() }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        // Loaded independently so one failure (e.g. a malformed reservation
        // document) doesn't blank out the user's listings as well.
        async let userFetch = try? ItemService.shared.fetchUser(id: userId)
        async let listingsFetch = try? ItemService.shared.fetchItems(forUserId: userId)
        async let reservationsFetch = try? ItemService.shared.fetchCompletedReservations(forUserId: userId)

        user = await userFetch ?? nil
        listings = await listingsFetch ?? []
        reservations = await reservationsFetch ?? []
        listings.sort { !$0.closed && $1.closed }
    }
}

