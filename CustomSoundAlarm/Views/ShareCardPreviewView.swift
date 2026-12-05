#if DEBUG
import SwiftUI

/// 共有カードのプレビュー（DEBUG・#393）。
/// Share Extension は UI テストから直接起動できないため、同じカードを本体で開く。
struct ShareCardPreviewView: View {
    let mediaPath: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let mediaPath {
                let url = URL(fileURLWithPath: mediaPath)
                let kind: ShareCardMediaKind = ["mov", "mp4", "m4v"]
                    .contains(url.pathExtension.lowercased()) ? .video : .audio
                ShareCardView(
                    session: ShareCardSession(
                        sourceURL: url,
                        displayName: url.deletingPathExtension().lastPathComponent,
                        kind: kind,
                        isPreview: true
                    ),
                    onClose: { dismiss() },
                    openApp: { completion in completion(false) }
                )
            } else {
                Color.warmListBackground
                    .ignoresSafeArea()
            }
        }
    }
}
#endif
