import SwiftUI

struct LeadersView: View {
    let teamName: String
    let leaders: [Player]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("\(teamName) Leaders")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                HStack(spacing: 10) {
                    statLabel("pts")
                    statLabel("reb")
                    statLabel("ast")
                }
            }

            ForEach(leaders) { player in
                HStack(spacing: 8) {
                    Text(player.name)
                        .font(.subheadline)
                        .lineLimit(1)
                        .help(player.detailTooltip)
                    
                    Spacer()
                    
                    HStack(spacing: 10) {
                        statValue(player.points)
                        statValue(player.rebounds)
                        statValue(player.assists)
                    }
                }
            }
        }
    }

    private func statLabel(_ label: String) -> some View {
        Text(label)
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)
            .frame(width: 28)
    }

    private func statValue(_ value: Int) -> some View {
        Text("\(value)")
            .font(.system(.subheadline, design: .rounded, weight: .semibold))
            .monospacedDigit()
            .frame(width: 28)
    }
}

#Preview {
    LeadersView(
        teamName: "LAL",
        leaders: [
            Player(name: "LeBron James", position: "F", points: 28, rebounds: 8, assists: 11),
            Player(name: "Anthony Davis", position: "C", points: 24, rebounds: 12, assists: 3)
        ]
    )
    .padding()
    .frame(width: 300)
    .background(.ultraThickMaterial)
}
