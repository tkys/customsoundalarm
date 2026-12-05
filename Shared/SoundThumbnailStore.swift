import Foundation
import AVFoundation
import CoreGraphics
import ImageIO
import UIKit
import os

/// 音源サムネイルの生成・保存（#86）。
///
/// - 保存先: `Library/Thumbnails`（小さな JPEG・数十KB・音源削除時に一緒に消す）
/// - 生成元: 動画は12枚のフレーム候補から**輝度分散が最大の1枚**を自動選択
///   （暗転・無地を避ける。FilmstripView と同じ AVAssetImageGenerator の使い方）。
///   音声は埋め込みアートワーク（ID3 / MP4 メタデータ）。
/// - 選択の優先順位や分散計算は `SoundThumbnailLogic`（純粋関数）が担う
@MainActor
final class SoundThumbnailStore {
    static let shared = SoundThumbnailStore()

    private let logger = Logger(subsystem: "com.tkysdev.customsoundalarm", category: "SoundThumbnail")

    /// メモリキャッシュ（一覧のスクロールで毎回ディスクを読まない）
    private let cache = NSCache<NSString, UIImage>()

    /// サムネイルと候補の保存ディレクトリ（App Group の共有フォルダ・#391）。
    /// スヌーズ中の表示（#390）からも同じ画像を使えるようにする。
    var thumbnailsDirectory: URL {
        let dir = AppGroup.containerURL
            .appendingPathComponent("Thumbnails", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 1.8.9 までアプリの Library/Thumbnails に置いていた画像（移し替え元）。
    var legacyThumbnailsDirectory: URL {
        let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first!
        return library.appendingPathComponent("Thumbnails", isDirectory: true)
    }

    private enum Migration {
        static let key = "sound_thumbnails_moved_to_app_group_v1"
    }

    private init() {}

    #if DEBUG
    /// テスト用: 移し替えの記録を消す。
    static func resetMigrationForTesting() {
        AppGroup.userDefaults.removeObject(forKey: Migration.key)
    }
    #endif

    /// 既存のサムネイルを App Group の共有フォルダへ一度だけ移す（#391）。
    func migrateToAppGroupIfNeeded() {
        let defaults = AppGroup.userDefaults
        guard !defaults.bool(forKey: Migration.key) else { return }

        let source = legacyThumbnailsDirectory
        let destination = thumbnailsDirectory
        var succeeded = true
        if FileManager.default.fileExists(atPath: source.path) {
            let files = (try? FileManager.default.contentsOfDirectory(
                at: source,
                includingPropertiesForKeys: nil
            )) ?? []
            for file in files {
                let target = destination.appendingPathComponent(file.lastPathComponent)
                if FileManager.default.fileExists(atPath: target.path) { continue }
                do {
                    try FileManager.default.copyItem(at: file, to: target)
                } catch {
                    succeeded = false
                }
            }
            if succeeded {
                try? FileManager.default.removeItem(at: source)
            }
        }
        // 失敗したら次の起動でもう一度試す（移し替えは成功するまで1回ずつ）
        if succeeded {
            defaults.set(true, forKey: Migration.key)
        }
    }

    // MARK: - 読み書き

    /// 保存済みサムネイルの読み込み（キャッシュ優先）。失敗は nil
    func image(fileName: String) -> UIImage? {
        if let cached = cache.object(forKey: fileName as NSString) {
            return cached
        }
        var url = thumbnailsDirectory.appendingPathComponent(fileName)
        if !FileManager.default.fileExists(atPath: url.path) {
            // 移し替えがまだでも、更新直後に空に見えないよう旧フォルダも見る（#391 レビュー）
            url = legacyThumbnailsDirectory.appendingPathComponent(fileName)
        }
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        cache.setObject(image, forKey: fileName as NSString)
        return image
    }

    /// CGImage を JPEG として保存し、ファイル名を返す（失敗は nil）。
    /// 一辺 ~300px・品質0.7 で数十KBに収める
    @discardableResult
    func save(_ image: CGImage) -> String? {
        let resized = Self.resized(image, maxDimension: 300)
        let fileName = "\(UUID().uuidString).jpg"
        let url = thumbnailsDirectory.appendingPathComponent(fileName)

        let uiImage = UIImage(cgImage: resized)
        guard let data = uiImage.jpegData(compressionQuality: 0.7) else { return nil }
        do {
            try data.write(to: url)
            cache.setObject(uiImage, forKey: fileName as NSString)
            return fileName
        } catch {
            logger.error("Failed to write thumbnail: \(error.localizedDescription)")
            return nil
        }
    }

    /// 画像を中央で正方形に切り抜いて保存する（#391）。
    @discardableResult
    func saveSquare(_ image: CGImage) -> String? {
        let side = min(image.width, image.height)
        guard side > 0,
              let cropped = image.cropping(to: CGRect(
                  x: (image.width - side) / 2,
                  y: (image.height - side) / 2,
                  width: side,
                  height: side
              )) else { return nil }
        return save(cropped)
    }

    /// サムネイルファイルを削除（音源削除時に呼ぶ）
    func delete(fileName: String) {
        cache.removeObject(forKey: fileName as NSString)
        let url = thumbnailsDirectory.appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - 動画フレーム

    /// 動画から12枚のフレーム候補を生成し、輝度分散が最大の1枚を返す（#86）。
    /// 映像トラックが無い素材は nil
    func bestVideoFrame(
        from videoURL: URL,
        endCardStart: Double? = nil
    ) async -> CGImage? {
        let asset = AVURLAsset(url: videoURL)
        guard let videoTracks = try? await asset.loadTracks(withMediaType: .video),
              !videoTracks.isEmpty else {
            return nil
        }
        guard let duration = try? await asset.load(.duration) else { return nil }
        let totalSeconds = CMTimeGetSeconds(duration)
        guard totalSeconds > 0 else { return nil }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 300, height: 300)

        // 均等間隔で12枚生成（FilmstripView と同じ構成）。
        // 末尾の締めの画面（#392）があれば、その区間のコマは候補から外す。
        let count = 12
        let interval = totalSeconds / Double(count)
        var candidates: [(time: Double, image: CGImage)] = []
        for i in 0..<count {
            if Task.isCancelled { return nil }
            let seconds = interval * Double(i)
            if let endCardStart, seconds >= endCardStart - 0.05 {
                continue
            }
            let time = CMTime(seconds: seconds, preferredTimescale: 600)
            if let frame = try? await generator.image(at: time).image {
                candidates.append((seconds, frame))
            }
        }
        // 全部外れたら（短い動画など）元の候補に戻す
        if candidates.isEmpty, endCardStart != nil {
            for i in 0..<count {
                if Task.isCancelled { return nil }
                let seconds = interval * Double(i)
                let time = CMTime(seconds: seconds, preferredTimescale: 600)
                if let frame = try? await generator.image(at: time).image {
                    candidates.append((seconds, frame))
                }
            }
        }
        let frames = candidates.map(\.image)
        guard !frames.isEmpty else { return nil }

        // 輝度分散が最大 = 暗転・無地でない フレームを自動選択
        let variances = frames.map { SoundThumbnailLogic.variance(samples: Self.luminanceSamples(of: $0)) }
        guard let best = SoundThumbnailLogic.bestFrameIndex(variances: variances) else { return nil }
        return frames[best]
    }

    /// 切り取った範囲から、候補のコマを `count` 枚生成する（#391）。
    /// 範囲が2秒未満なら動画全体。締めの画面があればその手前まで。
    func candidateFrames(
        from videoURL: URL,
        start: Double,
        end: Double,
        duration: Double,
        endCardStart: Double?,
        count: Int = 8
    ) async -> [CGImage] {
        let asset = AVURLAsset(url: videoURL)
        guard let videoTracks = try? await asset.loadTracks(withMediaType: .video),
              !videoTracks.isEmpty else {
            return []
        }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 300, height: 300)

        let times = SoundThumbnailLogic.candidateTimes(
            start: start,
            end: end,
            duration: duration,
            endCardStart: endCardStart,
            count: count
        )
        var frames: [CGImage] = []
        for seconds in times {
            if Task.isCancelled { return [] }
            let time = CMTime(seconds: seconds, preferredTimescale: 600)
            if let frame = try? await generator.image(at: time).image {
                frames.append(frame)
            }
        }
        return frames
    }

    /// 候補のコマのうち、明暗の差が最大の index（#86 の選び方）。
    func bestFrameIndex(in images: [CGImage]) -> Int? {
        let variances = images.map {
            SoundThumbnailLogic.variance(samples: Self.luminanceSamples(of: $0))
        }
        return SoundThumbnailLogic.bestFrameIndex(variances: variances)
    }

    /// 動画の末尾の締めの画面（暗い一色のコマ列）の開始秒（#392）。
    /// 見つからなければ nil。ファイル名では判定しない。
    func endCardStart(for videoURL: URL) async -> Double? {
        let asset = AVURLAsset(url: videoURL)
        guard let duration = try? await asset.load(.duration) else { return nil }
        let totalSeconds = CMTimeGetSeconds(duration)
        guard totalSeconds > 0 else { return nil }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 64, height: 64)

        var times: [Double] = [0, totalSeconds / 2]
        var time = max(0, totalSeconds - VideoEndCardLogic.maxDuration - 0.5)
        while time < totalSeconds {
            times.append(min(time, totalSeconds - 0.1))
            time += 0.5
        }
        var seen = Set<Int>()
        var frames: [VideoFrameLuminance] = []
        for seconds in times {
            let key = Int((seconds * 10).rounded())
            guard seen.insert(key).inserted else { continue }
            let cmTime = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
            guard let image = try? await generator.image(at: cmTime).image else { continue }
            let samples = Self.luminanceSamples(of: image)
            guard !samples.isEmpty else { continue }
            let mean = samples.reduce(0, +) / Double(samples.count)
            let variance = SoundThumbnailLogic.variance(samples: samples)
            frames.append(VideoFrameLuminance(
                time: seconds,
                mean: mean,
                variance: variance
            ))
        }
        return VideoEndCardLogic.endCardStart(
            frames: frames,
            duration: totalSeconds
        )
    }

    // MARK: - アートワーク

    /// 音声ファイルの埋め込みアートワーク（ID3 / MP4 メタデータ）を返す。無ければ nil
    func artwork(from audioURL: URL) async -> CGImage? {
        let asset = AVURLAsset(url: audioURL)
        guard let metadata = try? await asset.load(.metadata) else { return nil }
        let items = AVMetadataItem.metadataItems(
            from: metadata,
            filteredByIdentifier: .commonIdentifierArtwork
        )
        guard let item = items.first else { return nil }

        let data: Data?
        if let dataValue = item.dataValue {
            data = dataValue
        } else if let rawValue = item.value as? Data {
            data = rawValue
        } else {
            data = nil
        }
        guard let data,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return nil
        }
        return image
    }

    // MARK: - Private

    /// 画像を輝度の標本配列にdownsampleする（32x32 グレースケール）
    static func luminanceSamples(of image: CGImage) -> [Double] {
        let side = 32
        guard let context = CGContext(
            data: nil,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: side,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else {
            return []
        }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let buffer = context.data else { return [] }
        let pixels = buffer.bindMemory(to: UInt8.self, capacity: side * side)
        return (0..<(side * side)).map { Double(pixels[$0]) / 255.0 }
    }

    /// 長辺を maxDimension に収めるリサイズ（同一サイズ以下ならそのまま）
    static func resized(_ image: CGImage, maxDimension: Int) -> CGImage {
        let width = image.width
        let height = image.height
        let longest = max(width, height)
        guard longest > maxDimension, longest > 0 else { return image }
        let scale = Double(maxDimension) / Double(longest)
        let newWidth = max(1, Int(Double(width) * scale))
        let newHeight = max(1, Int(Double(height) * scale))

        guard let context = CGContext(
            data: nil,
            width: newWidth,
            height: newHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            return image
        }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: newWidth, height: newHeight))
        return context.makeImage() ?? image
    }
}