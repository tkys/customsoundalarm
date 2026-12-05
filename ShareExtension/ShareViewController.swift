import UIKit
import SwiftUI
import UniformTypeIdentifiers
import os

/// Share Extension: 共有された音・動画をステージングに置き、カードを出す（#393）。
///
/// - 1件目だけカードに出す。
/// - 残りは今までどおり Staging に残し、本体の切り取り画面に回す。
/// - カードで成功したら、カード側が最初の1件を Staging から消す。
/// - 「あとで」と下スワイプは、Staging を残したまま拡張を閉じる。
final class ShareViewController: UIViewController {
    private let logger = Logger(
        subsystem: "com.tkysdev.customsoundalarm.share",
        category: "ShareExt"
    )
    private var hostingController: UIViewController?

    private struct StagedItem {
        let displayName: String
        let mediaURL: URL
        let metadataURL: URL
        let mediaKind: ShareCardMediaKind
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        Task { await stageAllAndPresent() }
    }

    // MARK: - Staging

    private func stageAllAndPresent() async {
        let providers = sharedProviders()
        guard !providers.isEmpty else {
            await MainActor.run {
                showError(String(localized: "no_audio_found"))
            }
            return
        }

        var staged: [StagedItem] = []
        for provider in providers {
            if let item = await stage(provider) {
                staged.append(item)
            }
        }

        guard let first = staged.first else {
            await MainActor.run {
                showError(String(localized: "file_load_failed"))
            }
            return
        }

        await MainActor.run {
            presentCard(first)
        }
    }

    private func sharedProviders() -> [(NSItemProvider, String, ShareCardMediaKind)] {
        guard let items = extensionContext?.inputItems as? [NSExtensionItem] else {
            return []
        }
        var result: [(NSItemProvider, String, ShareCardMediaKind)] = []
        for item in items {
            for provider in item.attachments ?? [] {
                if provider.hasItemConformingToTypeIdentifier(UTType.audio.identifier) {
                    result.append((provider, UTType.audio.identifier, .audio))
                } else if provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) {
                    result.append((provider, UTType.movie.identifier, .video))
                }
            }
        }
        return result
    }

    private func stage(
        _ provider: (NSItemProvider, String, ShareCardMediaKind)
    ) async -> StagedItem? {
        let (provider, typeIdentifier, kind) = provider
        return await withCheckedContinuation { continuation in
            provider.loadFileRepresentation(forTypeIdentifier: typeIdentifier) { url, error in
                guard let url else {
                    self.logger.error(
                        "Load failed: \(error?.localizedDescription ?? "unknown")"
                    )
                    continuation.resume(returning: nil)
                    return
                }
                let staging = AppGroup.stagingDirectory
                let ext = url.pathExtension
                let stagedFileName = "\(UUID().uuidString).\(ext)"
                let destination = staging.appendingPathComponent(stagedFileName)
                let originalName = url.deletingPathExtension().lastPathComponent

                do {
                    try FileManager.default.copyItem(at: url, to: destination)
                    let pending = PendingSoundImport(
                        displayName: originalName,
                        stagedFileName: stagedFileName,
                        mediaKind: kind.rawValue
                    )
                    let metadataURL = staging.appendingPathComponent(
                        "\(UUID().uuidString).json"
                    )
                    let data = try JSONEncoder().encode(pending)
                    try data.write(to: metadataURL)
                    continuation.resume(returning: StagedItem(
                        displayName: originalName,
                        mediaURL: destination,
                        metadataURL: metadataURL,
                        mediaKind: kind
                    ))
                } catch {
                    self.logger.error(
                        "Staging failed: \(error.localizedDescription)"
                    )
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    // MARK: - Card

    private func presentCard(_ item: StagedItem) {
        let session = ShareCardSession(
            sourceURL: item.mediaURL,
            displayName: item.displayName,
            kind: item.mediaKind,
            stagingMetadataURL: item.metadataURL,
            stagingMediaURL: item.mediaURL
        )
        let root = ShareCardView(
            session: session,
            onClose: { [weak self] in
                self?.finish()
            },
            openApp: { [weak self] completion in
                self?.openContainingApp(completion: completion)
            }
        )
        let host = UIHostingController(rootView: root)
        host.view.backgroundColor = .clear
        addChild(host)
        view.addSubview(host.view)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        host.didMove(toParent: self)
        hostingController = host
    }

    private func openContainingApp(completion: @escaping (Bool) -> Void) {
        guard let url = URL(string: "customsoundalarm://share-card/finish") else {
            completion(false)
            return
        }
        var responder: UIResponder? = self
        while let current = responder {
            if let application = current as? UIApplication {
                application.open(url, options: [:]) { success in
                    DispatchQueue.main.async {
                        completion(success)
                    }
                }
                return
            }
            responder = current.next
        }
        completion(false)
    }

    // MARK: - Finish / Error

    private func finish() {
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }

    private func showError(_ message: String) {
        let label = UILabel()
        label.text = message
        label.numberOfLines = 0
        label.textAlignment = .center
        label.textColor = .secondaryLabel
        label.font = .preferredFont(forTextStyle: .body)
        label.translatesAutoresizingMaskIntoConstraints = false
        view.backgroundColor = .systemBackground
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            label.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            label.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24)
        ])
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            self?.extensionContext?.cancelRequest(withError: NSError(
                domain: "com.tkysdev.customsoundalarm.share",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: message]
            ))
        }
    }
}
