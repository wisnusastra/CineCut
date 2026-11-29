import Accelerate
import AVFoundation
import CoreImage
import Flutter
import Metal
import Photos
import PhotosUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Native AVPlayerLayer PlatformView (Real-Time NLE Live Monitor!)

private final class CineCutPlayerContainerView: UIView {
  let playerLayer = AVPlayerLayer()

  override init(frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = .black
    playerLayer.videoGravity = .resizeAspect
    playerLayer.backgroundColor = UIColor.black.cgColor
    layer.addSublayer(playerLayer)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    playerLayer.frame = bounds
    CATransaction.commit()
  }
}

private final class CineCutPlayerPlatformView: NSObject, FlutterPlatformView {
  private let container = CineCutPlayerContainerView()

  init(player: AVPlayer) {
    super.init()
    container.playerLayer.player = player
  }

  func view() -> UIView { container }
}

private final class CineCutPlayerViewFactory: NSObject, FlutterPlatformViewFactory {
  private let player: AVPlayer

  init(player: AVPlayer) {
    self.player = player
    super.init()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    return CineCutPlayerPlatformView(player: player)
  }
}

// MARK: - Apple "Chase Time" Live Scrubber & Real-Time Playback Manager

private final class CineCutPlayerController {
  let player = AVPlayer()
  private let stateLock = NSLock()
  private var timeObserver: Any?
  private var endObserver: NSObjectProtocol?
  private var isSeekInProgress = false
  private var chaseTime: CMTime = .zero
  private var pendingExactSeek = false
  private var loadGeneration: Int = 0
  private var currentDuration: Double = 0.0
  private var currentFps: Int = 24
  private var activeComposition: AVMutableComposition?
  private var activeVideoComp: AVVideoComposition?
  var onPlayerState: ((Double, Double, Bool) -> Void)?

  init() {
    player.actionAtItemEnd = .pause
    player.automaticallyWaitsToMinimizeStalling = false
    setupObservers()
  }

  deinit {
    if let obs = timeObserver {
      player.removeTimeObserver(obs)
    }
    if let endObs = endObserver {
      NotificationCenter.default.removeObserver(endObs)
    }
  }

  private func setupObservers() {
    let interval = CMTime(value: 1, timescale: 30)
    timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
      guard let self = self else { return }
      let sec = CMTimeGetSeconds(time)
      guard sec.isFinite else { return }
      let playing = self.player.rate != 0
      self.stateLock.lock()
      let dur = self.currentDuration
      self.stateLock.unlock()
      self.onPlayerState?(max(0.0, sec), dur, playing)
    }
    endObserver = NotificationCenter.default.addObserver(
      forName: .AVPlayerItemDidPlayToEndTime,
      object: nil,
      queue: .main
    ) { [weak self] note in
      guard let self = self,
            let item = note.object as? AVPlayerItem,
            item === self.player.currentItem else { return }
      self.player.pause()
      self.stateLock.lock()
      let dur = self.currentDuration
      self.stateLock.unlock()
      self.onPlayerState?(dur, dur, false)
    }
  }

  func load(
    composition: AVMutableComposition,
    videoComp: AVVideoComposition,
    audioMix: AVAudioMix?,
    duration: Double,
    fps: Int,
    seekTo: Double?
  ) {
    let wasPlaying = player.rate != 0
    let prevSec = seekTo ?? CMTimeGetSeconds(player.currentTime())
    let clampedSec = (prevSec.isFinite ? min(max(0.0, prevSec), max(0.0, duration - 0.02)) : 0.0)

    let item = AVPlayerItem(asset: composition)
    item.videoComposition = videoComp
    item.audioMix = audioMix

    loadGeneration += 1
    let myGen = loadGeneration
    isSeekInProgress = false

    stateLock.lock()
    activeComposition = composition
    activeVideoComp = videoComp
    currentDuration = duration
    currentFps = max(24, fps)
    stateLock.unlock()

    player.replaceCurrentItem(with: item)
    let target = CMTime(seconds: clampedSec, preferredTimescale: 600)
    player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
      guard let self = self, myGen == self.loadGeneration else { return }
      if wasPlaying {
        self.player.play()
      }
      self.onPlayerState?(clampedSec, duration, self.player.rate != 0)
    }
  }

  func clear() {
    loadGeneration += 1
    isSeekInProgress = false
    player.pause()
    player.replaceCurrentItem(with: nil)
    stateLock.lock()
    activeComposition = nil
    activeVideoComp = nil
    currentDuration = 0.0
    stateLock.unlock()
    onPlayerState?(0.0, 0.0, false)
  }

  func play(rate: Float = 1.0) {
    guard player.currentItem != nil else { return }
    try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
    try? AVAudioSession.sharedInstance().setActive(true)
    stateLock.lock()
    let dur = currentDuration
    stateLock.unlock()
    let cur = CMTimeGetSeconds(player.currentTime())
    if cur.isFinite && dur > 0.2 && cur >= dur - 0.08 {
      let myGen = loadGeneration
      player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
        guard let self = self, myGen == self.loadGeneration else { return }
        self.player.rate = rate
      }
      onPlayerState?(0.0, dur, true)
    } else {
      player.rate = rate
      onPlayerState?(max(0.0, cur.isFinite ? cur : 0.0), dur, true)
    }
  }

  func pause() {
    player.pause()
    stateLock.lock()
    let dur = currentDuration
    stateLock.unlock()
    let cur = CMTimeGetSeconds(player.currentTime())
    onPlayerState?(max(0.0, cur.isFinite ? cur : 0.0), dur, false)
  }

  func scrub(to seconds: Double, exact: Bool) {
    guard player.currentItem != nil else { return }
    if player.rate != 0 {
      player.pause()
    }
    stateLock.lock()
    let dur = currentDuration
    stateLock.unlock()
    let clamped = min(max(0.0, seconds), max(0.0, dur))
    chaseTime = CMTime(seconds: clamped, preferredTimescale: 600)
    pendingExactSeek = exact
    if !isSeekInProgress {
      trySeekToChaseTime()
    }
  }

  func stepFrame(delta: Int) {
    guard player.currentItem != nil else { return }
    player.pause()
    stateLock.lock()
    let dur = currentDuration
    let fps = currentFps
    stateLock.unlock()
    let cur = CMTimeGetSeconds(player.currentTime())
    let step = Double(delta) / Double(max(24, fps))
    let target = min(max(0.0, (cur.isFinite ? cur : 0.0) + step), max(0.0, dur))
    scrub(to: target, exact: true)
    onPlayerState?(target, dur, false)
  }

  private func trySeekToChaseTime() {
    guard let item = player.currentItem, item.status != .failed else {
      isSeekInProgress = false
      return
    }
    isSeekInProgress = true
    let myGen = loadGeneration
    let target = chaseTime
    let useExact = pendingExactSeek
    let tol = useExact ? CMTime.zero : CMTime(seconds: 0.06, preferredTimescale: 600)
    player.seek(to: target, toleranceBefore: tol, toleranceAfter: tol) { [weak self] _ in
      guard let self = self, myGen == self.loadGeneration else { return }
      self.isSeekInProgress = false
      if CMTimeCompare(target, self.chaseTime) != 0 || (self.pendingExactSeek && !useExact) {
        self.trySeekToChaseTime()
      } else {
        let finalSec = CMTimeGetSeconds(self.chaseTime)
        self.stateLock.lock()
        let dur = self.currentDuration
        self.stateLock.unlock()
        self.onPlayerState?(finalSec.isFinite ? finalSec : 0.0, dur, self.player.rate != 0)
      }
    }
  }

  func snapshotScope(at seconds: Double, context: CIContext) -> [String: Any]? {
    stateLock.lock()
    let comp = activeComposition
    let vComp = activeVideoComp
    let dur = currentDuration
    stateLock.unlock()
    guard let comp = comp, let vComp = vComp else { return nil }
    let gen = AVAssetImageGenerator(asset: comp)
    gen.videoComposition = vComp
    gen.maximumSize = CGSize(width: 160, height: 160)
    gen.requestedTimeToleranceBefore = CMTime(seconds: 0.15, preferredTimescale: 600)
    gen.requestedTimeToleranceAfter = CMTime(seconds: 0.15, preferredTimescale: 600)
    let ts = CMTime(seconds: min(max(0.0, seconds), max(0.0, dur)), preferredTimescale: 600)
    guard let cg = try? gen.copyCGImage(at: ts, actualTime: nil) else { return nil }
    let w = cg.width
    let h = cg.height
    guard w > 4 && h > 4 else { return nil }
    let bytesPerRow = w * 4
    var pixels = [UInt8](repeating: 0, count: h * bytesPerRow)
    guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
          let ctx = CGContext(
            data: &pixels,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
          ) else { return nil }
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

    let bins = 32
    var rBins = [Int](repeating: 0, count: bins)
    var gBins = [Int](repeating: 0, count: bins)
    var bBins = [Int](repeating: 0, count: bins)
    var lBins = [Int](repeating: 0, count: bins)
    var hiCount = 0
    var loCount = 0
    var lumaSum = 0.0
    let total = w * h

    for i in stride(from: 0, to: pixels.count, by: 4) {
      let r = Int(pixels[i])
      let g = Int(pixels[i + 1])
      let b = Int(pixels[i + 2])
      let l = (r * 2126 + g * 7152 + b * 722) / 10000
      rBins[min(bins - 1, r * bins / 256)] += 1
      gBins[min(bins - 1, g * bins / 256)] += 1
      bBins[min(bins - 1, b * bins / 256)] += 1
      lBins[min(bins - 1, l * bins / 256)] += 1
      if l >= 242 { hiCount += 1 }
      if l <= 12 { loCount += 1 }
      lumaSum += Double(l) / 255.0
    }

    func norm(_ arr: [Int]) -> [Double] {
      let peak = max(1, arr.max() ?? 1)
      return arr.map { Double($0) / Double(peak) }
    }

    return [
      "r": norm(rBins),
      "g": norm(gBins),
      "b": norm(bBins),
      "luma": norm(lBins),
      "hiPct": (Double(hiCount) / Double(max(1, total))) * 100.0,
      "loPct": (Double(loCount) / Double(max(1, total))) * 100.0,
      "avgIre": (lumaSum / Double(max(1, total))) * 100.0,
    ]
  }
}

// MARK: - Main AppDelegate (UIScene FlutterImplicitEngineDelegate)

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var channel: FlutterMethodChannel?
  private let mediaPicker = CineCutMediaPicker()
  private let playerController = CineCutPlayerController()
  private var activeExportSession: AVAssetExportSession?
  private var exportProgressTimer: Timer?
  private var renderGeneration: Int = 0
  private var renderCancelled: Bool = false
  private let previewBuildQueue = DispatchQueue(label: "com.cinecut.previewBuild", qos: .userInitiated)
  private var previewBuildGeneration: Int = 0

  private static let sharedCIContext: CIContext = {
    if let device = MTLCreateSystemDefaultDevice() {
      return CIContext(
        mtlDevice: device,
        options: [
          .workingColorSpace: CGColorSpace(name: CGColorSpace.displayP3)
            ?? CGColorSpaceCreateDeviceRGB(),
          .highQualityDownsample: true,
        ]
      )
    }
    return CIContext(options: [.useSoftwareRenderer: false])
  }()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    registerEngineChannel(with: engineBridge.applicationRegistrar)
  }

  private func registerEngineChannel(with registrar: FlutterApplicationRegistrar) {
    // Configure AVAudioSession for playback so audio plays even when iPhone Silent switch is ON!
    try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
    try? AVAudioSession.sharedInstance().setActive(true)
    Self.cleanupOrphanCacheAsync()

    // Register Live AVPlayerLayer PlatformView for real-time NLE monitor!
    let viewFactory = CineCutPlayerViewFactory(player: playerController.player)
    registrar.register(viewFactory, withId: "com.cinecut.ios/player_view")

    let ch = FlutterMethodChannel(
      name: "com.cinecut.ios/engine",
      binaryMessenger: registrar.messenger()
    )
    ch.setMethodCallHandler { [weak self] call, result in
      self?.handleMethodCall(call, result: result)
    }
    channel = ch

    playerController.onPlayerState = { [weak self] time, duration, isPlaying in
      self?.channel?.invokeMethod("playerState", arguments: [
        "time": time,
        "duration": duration,
        "isPlaying": isPlaying,
      ])
    }
  }

  private func topFlutterViewController() -> FlutterViewController? {
    if let vc = window?.rootViewController as? FlutterViewController {
      return vc
    }
    for scene in UIApplication.shared.connectedScenes {
      guard let winScene = scene as? UIWindowScene else { continue }
      for win in winScene.windows {
        if let vc = win.rootViewController as? FlutterViewController {
          return vc
        }
      }
    }
    return nil
  }

  private func topPresenter() -> UIViewController? {
    var top = topFlutterViewController() as UIViewController?
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }

  // MARK: - MethodChannel Router

  private func handleMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "pickVideosFromPhotos":
      let limit = (args["limit"] as? NSNumber)?.intValue ?? 20
      guard let presenter = topPresenter() else {
        result(FlutterError(code: "no_presenter", message: "Tidak dapat membuka pemilih galeri.", details: nil))
        return
      }
      mediaPicker.pickVideos(from: presenter, limit: max(1, min(limit, 30)), result: result)

    case "extractAudioFromVideo":
      guard let videoPath = args["videoPath"] as? String, !videoPath.isEmpty else {
        result(FlutterError(code: "bad_args", message: "Path video kosong.", details: nil))
        return
      }
      extractAudioFromVideo(videoPath: videoPath, result: result)

    case "analyzeMusicTrack":
      guard let audioPath = args["audioPath"] as? String, !audioPath.isEmpty else {
        result(FlutterError(code: "bad_args", message: "Path audio kosong.", details: nil))
        return
      }
      analyzeMusicTrack(audioPath: audioPath, result: result)

    case "prepareAudioForAI":
      guard let audioPath = args["audioPath"] as? String, !audioPath.isEmpty else {
        result(FlutterError(code: "bad_args", message: "Path audio kosong.", details: nil))
        return
      }
      let startSec = (args["startSec"] as? NSNumber)?.doubleValue ?? 0.0
      let maxSec = (args["maxSeconds"] as? NSNumber)?.doubleValue ?? 45.0
      prepareAudioForAI(audioPath: audioPath, startSec: startSec, maxSeconds: maxSec, result: result)

    case "analyzeClip":
      guard let videoPath = args["videoPath"] as? String, !videoPath.isEmpty else {
        result(FlutterError(code: "bad_args", message: "Path video kosong.", details: nil))
        return
      }
      analyzeClip(videoPath: videoPath, result: result)

    // Real-Time NLE Live Preview Controls
    case "updatePreview":
      updateLivePreview(args: args, result: result)

    case "clearPreview":
      previewBuildGeneration += 1
      playerController.clear()
      result(true)

    case "playerPlay":
      let rate = Float((args["rate"] as? NSNumber)?.doubleValue ?? 1.0)
      playerController.play(rate: rate)
      result(true)

    case "playerPause":
      playerController.pause()
      result(true)

    case "playerSeek":
      let sec = (args["seconds"] as? NSNumber)?.doubleValue ?? 0.0
      let exact = (args["exact"] as? Bool) ?? false
      playerController.scrub(to: sec, exact: exact)
      result(true)

    case "playerStepFrame":
      let delta = (args["delta"] as? NSNumber)?.intValue ?? 1
      playerController.stepFrame(delta: delta)
      result(true)

    case "computeLiveScope":
      let sec = (args["seconds"] as? NSNumber)?.doubleValue ?? 0.0
      previewBuildQueue.async { [weak self] in
        guard let self = self else { return }
        let scope = self.playerController.snapshotScope(at: sec, context: Self.sharedCIContext)
        DispatchQueue.main.async {
          result(scope)
        }
      }

    case "renderTimeline":
      playerController.pause()
      renderTimeline(args: args, result: result)

    case "cancelRender":
      renderCancelled = true
      activeExportSession?.cancelExport()
      activeExportSession = nil
      exportProgressTimer?.invalidate()
      exportProgressTimer = nil
      result(true)

    case "saveVideoToPhotos":
      guard let videoPath = args["videoPath"] as? String, !videoPath.isEmpty else {
        result(FlutterError(code: "bad_args", message: "Path video kosong.", details: nil))
        return
      }
      saveVideoToPhotos(videoPath: videoPath, result: result)

    case "listExports":
      listExports(result: result)

    case "deleteFile":
      if let path = args["path"] as? String, !path.isEmpty {
        try? FileManager.default.removeItem(atPath: path)
        // Clean up matching export thumbnail if present
        let url = URL(fileURLWithPath: path)
        let stem = url.deletingPathExtension().lastPathComponent
        let expThumbCache = Self.cachesSubdir("cinecut_thumbs").appendingPathComponent("EXP_\(stem).jpg")
        let expThumbLegacy = Self.docsSubdir("cinecut_thumbs").appendingPathComponent("EXP_\(stem).jpg")
        try? FileManager.default.removeItem(at: expThumbCache)
        try? FileManager.default.removeItem(at: expThumbLegacy)
      }
      result(true)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func docsSubdir(_ name: String, excludeBackup: Bool = false) -> URL {
    let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    var dir = docs.appendingPathComponent(name, isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    if excludeBackup {
      var res = URLResourceValues()
      res.isExcludedFromBackup = true
      try? dir.setResourceValues(res)
    }
    return dir
  }

  private static func cachesSubdir(_ name: String) -> URL {
    let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    let dir = caches.appendingPathComponent(name, isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }

  /// Deterministic 64-bit FNV-1a hex hash (never crashes on Int.min, stable across app launches).
  private static func stableHashHex(_ input: String) -> String {
    var hash: UInt64 = 14695981039346656037
    for byte in input.utf8 {
      hash ^= UInt64(byte)
      hash &*= 1099511628211
    }
    return String(format: "%016llx", hash)
  }

  /// Purges orphaned working media/thumbnails older than 7 days (never touches cinecut_exports).
  private static func cleanupOrphanCacheAsync() {
    DispatchQueue.global(qos: .utility).async {
      let fm = FileManager.default
      let cutoff = Date().addingTimeInterval(-7.0 * 24.0 * 3600.0)
      let dirs = [
        docsSubdir("cinecut_media", excludeBackup: true),
        docsSubdir("cinecut_audio", excludeBackup: true),
        docsSubdir("cinecut_thumbs", excludeBackup: true),
        cachesSubdir("cinecut_thumbs"),
      ]
      for dir in dirs {
        guard let urls = try? fm.contentsOfDirectory(
          at: dir,
          includingPropertiesForKeys: [.contentModificationDateKey],
          options: [.skipsHiddenFiles]
        ) else { continue }
        for u in urls {
          if let mtime = (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate),
             mtime < cutoff {
            try? fm.removeItem(at: u)
          }
        }
      }
    }
  }

  // MARK: - Live Preview Builder (< 40ms in-memory AVComposition swap!)

  private func updateLivePreview(args: [String: Any], result: @escaping FlutterResult) {
    previewBuildGeneration += 1
    let gen = previewBuildGeneration
    let seekTo = (args["seekTo"] as? NSNumber)?.doubleValue

    previewBuildQueue.async { [weak self] in
      guard let self = self else { return }
      guard let built = Self.buildComposition(args: args, isPreview: true) else {
        DispatchQueue.main.async {
          if gen == self.previewBuildGeneration {
            self.playerController.clear()
            result(["duration": 0.0])
          } else {
            result(["stale": true])
          }
        }
        return
      }
      DispatchQueue.main.async {
        guard gen == self.previewBuildGeneration else {
          result(["stale": true])
          return
        }
        self.playerController.load(
          composition: built.composition,
          videoComp: built.videoComposition,
          audioMix: built.audioMix,
          duration: built.totalDuration,
          fps: built.fps,
          seekTo: seekTo
        )
        result([
          "duration": built.totalDuration,
          "width": Int(built.renderSize.width),
          "height": Int(built.renderSize.height),
        ])
      }
    }
  }

  // MARK: - Extract Audio from Reference Video

  private func extractAudioFromVideo(videoPath: String, result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async {
      let srcURL = URL(fileURLWithPath: videoPath)
      let asset = AVURLAsset(url: srcURL)
      guard !asset.tracks(withMediaType: .audio).isEmpty else {
        DispatchQueue.main.async {
          result(FlutterError(code: "no_audio", message: "Video referensi tidak memiliki track audio.", details: nil))
        }
        return
      }
      let outDir = Self.docsSubdir("cinecut_audio", excludeBackup: true)
      let fileName = "AUDIO_\(Int(Date().timeIntervalSince1970))_\(Int.random(in: 100...999)).m4a"
      let outURL = outDir.appendingPathComponent(fileName)
      try? FileManager.default.removeItem(at: outURL)

      guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
        DispatchQueue.main.async {
          result(FlutterError(code: "export_init", message: "Gagal inisialisasi ekstraktor audio.", details: nil))
        }
        return
      }
      exporter.outputURL = outURL
      exporter.outputFileType = .m4a
      exporter.exportAsynchronously {
        DispatchQueue.main.async {
          if exporter.status == .completed {
            result(outURL.path)
          } else {
            result(FlutterError(
              code: "extract_failed",
              message: exporter.error?.localizedDescription ?? "Gagal mengekstrak audio dari video.",
              details: nil
            ))
          }
        }
      }
    }
  }

  // MARK: - On-Device Audio DSP Engine (Accelerate / vDSP)

  private func analyzeMusicTrack(audioPath: String, result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async {
      let url = URL(fileURLWithPath: audioPath)
      let asset = AVURLAsset(url: url)
      let duration = max(0.1, CMTimeGetSeconds(asset.duration))
      guard let audioTrack = asset.tracks(withMediaType: .audio).first else {
        DispatchQueue.main.async {
          result(FlutterError(code: "no_audio", message: "File audio tidak terbaca.", details: nil))
        }
        return
      }

      let sampleRate: Double = 16_000.0
      let maxSamples = Int(sampleRate * min(duration, 240.0))
      var samples = [Float]()
      samples.reserveCapacity(min(maxSamples, 16_000 * 60))

      do {
        let reader = try AVAssetReader(asset: asset)
        let settings: [String: Any] = [
          AVFormatIDKey: kAudioFormatLinearPCM,
          AVSampleRateKey: sampleRate,
          AVNumberOfChannelsKey: 1,
          AVLinearPCMBitDepthKey: 32,
          AVLinearPCMIsFloatKey: true,
          AVLinearPCMIsBigEndianKey: false,
          AVLinearPCMIsNonInterleaved: false,
        ]
        let output = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: settings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else {
          throw NSError(domain: "CineCut", code: 1, userInfo: [NSLocalizedDescriptionKey: "Tidak dapat membaca stream PCM audio."])
        }
        reader.add(output)
        reader.startReading()

        while reader.status == .reading && samples.count < maxSamples {
          guard let sb = output.copyNextSampleBuffer() else { break }
          guard let block = CMSampleBufferGetDataBuffer(sb) else { continue }
          var length = 0
          var dataPtr: UnsafeMutablePointer<Int8>?
          if CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &dataPtr) == kCMBlockBufferNoErr,
             let ptr = dataPtr, length > 0 {
            let floatCount = length / MemoryLayout<Float>.size
            let remaining = maxSamples - samples.count
            let countToCopy = min(floatCount, remaining)
            ptr.withMemoryRebound(to: Float.self, capacity: floatCount) { fPtr in
              samples.append(contentsOf: UnsafeBufferPointer(start: fPtr, count: countToCopy))
            }
          }
        }
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(code: "dsp_failed", message: error.localizedDescription, details: nil))
        }
        return
      }

      guard samples.count > 1600 else {
        DispatchQueue.main.async {
          result(FlutterError(code: "audio_short", message: "Durasi audio terlalu pendek untuk dianalisis.", details: nil))
        }
        return
      }

      let binCount = 64
      let binSize = max(1, samples.count / binCount)
      var waveform = [Double]()
      waveform.reserveCapacity(binCount)
      var maxWave: Float = 0.0001
      var rawBins = [Float](repeating: 0, count: binCount)
      for i in 0..<binCount {
        let start = i * binSize
        let end = min(samples.count, start + binSize)
        guard end > start else { continue }
        var peak: Float = 0
        samples.withUnsafeBufferPointer { buf in
          vDSP_maxmgv(buf.baseAddress! + start, 1, &peak, vDSP_Length(end - start))
        }
        rawBins[i] = peak
        if peak > maxWave { maxWave = peak }
      }
      for b in rawBins {
        waveform.append(Double(min(1.0, max(0.06, b / maxWave))))
      }

      let hopSize = 800
      let frameCount = max(1, samples.count / hopSize)
      var energy = [Float](repeating: 0, count: frameCount)
      var maxEnergy: Float = 0.0001
      for i in 0..<frameCount {
        let start = i * hopSize
        let count = min(hopSize, samples.count - start)
        var rms: Float = 0
        samples.withUnsafeBufferPointer { buf in
          vDSP_rmsqv(buf.baseAddress! + start, 1, &rms, vDSP_Length(count))
        }
        energy[i] = rms
        if rms > maxEnergy { maxEnergy = rms }
      }
      for i in 0..<frameCount { energy[i] /= maxEnergy }

      var onset = [Float](repeating: 0, count: frameCount)
      for i in 1..<frameCount {
        onset[i] = max(0, energy[i] - energy[i - 1])
      }

      let envRate = sampleRate / Double(hopSize)
      let minLag = max(4, Int(round(envRate * 60.0 / 172.0)))
      let maxLag = min(frameCount / 3, Int(round(envRate * 60.0 / 68.0)))
      var bestLag = 10
      var bestScore: Float = -1
      if maxLag > minLag {
        for lag in minLag...maxLag {
          var sum: Float = 0
          let limit = frameCount - lag
          for i in 0..<limit {
            sum += onset[i] * onset[i + lag]
          }
          let candBpm = 60.0 * envRate / Double(lag)
          let prior: Float = (candBpm >= 84 && candBpm <= 142) ? 1.15 : 0.95
          let score = (sum / Float(max(1, limit))) * prior
          if score > bestScore {
            bestScore = score
            bestLag = lag
          }
        }
      }
      var bpm = (60.0 * envRate) / Double(max(1, bestLag))
      bpm = min(max(bpm, 68.0), 172.0)
      let beatInterval = 60.0 / bpm

      let analyzedDuration = min(duration, Double(samples.count) / sampleRate)

      var bestPhase = 0.0
      var bestPhaseScore: Float = -1
      let phaseSteps = 12
      for p in 0..<phaseSteps {
        let offset = (Double(p) / Double(phaseSteps)) * beatInterval
        var score: Float = 0
        var t = offset
        while t < analyzedDuration {
          let idx = min(frameCount - 1, max(0, Int(round(t * envRate))))
          score += onset[idx] + energy[idx] * 0.25
          t += beatInterval
        }
        if score > bestPhaseScore {
          bestPhaseScore = score
          bestPhase = offset
        }
      }

      var beats = [Double]()
      var t = bestPhase
      while t < duration - 0.05 {
        if t < analyzedDuration {
          let centerIdx = min(frameCount - 1, max(0, Int(round(t * envRate))))
          var peakIdx = centerIdx
          let lo = max(0, centerIdx - 1)
          let hi = min(frameCount - 1, centerIdx + 1)
          for j in lo...hi {
            if onset[j] > onset[peakIdx] { peakIdx = j }
          }
          beats.append((Double(peakIdx) / envRate * 100.0).rounded() / 100.0)
        } else {
          // Extrapolate beat grid cleanly past 240s so beats never pile up at the buffer edge
          beats.append((t * 100.0).rounded() / 100.0)
        }
        t += beatInterval
      }

      let smoothWin = max(4, Int(round(1.5 * envRate)))
      var dropSec = min(duration * 0.35, 10.0)
      var bestJump: Float = -1
      let searchStart = max(smoothWin, Int(Double(frameCount) * 0.14))
      let searchEnd = min(frameCount - smoothWin - 1, Int(Double(frameCount) * 0.78))
      if searchEnd > searchStart {
        for i in searchStart..<searchEnd {
          var beforeSum: Float = 0
          var afterSum: Float = 0
          for k in 1...smoothWin {
            beforeSum += energy[i - k]
            afterSum += energy[i + k]
          }
          let jump = (afterSum - beforeSum) / Float(smoothWin) + energy[i] * 0.35
          if jump > bestJump {
            bestJump = jump
            dropSec = Double(i) / envRate
          }
        }
      }
      if let nearest = beats.min(by: { abs($0 - dropSec) < abs($1 - dropSec) }) {
        dropSec = nearest
      }

      let introEnd = min(duration * 0.25, max(1.0, min(dropSec * 0.45, 6.0)))
      let buildEnd = min(duration * 0.65, max(introEnd + 0.5, dropSec))
      let dropEnd = min(duration * 0.90, max(buildEnd + 0.8, duration * 0.82))

      func avgEnergy(from s: Double, to e: Double) -> Double {
        let i0 = max(0, min(frameCount - 1, Int(s * envRate)))
        let i1 = max(i0 + 1, min(frameCount, Int(e * envRate)))
        var sum: Float = 0
        for i in i0..<i1 { sum += energy[i] }
        return Double(sum / Float(max(1, i1 - i0)))
      }

      let sections: [[String: Any]] = [
        ["label": "Intro", "start": 0.0, "end": introEnd, "energy": avgEnergy(from: 0.0, to: introEnd)],
        ["label": "Build-Up", "start": introEnd, "end": buildEnd, "energy": avgEnergy(from: introEnd, to: buildEnd)],
        ["label": "Drop / Peak", "start": buildEnd, "end": dropEnd, "energy": avgEnergy(from: buildEnd, to: dropEnd)],
        ["label": "Outro", "start": dropEnd, "end": duration, "energy": avgEnergy(from: dropEnd, to: duration)],
      ]

      let globalAvg = avgEnergy(from: 0.0, to: duration)
      let paceProfile: String
      if bpm < 96 && globalAvg < 0.52 {
        paceProfile = "chill_lofi"
      } else if bpm >= 122 && (bestJump > 0.28 || globalAvg >= 0.55) {
        paceProfile = "high_energy_drop"
      } else if bpm >= 112 {
        paceProfile = "dynamic_upbeat"
      } else {
        paceProfile = "mid_cinematic"
      }

      var energyCurve = [Double]()
      let eBins = 40
      let eStep = max(1, frameCount / eBins)
      for i in 0..<eBins {
        let a = i * eStep
        let b = min(frameCount, a + eStep)
        guard b > a else { continue }
        var sum: Float = 0
        for k in a..<b { sum += energy[k] }
        energyCurve.append(Double(sum / Float(b - a)))
      }

      DispatchQueue.main.async {
        result([
          "duration": duration,
          "bpm": (bpm * 10.0).rounded() / 10.0,
          "beats": beats,
          "dropSec": (dropSec * 100.0).rounded() / 100.0,
          "waveform": waveform,
          "energyCurve": energyCurve,
          "avgEnergy": globalAvg,
          "paceProfile": paceProfile,
          "sections": sections,
        ])
      }
    }
  }

  // MARK: - Prepare Compact Audio Snippet for Gemini Audio API

  private func prepareAudioForAI(
    audioPath: String,
    startSec: Double,
    maxSeconds: Double,
    result: @escaping FlutterResult
  ) {
    DispatchQueue.global(qos: .userInitiated).async {
      let srcURL = URL(fileURLWithPath: audioPath)
      let asset = AVURLAsset(url: srcURL)
      let total = CMTimeGetSeconds(asset.duration)
      let clampedStart = min(max(0.0, startSec), max(0.0, total - 1.0))
      let clipDur = min(max(1.0, maxSeconds), max(1.0, total - clampedStart))

      if clampedStart < 0.2 && total <= maxSeconds + 2.0,
         let raw = try? Data(contentsOf: srcURL),
         raw.count <= 1_800_000 {
        let ext = srcURL.pathExtension.lowercased()
        let mime: String
        switch ext {
        case "mp3": mime = "audio/mp3"
        case "wav": mime = "audio/wav"
        case "aac": mime = "audio/aac"
        default: mime = "audio/mp4"
        }
        DispatchQueue.main.async {
          result(["base64": raw.base64EncodedString(), "mimeType": mime, "duration": total])
        }
        return
      }

      let outURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("cinecut_ai_audio_\(UUID().uuidString).m4a")
      try? FileManager.default.removeItem(at: outURL)

      guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
        DispatchQueue.main.async {
          result(FlutterError(code: "audio_prep", message: "Gagal memotong audio untuk AI.", details: nil))
        }
        return
      }
      exporter.outputURL = outURL
      exporter.outputFileType = .m4a
      exporter.timeRange = CMTimeRange(
        start: CMTime(seconds: clampedStart, preferredTimescale: 600),
        duration: CMTime(seconds: clipDur, preferredTimescale: 600)
      )
      exporter.exportAsynchronously {
        defer { try? FileManager.default.removeItem(at: outURL) }
        if exporter.status == .completed, let data = try? Data(contentsOf: outURL) {
          DispatchQueue.main.async {
            result(["base64": data.base64EncodedString(), "mimeType": "audio/mp4", "duration": clipDur])
          }
        } else {
          DispatchQueue.main.async {
            result(FlutterError(code: "audio_prep", message: exporter.error?.localizedDescription ?? "Gagal menyiapkan audio AI.", details: nil))
          }
        }
      }
    }
  }

  // MARK: - On-Device Clip Analyzer + 6-Frame NLE Filmstrip Generator

  private func analyzeClip(videoPath: String, result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async {
      let url = URL(fileURLWithPath: videoPath)
      let asset = AVURLAsset(url: url)
      let duration = max(0.1, CMTimeGetSeconds(asset.duration))
      guard let vTrack = asset.tracks(withMediaType: .video).first else {
        DispatchQueue.main.async {
          result(FlutterError(code: "no_video", message: "File tidak berisi track video.", details: nil))
        }
        return
      }

      let rawSize = vTrack.naturalSize
      let t = vTrack.preferredTransform
      let transformed = rawSize.applying(t)
      let width = abs(transformed.width)
      let height = abs(transformed.height)
      let fps = Double(vTrack.nominalFrameRate > 0 ? vTrack.nominalFrameRate : 30.0)
      let hasAudio = !asset.tracks(withMediaType: .audio).isEmpty

      var audioRms: Double = 0.0
      if let aTrack = asset.tracks(withMediaType: .audio).first,
         let reader = try? AVAssetReader(asset: asset) {
        let out = AVAssetReaderTrackOutput(
          track: aTrack,
          outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
          ]
        )
        if reader.canAdd(out) {
          reader.add(out)
          reader.timeRange = CMTimeRange(
            start: .zero,
            duration: CMTime(seconds: min(duration, 15.0), preferredTimescale: 600)
          )
          reader.startReading()
          var sqSum: Double = 0
          var totalN: Int = 0
          while reader.status == .reading && totalN < 240_000 {
            guard let sb = out.copyNextSampleBuffer() else { break }
            guard let block = CMSampleBufferGetDataBuffer(sb) else { continue }
            var len = 0
            var ptr: UnsafeMutablePointer<Int8>?
            if CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &len, dataPointerOut: &ptr) == kCMBlockBufferNoErr,
               let p = ptr, len > 0 {
              let n = len / MemoryLayout<Float>.size
              p.withMemoryRebound(to: Float.self, capacity: n) { fp in
                var rms: Float = 0
                vDSP_rmsqv(fp, 1, &rms, vDSP_Length(n))
                sqSum += Double(rms * rms) * Double(n)
                totalN += n
              }
            }
          }
          if totalN > 0 {
            audioRms = sqrt(sqSum / Double(totalN))
          }
        }
      }
      let hasDialogue = hasAudio && audioRms > 0.032

      // Generate 6 filmstrip thumbnails (180px) for Premiere/CapCut NLE track + 3 keyframes for AI
      let gen = AVAssetImageGenerator(asset: asset)
      gen.appliesPreferredTrackTransform = true
      gen.maximumSize = CGSize(width: 220, height: 220)
      gen.requestedTimeToleranceBefore = CMTime(seconds: 0.25, preferredTimescale: 600)
      gen.requestedTimeToleranceAfter = CMTime(seconds: 0.25, preferredTimescale: 600)

      let stripFracs = [0.08, 0.25, 0.42, 0.58, 0.75, 0.92]
      var ciFrames = [CIImage]()
      var keyframesBase64 = [String]()
      var filmstripPaths = [String]()
      var thumbPath = ""

      let thumbDir = Self.cachesSubdir("cinecut_thumbs")
      let hash = Self.stableHashHex(videoPath)

      for (idx, frac) in stripFracs.enumerated() {
        let ts = CMTime(seconds: min(max(0.0, duration * frac), max(0.0, duration - 0.05)), preferredTimescale: 600)
        if let cg = try? gen.copyCGImage(at: ts, actualTime: nil) {
          let stripURL = thumbDir.appendingPathComponent("FS_\(hash)_\(idx).jpg")
          if let jpg = UIImage(cgImage: cg).jpegData(compressionQuality: 0.62) {
            try? jpg.write(to: stripURL, options: .atomic)
            filmstripPaths.append(stripURL.path)
            if idx == 2 || thumbPath.isEmpty {
              thumbPath = stripURL.path
            }
            if idx == 1 || idx == 3 || idx == 4 {
              ciFrames.append(CIImage(cgImage: cg))
              keyframesBase64.append(jpg.base64EncodedString())
            }
          }
        }
      }

      var brightness = 0.5
      var sharpness = 0.5
      var motionScore = 0.35

      if !ciFrames.isEmpty {
        let mid = ciFrames[ciFrames.count / 2]
        brightness = Self.averageLuma(of: mid)
        let edges = mid.applyingFilter("CIEdges", parameters: [kCIInputIntensityKey: 2.0])
        sharpness = min(1.0, Self.averageLuma(of: edges) * 3.2)
      }
      if ciFrames.count >= 2 {
        var diffTotal = 0.0
        var pairs = 0
        for i in 0..<(ciFrames.count - 1) {
          let a = ciFrames[i]
          let b = ciFrames[i + 1]
          let ext = a.extent.intersection(b.extent)
          if !ext.isEmpty {
            let diff = a.cropped(to: ext).applyingFilter(
              "CIDifferenceBlendMode",
              parameters: [kCIInputBackgroundImageKey: b.cropped(to: ext)]
            )
            diffTotal += Self.averageLuma(of: diff)
            pairs += 1
          }
        }
        if pairs > 0 {
          motionScore = min(1.0, (diffTotal / Double(pairs)) * 4.5)
        }
      }

      let bestStart: Double = duration > 3.2 ? min(duration * 0.12, 1.2) : 0.0
      let bestEnd: Double = duration > 3.2 ? max(bestStart + 1.5, duration * 0.88) : duration

      DispatchQueue.main.async {
        result([
          "path": videoPath,
          "duration": (duration * 100.0).rounded() / 100.0,
          "width": Int(width),
          "height": Int(height),
          "fps": (fps * 10.0).rounded() / 10.0,
          "isPortrait": height >= width,
          "hasAudio": hasAudio,
          "hasDialogue": hasDialogue,
          "audioRms": audioRms,
          "brightness": brightness,
          "sharpness": sharpness,
          "motionScore": motionScore,
          "bestStartSec": (bestStart * 100.0).rounded() / 100.0,
          "bestEndSec": (bestEnd * 100.0).rounded() / 100.0,
          "thumbPath": thumbPath,
          "filmstripPaths": filmstripPaths,
          "keyframesBase64": keyframesBase64,
        ])
      }
    }
  }

  private static func averageLuma(of image: CIImage) -> Double {
    let ext = image.extent
    guard ext.width > 1 && ext.height > 1 else { return 0.5 }
    guard let filter = CIFilter(
      name: "CIAreaAverage",
      parameters: [
        kCIInputImageKey: image,
        kCIInputExtentKey: CIVector(cgRect: ext),
      ]
    ), let out = filter.outputImage else { return 0.5 }

    var bitmap = [UInt8](repeating: 0, count: 4)
    sharedCIContext.render(
      out,
      toBitmap: &bitmap,
      rowBytes: 4,
      bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
      format: .RGBA8,
      colorSpace: CGColorSpaceCreateDeviceRGB()
    )
    let r = Double(bitmap[0]) / 255.0
    let g = Double(bitmap[1]) / 255.0
    let b = Double(bitmap[2]) / 255.0
    return 0.2126 * r + 0.7152 * g + 0.0722 * b
  }

  // MARK: - Procedural Offline Cinema SFX Synthesizer

  private static func ensureCinemaSfxFiles() -> (riser: URL?, whoosh: URL?) {
    let dir = docsSubdir("cinecut_sfx")
    let riserURL = dir.appendingPathComponent("cine_riser.wav")
    let whooshURL = dir.appendingPathComponent("cine_whoosh.wav")

    if !FileManager.default.fileExists(atPath: riserURL.path) {
      let sr = 44_100
      let dur = 1.6
      let count = Int(Double(sr) * dur)
      var samples = [Int16](repeating: 0, count: count)
      var phase = 0.0
      for i in 0..<count {
        let t = Double(i) / Double(count)
        let freq = 48.0 + 82.0 * (t * t)
        phase += 2.0 * Double.pi * freq / Double(sr)
        let env = pow(t, 1.8) * (t > 0.92 ? max(0.0, (1.0 - t) / 0.08) : 1.0)
        let tone = sin(phase) * 0.65 + sin(phase * 2.0) * 0.15
        let val = max(-1.0, min(1.0, tone * env * 0.55))
        samples[i] = Int16(val * 32760.0)
      }
      writeMonoWav(samples: samples, sampleRate: sr, to: riserURL)
    }

    if !FileManager.default.fileExists(atPath: whooshURL.path) {
      let sr = 44_100
      let dur = 0.55
      let count = Int(Double(sr) * dur)
      var samples = [Int16](repeating: 0, count: count)
      var lp = 0.0
      for i in 0..<count {
        let t = Double(i) / Double(count)
        let env = sin(Double.pi * t)
        let noise = Double.random(in: -1.0...1.0)
        let cutoff = 0.04 + 0.18 * env
        lp += cutoff * (noise - lp)
        let val = max(-1.0, min(1.0, lp * env * 0.55))
        samples[i] = Int16(val * 32760.0)
      }
      writeMonoWav(samples: samples, sampleRate: sr, to: whooshURL)
    }

    return (
      FileManager.default.fileExists(atPath: riserURL.path) ? riserURL : nil,
      FileManager.default.fileExists(atPath: whooshURL.path) ? whooshURL : nil
    )
  }

  private static func writeMonoWav(samples: [Int16], sampleRate: Int, to url: URL) {
    let dataSize = samples.count * 2
    var data = Data()
    func appendU32(_ v: UInt32) {
      var le = v.littleEndian
      withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }
    func appendU16(_ v: UInt16) {
      var le = v.littleEndian
      withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }
    data.append(contentsOf: "RIFF".utf8)
    appendU32(UInt32(36 + dataSize))
    data.append(contentsOf: "WAVE".utf8)
    data.append(contentsOf: "fmt ".utf8)
    appendU32(16)
    appendU16(1)
    appendU16(1)
    appendU32(UInt32(sampleRate))
    appendU32(UInt32(sampleRate * 2))
    appendU16(2)
    appendU16(16)
    data.append(contentsOf: "data".utf8)
    appendU32(UInt32(dataSize))
    samples.withUnsafeBufferPointer { buf in
      data.append(UnsafeBufferPointer(
        start: UnsafeRawPointer(buf.baseAddress!).assumingMemoryBound(to: UInt8.self),
        count: dataSize
      ))
    }
    try? data.write(to: url, options: .atomic)
  }

  // MARK: - Unified Premiere Pro × DaVinci Resolve GPU Composition Builder

  private struct SegmentMeta {
    let path: String
    let srcStart: Double
    let srcEnd: Double
    let timelineStart: Double
    let timelineEnd: Double
    let orientation: CGImagePropertyOrientation
    let transition: String
    let transitionDuration: Double
    let isDropCue: Bool
    // Premiere Pro Transform
    let scale: Double
    let rotationDeg: Double
    let flipH: Bool
    // DaVinci Resolve Primary Color + Lift / Gamma / Gain + Look
    let exposure: Double
    let contrast: Double
    let saturation: Double
    let temperature: Double
    let tint: Double
    let highlights: Double
    let shadows: Double
    let lift: Double
    let gamma: Double
    let gain: Double
    let sharpen: Double
    let lutPreset: String
  }

  private struct BuiltComposition {
    let composition: AVMutableComposition
    let videoComposition: AVMutableVideoComposition
    let audioMix: AVAudioMix?
    let totalDuration: Double
    let renderSize: CGSize
    let fps: Int
  }

  /// Full 8-orientation mapping including mirrored front-camera / reflected transforms.
  private static func cgOrientation(from transform: CGAffineTransform) -> CGImagePropertyOrientation {
    let det = transform.a * transform.d - transform.b * transform.c
    let angle = atan2(transform.b, transform.a)
    if det < 0 {
      if abs(angle - .pi / 2.0) < 0.35 { return .rightMirrored }
      if abs(angle + .pi / 2.0) < 0.35 { return .leftMirrored }
      if abs(angle) > 2.5 { return .upMirrored }
      return .downMirrored
    }
    if abs(angle - .pi / 2.0) < 0.35 { return .right }
    if abs(angle + .pi / 2.0) < 0.35 { return .left }
    if abs(angle) > 2.5 { return .down }
    return .up
  }

  private static func applyDaVinciLook(_ preset: String, to input: CIImage) -> CIImage {
    switch preset {
    case "teal_orange":
      return input
        .applyingFilter("CITemperatureAndTint", parameters: [
          "inputNeutral": CIVector(x: 6500, y: 0),
          "inputTargetNeutral": CIVector(x: 7150, y: -6),
        ])
        .applyingFilter("CIColorMatrix", parameters: [
          "inputRVector": CIVector(x: 1.04, y: 0.02, z: -0.02, w: 0),
          "inputGVector": CIVector(x: -0.01, y: 1.01, z: 0.02, w: 0),
          "inputBVector": CIVector(x: -0.03, y: 0.05, z: 1.04, w: 0),
          "inputBiasVector": CIVector(x: -0.015, y: 0.008, z: 0.022, w: 0),
        ])
    case "blue_hour":
      return input
        .applyingFilter("CITemperatureAndTint", parameters: [
          "inputNeutral": CIVector(x: 6500, y: 0),
          "inputTargetNeutral": CIVector(x: 8200, y: 6),
        ])
        .applyingFilter("CIColorMatrix", parameters: [
          "inputRVector": CIVector(x: 0.94, y: 0.0, z: 0.0, w: 0),
          "inputGVector": CIVector(x: 0.0, y: 0.99, z: 0.02, w: 0),
          "inputBVector": CIVector(x: 0.0, y: 0.04, z: 1.10, w: 0),
          "inputBiasVector": CIVector(x: -0.02, y: 0.005, z: 0.035, w: 0),
        ])
    case "metro_teal":
      return input
        .applyingFilter("CITemperatureAndTint", parameters: [
          "inputNeutral": CIVector(x: 6500, y: 0),
          "inputTargetNeutral": CIVector(x: 7800, y: -16),
        ])
        .applyingFilter("CIColorControls", parameters: [
          kCIInputContrastKey: 1.08,
          kCIInputSaturationKey: 1.06,
        ])
    case "kodak_2383":
      return input
        .applyingFilter("CIColorMatrix", parameters: [
          "inputRVector": CIVector(x: 1.06, y: 0.02, z: -0.03, w: 0),
          "inputGVector": CIVector(x: 0.01, y: 1.00, z: -0.01, w: 0),
          "inputBVector": CIVector(x: -0.03, y: 0.02, z: 0.96, w: 0),
          "inputBiasVector": CIVector(x: -0.01, y: -0.005, z: 0.015, w: 0),
        ])
        .applyingFilter("CIColorControls", parameters: [kCIInputContrastKey: 1.10])
    case "fuji_chrome":
      return input
        .applyingFilter("CIColorMatrix", parameters: [
          "inputRVector": CIVector(x: 0.98, y: 0.01, z: 0.0, w: 0),
          "inputGVector": CIVector(x: 0.0, y: 1.03, z: 0.01, w: 0),
          "inputBVector": CIVector(x: 0.0, y: 0.02, z: 1.04, w: 0),
        ])
        .applyingFilter("CIColorControls", parameters: [
          kCIInputContrastKey: 1.05,
          kCIInputSaturationKey: 0.90,
        ])
    case "noir_bw":
      return input
        .applyingFilter("CIColorControls", parameters: [
          kCIInputSaturationKey: 0.0,
          kCIInputContrastKey: 1.22,
        ])
    case "vintage_warm":
      return input
        .applyingFilter("CITemperatureAndTint", parameters: [
          "inputNeutral": CIVector(x: 6500, y: 0),
          "inputTargetNeutral": CIVector(x: 5600, y: 8),
        ])
        .applyingFilter("CIColorControls", parameters: [
          kCIInputContrastKey: 0.96,
          kCIInputSaturationKey: 0.92,
        ])
    default:
      return input
    }
  }

  private static func renderTitleOverlay(
    size: CGSize,
    title: String,
    subtitle: String,
    style: String
  ) -> CIImage? {
    let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
    let cleanSub = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
    guard style != "none", (!cleanTitle.isEmpty || !cleanSub.isEmpty) else { return nil }

    let drawOnMain: () -> UIImage = {
      let format = UIGraphicsImageRendererFormat()
      format.scale = 1.0
      format.opaque = false
      let renderer = UIGraphicsImageRenderer(size: size, format: format)
      return renderer.image { ctx in
        let rect = CGRect(origin: .zero, size: size)
        ctx.cgContext.clear(rect)

        let shortSide = min(size.width, size.height)
        let isLowerThird = (style == "lower_third")
        let titleSize = max(22.0, shortSide * (isLowerThird ? 0.044 : (style == "a24" ? 0.068 : 0.056)))
        let subSize = max(12.0, shortSide * (isLowerThird ? 0.020 : 0.022))

        let titleFont: UIFont
        let subFont: UIFont
        let titleColor: UIColor
        let subColor: UIColor
        let kern: CGFloat

        switch style {
        case "a24":
          titleFont = UIFont(name: "Georgia-Bold", size: titleSize)
            ?? UIFont.systemFont(ofSize: titleSize, weight: .bold)
          subFont = UIFont.monospacedSystemFont(ofSize: subSize, weight: .medium)
          titleColor = UIColor(white: 0.98, alpha: 0.96)
          subColor = UIColor(red: 0.90, green: 0.66, blue: 0.23, alpha: 0.94)
          kern = titleSize * 0.14
        case "neon":
          titleFont = UIFont.systemFont(ofSize: titleSize, weight: .heavy)
          subFont = UIFont.monospacedSystemFont(ofSize: subSize, weight: .semibold)
          titleColor = UIColor(red: 0.96, green: 0.80, blue: 0.34, alpha: 0.98)
          subColor = UIColor(red: 0.56, green: 0.92, blue: 0.94, alpha: 0.92)
          kern = titleSize * 0.08
        case "slate", "lower_third":
          titleFont = UIFont.systemFont(ofSize: titleSize, weight: .bold)
          subFont = UIFont.monospacedSystemFont(ofSize: subSize, weight: .medium)
          titleColor = UIColor(white: 0.98, alpha: 0.96)
          subColor = UIColor(red: 0.90, green: 0.66, blue: 0.23, alpha: 0.92)
          kern = titleSize * 0.08
        default:
          titleFont = UIFont.systemFont(ofSize: titleSize * 0.9, weight: .light)
          subFont = UIFont.monospacedSystemFont(ofSize: subSize, weight: .medium)
          titleColor = UIColor(white: 0.98, alpha: 0.96)
          subColor = UIColor(white: 0.84, alpha: 0.86)
          kern = titleSize * 0.18
        }

        let para = NSMutableParagraphStyle()
        para.alignment = isLowerThird ? .left : .center
        para.lineBreakMode = .byWordWrapping

        let shadow = NSShadow()
        shadow.shadowColor = UIColor.black.withAlphaComponent(0.75)
        shadow.shadowBlurRadius = 14
        shadow.shadowOffset = CGSize(width: 0, height: 3)

        if isLowerThird {
          let x = size.width * 0.08
          let y = size.height * 0.78
          let textX = x + max(16, shortSide * 0.025)
          let boxW = size.width - textX - size.width * 0.08
          var titleBottom = y
          if !cleanTitle.isEmpty {
            let attr = NSAttributedString(string: cleanTitle.uppercased(), attributes: [
              .font: titleFont, .foregroundColor: titleColor, .paragraphStyle: para, .kern: kern, .shadow: shadow,
            ])
            let h = attr.boundingRect(
              with: CGSize(width: boxW, height: size.height * 0.16),
              options: [.usesLineFragmentOrigin, .usesFontLeading],
              context: nil
            ).height
            attr.draw(in: CGRect(x: textX, y: y, width: boxW, height: h + 4))
            titleBottom = y + h + 4
          }
          var totalBlockH = max(titleSize * 1.4, titleBottom - y)
          if !cleanSub.isEmpty {
            let subY = cleanTitle.isEmpty ? y : (titleBottom + subSize * 0.25)
            NSAttributedString(string: cleanSub.uppercased(), attributes: [
              .font: subFont, .foregroundColor: subColor, .paragraphStyle: para, .kern: subSize * 0.16, .shadow: shadow,
            ]).draw(in: CGRect(x: textX, y: subY, width: boxW, height: subSize * 1.8))
            totalBlockH = (subY + subSize * 1.4) - y
          }
          UIColor(red: 0.90, green: 0.66, blue: 0.23, alpha: 0.95).setFill()
          UIBezierPath(roundedRect: CGRect(x: x, y: y, width: max(5, shortSide * 0.008), height: totalBlockH), cornerRadius: 3).fill()
          return
        }

        let marginX = size.width * 0.10
        let boxW = size.width - marginX * 2.0
        let centerY = size.height * 0.46
        var subTop = centerY

        if !cleanTitle.isEmpty {
          let attr = NSAttributedString(string: cleanTitle.uppercased(), attributes: [
            .font: titleFont, .foregroundColor: titleColor, .paragraphStyle: para, .kern: kern, .shadow: shadow,
          ])
          let h = attr.boundingRect(
            with: CGSize(width: boxW, height: size.height * 0.34),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
          ).height
          let drawTop = centerY - h * 0.5
          attr.draw(in: CGRect(x: marginX, y: drawTop, width: boxW, height: h + 8))
          subTop = drawTop + h + titleSize * 0.28
        }

        if !cleanSub.isEmpty {
          NSAttributedString(string: cleanSub.uppercased(), attributes: [
            .font: subFont, .foregroundColor: subColor, .paragraphStyle: para, .kern: subSize * 0.22, .shadow: shadow,
          ]).draw(in: CGRect(x: marginX, y: subTop, width: boxW, height: subSize * 2.5))
        }
      }
    }

    let uiImage: UIImage
    if Thread.isMainThread {
      uiImage = drawOnMain()
    } else {
      uiImage = DispatchQueue.main.sync(execute: drawOnMain)
    }
    return CIImage(image: uiImage)
  }

  /// Shared GPU frame processor used for both live frames and cross-dissolve boundary frames.
  private static func processClipFrame(
    _ rawImage: CIImage,
    seg: SegmentMeta,
    applyOrientation: Bool,
    extraZoom: CGFloat,
    renderSize: CGSize,
    targetRect: CGRect,
    cinemaContrast: Double,
    globalLut: String
  ) -> CIImage {
    var img = applyOrientation ? rawImage.oriented(seg.orientation) : rawImage
    if img.extent.origin != .zero {
      img = img.transformed(by: CGAffineTransform(translationX: -img.extent.origin.x, y: -img.extent.origin.y))
    }

    let srcW = max(1.0, img.extent.width)
    let srcH = max(1.0, img.extent.height)
    let baseScale = max(renderSize.width / srcW, renderSize.height / srcH) * extraZoom

    var tx = CGAffineTransform(translationX: -srcW * 0.5, y: -srcH * 0.5)
    if seg.flipH {
      tx = tx.concatenating(CGAffineTransform(scaleX: -1.0, y: 1.0))
    }
    if abs(seg.rotationDeg) > 0.1 {
      tx = tx.concatenating(CGAffineTransform(rotationAngle: CGFloat(-seg.rotationDeg * Double.pi / 180.0)))
    }
    tx = tx.concatenating(CGAffineTransform(scaleX: baseScale, y: baseScale))
    tx = tx.concatenating(CGAffineTransform(translationX: renderSize.width * 0.5, y: renderSize.height * 0.5))
    img = img.transformed(by: tx).cropped(to: targetRect)

    // DaVinci Resolve Primary Color Grading (per-clip!)
    if abs(seg.exposure) > 0.01 {
      img = img.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: seg.exposure]).cropped(to: targetRect)
    }
    if abs(seg.temperature) > 0.01 || abs(seg.tint) > 0.01 {
      let targetK = 6500.0 - seg.temperature * 2200.0
      let targetTint = seg.tint * 65.0
      img = img.applyingFilter("CITemperatureAndTint", parameters: [
        "inputNeutral": CIVector(x: 6500, y: 0),
        "inputTargetNeutral": CIVector(x: CGFloat(targetK), y: CGFloat(targetTint)),
      ]).cropped(to: targetRect)
    }
    // Highlights Recovery (<0) + Shadows via CIHighlightShadowAdjust
    if seg.highlights < -0.01 || abs(seg.shadows) > 0.01 {
      let hlAmt = seg.highlights < -0.01 ? max(0.0, 1.0 + seg.highlights * 0.65) : 1.0
      img = img.applyingFilter("CIHighlightShadowAdjust", parameters: [
        "inputHighlightAmount": hlAmt,
        "inputShadowAmount": seg.shadows * 0.65,
      ]).cropped(to: targetRect)
    }
    // Positive Highlights Boost (>0) via CIToneCurve (since CIHighlightShadowAdjust clamps >1.0)
    if seg.highlights > 0.01 {
      let liftHi = min(0.96, 0.75 + seg.highlights * 0.16)
      img = img.applyingFilter("CIToneCurve", parameters: [
        "inputPoint0": CIVector(x: 0.0, y: 0.0),
        "inputPoint1": CIVector(x: 0.25, y: 0.25),
        "inputPoint2": CIVector(x: 0.50, y: 0.50),
        "inputPoint3": CIVector(x: 0.75, y: CGFloat(liftHi)),
        "inputPoint4": CIVector(x: 1.0, y: 1.0),
      ]).cropped(to: targetRect)
    }
    // DaVinci Lift / Gain + Gamma + Contrast / Saturation
    if abs(seg.lift) > 0.005 || abs(seg.gain) > 0.005 {
      let g = CGFloat(1.0 + seg.gain)
      let l = CGFloat(seg.lift)
      img = img.applyingFilter("CIColorMatrix", parameters: [
        "inputRVector": CIVector(x: g, y: 0, z: 0, w: 0),
        "inputGVector": CIVector(x: 0, y: g, z: 0, w: 0),
        "inputBVector": CIVector(x: 0, y: 0, z: g, w: 0),
        "inputBiasVector": CIVector(x: l, y: l, z: l, w: 0),
      ]).cropped(to: targetRect)
    }
    if abs(seg.gamma) > 0.01 {
      let power = max(0.45, min(2.2, 1.0 - seg.gamma * 0.75))
      img = img.applyingFilter("CIGammaAdjust", parameters: ["inputPower": power]).cropped(to: targetRect)
    }
    let totalContrast = 1.0 + seg.contrast * 0.55 + cinemaContrast * 0.14
    let totalSat = max(0.0, 1.0 + seg.saturation + cinemaContrast * 0.04)
    if abs(totalContrast - 1.0) > 0.01 || abs(totalSat - 1.0) > 0.01 {
      img = img.applyingFilter("CIColorControls", parameters: [
        kCIInputContrastKey: totalContrast,
        kCIInputSaturationKey: totalSat,
      ]).cropped(to: targetRect)
    }
    if seg.sharpen > 0.02 {
      img = img.applyingFilter("CISharpenLuminance", parameters: [
        kCIInputSharpnessKey: seg.sharpen * 0.75,
      ]).cropped(to: targetRect)
    }

    let activeLut = (seg.lutPreset != "none") ? seg.lutPreset : globalLut
    if activeLut != "none" {
      img = Self.applyDaVinciLook(activeLut, to: img).cropped(to: targetRect)
    }
    return img
  }

  private static func buildComposition(args: [String: Any], isPreview: Bool) -> BuiltComposition? {
    guard let clipDicts = args["clips"] as? [[String: Any]], !clipDicts.isEmpty else { return nil }

    let aspectRatio = (args["aspectRatio"] as? String) ?? "9:16"
    let resolution = (args["resolution"] as? String) ?? "1080p"
    let fps = max(24, min(60, (args["fps"] as? NSNumber)?.intValue ?? 24))
    let colorProfile = (args["colorProfile"] as? String) ?? "srgb"
    let letterbox = (args["letterbox"] as? Bool) ?? false
    let masterFade = (args["masterFade"] as? Bool) ?? false
    let filmGrain = min(max((args["filmGrain"] as? NSNumber)?.doubleValue ?? 0.0, 0.0), 1.0)
    let vignette = min(max((args["vignette"] as? NSNumber)?.doubleValue ?? 0.0, 0.0), 1.0)
    let cinemaContrast = min(max((args["cinemaContrast"] as? NSNumber)?.doubleValue ?? 0.0, 0.0), 1.0)
    let globalLut = (args["globalLut"] as? String) ?? "none"
    let titleText = (args["titleText"] as? String) ?? ""
    let titleSubtitle = (args["titleSubtitle"] as? String) ?? ""
    let titleStyle = (args["titleStyle"] as? String) ?? "none"
    let titleStartSec = max(0.0, (args["titleStartSec"] as? NSNumber)?.doubleValue ?? 0.25)
    let titleEndSec = max(titleStartSec + 0.6, (args["titleEndSec"] as? NSNumber)?.doubleValue ?? 3.6)

    let musicPath = args["musicPath"] as? String
    let musicStartSec = max(0.0, (args["musicStartSec"] as? NSNumber)?.doubleValue ?? 0.0)
    let musicVolume = Float(min(max((args["musicVolume"] as? NSNumber)?.doubleValue ?? 0.78, 0.0), 1.0))
    let autoDucking = (args["autoDucking"] as? Bool) ?? true
    let enableSfx = (args["enableSfx"] as? Bool) ?? true
    let clipAudioMuted = (args["clipAudioMuted"] as? Bool) ?? false
    let musicMuted = (args["musicMuted"] as? Bool) ?? false
    let sfxMuted = (args["sfxMuted"] as? Bool) ?? false

    // Preview uses fast 720p proxy for buttery 60fps real-time scrubbing; Export uses full 1080p/4K!
    let is4K = !isPreview && (resolution == "4k")
    let renderSize: CGSize
    if isPreview {
      switch aspectRatio {
      case "16:9": renderSize = CGSize(width: 960, height: 540)
      case "2.39:1": renderSize = CGSize(width: 960, height: 402)
      case "4:5": renderSize = CGSize(width: 576, height: 720)
      default: renderSize = CGSize(width: 540, height: 960)
      }
    } else {
      switch aspectRatio {
      case "16:9": renderSize = is4K ? CGSize(width: 3840, height: 2160) : CGSize(width: 1920, height: 1080)
      case "2.39:1": renderSize = is4K ? CGSize(width: 3840, height: 1608) : CGSize(width: 1920, height: 804)
      case "4:5": renderSize = is4K ? CGSize(width: 2160, height: 2700) : CGSize(width: 1080, height: 1350)
      default: renderSize = is4K ? CGSize(width: 2160, height: 3840) : CGSize(width: 1080, height: 1920)
      }
    }

    let composition = AVMutableComposition()
    guard let compVideo = composition.addMutableTrack(
      withMediaType: .video,
      preferredTrackID: kCMPersistentTrackID_Invalid
    ) else { return nil }
    compVideo.preferredTransform = .identity

    let compClipAudio = composition.addMutableTrack(
      withMediaType: .audio,
      preferredTrackID: kCMPersistentTrackID_Invalid
    )

    var segments = [SegmentMeta]()
    var audioMixParams = [AVMutableAudioMixInputParameters]()
    let clipAudioParams = compClipAudio.map { AVMutableAudioMixInputParameters(track: $0) }
    var clipAudioInserted = false
    var dialogueRanges = [(start: Double, end: Double)]()
    var cursor = CMTime.zero

    for clip in clipDicts {
      guard let path = clip["path"] as? String else { continue }
      let asset = AVURLAsset(url: URL(fileURLWithPath: path))
      guard let srcVideo = asset.tracks(withMediaType: .video).first else { continue }
      let containerDur = CMTimeGetSeconds(asset.duration)
      let trackVideoDur = CMTimeGetSeconds(srcVideo.timeRange.duration)
      let assetDur = (trackVideoDur.isFinite && trackVideoDur > 0.1)
        ? min(containerDur, trackVideoDur)
        : containerDur
      guard assetDur.isFinite && assetDur > 0.1 else { continue }

      let srcStart = min(max(0.0, (clip["sourceStart"] as? NSNumber)?.doubleValue ?? 0.0), max(0.0, assetDur - 0.15))
      let requestedEnd = (clip["sourceEnd"] as? NSNumber)?.doubleValue ?? assetDur
      let srcEnd = min(assetDur, max(srcStart + 0.15, requestedEnd))
      let srcDur = max(0.10, srcEnd - srcStart)
      let speed = min(max((clip["speed"] as? NSNumber)?.doubleValue ?? 1.0, 0.25), 4.0)
      let clipMuted = (clip["muted"] as? Bool) ?? false
      // AVFoundation AVMutableAudioMixInputParameters strictly requires volume in 0.0...1.0
      let vol: Float = (clipAudioMuted || clipMuted)
        ? 0.0
        : Float(min(max((clip["volume"] as? NSNumber)?.doubleValue ?? 0.65, 0.0), 1.0))
      let transition = (clip["transition"] as? String) ?? "hard_cut"
      let transDur = min(max((clip["transitionDuration"] as? NSNumber)?.doubleValue ?? 0.25, 0.10), 0.85)
      let hasDialogue = (clip["hasDialogue"] as? Bool) ?? false
      let isDropCue = (clip["isDropCue"] as? Bool) ?? false

      let srcRange = CMTimeRange(
        start: CMTime(seconds: srcStart, preferredTimescale: 600),
        duration: CMTime(seconds: srcDur, preferredTimescale: 600)
      )
      let segStartSec = CMTimeGetSeconds(cursor)
      let scaledDurSec = max(0.15, srcDur / speed)
      let scaledDur = CMTime(seconds: scaledDurSec, preferredTimescale: 600)
      let segEndTime = CMTimeAdd(cursor, scaledDur)

      do {
        try compVideo.insertTimeRange(srcRange, of: srcVideo, at: cursor)
        if abs(speed - 1.0) > 0.02 {
          compVideo.scaleTimeRange(CMTimeRange(start: cursor, duration: srcRange.duration), toDuration: scaledDur)
        }
        if vol > 0.005,
           let dstAudio = compClipAudio,
           let srcAudio = asset.tracks(withMediaType: .audio).first {
          let audioTrackEnd = CMTimeGetSeconds(CMTimeRangeGetEnd(srcAudio.timeRange))
          let clampedAudioEnd = (audioTrackEnd.isFinite && audioTrackEnd > srcStart + 0.05)
            ? min(srcEnd, audioTrackEnd)
            : srcEnd
          let audioSrcDur = max(0.05, clampedAudioEnd - srcStart)
          let audioSrcRange = CMTimeRange(
            start: CMTime(seconds: srcStart, preferredTimescale: 600),
            duration: CMTime(seconds: audioSrcDur, preferredTimescale: 600)
          )
          let audioScaledDur = CMTime(seconds: max(0.05, audioSrcDur / speed), preferredTimescale: 600)
          if (try? dstAudio.insertTimeRange(audioSrcRange, of: srcAudio, at: cursor)) != nil {
            clipAudioInserted = true
            if abs(speed - 1.0) > 0.02 {
              dstAudio.scaleTimeRange(CMTimeRange(start: cursor, duration: audioSrcRange.duration), toDuration: audioScaledDur)
            }
            // Strict non-overlapping CMTime ramps anchored inside [cursor .. segEndTime - 1 tick]
            let effAudioDur = min(scaledDurSec, CMTimeGetSeconds(audioScaledDur))
            if effAudioDur >= 0.22 {
              let fadeSec = min(0.14, effAudioDur * 0.20)
              let fadeCM = CMTime(seconds: fadeSec, preferredTimescale: 600)
              let safeTailEnd = CMTimeSubtract(
                CMTimeAdd(cursor, CMTime(seconds: effAudioDur, preferredTimescale: 600)),
                CMTime(value: 1, timescale: 600)
              )
              let tailStart = CMTimeSubtract(safeTailEnd, fadeCM)
              let fadeInEnd = CMTimeAdd(cursor, fadeCM)
              if CMTimeCompare(tailStart, fadeInEnd) > 0 && CMTimeCompare(safeTailEnd, segEndTime) <= 0 {
                clipAudioParams?.setVolumeRamp(
                  fromStartVolume: 0.0,
                  toEndVolume: vol,
                  timeRange: CMTimeRange(start: cursor, duration: fadeCM)
                )
                clipAudioParams?.setVolumeRamp(
                  fromStartVolume: vol,
                  toEndVolume: 0.0,
                  timeRange: CMTimeRange(start: tailStart, duration: CMTimeSubtract(safeTailEnd, tailStart))
                )
              } else {
                clipAudioParams?.setVolume(vol, at: cursor)
              }
            } else {
              clipAudioParams?.setVolume(vol, at: cursor)
            }
          }
        }

        let segEndSec = CMTimeGetSeconds(segEndTime)
        segments.append(SegmentMeta(
          path: path,
          srcStart: srcStart,
          srcEnd: srcEnd,
          timelineStart: segStartSec,
          timelineEnd: segEndSec,
          orientation: Self.cgOrientation(from: srcVideo.preferredTransform),
          transition: transition,
          transitionDuration: transDur,
          isDropCue: isDropCue,
          scale: min(max((clip["scale"] as? NSNumber)?.doubleValue ?? 1.0, 1.0), 2.5),
          rotationDeg: min(max((clip["rotationDeg"] as? NSNumber)?.doubleValue ?? 0.0, -180.0), 180.0),
          flipH: (clip["flipH"] as? Bool) ?? false,
          exposure: min(max((clip["exposure"] as? NSNumber)?.doubleValue ?? 0.0, -2.0), 2.0),
          contrast: min(max((clip["contrast"] as? NSNumber)?.doubleValue ?? 0.0, -0.5), 0.5),
          saturation: min(max((clip["saturation"] as? NSNumber)?.doubleValue ?? 0.0, -1.0), 1.0),
          temperature: min(max((clip["temperature"] as? NSNumber)?.doubleValue ?? 0.0, -1.0), 1.0),
          tint: min(max((clip["tint"] as? NSNumber)?.doubleValue ?? 0.0, -1.0), 1.0),
          highlights: min(max((clip["highlights"] as? NSNumber)?.doubleValue ?? 0.0, -1.0), 1.0),
          shadows: min(max((clip["shadows"] as? NSNumber)?.doubleValue ?? 0.0, -1.0), 1.0),
          lift: min(max((clip["lift"] as? NSNumber)?.doubleValue ?? 0.0, -0.25), 0.25),
          gamma: min(max((clip["gamma"] as? NSNumber)?.doubleValue ?? 0.0, -0.4), 0.4),
          gain: min(max((clip["gain"] as? NSNumber)?.doubleValue ?? 0.0, -0.4), 0.4),
          sharpen: min(max((clip["sharpen"] as? NSNumber)?.doubleValue ?? 0.0, 0.0), 1.0),
          lutPreset: (clip["lutPreset"] as? String) ?? "none"
        ))
        if hasDialogue && vol > 0.08 {
          dialogueRanges.append((start: segStartSec, end: segEndSec))
        }
        cursor = segEndTime
      } catch {
        continue
      }
    }

    let totalDurationSec = CMTimeGetSeconds(cursor)
    guard totalDurationSec > 0.15 && !segments.isEmpty else { return nil }

    if clipAudioInserted, let cap = clipAudioParams {
      audioMixParams.append(cap)
    } else if let empty = compClipAudio {
      composition.removeTrack(empty)
    }

    // Track A1: Music with non-overlapping Auto-Ducking
    if !musicMuted, let mPath = musicPath, !mPath.isEmpty, musicVolume > 0.01 {
      let mAsset = AVURLAsset(url: URL(fileURLWithPath: mPath))
      if let srcMusic = mAsset.tracks(withMediaType: .audio).first,
         let compMusic = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
        let mDur = CMTimeGetSeconds(mAsset.duration)
        let mStart = min(musicStartSec, max(0.0, mDur - 1.0))
        let avail = max(0.1, mDur - mStart)
        let useDur = min(totalDurationSec, avail)
        let mRange = CMTimeRange(
          start: CMTime(seconds: mStart, preferredTimescale: 600),
          duration: CMTime(seconds: useDur, preferredTimescale: 600)
        )
        if (try? compMusic.insertTimeRange(mRange, of: srcMusic, at: .zero)) != nil {
          let mParams = AVMutableAudioMixInputParameters(track: compMusic)
          if useDur < 0.35 {
            mParams.setVolume(musicVolume, at: .zero)
          } else {
            let fadeIn = min(0.65, useDur * 0.20)
            let fadeOut = min(1.8, useDur * 0.28)
            let fadeOutStart = max(fadeIn + 0.08, useDur - fadeOut)
            let fadeOutDur = max(0.05, useDur - fadeOutStart)

            mParams.setVolumeRamp(
              fromStartVolume: 0.0,
              toEndVolume: musicVolume,
              timeRange: CMTimeRange(start: .zero, duration: CMTime(seconds: fadeIn, preferredTimescale: 600))
            )
            if autoDucking && !dialogueRanges.isEmpty {
              var merged = [(start: Double, end: Double)]()
              for r in dialogueRanges.sorted(by: { $0.start < $1.start }) {
                if let last = merged.last, r.start <= last.end + 0.50 {
                  merged[merged.count - 1].end = max(last.end, r.end)
                } else {
                  merged.append(r)
                }
              }
              let ducked = musicVolume * 0.30
              for d in merged {
                let dStart = max(fadeIn + 0.06, d.start)
                let dEnd = min(fadeOutStart - 0.06, d.end)
                guard dEnd > dStart + 0.65 else { continue }
                mParams.setVolumeRamp(
                  fromStartVolume: musicVolume,
                  toEndVolume: ducked,
                  timeRange: CMTimeRange(start: CMTime(seconds: dStart, preferredTimescale: 600), duration: CMTime(seconds: 0.25, preferredTimescale: 600))
                )
                mParams.setVolumeRamp(
                  fromStartVolume: ducked,
                  toEndVolume: musicVolume,
                  timeRange: CMTimeRange(start: CMTime(seconds: dEnd - 0.30, preferredTimescale: 600), duration: CMTime(seconds: 0.30, preferredTimescale: 600))
                )
              }
            }
            mParams.setVolumeRamp(
              fromStartVolume: musicVolume,
              toEndVolume: 0.0,
              timeRange: CMTimeRange(
                start: CMTime(seconds: fadeOutStart, preferredTimescale: 600),
                duration: CMTime(seconds: fadeOutDur, preferredTimescale: 600)
              )
            )
          }
          audioMixParams.append(mParams)
        } else {
          composition.removeTrack(compMusic)
        }
      }
    }

    // Track A2: Cinema SFX
    if enableSfx && !sfxMuted {
      let sfx = Self.ensureCinemaSfxFiles()
      if let compSfx = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
        var sfxInserted = false
        var sfxCursorEnd = 0.0
        for seg in segments {
          if seg.isDropCue, let riserURL = sfx.riser, seg.timelineStart >= 1.3 {
            let rAsset = AVURLAsset(url: riserURL)
            if let rTrack = rAsset.tracks(withMediaType: .audio).first {
              let atSec = max(sfxCursorEnd, seg.timelineStart - 1.45)
              let dur = min(1.5, CMTimeGetSeconds(rAsset.duration))
              if atSec + dur <= totalDurationSec,
                 (try? compSfx.insertTimeRange(
                   CMTimeRange(start: .zero, duration: CMTime(seconds: dur, preferredTimescale: 600)),
                   of: rTrack,
                   at: CMTime(seconds: atSec, preferredTimescale: 600)
                 )) != nil {
                sfxCursorEnd = atSec + dur + 0.05
                sfxInserted = true
              }
            }
          } else if seg.transition == "flash" || seg.transition == "dissolve" || seg.transition == "zoom_in",
                    let whooshURL = sfx.whoosh,
                    seg.timelineStart > max(0.5, sfxCursorEnd + 0.2) {
            let wAsset = AVURLAsset(url: whooshURL)
            if let wTrack = wAsset.tracks(withMediaType: .audio).first {
              let atSec = max(sfxCursorEnd, seg.timelineStart - 0.22)
              let dur = min(0.5, CMTimeGetSeconds(wAsset.duration))
              if atSec + dur <= totalDurationSec,
                 (try? compSfx.insertTimeRange(
                   CMTimeRange(start: .zero, duration: CMTime(seconds: dur, preferredTimescale: 600)),
                   of: wTrack,
                   at: CMTime(seconds: atSec, preferredTimescale: 600)
                 )) != nil {
                sfxCursorEnd = atSec + dur + 0.15
                sfxInserted = true
              }
            }
          }
        }
        if sfxInserted {
          let sParams = AVMutableAudioMixInputParameters(track: compSfx)
          sParams.setVolume(0.42, at: .zero)
          audioMixParams.append(sParams)
        } else {
          composition.removeTrack(compSfx)
        }
      }
    }

    let titleCI = Self.renderTitleOverlay(size: renderSize, title: titleText, subtitle: titleSubtitle, style: titleStyle)
    let targetRect = CGRect(origin: .zero, size: renderSize)

    // Pre-capture & pre-grade boundary frames ONLY for genuine Cross-Dissolve boundaries!
    var dissolvePrevTail = [Int: CIImage]()
    var dissolveNextHead = [Int: CIImage]()
    if segments.count >= 2 {
      let maxDim = max(renderSize.width, renderSize.height)
      for idx in 1..<segments.count {
        let curSeg = segments[idx]
        guard curSeg.transition == "dissolve" else { continue }
        let prevSeg = segments[idx - 1]
        // Outgoing tail frame of clip (idx - 1)
        let prevAsset = AVURLAsset(url: URL(fileURLWithPath: prevSeg.path))
        let prevGen = AVAssetImageGenerator(asset: prevAsset)
        prevGen.appliesPreferredTrackTransform = true
        prevGen.maximumSize = CGSize(width: maxDim, height: maxDim)
        prevGen.requestedTimeToleranceBefore = CMTime(seconds: 0.08, preferredTimescale: 600)
        prevGen.requestedTimeToleranceAfter = CMTime(seconds: 0.08, preferredTimescale: 600)
        let tailTime = CMTime(seconds: max(0.0, prevSeg.srcEnd - 0.04), preferredTimescale: 600)
        if let cg = try? prevGen.copyCGImage(at: tailTime, actualTime: nil) {
          dissolvePrevTail[idx] = Self.processClipFrame(
            CIImage(cgImage: cg),
            seg: prevSeg,
            applyOrientation: false,
            extraZoom: CGFloat(prevSeg.scale),
            renderSize: renderSize,
            targetRect: targetRect,
            cinemaContrast: cinemaContrast,
            globalLut: globalLut
          )
        }
        // Incoming head frame of clip (idx)
        let nextAsset = AVURLAsset(url: URL(fileURLWithPath: curSeg.path))
        let nextGen = AVAssetImageGenerator(asset: nextAsset)
        nextGen.appliesPreferredTrackTransform = true
        nextGen.maximumSize = CGSize(width: maxDim, height: maxDim)
        nextGen.requestedTimeToleranceBefore = CMTime(seconds: 0.08, preferredTimescale: 600)
        nextGen.requestedTimeToleranceAfter = CMTime(seconds: 0.08, preferredTimescale: 600)
        let headTime = CMTime(seconds: max(0.0, curSeg.srcStart), preferredTimescale: 600)
        if let cg = try? nextGen.copyCGImage(at: headTime, actualTime: nil) {
          dissolveNextHead[idx - 1] = Self.processClipFrame(
            CIImage(cgImage: cg),
            seg: curSeg,
            applyOrientation: false,
            extraZoom: CGFloat(curSeg.scale),
            renderSize: renderSize,
            targetRect: targetRect,
            cinemaContrast: cinemaContrast,
            globalLut: globalLut
          )
        }
      }
    }

    let videoComp = AVMutableVideoComposition(asset: composition) { request in
      let tSec = CMTimeGetSeconds(request.compositionTime)
      let segIdx = segments.firstIndex(where: { tSec >= $0.timelineStart && tSec < $0.timelineEnd })
        ?? (segments.count - 1)
      let seg = segments[segIdx]
      let nextSeg: SegmentMeta? = (segIdx + 1 < segments.count) ? segments[segIdx + 1] : nil
      let localIn = max(0.0, tSec - seg.timelineStart)
      let localOut = max(0.0, seg.timelineEnd - tSec)

      var extraZoom = CGFloat(seg.scale)
      if segIdx > 0 && seg.transition == "zoom_in" && localIn < seg.transitionDuration {
        let p = max(0.0, min(1.0, localIn / seg.transitionDuration))
        let ease = 1.0 - pow(1.0 - p, 3.0)
        extraZoom *= CGFloat(1.0 + (1.0 - ease) * 0.24)
      }

      var img = Self.processClipFrame(
        request.sourceImage,
        seg: seg,
        applyOrientation: true,
        extraZoom: extraZoom,
        renderSize: renderSize,
        targetRect: targetRect,
        cinemaContrast: cinemaContrast,
        globalLut: globalLut
      )

      // Clip Transitions (correctly scoped to the incoming boundary of seg and outgoing boundary into nextSeg!)
      // 1. Incoming Genuine Cross-Dissolve (second half: prevTail -> live current clip)
      if segIdx > 0 && seg.transition == "dissolve" {
        let halfDur = max(0.05, seg.transitionDuration * 0.5)
        if localIn < halfDur, let prevImg = dissolvePrevTail[segIdx] {
          let t = max(0.0, min(1.0, 0.5 + 0.5 * (localIn / halfDur)))
          img = prevImg.applyingFilter("CIDissolveTransition", parameters: [
            kCIInputTargetImageKey: img,
            kCIInputTimeKey: t,
          ]).cropped(to: targetRect)
        }
      }
      // 2. Outgoing Genuine Cross-Dissolve (first half: live current clip -> nextHead)
      if let nSeg = nextSeg, nSeg.transition == "dissolve" {
        let halfDur = max(0.05, nSeg.transitionDuration * 0.5)
        if localOut < halfDur, let nextImg = dissolveNextHead[segIdx] {
          let t = max(0.0, min(1.0, 0.5 * (1.0 - localOut / halfDur)))
          img = img.applyingFilter("CIDissolveTransition", parameters: [
            kCIInputTargetImageKey: nextImg,
            kCIInputTimeKey: t,
          ]).cropped(to: targetRect)
        }
      }
      // 3. Dip to Black (incoming fade-in only if seg is dip_black; outgoing fade-out only if nextSeg is dip_black!)
      var dipMult = 1.0
      if segIdx > 0 && seg.transition == "dip_black" {
        let halfDur = max(0.05, seg.transitionDuration * 0.5)
        if localIn < halfDur {
          dipMult = min(dipMult, max(0.0, localIn / halfDur))
        }
      }
      if let nSeg = nextSeg, nSeg.transition == "dip_black" {
        let halfDur = max(0.05, nSeg.transitionDuration * 0.5)
        if localOut < halfDur {
          dipMult = min(dipMult, max(0.0, localOut / halfDur))
        }
      }
      if dipMult < 0.999 {
        img = img.applyingFilter("CIColorMatrix", parameters: [
          "inputRVector": CIVector(x: CGFloat(dipMult), y: 0, z: 0, w: 0),
          "inputGVector": CIVector(x: 0, y: CGFloat(dipMult), z: 0, w: 0),
          "inputBVector": CIVector(x: 0, y: 0, z: CGFloat(dipMult), w: 0),
        ]).cropped(to: targetRect)
      }
      // 4. Film Flash
      if segIdx > 0 && seg.transition == "flash" && localIn < seg.transitionDuration {
        let flashAmt = max(0.0, 1.0 - localIn / seg.transitionDuration) * 0.58
        let whiteFlash = CIImage(color: CIColor(red: 1.0, green: 0.96, blue: 0.88, alpha: CGFloat(flashAmt))).cropped(to: targetRect)
        img = whiteFlash.composited(over: img).cropped(to: targetRect)
      }

      // Global Vignette & Film Grain
      if vignette > 0.01 {
        img = img.applyingFilter("CIVignette", parameters: [
          kCIInputIntensityKey: vignette * 1.15,
          kCIInputRadiusKey: max(renderSize.width, renderSize.height) * 0.72,
        ]).cropped(to: targetRect)
      }
      if filmGrain > 0.01, let noise = CIFilter(name: "CIRandomGenerator")?.outputImage {
        let shiftX = CGFloat((Int(tSec * 240.0) * 73) % 512)
        let shiftY = CGFloat((Int(tSec * 240.0) * 131) % 512)
        let monoGrain = noise
          .transformed(by: CGAffineTransform(translationX: shiftX, y: shiftY))
          .cropped(to: targetRect)
          .applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 0.25, y: 0.25, z: 0.25, w: 0),
            "inputGVector": CIVector(x: 0.25, y: 0.25, z: 0.25, w: 0),
            "inputBVector": CIVector(x: 0.25, y: 0.25, z: 0.25, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(filmGrain * 0.09)),
          ])
        img = monoGrain.applyingFilter("CIOverlayBlendMode", parameters: [kCIInputBackgroundImageKey: img]).cropped(to: targetRect)
      }

      // Optional Opening / Closing Master Fade (off by default so frame 0 is crisp!)
      if masterFade {
        var fadeAmt = 1.0
        if tSec < 0.30 {
          fadeAmt = max(0.0, tSec / 0.30)
        } else if totalDurationSec - tSec < 0.65 {
          fadeAmt = max(0.0, (totalDurationSec - tSec) / 0.65)
        }
        if fadeAmt < 0.999 {
          img = img.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: CGFloat(fadeAmt), y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: CGFloat(fadeAmt), z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: CGFloat(fadeAmt), w: 0),
          ]).cropped(to: targetRect)
        }
      }

      // 2.39:1 Letterbox Bars (skip if canvas is already 2.39:1 to prevent double letterboxing)
      if letterbox && aspectRatio != "2.39:1" {
        let barH = floor(renderSize.height * (aspectRatio == "9:16" ? 0.11 : 0.125))
        let black = CIImage(color: .black)
        let topBar = black.cropped(to: CGRect(x: 0, y: renderSize.height - barH, width: renderSize.width, height: barH))
        let botBar = black.cropped(to: CGRect(x: 0, y: 0, width: renderSize.width, height: barH))
        img = topBar.composited(over: botBar.composited(over: img)).cropped(to: targetRect)
      }

      // Track T1: Title / Lower Third Overlay positioned cleanly at [titleStartSec .. titleEndSec]
      let effEnd = min(titleEndSec, totalDurationSec - 0.1)
      if let titleImg = titleCI, tSec >= titleStartSec && tSec <= effEnd {
        let fadeIn = min(1.0, max(0.0, (tSec - titleStartSec) / 0.35))
        let fadeOut = min(1.0, max(0.0, (effEnd - tSec) / 0.45))
        let alpha = CGFloat(min(fadeIn, fadeOut))
        if alpha > 0.01 {
          let fadedTitle = titleImg.applyingFilter("CIColorMatrix", parameters: [
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: alpha),
          ])
          img = fadedTitle.composited(over: img).cropped(to: targetRect)
        }
      }

      request.finish(with: img, context: Self.sharedCIContext)
    }

    videoComp.renderSize = renderSize
    videoComp.frameDuration = CMTime(value: 1, timescale: CMTimeScale(fps))
    if colorProfile == "p3" {
      videoComp.colorPrimaries = AVVideoColorPrimaries_P3_D65
      videoComp.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
      videoComp.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
    } else {
      videoComp.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
      videoComp.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
      videoComp.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
    }

    var mix: AVAudioMix?
    if !audioMixParams.isEmpty {
      let m = AVMutableAudioMix()
      m.inputParameters = audioMixParams
      mix = m
    }

    return BuiltComposition(
      composition: composition,
      videoComposition: videoComp,
      audioMix: mix,
      totalDuration: totalDurationSec,
      renderSize: renderSize,
      fps: fps
    )
  }

  // MARK: - Full Master Export

  private func renderTimeline(args: [String: Any], result: @escaping FlutterResult) {
    let saveToPhotos = (args["saveToPhotos"] as? Bool) ?? false
    renderGeneration += 1
    let myGen = renderGeneration
    renderCancelled = false

    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      guard let self = self else { return }
      guard let built = Self.buildComposition(args: args, isPreview: false) else {
        DispatchQueue.main.async {
          result(FlutterError(code: "empty_timeline", message: "Timeline kosong — tambahkan minimal 1 klip video.", details: nil))
        }
        return
      }

      let outDir = Self.docsSubdir("cinecut_exports")
      let outURL = outDir.appendingPathComponent("CINECUT_\(Int(Date().timeIntervalSince1970))_\(Int.random(in: 100...999)).mp4")
      try? FileManager.default.removeItem(at: outURL)

      let availablePresets = AVAssetExportSession.exportPresets(compatibleWith: built.composition)
      let preset = availablePresets.contains(AVAssetExportPresetHEVCHighestQuality)
        ? AVAssetExportPresetHEVCHighestQuality
        : AVAssetExportPresetHighestQuality

      guard let exporter = AVAssetExportSession(asset: built.composition, presetName: preset) else {
        DispatchQueue.main.async {
          result(FlutterError(code: "exporter_init", message: "Gagal inisialisasi AVAssetExportSession.", details: nil))
        }
        return
      }

      exporter.outputURL = outURL
      exporter.outputFileType = .mp4
      exporter.shouldOptimizeForNetworkUse = true
      exporter.videoComposition = built.videoComposition
      exporter.audioMix = built.audioMix

      DispatchQueue.main.async {
        if self.renderCancelled || myGen != self.renderGeneration {
          result(FlutterError(code: "cancelled", message: "Render dibatalkan.", details: nil))
          return
        }
        self.activeExportSession?.cancelExport()
        self.activeExportSession = exporter
        self.exportProgressTimer?.invalidate()
        self.exportProgressTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self, weak exporter] _ in
          guard let self = self, let exp = exporter else { return }
          self.channel?.invokeMethod("renderProgress", arguments: Double(exp.progress))
        }

        exporter.exportAsynchronously {
          DispatchQueue.main.async {
            self.exportProgressTimer?.invalidate()
            self.exportProgressTimer = nil
            if self.activeExportSession === exporter {
              self.activeExportSession = nil
            }
            Self.sharedCIContext.clearCaches()

            if exporter.status == .completed {
              self.channel?.invokeMethod("renderProgress", arguments: 1.0)
              if saveToPhotos {
                self.saveVideoToPhotosInternal(outURL) { saveErr in
                  DispatchQueue.main.async {
                    result([
                      "path": outURL.path,
                      "duration": built.totalDuration,
                      "width": Int(built.renderSize.width),
                      "height": Int(built.renderSize.height),
                      "savedToPhotos": saveErr == nil,
                      "saveError": saveErr?.localizedDescription ?? "",
                    ])
                  }
                }
              } else {
                result([
                  "path": outURL.path,
                  "duration": built.totalDuration,
                  "width": Int(built.renderSize.width),
                  "height": Int(built.renderSize.height),
                  "savedToPhotos": false,
                  "saveError": "",
                ])
              }
            } else if exporter.status == .cancelled {
              try? FileManager.default.removeItem(at: outURL)
              result(FlutterError(code: "cancelled", message: "Render dibatalkan.", details: nil))
            } else {
              try? FileManager.default.removeItem(at: outURL)
              result(FlutterError(
                code: "render_failed",
                message: exporter.error?.localizedDescription ?? "Gagal merender video timeline.",
                details: nil
              ))
            }
          }
        }
      }
    }
  }

  // MARK: - Save & List Exports

  private func saveVideoToPhotos(videoPath: String, result: @escaping FlutterResult) {
    let url = URL(fileURLWithPath: videoPath)
    saveVideoToPhotosInternal(url) { err in
      DispatchQueue.main.async {
        if let err = err {
          result(FlutterError(code: "photos_failed", message: err.localizedDescription, details: nil))
        } else {
          result(true)
        }
      }
    }
  }

  private func saveVideoToPhotosInternal(_ url: URL, completion: @escaping (Error?) -> Void) {
    let performSave = {
      PHPhotoLibrary.shared().performChanges({
        PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
      }, completionHandler: { success, error in
        completion(success ? nil : (error ?? NSError(domain: "CineCut", code: 2, userInfo: [NSLocalizedDescriptionKey: "Gagal menyimpan ke Apple Photos."])))
      })
    }
    let status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
    if status == .authorized || status == .limited {
      performSave()
    } else if status == .notDetermined {
      PHPhotoLibrary.requestAuthorization(for: .addOnly) { newStatus in
        if newStatus == .authorized || newStatus == .limited {
          performSave()
        } else {
          completion(NSError(domain: "CineCut", code: 3, userInfo: [NSLocalizedDescriptionKey: "Izin Apple Photos ditolak."]))
        }
      }
    } else {
      completion(NSError(domain: "CineCut", code: 3, userInfo: [NSLocalizedDescriptionKey: "Aktifkan izin Photos untuk CineCut di Pengaturan iPhone."]))
    }
  }

  private func listExports(result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async {
      let dir = Self.docsSubdir("cinecut_exports")
      let fm = FileManager.default
      let urls = (try? fm.contentsOfDirectory(
        at: dir,
        includingPropertiesForKeys: [.creationDateKey, .fileSizeKey],
        options: [.skipsHiddenFiles]
      )) ?? []

      let sorted = urls
        .filter { $0.pathExtension.lowercased() == "mp4" || $0.pathExtension.lowercased() == "mov" }
        .sorted { a, b in
          let da = (try? a.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
          let db = (try? b.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
          return da > db
        }

      var items = [[String: Any]]()
      let thumbDir = Self.cachesSubdir("cinecut_thumbs")
      for url in sorted {
        let vals = try? url.resourceValues(forKeys: [.creationDateKey, .fileSizeKey])
        let asset = AVURLAsset(url: url)
        let dur = CMTimeGetSeconds(asset.duration)
        let thumbURL = thumbDir.appendingPathComponent("EXP_\(url.deletingPathExtension().lastPathComponent).jpg")
        if !fm.fileExists(atPath: thumbURL.path) {
          let gen = AVAssetImageGenerator(asset: asset)
          gen.appliesPreferredTrackTransform = true
          gen.maximumSize = CGSize(width: 480, height: 480)
          if let cg = try? gen.copyCGImage(at: CMTime(seconds: min(0.8, max(0.0, dur * 0.25)), preferredTimescale: 600), actualTime: nil),
             let jpg = UIImage(cgImage: cg).jpegData(compressionQuality: 0.78) {
            try? jpg.write(to: thumbURL, options: .atomic)
          }
        }
        items.append([
          "path": url.path,
          "name": url.lastPathComponent,
          "duration": dur.isFinite ? dur : 0.0,
          "sizeBytes": vals?.fileSize ?? 0,
          "createdAtMs": Int64(((vals?.creationDate ?? Date()).timeIntervalSince1970) * 1000.0),
          "thumbPath": fm.fileExists(atPath: thumbURL.path) ? thumbURL.path : "",
        ])
      }
      DispatchQueue.main.async {
        result(items)
      }
    }
  }
}

// MARK: - Native PHPickerViewController Video Importer

private final class CineCutMediaPicker: NSObject, PHPickerViewControllerDelegate {
  private var pendingResult: FlutterResult?

  func pickVideos(from presenter: UIViewController, limit: Int, result: @escaping FlutterResult) {
    if let old = pendingResult { old([]) }
    pendingResult = result
    var config = PHPickerConfiguration(photoLibrary: .shared())
    config.filter = .videos
    config.selectionLimit = limit
    config.preferredAssetRepresentationMode = .current
    let picker = PHPickerViewController(configuration: config)
    picker.delegate = self
    presenter.present(picker, animated: true)
  }

  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    guard let callback = pendingResult else { return }
    pendingResult = nil
    guard !results.isEmpty else {
      callback([String]())
      return
    }

    let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    var destDir = docs.appendingPathComponent("cinecut_media", isDirectory: true)
    try? FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
    var resVals = URLResourceValues()
    resVals.isExcludedFromBackup = true
    try? destDir.setResourceValues(resVals)

    let group = DispatchGroup()
    let lock = NSLock()
    var orderedPaths = Array<String?>(repeating: nil, count: results.count)

    for (index, item) in results.enumerated() {
      let provider = item.itemProvider
      guard provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) else { continue }
      group.enter()
      provider.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier) { tempURL, _ in
        defer { group.leave() }
        guard let src = tempURL else { return }
        let ext = src.pathExtension.isEmpty ? "mov" : src.pathExtension
        let fileName = "CLIP_\(Int(Date().timeIntervalSince1970))_\(index)_\(Int.random(in: 100...999)).\(ext)"
        let dst = destDir.appendingPathComponent(fileName)
        do {
          try FileManager.default.copyItem(at: src, to: dst)
          lock.lock()
          orderedPaths[index] = dst.path
          lock.unlock()
        } catch {}
      }
    }

    group.notify(queue: .main) {
      callback(orderedPaths.compactMap { $0 })
    }
  }
}
