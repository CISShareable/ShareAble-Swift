import SwiftUI

/// Replaces another_profile.html + another_profile.js — a read-only view of
/// someone else's profile, their listings, and their completed reservations.
struct AnotherProfileView: View {
    let userId: String

    @State private var user: AppUser?
    @State private var listings: [DonationItem] = []
    @State private var reservations: [DonationItem] = []
    @State private var isLoading = true

    var body: some View {
        Group {
            if isLoading {
                ProgressView()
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

