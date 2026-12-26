import SwiftUI

struct GameListView: View {
    let games: [Game]
    /// Completes "No games …", e.g. "today" or "on Saturday".
    let dayPhrase: String
    @Binding var expanded: Set<String>
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var motion: Animation? {
        reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 1)
    }

    /// Changes only when a game changes section, so score updates stay still.
    private var sectionLayout: [String] { games.map { "\($0.id):\($0.status.rawValue)" } }

    var body: some View {
        if games.isEmpty {
            emptyState
        } else {
            LazyVStack(spacing: 0) {
                section("Live", games: liveGames)
                section("Upcoming", games: upcomingGames)
                section("Final", games: finishedGames)
            }
            .padding(.bottom, 8)
            .animation(motion, value: sectionLayout)
        }
    }

    @ViewBuilder
    private func section(_ title: String, games: [Game]) -> some View {
        if !games.isEmpty {
            Section {
                ForEach(games) { game in
                    GameRowView(game: game, isExpanded: expanded.contains(game.id)) {
                        withAnimation(motion) { expanded.formSymmetricDifference([game.id]) }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    // LazyVStack reuses a row's rendered view, without updating it,
                    // when its ID moves to another section's ForEach.
                    .id("\(game.id):\(game.status.rawValue)")
                    .transition(.opacity)
                }
            } header: {
                sectionHeader(title)
            }
        }
    }

    private var emptyState: some View {
        Text("No games \(dayPhrase)")
            .font(.body.weight(.medium))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 72)
    }

    private func sectionHeader(_ title: String) -> some View {
        HStack {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private var liveGames: [Game] { games.filter { $0.status == .live } }
    private var upcomingGames: [Game] { games.filter { $0.status == .upcoming } }
    private var finishedGames: [Game] { games.filter { $0.status == .finished } }
}

#Preview {
    GameListView(games: [], dayPhrase: "today", expanded: .constant([]))
}
