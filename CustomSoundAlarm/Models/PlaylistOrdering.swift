import Foundation

/// プレイリストの表示順（#372）。
///
/// 保存は今までどおり古い順（配列の末尾に足す）。表示するときだけ新しい順にする。
enum PlaylistOrdering {
    static func newestFirst(_ playlists: [Playlist]) -> [Playlist] {
        playlists.reversed()
    }
}
