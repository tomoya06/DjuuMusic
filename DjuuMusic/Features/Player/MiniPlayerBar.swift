import SwiftUI

/// 常驻迷你播放条：液态玻璃胶囊，悬浮于 Tab 栏上方。
struct MiniPlayerBar: View {
    @Environment(PlayerModel.self) private var player

    @State private var dragX: CGFloat = 0

    var body: some View {
        @Bindable var player = player

        // tabViewBottomAccessory 自带液态玻璃壳，内容不能再叠 glassEffect：
        // 嵌套玻璃在真机上会让文字/图标出现重影（嵌套 glassEffect 叠影教训）。
        HStack(spacing: 12) {
            artwork
                .onTapGesture { player.showFullScreen = true }

            Button {
                player.showFullScreen = true
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(player.currentTrack?.songName ?? "未在播放")
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    if let artist = player.displayArtist {
                        Text(artist)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressFeedbackStyle())

            Button {
                Haptics.tap()
                player.toggle()
            } label: {
                Group {
                    if player.isLoading {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.body.bold())
                    }
                }
                .frame(width: 40, height: 40)
                .background(Color.accentColor, in: .circle)
                .foregroundStyle(.white)
            }
            .buttonStyle(PressFeedbackStyle())
            .disabled(player.isLoading)

            Button {
                Haptics.tap()
                player.next()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.body)
                    .frame(width: 40, height: 40)
                    .background(.quaternary, in: .circle)
            }
            .buttonStyle(PressFeedbackStyle())
        }
        .padding(.leading, 8)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .onTapGesture { player.showFullScreen = true }
        .overlay(alignment: .top) {
            GeometryReader { proxy in
                ProgressView(value: player.duration > 0 ? player.elapsed / player.duration : 0)
                    .progressViewStyle(MiniBarProgressStyle())
                    .frame(width: proxy.size.width - 32)
                    .offset(y: 1)
            }
            .allowsHitTesting(false)
        }
        // QQ 音乐式左右滑切歌：跟手 0.6 倍；禁用方向（单曲队列）只给 0.15 倍阻尼弹回。
        .gesture(swipeGesture)
        .offset(x: dragX)
    }

    /// 左滑=下一首，右滑=上一首（播放超 5 秒右滑为重听，沿用 previous 语义）；
    /// 位移超阈值或快速轻扫都算切歌，加载中不响应，避免叠加 resolve。
    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 20)
            .onChanged { value in
                let factor: CGFloat = player.canSwipeTracks ? 0.6 : 0.15
                dragX = value.translation.width * factor
            }
            .onEnded { value in
                withAnimation(.snappy(duration: 0.35)) { dragX = 0 }
                guard player.canSwipeTracks, !player.isLoading else { return }
                let t = value.translation.width
                guard abs(t) > 70 || abs(value.predictedEndTranslation.width) > 220 else { return }
                Haptics.selection()
                if t < 0 {
                    player.next()
                } else {
                    player.previous()
                }
            }
    }

    @ViewBuilder
    private var artwork: some View {
        let theme = TrackTheme.classify(player.currentTrack?.title)
        ZStack {
            Circle()
                .fill(LinearGradient(colors: theme.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            ThemePattern(symbol: theme.symbol, symbolSize: 16, opacity: 0.28)
                .clipShape(Circle())
        }
        // 与右侧两个 40pt 圆形播控按钮同尺寸，形成等大的圆点节奏。
        .frame(width: 40, height: 40)
        .overlay {
            // 待播放资源加载中：压暗 + 转圈。
            if player.isLoading {
                Circle()
                    .fill(.black.opacity(0.45))
                    .overlay(ProgressView().tint(.white))
            }
        }
    }
}

/// 自绘加粗进度条：系统 .linear 样式固定 4pt 高，无法调粗。
private struct MiniBarProgressStyle: ProgressViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        let fraction = min(max(configuration.fractionCompleted ?? 0, 0), 1)
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: fraction * proxy.size.width)
            }
        }
        .frame(height: 6)
    }
}
