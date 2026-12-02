import Foundation
import CoreGraphics

/// 波形クロップUI（#77）のズーム窓。
/// 上段（全体波形）の選択範囲周辺の時間窓を表す。
struct CropWindow: Equatable, Sendable {
    var start: Double
    var end: Double

    init(start: Double, end: Double) {
        self.start = min(start, end)
        self.end = max(start, end)
    }

    var width: Double { end - start }

    func contains(_ time: Double) -> Bool {
        time >= start && time <= end
    }
}

/// ピンチと重なった操作だけを抑止する判定（#316）。
///
/// ピンチの最中に触れていた指を離した瞬間に、その位置でスクラブ再生が始まったり
/// 選択範囲・窓が動いたりしないようにする。一方、**ピンチが終わったあとに
/// 新しく触れた指は抑止しない**（普通のタップ・ドラッグとして扱う）。
///
/// 判定は「操作が始まった時刻」と「ピンチが終わった時刻」の比較だけで行う。
/// 操作がピンチより先に始まっていれば、ピンチと重なっているとみなす。
///
/// ⚠️ 時刻は同じ出どころのものを使うこと。View では `Date()` ではなく、
/// ピンチとドラッグの両方の `gesture.value.time` を渡している
/// （`DragGesture.Value.time` と `MagnifyGesture.Value.time` は同じ時計で、
/// `Date()` とは基準が違う）。混ぜると比較が常に「ピンチより前」になる。
///
/// - ピンチ中に始めた操作: 抑止する
/// - ピンチが終わったあとに始めた操作: 抑止しない
struct PinchSuppression: Equatable, Sendable {
    /// いまピンチ中か
    private(set) var isPinching = false
    /// 最後にピンチが終わった時刻。一度もピンチしていなければ nil
    private(set) var endedAt: Date?

    /// ピンチが始まった
    mutating func begin() {
        isPinching = true
    }

    /// ピンチが終わった。`time` より後に始まった操作は抑止しない
    mutating func end(at time: Date) {
        isPinching = false
        endedAt = time
    }

    /// `startedAt` に触れ始めた操作を抑止するか。
    ///
    /// ピンチ中は常に抑止する。ピンチが終わっていれば、終わった時刻より前に
    /// 始まっていた操作（＝ピンチと重なっていた指）だけを抑止する。
    func suppresses(operationStartedAt startedAt: Date) -> Bool {
        if isPinching { return true }
        guard let endedAt else { return false }
        return startedAt <= endedAt
    }
}

/// 波形クロップUI（#77）の座標→時間変換・ズーム窓の算出・同期の純粋関数群。
///
/// 設計意図:
/// - 範囲のクランプは常に `TrimRange`（既存の純粋ロジック）が担う
/// - この型は「座標系の変換」と「上段/下段の窓同期」のみを担い、View に散らさない
/// - #76 対策: 上段（全体）は 1pt≈1.7秒（600秒ファイル）になるため、
///   下段（拡大）で選択周辺のみを表示して秒以下の調整を可能にする
enum WaveformCropMath {

    // MARK: - 上段（全体波形）の座標変換

    /// 上段の x 座標 → 時間。`[0, width]` を `[0, duration]` に写像しクランプする
    static func overviewTime(atX x: Double, width: Double, duration: Double) -> Double {
        guard width > 0, duration > 0 else { return 0 }
        let fraction = min(max(x / width, 0), 1)
        return fraction * duration
    }

    /// 時間 → 上段の x 座標
    static func overviewX(for time: Double, width: Double, duration: Double) -> Double {
        guard duration > 0 else { return 0 }
        let fraction = min(max(time / duration, 0), 1)
        return fraction * width
    }

    // MARK: - 下段（拡大波形）の座標変換

    /// 下段の描画バケット数 = 描画する**バーの本数**（#82-1）。
    ///
    /// 下段は自前の Canvas 描画で 1バーを `barPitch`（既定4pt = 幅2+間隔2）の
    /// ピッチで並べる。バケット数はバー本数と一致させ、**1バケット＝1バー** として
    /// `slice[i]` をそのまま描く。バケット数 > バー本数だと resample が取った
    /// ピークからさらにピークを取る二重集約になり、振幅が最大値付近に飽和する（#82-1）。
    ///
    /// ※ #79 バグ1当時の「バケット数＝バー幅（1サンプル=1pt）」は WaveformShape 前提の
    /// 契約。#81-1 で自前 Canvas（4ptピッチ）に置き換えた時点で前提は変わり、
    /// 正しい契約はこちら。「選択範囲に対応する正しい時間範囲からサンプルを取る」
    /// という #79 の本質的な契約（resample の時間マッピング）は維持する。
    static func zoomBucketCount(viewWidth: Double, barPitch: Double = 4) -> Int {
        guard viewWidth > 0, barPitch > 0 else { return 1 }
        return max(Int(viewWidth / barPitch), 1)
    }

    /// 下段の x 座標 → 時間。`[0, width]` を `window` に写像する
    static func zoomTime(atX x: Double, width: Double, window: CropWindow) -> Double {
        guard width > 0, window.width > 0 else { return window.start }
        let fraction = min(max(x / width, 0), 1)
        return window.start + fraction * window.width
    }

    /// 時間 → 下段の x 座標。窓の外の時間はクランプされる
    static func zoomX(for time: Double, width: Double, window: CropWindow) -> Double {
        guard window.width > 0 else { return 0 }
        let clamped = min(max(time, window.start), window.end)
        return (clamped - window.start) / window.width * width
    }

    // MARK: - ズーム窓の算出

    /// 選択範囲からズーム窓を算出する。
    ///
    /// 方針: 選択範囲を中心に置き、選択幅の3倍（最低8秒・最大60秒）の窓を取る。
    /// - 最低8秒: 窓が狭すぎると前後の文脈が見えず、調整の基準が失われる
    /// - 最大60秒: 窓が広すぎると拡大効果が消え #76 の精度問題が再発する
    /// - `[0, duration]` に収まるよう端では寄せる
    static func zoomWindow(range: TrimRange, duration: Double) -> CropWindow {
        guard duration > 0 else { return CropWindow(start: 0, end: 0) }
        let selectionWidth = min(range.width, duration)
        let desired = min(max(selectionWidth * 3, 8), 60)
        let center = (range.start + range.end) / 2

        var start = center - desired / 2
        var end = center + desired / 2
        if start < 0 {
            start = 0
            end = min(desired, duration)
        }
        if end > duration {
            end = duration
            start = max(0, duration - desired)
        }
        return CropWindow(start: start, end: end)
    }

    /// ピンチでズーム窓を拡大・縮小する（#292）。
    ///
    /// 指の中心にある時刻（`anchorTime`）を動かさずに窓の幅だけを変える。
    /// `magnification` はピンチ開始時からの累積倍率（2 で幅が半分＝拡大）。
    /// 窓は `[0, duration]` に収め、`minimumWidth` より狭くしない。
    static func zoomedWindow(
        _ window: CropWindow,
        magnification: Double,
        anchorTime: Double,
        duration: Double,
        minimumWidth: Double = 0.5
    ) -> CropWindow {
        guard duration > 0, window.width > 0,
              magnification.isFinite, magnification > 0 else {
            return window
        }
        let minWidth = min(max(minimumWidth, 0.0001), duration)
        let newWidth = min(max(window.width / magnification, minWidth), duration)
        let anchorFraction = min(max((anchorTime - window.start) / window.width, 0), 1)
        var start = anchorTime - anchorFraction * newWidth
        start = min(max(start, 0), max(0, duration - newWidth))
        return CropWindow(start: start, end: start + newWidth)
    }

    // MARK: - 触っている端が窓に入るよう横にずらす（#303）

    /// 動かしている端。窓の幅は変えず、位置だけを決めるために使う。
    enum CropEdge: Sendable {
        case start
        case end
    }

    /// 端が窓の外に出たときだけ、その端が見える位置へ窓を横にずらす（#303）。
    ///
    /// **窓の幅（拡大率）は変えない。** 以前は選択範囲から窓を作り直していたため、
    /// ピンチで拡大したあとに上段へ触ると拡大がやり直しになり、選択範囲が窓より
    /// 広いと左右の端が両方窓の外へ出て、下段のつまみが両方消えていた。
    ///
    /// - 端が両端 `marginFraction`（既定 10%）の内側にあれば動かさない
    /// - 外に出たら、開始は窓の左から 30%、終了は 70% の位置へ寄せる
    /// - 窓は `[0, duration]` に収める
    static func window(
        showing edgeTime: Double,
        edge: CropEdge,
        in window: CropWindow,
        duration: Double,
        marginFraction: Double = 0.1
    ) -> CropWindow {
        guard duration > 0, window.width > 0, window.width < duration else { return window }
        let margin = window.width * marginFraction
        if edgeTime >= window.start + margin, edgeTime <= window.end - margin {
            return window
        }
        let fraction = edge == .start ? 0.3 : 0.7
        let maxStart = max(0, duration - window.width)
        let start = min(max(edgeTime - window.width * fraction, 0), maxStart)
        return CropWindow(start: start, end: start + window.width)
    }

    /// 窓を秒数だけ横にずらす（#303）。幅は変えず、`[0, duration]` に収める。
    /// 上段で枠ごと動かしたときに、範囲と窓の位置関係を保つために使う。
    static func window(
        shiftedBy seconds: Double,
        in window: CropWindow,
        duration: Double
    ) -> CropWindow {
        guard duration > 0, window.width > 0, seconds.isFinite else { return window }
        let maxStart = max(0, duration - window.width)
        let start = min(max(window.start + seconds, 0), maxStart)
        return CropWindow(start: start, end: start + window.width)
    }

    /// 上段のつまみを離したときに、下段の窓を一度だけ横へ滑らせるための値（#303）。
    ///
    /// 上段のドラッグ中は窓を動かさない（`windowDuringDrag`）。触っているのは上段なので、
    /// 端が下段の外へ出て見えなくなってもよい。離したときに `begin` で目標を1回だけ決め、
    /// 幅（拡大率）を変えずに開始位置だけを滑らせる（端が両端10%の余白の内側なら動かさない）。
    struct OverviewWindowSettle: Equatable, Sendable {
        let from: CropWindow
        let to: CropWindow

        /// 動かす必要があるか（端が余白の内側なら目標＝現在）
        var shouldAnimate: Bool { abs(to.start - from.start) > 0.0001 }

        /// 上段のドラッグ中は窓を変えない
        static func windowDuringDrag(_ window: CropWindow) -> CropWindow { window }

        /// 上段のつまみを離したときの目標。`window(showing:)` の規則をそのまま使う
        static func begin(
            from window: CropWindow,
            showing edgeTime: Double,
            edge: CropEdge,
            duration: Double
        ) -> OverviewWindowSettle {
            OverviewWindowSettle(
                from: window,
                to: WaveformCropMath.window(
                    showing: edgeTime,
                    edge: edge,
                    in: window,
                    duration: duration
                )
            )
        }

        /// 滑らせている途中の窓（`progress` は 0...1）。幅は変えない
        func window(at progress: Double) -> CropWindow {
            let p = min(max(progress, 0), 1)
            let start = from.start + (to.start - from.start) * p
            return CropWindow(start: start, end: start + from.width)
        }
    }

    /// ズーム窓の平行移動（下段の波形ドラッグ）。
    /// 移動量は「下段の表示幅に対する割合」で受け取り、窓の時間スケールに変換する。
    /// `[0, duration]` にクランプする。
    static func pannedWindow(
        _ window: CropWindow,
        translationX dx: Double,
        width: Double,
        duration: Double
    ) -> CropWindow {
        guard window.width > 0, width > 0 else { return window }
        let delta = dx / width * window.width
        var start = window.start - delta
        var end = window.end - delta
        if start < 0 {
            start = 0
            end = window.width
        }
        if end > duration {
            end = duration
            start = max(0, duration - window.width)
        }
        return CropWindow(start: start, end: end)
    }

    // MARK: - 時間表示フォーマット

    /// 秒 → "m:ss" 形式。負数は 0 扱い。1時間超は m が60を超える（"60:00" 等）
    static func formatTime(_ seconds: Double) -> String {
        let total = max(0, Int(seconds))
        let m = total / 60
        let s = total % 60
        return String(format: "%d:%02d", m, s)
    }

    /// 秒 → "00:05.70" 形式（1/100秒まで・#80-3）。
    /// 再生位置の主役表示に使う。負数は 0 扱い。
    static func formatPreciseTime(_ seconds: Double) -> String {
        let clamped = max(0, seconds)
        let totalHundredths = Int((clamped * 100).rounded())
        let m = totalHundredths / 6000
        let s = (totalHundredths % 6000) / 100
        let cs = totalHundredths % 100
        return String(format: "%02d:%02d.%02d", m, s, cs)
    }

    // MARK: - 再生位置の線（#357 の残り）

    /// 再生位置の線を出すか。
    ///
    /// - 鳴っている間は、範囲の始まりにいても出す（次にどこから鳴るかを示す）
    /// - 止めていて、位置が範囲の始まりと同じときは出さない。
    ///   始まりのつまみがその位置を示しているため（0:00 の左端で丸が半分に切れるのを避ける）
    static func shouldShowPlayhead(
        isPlaying: Bool,
        currentTime: Double,
        range: TrimRange,
        tolerance: Double = 0.001
    ) -> Bool {
        if isPlaying { return true }
        return currentTime > range.start + tolerance
    }

    // MARK: - 時間目盛り（#80-5）

    /// 目盛りに使う刻み幅の候補（秒）
    private static let rulerStepCandidates: [Double] = [
        1, 2, 5, 10, 15, 30, 60, 120, 300, 600, 900, 1800, 3600
    ]

    /// 表示幅（秒）から目盛りの刻み幅を選ぶ。
    /// ラベル数が `targetCount`（既定6）を超えない最小の「きりの良い」刻みを選ぶ。
    /// どの候補でも収まらないときは最大候補（3600）を返す。
    static func rulerStep(forSpan span: Double, targetCount: Int = 6) -> Double {
        guard span > 0, targetCount > 0 else { return rulerStepCandidates.last! }
        for step in rulerStepCandidates where span / step <= Double(targetCount) {
            return step
        }
        return rulerStepCandidates.last!
    }

    /// ラベルの実描画幅を考慮した刻み幅の選択（#81-3）。
    ///
    /// 隣接ラベルの間隔（px）が `labelWidth + minGap` に満たない刻みは除外することで、
    /// ラベル同士の重なりを防ぐ。ラベル数の上限（targetCount）との両方を満たす
    /// 最小の候補を返し、無い場合は最大候補（3600）を返す。
    ///
    /// - Parameters:
    ///   - span: 表示幅（秒）
    ///   - barWidth: 目盛りを描くバーの幅（pt）
    ///   - labelWidth: ラベル1つの実描画幅（pt）
    ///   - minGap: ラベル間の最小間隔（pt）
    ///   - targetCount: ラベル数の上限
    static func rulerStep(
        forSpan span: Double,
        barWidth: Double,
        labelWidth: Double,
        minGap: Double = 8,
        targetCount: Int = 6
    ) -> Double {
        guard span > 0, barWidth > 0, labelWidth >= 0, minGap >= 0 else {
            return rulerStepCandidates.last!
        }
        let pxPerSecond = barWidth / span
        for step in rulerStepCandidates {
            let labelSpacing = step * pxPerSecond
            if span / step <= Double(targetCount) && labelSpacing >= labelWidth + minGap {
                return step
            }
        }
        return rulerStepCandidates.last!
    }

    /// 目盛りラベルのX位置を両端で内側にクランプする（#81-3）。
    /// 最初のラベルは左端で切れず（x >= 0）、最後のラベルは右端に収まる（x <= barWidth - labelWidth）。
    static func clampedRulerX(x: Double, barWidth: Double, labelWidth: Double) -> Double {
        guard barWidth > 0, labelWidth > 0 else { return x }
        return min(max(x, 0), max(0, barWidth - labelWidth))
    }

    /// 目盛りの線のX位置（#357）。波形の同じ時刻を指す位置（つまみ・再生位置と同じ `zoomX`）。
    static func rulerTickX(for time: Double, width: Double, window: CropWindow) -> Double {
        zoomX(for: time, width: width, window: window)
    }

    /// 目盛り数字の左端（#357）。
    /// 数字の中心が線（`tickX`）に来るように置き、両端だけ内側へ寄せる。
    static func rulerLabelLeadingX(
        tickX: Double,
        barWidth: Double,
        labelWidth: Double
    ) -> Double {
        clampedRulerX(
            x: tickX - labelWidth / 2,
            barWidth: barWidth,
            labelWidth: labelWidth
        )
    }

    /// 目盛り数字の中心（#357）。線と一致するか（両端の寄せを見るか）の判定に使う。
    static func rulerLabelCenterX(
        tickX: Double,
        barWidth: Double,
        labelWidth: Double
    ) -> Double {
        rulerLabelLeadingX(
            tickX: tickX,
            barWidth: barWidth,
            labelWidth: labelWidth
        ) + labelWidth / 2
    }

    /// 目盛りの時刻一覧（0 から step 刻み、span 以下）
    static func rulerTimes(span: Double, step: Double) -> [Double] {
        guard span > 0, step > 0 else { return [] }
        var times: [Double] = []
        var t = 0.0
        while t <= span + 0.0001 {
            times.append(t)
            t += step
        }
        return times
    }

    /// 窓内の目盛り時刻一覧（**絶対時刻**・step の倍数に揃える・#87）。
    ///
    /// ラベル値が常に「きりの良い」時刻（0, 5, 10…秒の倍数）になり、
    /// 窓のどこを表示していても等間隔に並ぶ。`span` 版（0 基点の相対時刻）と違い、
    /// この関数の戻り値はそのまま `zoomX(for:)`（絶対時刻→座標）に渡せる。
    /// ⚠️ #87 の教訓: 相対時刻を絶対座標変換に渡すと窓が t=0 に無いとき
    /// 全ラベルが左端にクランプされ重なる（単体テストでは捕まらない結合バグ）。
    static func rulerTimes(in window: CropWindow, step: Double) -> [Double] {
        guard window.width > 0, step > 0 else { return [] }
        var times: [Double] = []
        var t = (window.start / step).rounded(.up) * step
        // 浮動小数の丸め誤差で窓の開始を下回らないよう補正
        while t < window.start - 0.0001 {
            t += step
        }
        while t <= window.end + 0.0001 {
            times.append(t)
            t += step
        }
        return times
    }

    // MARK: - サンプルのリサンプル（下段描画用）

    /// 全体サンプル配列から窓の範囲のみをピークホールドでリサンプルする。
    ///
    /// ⚠️ **入力の正規化は反転している（ライブラリ仕様・#83）**:
    /// DSWaveformImage の `WaveformAnalyzer` が返すサンプルは
    /// **1 = 無音（-50dB）、0 = 最大音量**（dB を線形正規化したもの）。
    /// この関数は内部で `1 - x` を施し、**0 = 無音・1 = 最大音量の「レベル値」に変換してから**
    /// ピークホールド（max）を取って返す。生値のままで max を集約すると
    /// 「最も静かな値」が残ってしまい、描画時に正負が逆転する
    /// （#79 空白 → #82 飽和 → #83 反転と3回踏んだ罠。値だけ見ても分からないため
    /// ここに明記する）。
    ///
    /// - Parameters:
    ///   - samples: 全体波形の振幅配列（**反転正規化: 1 = 無音, 0 = 最大音量**）
    ///   - window: 取り出す時間窓
    ///   - sampleDuration: `samples` がカバーする全体の秒数
    ///   - count: 出力バケット数（下段のバー本数に一致させる・#82）
    /// - Returns: 窓の範囲のレベル配列（**0 = 無音, 1 = 最大音量**）。入力が空の場合は空配列
    ///
    /// ピークホールド（平均でなく最大）なのは、変換後のレベル値において
    /// 短いトランジェント（ドラムのアタック等）が平均で潰れないようにするため。
    static func resample(
        _ samples: [Float],
        in window: CropWindow,
        sampleDuration: Double,
        count: Int
    ) -> [Float] {
        guard !samples.isEmpty, sampleDuration > 0, count > 0, window.width > 0 else { return [] }
        let samplesPerSecond = Double(samples.count) / sampleDuration
        var result = [Float](repeating: 0, count: count)
        for i in 0..<count {
            let t0 = window.start + Double(i) / Double(count) * window.width
            let t1 = window.start + Double(i + 1) / Double(count) * window.width
            let index0 = max(0, min(Int(t0 * samplesPerSecond), samples.count))
            let index1 = max(0, min(Int(ceil(t1 * samplesPerSecond)), samples.count))
            guard index1 > index0 else { continue }
            var peakLevel: Float = 0
            for j in index0..<index1 {
                let level = 1 - samples[j]  // 反転正規化 → レベル値（0=無音, 1=最大）
                if level > peakLevel {
                    peakLevel = level
                }
            }
            result[i] = peakLevel
        }
        return result
    }
}
// MARK: - 拡大波形の高さ（#357）

/// 画面の空きを拡大波形に回すときの計算。
///
/// 切り取り画面は `ScrollView` の中に波形と［再生・長さ］を置き、名前と保存は下に固定する。
/// 縦に余るときだけ、［再生・長さ］の下に `bottomGap` を残して、残りを拡大波形へ足す。
enum CropZoomFill {
    /// ［再生・長さ］の行の下に残す余白（pt）
    static let bottomGap: CGFloat = 32
    /// 拡大波形に足す上限（pt）。足したあとの高さは最大 320pt。
    static let maximumExtraHeight: CGFloat = 140

    /// 足す高さを求める。
    ///
    /// - Parameters:
    ///   - viewportHeight: `ScrollView` の見えている高さ
    ///   - contentHeight: いまの中身の高さ（**足した高さを含む**）
    ///   - currentExtraHeight: いま足している高さ
    /// - Returns: 0〜`maximumExtraHeight`。測れていないときは今の値のまま。
    static func extraHeight(
        viewportHeight: CGFloat,
        contentHeight: CGFloat,
        currentExtraHeight: CGFloat
    ) -> CGFloat {
        guard viewportHeight > 0, contentHeight > 0 else { return currentExtraHeight }
        // 中身の高さには足した分が含まれるので、引いて「自然な高さ」に戻す。
        // これで、自分の値で振動しない。
        let naturalHeight = contentHeight - currentExtraHeight
        guard naturalHeight > 0 else { return currentExtraHeight }
        let available = viewportHeight - naturalHeight - bottomGap
        return min(max(available, 0), maximumExtraHeight)
    }
}
