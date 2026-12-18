import SwiftUI

struct NowPlayingView: View {
    @Environment(PlayerModel.self) private var player

    @State private var scrubValue: Double?
    @State private var showQueue = false
    @State private var showCollect = false
    @State private var isCollecting = false
    @State private var collectConfirm: String?

    var body: some View {
        VStack(spacing: 0) {
            NowPlayingHeader(showQueue: $showQueue)
            themePanel
            info
            progress
            volumeRow
            // 音控行贴近拇指热区：下对齐 + 与进度条保持呼吸间距。
            Spacer(minLength: 16)
            controls
        }
        // 背景必须用 background 修饰符挂载：scaledToFill 的封面图会返回超出屏幕的
        // 布局尺寸，若作为 ZStack 子视图会把整个 ZStack 撑大（如 778pt 宽），
        // VStack 随之在放大后的坐标空间里居中，头部按钮被推出屏幕外。
        .background { background }
        // 收藏确认提示：默认已收进「默认音乐盒」，可改投其他盒子（弹出现有选择框）。
        .overlay(alignment: .bottom) {
            if let message = collectConfirm {
                HStack(spacing: 8) {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Button("修改") {
                        collectConfirm = nil
                        showCollect = true
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.black.opacity(0.8), in: Capsule())
                .padding(.bottom, 112)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task {
                    try? await Task.sleep(for: .seconds(4))
                    withAnimation { collectConfirm = nil }
                }
            }
        }
        .animation(.snappy, value: collectConfirm)
        .sheet(isPresented: $showQueue) {
            QueueSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showCollect) {
            CollectPickerSheet()
        }
    }

    // MARK: - Pieces

    private var background: some View {
        let theme = TrackTheme.classify(player.currentTrack?.title)
        return ZStack {
            Color.black
            LinearGradient(colors: theme.colors, startPoint: .top, endPoint: .bottom)
                .opacity(0.5)
            LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
        }
        .ignoresSafeArea()
    }

    private var themePanel: some View {
        let theme = TrackTheme.classify(player.currentTrack?.title)
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 28)
                .fill(LinearGradient(colors: theme.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            ThemePattern(symbol: theme.symbol)
                .clipShape(RoundedRectangle(cornerRadius: 28))
            // 分类标签（站点无作者头像数据，面板不再放任何图片）
            HStack(spacing: 6) {
                Image(systemName: theme.symbol).font(.footnote)
                Text(theme.label).font(.footnote.weight(.medium))
            }
            .foregroundStyle(.white.opacity(0.92))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(.white.opacity(0.16), in: .capsule)
            .padding(16)
        }
        .frame(maxWidth: 320)
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .overlay {
            if player.isLoading {
                RoundedRectangle(cornerRadius: 28)
                    .fill(.black.opacity(0.4))
                    .overlay(ProgressView().controlSize(.large).tint(.white))
            }
        }
        .shadow(color: theme.colors[0].opacity(0.45), radius: 24, y: 12)
        .padding(.horizontal, 28)
        .padding(.top, 24)
    }

    private var info: some View {
        VStack(spacing: 4) {
            Text(player.currentTrack?.songName ?? "未在播放")
                .font(.headline)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            if let artist = player.displayArtist, !artist.isEmpty {
                Text(artist)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 16)
    }

    private var progress: some View {
        let binding = Binding<Double>(
            get: { scrubValue ?? player.elapsed },
            set: { scrubValue = $0 })
        return VStack(spacing: 4) {
            Slider(value: binding, in: 0...max(player.duration, 0.1)) { editing in
                if !editing {
                    player.seek(to: scrubValue ?? 0)
                    scrubValue = nil
                }
            }
            .tint(.accentColor)
            HStack {
                Text(timeString(scrubValue ?? player.elapsed))
                Spacer()
                Text(timeString(player.duration))
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 28)
        .padding(.top, 18)
    }

    /// app 内音量（AVPlayer.volume 软件增益）：左侧图标点按静音/恢复，不触系统音量。
    private var volumeRow: some View {
        HStack(spacing: 12) {
            Button {
                Haptics.selection()
                player.toggleMute()
            } label: {
                Image(systemName: muteIcon(player.volume))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
            }
            .buttonStyle(PressFeedbackStyle())
            Slider(value: Binding(
                get: { player.volume },
                set: { player.setVolume($0) }), in: 0...1)
            .tint(.accentColor)
            Image(systemName: "speaker.wave.3.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 28)
        .padding(.top, 14)
    }

    private func muteIcon(_ value: Double) -> String {
        if value == 0 { return "speaker.slash.fill" }
        if value < 0.5 { return "speaker.wave.1.fill" }
        return "speaker.wave.2.fill"
    }

    private var controls: some View {
        GlassEffectContainer(spacing: 16) {
            HStack(spacing: 16) {
                Button {
                    Haptics.selection()
                    player.cycleMode()
                } label: {
                    Image(systemName: player.mode.iconName)
                        .font(.body)
                        .frame(width: 48, height: 48)
                }
                .glassEffect(.regular.interactive(), in: .circle)

                Button {
                    Haptics.tap()
                    player.previous()
                } label: {
                    Image(systemName: "backward.fill")
                        .font(.title2)
                        .frame(width: 56, height: 56)
                }
                .glassEffect(.regular.interactive(), in: .circle)

                Button {
                    Haptics.tap()
                    player.toggle()
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title.bold())
                        .foregroundStyle(.white)
                        .frame(width: 76, height: 76)
                }
                // 不能再叠 buttonStyle(.glassProminent)：它自带胶囊底，与外层
                // glassEffect 的圆嵌套后常态呈扁椭圆（嵌套玻璃叠影同源问题）。
                .glassEffect(.regular.tint(.accentColor).interactive(), in: .circle)

                Button {
                    Haptics.tap()
                    player.next()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.title2)
                        .frame(width: 56, height: 56)
                }
                .glassEffect(.regular.interactive(), in: .circle)

                // 收藏：点星标默认收进「默认音乐盒」，确认提示里可改投其他盒子。
                Button {
                    performCollect()
                } label: {
                    if isCollecting {
                        ProgressView()
                            .tint(.white)
                            .frame(width: 48, height: 48)
                    } else {
                        Image(systemName: "star")
                            .font(.body)
                            .frame(width: 48, height: 48)
                    }
                }
                .glassEffect(.regular.interactive(), in: .circle)
                .disabled(player.currentTrack == nil)
                .opacity(player.currentTrack == nil ? 0.4 : 1)
            }
        }
        .padding(.bottom, 24)
    }

    private func timeString(_ seconds: Double) -> String {
        let total = Int(max(0, seconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func performCollect() {
        guard let track = player.currentTrack, !isCollecting else { return }
        Haptics.tap()
        isCollecting = true
        Task {
            defer { isCollecting = false }
            await collectToDefault(track)
        }
    }

    /// 默认收进「默认音乐盒」（无同名盒子时取第一个）；失败与改投都走确认提示，
    /// 109（未登录/会话失效）直接弹选择框，里面带重新登录入口。
    private func collectToDefault(_ track: Track) async {
        do {
            let boxes = try await DjuuAPI.collectBoxes()
            guard let box = boxes.first(where: { $0.title == "默认音乐盒" }) ?? boxes.first else {
                showCollect = true
                return
            }
            _ = try await DjuuAPI.addToCollect(boxID: box.id, musicID: track.id)
            Haptics.success()
            withAnimation { collectConfirm = "已收藏到「\(box.title)」" }
        } catch DjuuError.server(DjuuAPI.notLoggedInCode, _) {
            showCollect = true
        } catch {
            Haptics.failure()
            // 已收藏等错误由服务端返回，提示里保留「修改」改投其他盒子。
            withAnimation { collectConfirm = error.localizedDescription }
        }
    }
}

/// 播放页头部：不依赖 player 状态（进度刷新时本视图不重绘）。
private struct NowPlayingHeader: View {
    @Binding var showQueue: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack {
            circleButton("chevron.down", bold: true) { dismiss() }
            Spacer()
            Text("正在播放")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer()
            circleButton("list.bullet") { showQueue = true }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
    }

    private func circleButton(_ systemName: String, bold: Bool = false,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(bold ? .title3.bold() : .title3)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.thinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.14)))
        }
        .buttonStyle(PressFeedbackStyle())
    }
}

/// 播放队列面板。
struct QueueSheet: View {
    @Environment(PlayerModel.self) private var player

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    ForEach(Array(player.queue.enumerated()), id: \.element.id) { index, track in
                        Button {
                            Haptics.tap()
                            player.play(track, in: player.queue)
                        } label: {
                            HStack {
                                Text("\(index + 1)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 30, alignment: .leading)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(track.songName)
                                        .font(.subheadline)
                                        .lineLimit(1)
                                        .foregroundStyle(index == player.currentIndex ? Color.accentColor : .primary)
                                    if let artist = track.parsedArtist {
                                        Text(artist)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                                if index == player.currentIndex {
                                    Image(systemName: "waveform")
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                        }
                        .id(track.id)
                    }
                }
                .navigationTitle("播放队列")
                .navigationBarTitleDisplayMode(.inline)
                .task {
                    // 打开抽屉时定位到当前播放曲目；稍候一拍等 List 完成首次布局。
                    if let id = player.currentTrack?.id {
                        try? await Task.sleep(for: .seconds(0.1))
                        proxy.scrollTo(id, anchor: .center)
                    }
                }
            }
        }
    }
}

// MARK: - 曲目分类主题

/// 从曲目标题关键词判别类别，覆盖 m 站曲库抽屉的全部子类目
/// （独家舞曲/串烧/Remix/HOUSE/霓虹风格/Mashup/DISCO，关键词取自子类目名），
/// 每类提供主题色渐变 + 花纹符号，替代大封面的视觉主体。
enum TrackTheme {
    case medley      // 串烧（迪高/慢摇/慢歌串烧）
    case electro     // Electro / Y鼓
    case funkyHouse  // FunkyHouse / 咚鼓
    case progHouse   // ProgHouse / 福鼓
    case vina        // 越南鼓 Vina/Lak
    case car         // 车载版
    case ktv
    case slowRock    // 慢摇
    case dubstep
    case douyin      // 抖音热歌
    case disco       // DISCO / Nudisco / Club
    case bounce      // Bounce / 棒丝 / 弹跳
    case neon        // 霓虹风格: HipHop/Rap/Trap/RnB/Reggae/DanceHall/BreakBeat/Rock
    case mashup      // Mashup / PartyBreak / Remix / E.D.M
    case techno      // Techno / Trance
    case generic

    static func classify(_ title: String?) -> TrackTheme {
        guard let title, !title.isEmpty else { return .generic }
        // 场景标签比风格标签更具体，优先匹配
        if title.contains("车载") { return .car }
        if title.contains("KTV") || title.contains("ktv") { return .ktv }
        if title.contains("抖音") { return .douyin }
        // 风格标签：先具体复合词，后宽泛词；Remix 后缀排在各风格之后
        if title.contains("Dubstep") || title.contains("dubstep") { return .dubstep }
        if title.lowercased().contains("bounce") || title.contains("棒丝") || title.contains("弹跳") { return .bounce }
        if title.contains("FunkyHouse") || title.contains("Funky") || title.contains("咚鼓") { return .funkyHouse }
        if title.contains("ProgHouse") || title.contains("Prog") || title.contains("福鼓") { return .progHouse }
        if title.contains("Electro") || title.contains("electro") || title.contains("Y鼓") { return .electro }
        if title.contains("越南鼓") || title.lowercased().contains("vina") || title.lowercased().contains("lak") { return .vina }
        if title.lowercased().contains("disco") || title.lowercased().contains("club") { return .disco }
        if title.contains("HipHop") || title.contains("Hip-Hop") || title.contains("Trap") || title.contains("RnB") || title.contains("R&B") || title.contains("Reggae") || title.contains("DanceHall") || title.contains("BreakBeat") || title.contains("Breakbeat") || title.contains("Rap") || title.contains("Rock") || title.contains("摇滚") || title.contains("蓝调") { return .neon }
        if title.contains("Techno") || title.contains("Trance") { return .techno }
        if title.contains("Mashup") || title.contains("PartyBreak") || title.contains("E.D.M") || title.lowercased().contains("edm") || title.contains("Remix") || title.contains("remix") { return .mashup }
        if title.contains("慢摇") { return .slowRock }
        if title.contains("串烧") { return .medley }
        return .generic
    }

    var label: String {
        switch self {
        case .medley: return "DJ 串烧"
        case .electro: return "Electro 舞曲"
        case .funkyHouse: return "FunkyHouse"
        case .progHouse: return "ProgHouse"
        case .vina: return "越南鼓"
        case .car: return "车载专用"
        case .ktv: return "KTV 精选"
        case .slowRock: return "慢摇"
        case .dubstep: return "Dubstep"
        case .douyin: return "抖音热歌"
        case .disco: return "DISCO"
        case .bounce: return "弹跳 Bounce"
        case .neon: return "霓虹风格"
        case .mashup: return "Mashup/Remix"
        case .techno: return "Techno/Trance"
        case .generic: return "DJ 呦呦"
        }
    }

    var symbol: String {
        switch self {
        case .medley: return "music.note.list"
        case .electro: return "bolt.fill"
        case .funkyHouse: return "house.fill"
        case .progHouse: return "water.waves"
        case .vina: return "metronome"
        case .car: return "car.fill"
        case .ktv: return "mic.fill"
        case .slowRock: return "waveform"
        case .dubstep: return "waveform.path"
        case .douyin: return "music.note"
        case .disco: return "disc"
        case .bounce: return "arrow.up.arrow.down"
        case .neon: return "headphones"
        case .mashup: return "shuffle"
        case .techno: return "gauge"
        case .generic: return "music.note"
        }
    }

    var colors: [Color] {
        switch self {
        case .medley: return [Color(hex: 0xE34A85), Color(hex: 0x6E2B77)]
        case .electro: return [Color(hex: 0x2FA7E8), Color(hex: 0x2547B8)]
        case .funkyHouse: return [Color(hex: 0xF2A93B), Color(hex: 0xC25517)]
        case .progHouse: return [Color(hex: 0x6E7BF2), Color(hex: 0x262B6B)]
        case .vina: return [Color(hex: 0x24A85F), Color(hex: 0x08472A)]
        case .car: return [Color(hex: 0xE4484F), Color(hex: 0x7C1D2B)]
        case .ktv: return [Color(hex: 0x9B64F2), Color(hex: 0x4B2492)]
        case .slowRock: return [Color(hex: 0x27B8A4), Color(hex: 0x0E6E63)]
        case .dubstep: return [Color(hex: 0x93C83D), Color(hex: 0x3E641C)]
        case .douyin: return [Color(hex: 0x25C4D8), Color(hex: 0xC22B4B)]
        case .disco: return [Color(hex: 0xFF9A5A), Color(hex: 0xB31330)]
        case .bounce: return [Color(hex: 0xF7D24B), Color(hex: 0x8F6A00)]
        case .neon: return [Color(hex: 0xFF3CAC), Color(hex: 0x784BA0)]
        case .mashup: return [Color(hex: 0x3AC2E0), Color(hex: 0x1B6E86)]
        case .techno: return [Color(hex: 0x9BB0D0), Color(hex: 0x31415E)]
        case .generic: return [Color(hex: 0x5C6B84), Color(hex: 0x232B3A)]
        }
    }
}

struct ThemePattern: View {
    var symbol: String
    var symbolSize: CGFloat = 32
    var opacity: Double = 0.09

    var body: some View {
        let spacing = symbolSize * 2.06
        Canvas { context, size in
            var y: CGFloat = -spacing
            var row = 0
            while y < size.height + spacing {
                var x: CGFloat = row.isMultiple(of: 2) ? 0 : -spacing / 2
                while x < size.width + spacing {
                    context.draw(
                        Text(Image(systemName: symbol))
                            .font(.system(size: symbolSize, weight: .semibold))
                            .foregroundColor(.white.opacity(opacity)),
                        at: CGPoint(x: x, y: y))
                    x += spacing
                }
                y += spacing * 0.78
                row += 1
            }
        }
        .rotationEffect(.degrees(-10))
        .scaleEffect(1.3)
        .allowsHitTesting(false)
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }
}
