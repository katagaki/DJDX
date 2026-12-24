import SwiftUI

struct CapturedPlayRow: View {
    var play: CapturedPlay

    @Namespace private var namespace

    private var songInfo: IIDXSessionSongInfo { .shared }

    var body: some View {
        if play.state == .done || play.state == .needsReview {
            scoreRow
                .overlay(alignment: .topTrailing) {
                    if play.state == .needsReview {
                        reviewBadge
                            .padding(.trailing, 8.0)
                    }
                }
        } else {
            statusRow
        }
    }

    @ViewBuilder
    private var scoreRow: some View {
        switch play {
        case .iidx(let play):
            IIDXScoreRow(
                namespace: namespace,
                songRecord: play.asSongRecord(metadata: songInfo.metadata),
                level: play.level == .unknown ? .another : play.level,
                score: play.levelScore(),
                scoreRate: play.scoreRate(songCompactTitles: songInfo.songs)
            )
            .task { await songInfo.loadIfNeeded() }
        case .sdvx(let play):
            SDVXScoreRow(namespace: namespace, record: play.asSongRecord())
        }
    }

    private var reviewBadge: some View {
        Image(systemName: "exclamationmark")
            .font(.system(size: 10.0, weight: .black))
            .foregroundStyle(.white)
            .frame(width: 16.0, height: 16.0)
            .background(.orange, in: Circle())
            .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1.0)
    }

    private var statusRow: some View {
        HStack(alignment: .center, spacing: 8.0) {
            Rectangle()
                .fill(Color.gray.opacity(0.3))
                .frame(width: 10.0)
                .frame(maxHeight: .infinity)
            Text(verbatim: play.songTitle ?? String(localized: "Sessions.UnknownSong"))
                .fontWeight(.heavy)
                .fontWidth(.compressed)
                .squashedHorizontally()
                .lineLimit(1)
                .padding(.vertical, 16.0)
            Spacer(minLength: 8.0)
            HStack(spacing: 6.0) {
                stateIcon
                Text(statusText)
                    .font(.playline(.caption))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.trailing)
    }

    @ViewBuilder
    private var stateIcon: some View {
        switch play.state {
        case .pending:
            Image(systemName: "clock")
                .foregroundStyle(.secondary)
        case .processing:
            ProgressView()
                .controlSize(.small)
        default:
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.red)
        }
    }

    private var statusText: LocalizedStringKey {
        switch play.state {
        case .pending: "Sessions.State.Pending"
        case .processing: "Sessions.State.Processing"
        default: "Sessions.State.Failed"
        }
    }
}
