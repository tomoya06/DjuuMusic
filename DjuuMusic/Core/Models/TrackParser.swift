import Foundation

/// 曲目标题规则解析。站点无独立歌手字段：列表 HTML 只有标题，
/// 播放接口的 album.title 是 DJ 名（专辑即 DJ 合集）。实测 164 条语料的形态：
/// ① DJ 串烧：「[城市]DJ名( vs DJ名)-曲名描述」，连字符无空格
/// ② 翻唱 Remix：「[【DJUU独家】]歌手 - 曲名(DJxx Electro Rmx 2026)」
enum TrackParser {
    struct Parts: Equatable {
        var artist: String?
        var song: String
        var remix: String?
    }

    static func parse(_ raw: String) -> Parts {
        var title = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        // 站方前缀：【DJUU独家】等
        if title.hasPrefix("【"), let end = title.firstIndex(of: "】") {
            title = String(title[title.index(after: end)...]).trimmingCharacters(in: .whitespaces)
        }

        // 尾部括号里的 remix 描述，内容像 remix 才拆，避免误伤普通括号
        var remix: String?
        if title.hasSuffix(")"), let open = title.lastIndex(of: "(") {
            let inner = String(title[title.index(after: open)..<title.index(before: title.endIndex)])
            let looksLikeRemix = inner.range(
                of: "rmx|remix|electro|house|techno|bounce|disco|bootleg|extended|mix|dj",
                options: [.regularExpression, .caseInsensitive]) != nil
            if looksLikeRemix, inner.count <= 40 {
                remix = inner
                title = String(title[..<open]).trimmingCharacters(in: .whitespaces)
            }
        }

        // 「歌手 - 曲名」（带空格的分隔）
        for separator in [" - ", " – ", " — "] {
            if let range = title.range(of: separator) {
                let artist = String(title[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
                let song = String(title[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                if !artist.isEmpty, !song.isEmpty, artist.count <= 24 {
                    return Parts(artist: artist, song: song, remix: remix)
                }
            }
        }

        // 「DJ名-曲名」（无空格连字符；前段须含 dj 且够短，防止误拆曲名里的连字符）
        if let range = title.range(of: "-") {
            let head = String(title[..<range.lowerBound])
            let tail = String(title[range.upperBound...])
            if !tail.isEmpty, head.count <= 24,
               head.range(of: "dj", options: .caseInsensitive) != nil {
                return Parts(artist: head, song: tail, remix: remix)
            }
        }

        return Parts(artist: nil, song: title, remix: remix)
    }
}

extension Track {
    /// 规则解析的展示拆分；播放态作者可被 MusicDetail.album.title 覆盖。
    var songName: String { TrackParser.parse(title).song }
    var parsedArtist: String? { TrackParser.parse(title).artist }
    var parsedRemix: String? { TrackParser.parse(title).remix }
}
