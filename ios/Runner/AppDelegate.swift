import Accelerate
import AVFoundation
import CoreImage
import Flutter
import Metal
import Photos
import PhotosUI
import UIKit
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var channel: FlutterMethodChannel?
  private let mediaPicker = CineCutMediaPicker()
  private var activeExportSession: AVAssetExportSession?
  private var exportProgressTimer: Timer?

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

  /// UIScene lifecycle entry point for Flutter 3.x+: plugins and MethodChannels
  /// MUST be registered here via `engineBridge` instead of `didFinishLaunchingWithOptions`.
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    registerEngineChannel(with: engineBridge.applicationRegistrar)
  }

  private func registerEngineChannel(with registrar: FlutterApplicationRegistrar) {
    let ch = FlutterMethodChannel(
      name: "com.cinecut.ios/engine",
      binaryMessenger: registrar.messenger()
    )
    ch.setMethodCallHandler { [weak self] call, result in
      self?.handleMethodCall(call, result: result)
    }
    channel = ch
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

    case "renderTimeline":
      renderTimeline(args: args, result: result)

    case "cancelRender":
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
      }
      result(true)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - Storage Directories

  private static func docsSubdir(_ name: String) -> URL {
    let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    let dir = docs.appendingPathComponent(name, isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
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
      let outDir = Self.docsSubdir("cinecut_audio")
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

      // Decode mono 16kHz Float32 PCM (cap analysis at 240s to keep RAM crisp)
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

      // 1. 64-bin visual waveform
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

      // 2. Short-time RMS energy envelope (hop = 50ms -> 20 Hz envelope for sharp beat accuracy)
      let hopSize = 800 // 50ms @ 16kHz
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

      // 3. Onset novelty curve (positive first difference of energy)
      var onset = [Float](repeating: 0, count: frameCount)
      for i in 1..<frameCount {
        onset[i] = max(0, energy[i] - energy[i - 1])
      }

      // 4. Autocorrelation BPM estimator (68 .. 172 BPM)
      let envRate = sampleRate / Double(hopSize) // 20.0 Hz
      let minLag = max(4, Int(round(envRate * 60.0 / 172.0))) // ~7
      let maxLag = min(frameCount / 3, Int(round(envRate * 60.0 / 68.0))) // ~18
      var bestLag = 10
      var bestScore: Float = -1
      if maxLag > minLag {
        for lag in minLag...maxLag {
          var sum: Float = 0
          let limit = frameCount - lag
          for i in 0..<limit {
            sum += onset[i] * onset[i + lag]
          }
          // Gentle musical preference toward 90..136 BPM to avoid half/double-time errors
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

      // 5. Phase-aligned Beat Grid + Local Onset Snapping
      var bestPhase = 0.0
      var bestPhaseScore: Float = -1
      let phaseSteps = 12
      for p in 0..<phaseSteps {
        let offset = (Double(p) / Double(phaseSteps)) * beatInterval
        var score: Float = 0
        var t = offset
        while t < duration {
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
        // Refine +/- 50ms around grid to snap onto exact transient
        let centerIdx = min(frameCount - 1, max(0, Int(round(t * envRate))))
        var peakIdx = centerIdx
        let lo = max(0, centerIdx - 1)
        let hi = min(frameCount - 1, centerIdx + 1)
        for j in lo...hi {
          if onset[j] > onset[peakIdx] { peakIdx = j }
        }
        beats.append((Double(peakIdx) / envRate * 100.0).rounded() / 100.0)
        t += beatInterval
      }

      // 6. Main Beat Drop Detector (largest sustained energy jump between 15% and 78% of track)
      let smoothWin = max(4, Int(round(1.5 * envRate))) // 1.5s window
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
      // Snap dropSec to nearest beat for razor-sharp musical drop!
      if let nearest = beats.min(by: { abs($0 - dropSec) < abs($1 - dropSec) }) {
        dropSec = nearest
      }

      // 7. Auto Musical Sections (strictly monotonic even for short 4-7s clips)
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

      // Downsample energy curve to 40 points for compact transport to Dart/AI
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

      let payload: [String: Any] = [
        "duration": duration,
        "bpm": (bpm * 10.0).rounded() / 10.0,
        "beats": beats,
        "dropSec": (dropSec * 100.0).rounded() / 100.0,
        "waveform": waveform,
        "energyCurve": energyCurve,
        "avgEnergy": globalAvg,
        "paceProfile": paceProfile,
        "sections": sections,
      ]
      DispatchQueue.main.async {
        result(payload)
      }
    }
  }

  // MARK: - Prepare Compact Audio Snippet for Gemini Multimodal Audio API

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

      // Fast path: if file is already small (< 1.8 MB) and starting at 0 with full length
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
          result([
            "base64": raw.base64EncodedString(),
            "mimeType": mime,
            "duration": total,
          ])
        }
        return
      }

      // Trim to compact M4A snippet for fast upload to Gemini Audio
      let outURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("cinecut_ai_audio_\(Int(Date().timeIntervalSince1970)).m4a")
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
            result([
              "base64": data.base64EncodedString(),
              "mimeType": "audio/mp4",
              "duration": clipDur,
            ])
          }
        } else {
          DispatchQueue.main.async {
            result(FlutterError(
              code: "audio_prep",
              message: exporter.error?.localizedDescription ?? "Gagal menyiapkan audio AI.",
              details: nil
            ))
          }
        }
      }
    }
  }

  // MARK: - On-Device Video Clip Analyzer (Quality, Motion, Luma, Golden Trim, Keyframes)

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

      // Quick speech/audio RMS probe (first 4 seconds)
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
            duration: CMTime(seconds: min(duration, 4.0), preferredTimescale: 600)
          )
          reader.startReading()
          var sqSum: Double = 0
          var totalN: Int = 0
          while reader.status == .reading && totalN < 64_000 {
            guard let sb = out.copyNextSampleBuffer(),
                  let block = CMSampleBufferGetDataBuffer(sb) else { break }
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

      // Generate 3 keyframes (20%, 50%, 80%) for AI Vision + Thumbnail + Motion/Luma/Sharpness
      let gen = AVAssetImageGenerator(asset: asset)
      gen.appliesPreferredTrackTransform = true
      gen.maximumSize = CGSize(width: 320, height: 320)
      gen.requestedTimeToleranceBefore = CMTime(seconds: 0.25, preferredTimescale: 600)
      gen.requestedTimeToleranceAfter = CMTime(seconds: 0.25, preferredTimescale: 600)

      let sampleFracs = [0.20, 0.50, 0.80]
      var ciFrames = [CIImage]()
      var keyframesBase64 = [String]()
      var thumbPath = ""

      let thumbDir = Self.docsSubdir("cinecut_thumbs")
      let thumbURL = thumbDir.appendingPathComponent("T_\(abs(videoPath.hashValue))_\(Int(duration * 10)).jpg")

      for (idx, frac) in sampleFracs.enumerated() {
        let ts = CMTime(seconds: min(max(0.0, duration * frac), max(0.0, duration - 0.05)), preferredTimescale: 600)
        if let cg = try? gen.copyCGImage(at: ts, actualTime: nil) {
          let ci = CIImage(cgImage: cg)
          ciFrames.append(ci)
          let ui = UIImage(cgImage: cg)
          if let jpg = ui.jpegData(compressionQuality: 0.65) {
            keyframesBase64.append(jpg.base64EncodedString())
            if idx == 1 || thumbPath.isEmpty {
              try? jpg.write(to: thumbURL, options: .atomic)
              thumbPath = thumbURL.path
            }
          }
        }
      }

      // Compute Luma, Sharpness, & Motion Score via GPU CoreImage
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

      // Golden Segment: skip first/last 12% camera pick-up/put-down shake on clips > 3s
      let bestStart: Double = duration > 3.2 ? min(duration * 0.12, 1.2) : 0.0
      let bestEnd: Double = duration > 3.2 ? max(bestStart + 1.5, duration * 0.88) : duration

      let payload: [String: Any] = [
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
        "keyframesBase64": keyframesBase64,
      ]
      DispatchQueue.main.async {
        result(payload)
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
        // Smooth sub-bass sweep 48Hz -> 130Hz + gentle airy swell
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
    appendU16(1) // PCM
    appendU16(1) // mono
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

  // MARK: - Native GPU AVMutableComposition + CoreImage Cinema Renderer

  private struct RenderedSegmentMeta {
    let timelineStart: Double
    let timelineEnd: Double
    let orientation: CGImagePropertyOrientation
    let transition: String
    let isDropCue: Bool
  }

  private static func cgOrientation(from transform: CGAffineTransform) -> CGImagePropertyOrientation {
    let angle = atan2(transform.b, transform.a)
    if abs(angle - .pi / 2.0) < 0.35 {
      return .right
    } else if abs(angle + .pi / 2.0) < 0.35 {
      return .left
    } else if abs(angle) > 2.5 {
      return .down
    }
    return .up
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

    let format = UIGraphicsImageRendererFormat()
    format.scale = 1.0
    format.opaque = false
    let renderer = UIGraphicsImageRenderer(size: size, format: format)
    let uiImage = renderer.image { ctx in
      let rect = CGRect(origin: .zero, size: size)
      ctx.cgContext.clear(rect)

      let shortSide = min(size.width, size.height)
      let titleSize = max(28.0, shortSide * (style == "a24" ? 0.068 : 0.056))
      let subSize = max(14.0, shortSide * 0.022)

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
        subColor = UIColor(red: 0.90, green: 0.66, blue: 0.23, alpha: 0.92)
        kern = titleSize * 0.14
      case "neon":
        titleFont = UIFont.systemFont(ofSize: titleSize, weight: .heavy)
        subFont = UIFont.monospacedSystemFont(ofSize: subSize, weight: .semibold)
        titleColor = UIColor(red: 0.96, green: 0.80, blue: 0.34, alpha: 0.98)
        subColor = UIColor(red: 0.56, green: 0.92, blue: 0.94, alpha: 0.92)
        kern = titleSize * 0.08
      case "slate":
        titleFont = UIFont.monospacedSystemFont(ofSize: titleSize * 0.85, weight: .bold)
        subFont = UIFont.monospacedSystemFont(ofSize: subSize, weight: .regular)
        titleColor = UIColor(white: 0.96, alpha: 0.95)
        subColor = UIColor(white: 0.78, alpha: 0.88)
        kern = titleSize * 0.10
      default: // mono / minimal
        titleFont = UIFont.systemFont(ofSize: titleSize * 0.9, weight: .light)
        subFont = UIFont.monospacedSystemFont(ofSize: subSize, weight: .medium)
        titleColor = UIColor(white: 0.98, alpha: 0.96)
        subColor = UIColor(white: 0.84, alpha: 0.86)
        kern = titleSize * 0.18
      }

      let para = NSMutableParagraphStyle()
      para.alignment = .center
      para.lineBreakMode = .byWordWrapping

      let shadow = NSShadow()
      shadow.shadowColor = UIColor.black.withAlphaComponent(0.75)
      shadow.shadowBlurRadius = 14
      shadow.shadowOffset = CGSize(width: 0, height: 3)

      let marginX = size.width * 0.10
      let boxW = size.width - marginX * 2.0
      let centerY = size.height * 0.46

      if !cleanTitle.isEmpty {
        let attr = NSAttributedString(
          string: cleanTitle.uppercased(),
          attributes: [
            .font: titleFont,
            .foregroundColor: titleColor,
            .paragraphStyle: para,
            .kern: kern,
            .shadow: shadow,
          ]
        )
        let h = attr.boundingRect(
          with: CGSize(width: boxW, height: size.height * 0.3),
          options: [.usesLineFragmentOrigin, .usesFontLeading],
          context: nil
        ).height
        attr.draw(in: CGRect(x: marginX, y: centerY - h * 0.5, width: boxW, height: h + 8))
      }

      if !cleanSub.isEmpty {
        let attrSub = NSAttributedString(
          string: cleanSub.uppercased(),
          attributes: [
            .font: subFont,
            .foregroundColor: subColor,
            .paragraphStyle: para,
            .kern: subSize * 0.22,
            .shadow: shadow,
          ]
        )
        attrSub.draw(in: CGRect(x: marginX, y: centerY + titleSize * 0.72, width: boxW, height: subSize * 2.5))
      }
    }
    return CIImage(image: uiImage)
  }

  private func renderTimeline(args: [String: Any], result: @escaping FlutterResult) {
    guard let clipDicts = args["clips"] as? [[String: Any]], !clipDicts.isEmpty else {
      result(FlutterError(code: "no_clips", message: "Timeline kosong — tambahkan minimal 1 klip video.", details: nil))
      return
    }

    let aspectRatio = (args["aspectRatio"] as? String) ?? "9:16"
    let resolution = (args["resolution"] as? String) ?? "1080p"
    let fps = max(24, min(60, (args["fps"] as? NSNumber)?.intValue ?? 24))
    let colorProfile = (args["colorProfile"] as? String) ?? "srgb"
    let letterbox = (args["letterbox"] as? Bool) ?? false
    let filmGrain = min(max((args["filmGrain"] as? NSNumber)?.doubleValue ?? 0.0, 0.0), 1.0)
    let vignette = min(max((args["vignette"] as? NSNumber)?.doubleValue ?? 0.0, 0.0), 1.0)
    let cinemaContrast = min(max((args["cinemaContrast"] as? NSNumber)?.doubleValue ?? 0.0, 0.0), 1.0)
    let titleText = (args["titleText"] as? String) ?? ""
    let titleSubtitle = (args["titleSubtitle"] as? String) ?? ""
    let titleStyle = (args["titleStyle"] as? String) ?? "none"

    let musicPath = args["musicPath"] as? String
    let musicStartSec = max(0.0, (args["musicStartSec"] as? NSNumber)?.doubleValue ?? 0.0)
    let musicVolume = Float(min(max((args["musicVolume"] as? NSNumber)?.doubleValue ?? 0.78, 0.0), 1.0))
    let autoDucking = (args["autoDucking"] as? Bool) ?? true
    let enableSfx = (args["enableSfx"] as? Bool) ?? true
    let saveToPhotos = (args["saveToPhotos"] as? Bool) ?? false

    // Target render size (even dimensions for hardware H.264/HEVC)
    let is4K = (resolution == "4k")
    let renderSize: CGSize
    switch aspectRatio {
    case "16:9":
      renderSize = is4K ? CGSize(width: 3840, height: 2160) : CGSize(width: 1920, height: 1080)
    case "2.39:1":
      renderSize = is4K ? CGSize(width: 3840, height: 1608) : CGSize(width: 1920, height: 804)
    case "4:5":
      renderSize = is4K ? CGSize(width: 2160, height: 2700) : CGSize(width: 1080, height: 1350)
    default: // 9:16 Reels / TikTok
      renderSize = is4K ? CGSize(width: 2160, height: 3840) : CGSize(width: 1080, height: 1920)
    }

    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      guard let self = self else { return }

      let composition = AVMutableComposition()
      guard let compVideo = composition.addMutableTrack(
        withMediaType: .video,
        preferredTrackID: kCMPersistentTrackID_Invalid
      ) else {
        DispatchQueue.main.async {
          result(FlutterError(code: "comp_failed", message: "Gagal membuat komposisi video.", details: nil))
        }
        return
      }
      compVideo.preferredTransform = .identity

      let compClipAudio = composition.addMutableTrack(
        withMediaType: .audio,
        preferredTrackID: kCMPersistentTrackID_Invalid
      )

      var segments = [RenderedSegmentMeta]()
      var audioMixParams = [AVMutableAudioMixInputParameters]()
      let clipAudioParams = compClipAudio.map { AVMutableAudioMixInputParameters(track: $0) }
      var clipAudioInserted = false
      var dialogueRanges = [(start: Double, end: Double)]()
      var cursor = CMTime.zero

      for clip in clipDicts {
        guard let path = clip["path"] as? String else { continue }
        let url = URL(fileURLWithPath: path)
        let asset = AVURLAsset(url: url)
        guard let srcVideo = asset.tracks(withMediaType: .video).first else { continue }

        let assetDur = CMTimeGetSeconds(asset.duration)
        guard assetDur > 0.1 else { continue }

        let srcStart = min(max(0.0, (clip["sourceStart"] as? NSNumber)?.doubleValue ?? 0.0), max(0.0, assetDur - 0.15))
        let requestedEnd = (clip["sourceEnd"] as? NSNumber)?.doubleValue ?? assetDur
        let srcEnd = min(assetDur, max(srcStart + 0.15, requestedEnd))
        let srcDur = srcEnd - srcStart
        let speed = min(max((clip["speed"] as? NSNumber)?.doubleValue ?? 1.0, 0.35), 2.5)
        let vol = Float(min(max((clip["volume"] as? NSNumber)?.doubleValue ?? 0.65, 0.0), 1.5))
        let transition = (clip["transition"] as? String) ?? "hard_cut"
        let hasDialogue = (clip["hasDialogue"] as? Bool) ?? false
        let isDropCue = (clip["isDropCue"] as? Bool) ?? false

        let srcRange = CMTimeRange(
          start: CMTime(seconds: srcStart, preferredTimescale: 600),
          duration: CMTime(seconds: srcDur, preferredTimescale: 600)
        )
        let segStartSec = CMTimeGetSeconds(cursor)
        let scaledDurSec = max(0.15, srcDur / speed)
        let scaledDur = CMTime(seconds: scaledDurSec, preferredTimescale: 600)

        do {
          try compVideo.insertTimeRange(srcRange, of: srcVideo, at: cursor)
          if abs(speed - 1.0) > 0.02 {
            compVideo.scaleTimeRange(CMTimeRange(start: cursor, duration: srcRange.duration), toDuration: scaledDur)
          }
          if let dstAudio = compClipAudio,
             let srcAudio = asset.tracks(withMediaType: .audio).first,
             (try? dstAudio.insertTimeRange(srcRange, of: srcAudio, at: cursor)) != nil {
            clipAudioInserted = true
            if abs(speed - 1.0) > 0.02 {
              dstAudio.scaleTimeRange(CMTimeRange(start: cursor, duration: srcRange.duration), toDuration: scaledDur)
            }
            // Smooth non-overlapping J/L-cut fade-in & fade-out ramp on original clip audio
            let fade = min(0.18, scaledDurSec * 0.22)
            clipAudioParams?.setVolumeRamp(
              fromStartVolume: 0.0,
              toEndVolume: vol,
              timeRange: CMTimeRange(start: cursor, duration: CMTime(seconds: fade, preferredTimescale: 600))
            )
            let tailStart = CMTimeAdd(cursor, CMTime(seconds: max(fade + 0.02, scaledDurSec - fade), preferredTimescale: 600))
            let tailDur = max(0.02, scaledDurSec - max(fade + 0.02, scaledDurSec - fade))
            clipAudioParams?.setVolumeRamp(
              fromStartVolume: vol,
              toEndVolume: 0.0,
              timeRange: CMTimeRange(start: tailStart, duration: CMTime(seconds: tailDur, preferredTimescale: 600))
            )
          }

          let segEndSec = segStartSec + scaledDurSec
          segments.append(RenderedSegmentMeta(
            timelineStart: segStartSec,
            timelineEnd: segEndSec,
            orientation: Self.cgOrientation(from: srcVideo.preferredTransform),
            transition: transition,
            isDropCue: isDropCue
          ))
          if hasDialogue && vol > 0.08 {
            dialogueRanges.append((start: segStartSec, end: segEndSec))
          }
          cursor = CMTimeAdd(cursor, scaledDur)
        } catch {
          continue
        }
      }

      let totalDurationSec = CMTimeGetSeconds(cursor)
      guard totalDurationSec > 0.15 && !segments.isEmpty else {
        DispatchQueue.main.async {
          result(FlutterError(code: "empty_timeline", message: "Tidak ada klip valid yang dapat dirender.", details: nil))
        }
        return
      }

      if clipAudioInserted, let cap = clipAudioParams {
        audioMixParams.append(cap)
      } else if let emptyClipAudio = compClipAudio {
        // Never leave an empty audio track inside AVMutableComposition (causes -11800 on iOS!)
        composition.removeTrack(emptyClipAudio)
      }

      // Track 2: Music Track with Smooth Fade + Non-Overlapping Auto-Ducking (-10 dB on dialogue clips!)
      if let mPath = musicPath, !mPath.isEmpty, musicVolume > 0.01 {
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
            let fadeIn = min(0.65, useDur * 0.2)
            let fadeOut = min(1.8, useDur * 0.28)
            let fadeOutStart = max(fadeIn + 0.1, useDur - fadeOut)

            mParams.setVolume(musicVolume, at: .zero)
            mParams.setVolumeRamp(
              fromStartVolume: 0.0,
              toEndVolume: musicVolume,
              timeRange: CMTimeRange(start: .zero, duration: CMTime(seconds: fadeIn, preferredTimescale: 600))
            )
            // Merge adjacent dialogue ranges & clamp strictly between fadeIn and fadeOutStart
            // so AVAudioMix volume ramps NEVER overlap!
            if autoDucking && !dialogueRanges.isEmpty {
              var merged = [(start: Double, end: Double)]()
              for r in dialogueRanges.sorted(by: { $0.start < $1.start }) {
                if let last = merged.last, r.start <= last.end + 0.50 {
                  merged[merged.count - 1].end = max(last.end, r.end)
                } else {
                  merged.append(r)
                }
              }
              let ducked = musicVolume * 0.30 // ~ -10.5 dB
              for d in merged {
                let dStart = max(fadeIn + 0.05, d.start)
                let dEnd = min(fadeOutStart - 0.05, d.end)
                guard dEnd > dStart + 0.65 else { continue }
                mParams.setVolumeRamp(
                  fromStartVolume: musicVolume,
                  toEndVolume: ducked,
                  timeRange: CMTimeRange(
                    start: CMTime(seconds: dStart, preferredTimescale: 600),
                    duration: CMTime(seconds: 0.25, preferredTimescale: 600)
                  )
                )
                mParams.setVolumeRamp(
                  fromStartVolume: ducked,
                  toEndVolume: musicVolume,
                  timeRange: CMTimeRange(
                    start: CMTime(seconds: dEnd - 0.30, preferredTimescale: 600),
                    duration: CMTime(seconds: 0.30, preferredTimescale: 600)
                  )
                )
              }
            }
            mParams.setVolumeRamp(
              fromStartVolume: musicVolume,
              toEndVolume: 0.0,
              timeRange: CMTimeRange(
                start: CMTime(seconds: fadeOutStart, preferredTimescale: 600),
                duration: CMTime(seconds: max(0.05, useDur - fadeOutStart), preferredTimescale: 600)
              )
            )
            audioMixParams.append(mParams)
          } else {
            composition.removeTrack(compMusic)
          }
        }
      }

      // Track 3: Offline Cinema SFX (Sub-Bass Drop Riser + Subtle Transition Whoosh)
      if enableSfx {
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
                if atSec + dur <= totalDurationSec {
                  if (try? compSfx.insertTimeRange(
                    CMTimeRange(start: .zero, duration: CMTime(seconds: dur, preferredTimescale: 600)),
                    of: rTrack,
                    at: CMTime(seconds: atSec, preferredTimescale: 600)
                  )) != nil {
                    sfxCursorEnd = atSec + dur + 0.05
                    sfxInserted = true
                  }
                }
              }
            } else if seg.transition == "flash" || seg.transition == "dissolve",
                      let whooshURL = sfx.whoosh,
                      seg.timelineStart > max(0.5, sfxCursorEnd + 0.2) {
              let wAsset = AVURLAsset(url: whooshURL)
              if let wTrack = wAsset.tracks(withMediaType: .audio).first {
                let atSec = max(sfxCursorEnd, seg.timelineStart - 0.22)
                let dur = min(0.5, CMTimeGetSeconds(wAsset.duration))
                if atSec + dur <= totalDurationSec {
                  if (try? compSfx.insertTimeRange(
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

      // Pre-render cinema opening title overlay once on CPU -> cached CIImage
      let titleCI = Self.renderTitleOverlay(
        size: renderSize,
        title: titleText,
        subtitle: titleSubtitle,
        style: titleStyle
      )
      let targetRect = CGRect(origin: .zero, size: renderSize)

      // GPU Video Composition with Orientation Normalization, Aspect-Fill, Transitions & Global Polish
      let fallbackSeg = segments[segments.count - 1]
      let videoComp = AVMutableVideoComposition(asset: composition) { request in
        let tSec = CMTimeGetSeconds(request.compositionTime)
        let seg = segments.first(where: { tSec >= $0.timelineStart && tSec < $0.timelineEnd })
          ?? fallbackSeg

        var img = request.sourceImage.oriented(seg.orientation)
        let ext = img.extent
        if ext.origin != .zero {
          img = img.transformed(by: CGAffineTransform(translationX: -ext.origin.x, y: -ext.origin.y))
        }

        // Aspect-Fill center crop to renderSize (never stretches!)
        let srcW = max(1.0, img.extent.width)
        let srcH = max(1.0, img.extent.height)
        let scale = max(renderSize.width / srcW, renderSize.height / srcH)
        img = img.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let scaledW = img.extent.width
        let scaledH = img.extent.height
        let dx = (renderSize.width - scaledW) * 0.5
        let dy = (renderSize.height - scaledH) * 0.5
        img = img.transformed(by: CGAffineTransform(translationX: dx, y: dy)).cropped(to: targetRect)

        // Subtle global cinema contrast cohesion
        if cinemaContrast > 0.01 {
          img = img.applyingFilter(
            "CIColorControls",
            parameters: [
              kCIInputContrastKey: 1.0 + cinemaContrast * 0.14,
              kCIInputSaturationKey: 1.0 + cinemaContrast * 0.04,
            ]
          ).cropped(to: targetRect)
        }

        // Subtle vignette
        if vignette > 0.01 {
          img = img.applyingFilter(
            "CIVignette",
            parameters: [
              kCIInputIntensityKey: vignette * 1.15,
              kCIInputRadiusKey: max(renderSize.width, renderSize.height) * 0.72,
            ]
          ).cropped(to: targetRect)
        }

        // Authentic subtle film grain
        if filmGrain > 0.01, let noise = CIFilter(name: "CIRandomGenerator")?.outputImage {
          let shiftX = CGFloat((Int(tSec * 240.0) * 73) % 512)
          let shiftY = CGFloat((Int(tSec * 240.0) * 131) % 512)
          let monoGrain = noise
            .transformed(by: CGAffineTransform(translationX: shiftX, y: shiftY))
            .cropped(to: targetRect)
            .applyingFilter(
              "CIColorMatrix",
              parameters: [
                "inputRVector": CIVector(x: 0.25, y: 0.25, z: 0.25, w: 0),
                "inputGVector": CIVector(x: 0.25, y: 0.25, z: 0.25, w: 0),
                "inputBVector": CIVector(x: 0.25, y: 0.25, z: 0.25, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(filmGrain * 0.09)),
              ]
            )
          img = monoGrain.applyingFilter(
            "CIOverlayBlendMode",
            parameters: [kCIInputBackgroundImageKey: img]
          ).cropped(to: targetRect)
        }

        // Clip transitions (Dip-to-Black, Cross-Dissolve dip, Film Flash) + Global Opening/Ending Fade
        let localIn = tSec - seg.timelineStart
        let localOut = seg.timelineEnd - tSec
        if seg.transition == "dip_black" || seg.transition == "dissolve" {
          let fadeDur = (seg.transition == "dip_black") ? 0.28 : 0.16
          var mult = 1.0
          if localIn < fadeDur && seg.timelineStart > 0.05 {
            mult = min(mult, max(0.0, localIn / fadeDur))
          }
          if localOut < fadeDur && seg.timelineEnd < totalDurationSec - 0.05 {
            mult = min(mult, max(0.0, localOut / fadeDur))
          }
          if mult < 0.999 {
            img = img.applyingFilter(
              "CIColorMatrix",
              parameters: [
                "inputRVector": CIVector(x: CGFloat(mult), y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: CGFloat(mult), z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: CGFloat(mult), w: 0),
              ]
            ).cropped(to: targetRect)
          }
        } else if seg.transition == "flash" && localIn < 0.18 && seg.timelineStart > 0.05 {
          let flashAmt = max(0.0, 1.0 - localIn / 0.18) * 0.55
          let whiteFlash = CIImage(color: CIColor(red: 1.0, green: 0.96, blue: 0.88, alpha: CGFloat(flashAmt)))
            .cropped(to: targetRect)
          img = whiteFlash.composited(over: img).cropped(to: targetRect)
        }

        // Smooth opening fade-in (0.35s) & closing fade-out (0.75s)
        var masterFade = 1.0
        if tSec < 0.35 {
          masterFade = max(0.0, tSec / 0.35)
        } else if totalDurationSec - tSec < 0.75 {
          masterFade = max(0.0, (totalDurationSec - tSec) / 0.75)
        }
        if masterFade < 0.999 {
          img = img.applyingFilter(
            "CIColorMatrix",
            parameters: [
              "inputRVector": CIVector(x: CGFloat(masterFade), y: 0, z: 0, w: 0),
              "inputGVector": CIVector(x: 0, y: CGFloat(masterFade), z: 0, w: 0),
              "inputBVector": CIVector(x: 0, y: 0, z: CGFloat(masterFade), w: 0),
            ]
          ).cropped(to: targetRect)
        }

        // Optional 2.39:1 Anamorphic Cinema Letterbox Bars (on 16:9 / 9:16 frames)
        if letterbox {
          let barH = floor(renderSize.height * (aspectRatio == "9:16" ? 0.11 : 0.125))
          let black = CIImage(color: .black)
          let topBar = black.cropped(to: CGRect(x: 0, y: renderSize.height - barH, width: renderSize.width, height: barH))
          let botBar = black.cropped(to: CGRect(x: 0, y: 0, width: renderSize.width, height: barH))
          img = topBar.composited(over: botBar.composited(over: img)).cropped(to: targetRect)
        }

        // Opening Cinema Title Card (0.35s .. 3.4s with graceful fade-in/out)
        if let titleImg = titleCI, tSec >= 0.25 && tSec <= min(3.6, totalDurationSec - 0.2) {
          let fadeIn = min(1.0, max(0.0, (tSec - 0.25) / 0.45))
          let fadeOut = min(1.0, max(0.0, (min(3.6, totalDurationSec - 0.2) - tSec) / 0.55))
          let alpha = CGFloat(min(fadeIn, fadeOut))
          if alpha > 0.01 {
            let fadedTitle = titleImg.applyingFilter(
              "CIColorMatrix",
              parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: alpha)]
            )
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

      let outDir = Self.docsSubdir("cinecut_exports")
      let outURL = outDir.appendingPathComponent("CINECUT_\(Int(Date().timeIntervalSince1970)).mp4")
      try? FileManager.default.removeItem(at: outURL)

      let availablePresets = AVAssetExportSession.exportPresets(compatibleWith: composition)
      let preset: String
      if availablePresets.contains(AVAssetExportPresetHEVCHighestQuality) {
        preset = AVAssetExportPresetHEVCHighestQuality
      } else {
        preset = AVAssetExportPresetHighestQuality
      }

      guard let exporter = AVAssetExportSession(asset: composition, presetName: preset) else {
        DispatchQueue.main.async {
          result(FlutterError(code: "exporter_init", message: "Gagal inisialisasi AVAssetExportSession.", details: nil))
        }
        return
      }

      exporter.outputURL = outURL
      exporter.outputFileType = .mp4
      exporter.shouldOptimizeForNetworkUse = true
      exporter.videoComposition = videoComp
      if !audioMixParams.isEmpty {
        let mix = AVMutableAudioMix()
        mix.inputParameters = audioMixParams
        exporter.audioMix = mix
      }

      DispatchQueue.main.async {
        self.activeExportSession?.cancelExport()
        self.activeExportSession = exporter
        self.exportProgressTimer?.invalidate()
        self.exportProgressTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self, weak exporter] _ in
          guard let self = self, let exp = exporter else { return }
          self.channel?.invokeMethod("renderProgress", arguments: Double(exp.progress))
        }
      }

      exporter.exportAsynchronously {
        DispatchQueue.main.async {
          self.exportProgressTimer?.invalidate()
          self.exportProgressTimer = nil
          self.activeExportSession = nil
          Self.sharedCIContext.clearCaches()

          if exporter.status == .completed {
            self.channel?.invokeMethod("renderProgress", arguments: 1.0)
            if saveToPhotos {
              self.saveVideoToPhotosInternal(outURL) { _ in }
            }
            result([
              "path": outURL.path,
              "duration": totalDurationSec,
              "width": Int(renderSize.width),
              "height": Int(renderSize.height),
            ])
          } else if exporter.status == .cancelled {
            result(FlutterError(code: "cancelled", message: "Render dibatalkan.", details: nil))
          } else {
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
      let thumbDir = Self.docsSubdir("cinecut_thumbs")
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
    if let old = pendingResult {
      old([])
    }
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
    let destDir = docs.appendingPathComponent("cinecut_media", isDirectory: true)
    try? FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)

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
