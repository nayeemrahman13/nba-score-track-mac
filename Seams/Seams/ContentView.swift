import SwiftUI

struct ContentView: View {
    @EnvironmentObject var nbaService: NBAService
    @ObservedObject private var updateManager = UpdateManager.shared
    @State private var selectedOffset = 0
    // Lives above the rows so a game keeps its leaders open when it moves
    // between the Live, Upcoming and Final sections.
    @State private var expandedGames: Set<String> = []
    @State private var showingSettings = false
    @State private var isPopoverVisible = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let dayOffsets = ScoreDate.trackedOffsets.sorted()

    private var baseDate: Date { ScoreDate.date(for: nbaService.day) ?? Date() }
    private var dateKey: String { ScoreDate.key(offset: selectedOffset, now: baseDate) }
    private var selectedDay: Date { Calendar.current.date(byAdding: .day, value: selectedOffset, to: baseDate) ?? baseDate }
    private var currentGames: [Game] { nbaService.games[dateKey] ?? [] }
    private var dayPhrase: String {
        switch selectedOffset {
        case 0: return "today"
        case -1: return "yesterday"
        default: return "on " + selectedDay.formatted(.dateTime.weekday(.wide))
        }
    }

    private var motion: Animation? {
        reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 1)
    }

    var body: some View {
        VStack(spacing: 0) {
            if showingSettings {
                SettingsView {
                    withAnimation(motion) { showingSettings = false }
                }
                .transition(.opacity)
            } else {
                header
                DayStrip(offsets: Self.dayOffsets, reference: baseDate,
                         selection: Binding(get: { selectedOffset }, set: { selectDate($0) })) { offset in
                    nbaService.games[ScoreDate.key(offset: offset, now: baseDate)]?.contains { $0.status == .live } == true
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)

                Divider()
                ScrollView {
                    if nbaService.games[dateKey] == nil {
                        if let error = nbaService.errors[dateKey] {
                            stateView(title: "Scores unavailable", detail: error)
                        } else {
                            LoadingRowsView()
                        }
                    } else {
                        VStack(spacing: 0) {
                            if let error = nbaService.errors[dateKey] {
                                Label("Couldn't refresh", systemImage: "exclamationmark.triangle")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .padding(12)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Color.orange.opacity(0.08))
                                    .help(error)
                            }
                            // A new identity per day: switching days replaces the list
                            // instead of animating one day's rows into another's.
                            GameListView(games: currentGames, dayPhrase: dayPhrase, expanded: $expandedGames)
                                .id(dateKey)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .frame(height: 440)
            }
            Divider()
            footer
        }
        .frame(width: 360)
        .background(PopoverVisibilityReader(onChange: setPopoverVisible))
        .onAppear {
            nbaService.setExpandedGames(expandedGames)
            setPopoverVisible(true)
        }
        .onDisappear { setPopoverVisible(false) }
        .onChange(of: expandedGames) { nbaService.setExpandedGames($0) }
    }

    private func setPopoverVisible(_ visible: Bool) {
        guard isPopoverVisible != visible else { return }
        isPopoverVisible = visible
        if visible {
            showingSettings = false
            selectedOffset = 0
        }
        nbaService.setPopoverVisible(visible)
    }

    private func selectDate(_ offset: Int) {
        selectedOffset = offset
        nbaService.selectDate(offset: offset)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("Seams").font(.title3.weight(.semibold))
            Spacer()
            Button {
                Task { await nbaService.refreshAll() }
            } label: {
                ZStack {
                    Image(systemName: "arrow.clockwise").opacity(nbaService.isLoading ? 0 : 1)
                    if nbaService.isLoading { ProgressView().controlSize(.mini) }
                }
                .frame(width: 28, height: 28)
            }
            .buttonStyle(.borderless)
            .disabled(nbaService.isLoading)
            .keyboardShortcut("r", modifiers: .command)
            .accessibilityLabel(nbaService.isLoading ? "Refreshing scores" : "Refresh scores")
            .help("Refresh scores (⌘R)")
            Button {
                withAnimation(motion) { showingSettings = true }
            } label: {
                Image(systemName: "gearshape").frame(width: 28, height: 28)
            }
            .buttonStyle(.borderless)
            .keyboardShortcut(",", modifiers: .command)
            .accessibilityLabel("Settings")
            .help("Settings (⌘,)")
        }
        .padding(16)
        .background {
            // Calendar-style ⌘← / ⌘→ day stepping. Zero opacity keeps the
            // shortcuts active, which .hidden() would not.
            HStack {
                Button("Previous day") { step(-1) }.keyboardShortcut(.leftArrow, modifiers: .command)
                Button("Next day") { step(1) }.keyboardShortcut(.rightArrow, modifiers: .command)
            }
            .opacity(0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func step(_ delta: Int) {
        guard let index = Self.dayOffsets.firstIndex(of: selectedOffset) else { return }
        let next = min(max(index + delta, 0), Self.dayOffsets.count - 1)
        selectDate(Self.dayOffsets[next])
    }

    private var footer: some View {
        HStack {
            Group {
                // Only run the 15s periodic clock while the popover is open and
                // online so hidden or offline windows incur zero timer wakeups.
                if isPopoverVisible && nbaService.isOnline {
                    TimelineView(.periodic(from: .now, by: 15)) { context in
                        footerStatus(at: context.date)
                    }
                } else {
                    footerStatus(at: Date())
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            Spacer()
            if updateManager.updateAvailable {
                Button("Install update…") { updateManager.checkForUpdates() }
                    .buttonStyle(.borderless)
                    .font(.subheadline)
                    .disabled(!updateManager.canCheckForUpdates)
            }
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .buttonStyle(.borderless)
                .font(.subheadline)
                .keyboardShortcut("q", modifiers: .command)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private func footerStatus(at date: Date) -> some View {
        if let updated = nbaService.updatedAt[dateKey] {
            let stale = nbaService.errors[dateKey] != nil || date.timeIntervalSince(updated) > 120
            let time = updated.formatted(date: .omitted, time: .shortened)
            HStack(spacing: 4) {
                Circle().fill(stale ? Color.orange : Color.secondary).frame(width: 4, height: 4)
                    .accessibilityHidden(true)
                Text(stale ? "Not updated since \(time)" : "Updated \(time)")
            }
            .help(stale ? "Scores may be out of date. Refresh to try again." : "Scores refresh automatically while this window is open.")
        } else if nbaService.loadingDates.contains(dateKey) {
            Text("Loading scores…")
        }
    }

    private func stateView(title: String, detail: String) -> some View {
        VStack(spacing: 12) {
            Text(title).font(.title3.weight(.semibold))
            Text(detail).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Try again") { Task { await nbaService.refreshAll() } }
                .disabled(nbaService.isLoading)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 64)
        .frame(maxWidth: .infinity)
    }
}

private struct LoadingRowsView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SkeletonLine(width: 54, height: 17)
                .padding(.leading, 4)
                .padding(.top, 8)
                .padding(.bottom, 4)

            VStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { _ in
                    LoadingRowView()
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, alignment: .top)
    }
}

private struct LoadingRowView: View {
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 12) {
                SkeletonLine(width: 96, height: 18)
                SkeletonLine(width: 96, height: 18)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 8) {
                SkeletonLine(width: 42, height: 13)
                SkeletonLine(width: 34, height: 10)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.03))
        )
    }
}

private struct SkeletonLine: View {
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: height / 2, style: .continuous)
            .fill(Color.primary.opacity(0.09))
            .frame(width: width, height: height)
    }
}

/// One chip per tracked day, in the style of Apple Sports' schedule strip.
private struct DayStrip: View {
    let offsets: [Int]
    let reference: Date
    @Binding var selection: Int
    let hasLiveGames: (Int) -> Bool
    @Namespace private var highlight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 4) {
            ForEach(offsets, id: \.self) { offset in
                DayChip(offset: offset,
                        day: Calendar.current.date(byAdding: .day, value: offset, to: reference) ?? reference,
                        isSelected: offset == selection,
                        isLive: hasLiveGames(offset),
                        highlight: highlight) {
                    selection = offset
                }
            }
        }
        // Scoped to the strip: only the highlight slides; the game list swaps at once.
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 1), value: selection)
    }
}

private struct DayChip: View {
    let offset: Int
    let day: Date
    let isSelected: Bool
    let isLive: Bool
    let highlight: Namespace.ID
    let action: () -> Void
    @State private var isHovering = false

    private var title: String {
        switch offset {
        case 0: return "Today"
        case -1: return "Yesterday"
        default: return day.formatted(.dateTime.weekday(.abbreviated))
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Text(title)
                    .font(.caption)
                    .lineLimit(1)
                Text(day, format: .dateTime.day())
                    .font(.system(.title3, design: .rounded))
                    .monospacedDigit()
            }
            .foregroundStyle(isSelected ? .primary : .secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.1))
                        .matchedGeometryEffect(id: "selection", in: highlight)
                } else if isHovering {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                }
            }
            .overlay(alignment: .topTrailing) {
                if isLive {
                    Circle().fill(.red).frame(width: 4, height: 4).padding(4)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(DayChipButtonStyle())
        .onHover { isHovering = $0 }
        .accessibilityLabel("\(title), \(day.formatted(.dateTime.weekday(.wide).month(.wide).day()))\(isLive ? ", live games" : "")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Press feedback lands on pointer-down with no transition, like native controls.
private struct DayChipButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

#Preview { ContentView().environmentObject(NBAService()) }
