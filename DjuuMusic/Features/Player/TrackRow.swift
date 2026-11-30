import SwiftUI

struct TrackRow: View {
    let index: Int?
    let track: Track
    let isCurrent: Bool
    var onPlay: () -> Void
    var onPlayNext: (() -> Void)?

    var body: some View {
        Button {
            Haptics.tap()
            onPlay()
        } label: {
            HStack(spacing: 12) {
                if let index {
                    Text("\(index)")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(isCurrent ? Color.accentColor : .secondary)
                        .frame(width: 26)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(track.songName)
                        .font(.subheadline.weight(isCurrent ? .semibold : .regular))
                        .foregroundStyle(isCurrent ? Color.accentColor : .primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: isCurrent ? "waveform" : "play.circle")
                    .foregroundStyle(isCurrent ? Color.accentColor : .secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedbackStyle())
        .contextMenu {
            Button {
                onPlay()
            } label: {
                Label("播放", systemImage: "play.fill")
            }
            if let onPlayNext {
                Button {
                    onPlayNext()
                } label: {
                    Label("下一首播放", systemImage: "text.line.first.and.arrowtriangle.forward")
                }
            }
        }
    }

    /// 副标题：作者/Remix 信息在前，ID/HIT/TIME 兜底，一行截断。
    private var subtitle: String {
        var parts: [String] = []
        if let artist = track.parsedArtist { parts.append(artist) }
        if let remix = track.parsedRemix { parts.append(remix) }
        parts.append(meta)
        return parts.joined(separator: " · ")
    }

    private var meta: String {
        var parts: [String] = ["ID:\(track.id)"]
        if let hit = track.hit, !hit.isEmpty { parts.append("HIT:\(hit)") }
        if let date = track.date, !date.isEmpty { parts.append(date) }
        return parts.joined(separator: " · ")
    }
}
