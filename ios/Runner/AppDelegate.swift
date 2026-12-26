import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var videoToolsChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "messenger/video_tools",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "concatVideos" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard
        let args = call.arguments as? [String: Any],
        let inputs = args["inputs"] as? [String], !inputs.isEmpty,
        let outputPath = args["output"] as? String, !outputPath.isEmpty
      else {
        result(
          FlutterError(
            code: "invalid_args",
            message: "Не указаны фрагменты видео",
            details: nil
          )
        )
        return
      }
      if inputs.count == 1 {
        result(inputs[0])
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let merged = try AppDelegate.concatVideos(inputs: inputs, outputPath: outputPath)
          DispatchQueue.main.async { result(merged) }
        } catch {
          DispatchQueue.main.async {
            result(
              FlutterError(
                code: "concat_failed",
                message: error.localizedDescription,
                details: nil
              )
            )
          }
        }
      }
    }
    videoToolsChannel = channel
  }

  private static func concatError(_ message: String) -> NSError {
    return NSError(
      domain: "messenger.video_tools",
      code: 1,
      userInfo: [NSLocalizedDescriptionKey: message]
    )
  }

  private static func concatVideos(inputs: [String], outputPath: String) throws -> String {
    let fileManager = FileManager.default
    for input in inputs {
      if !fileManager.fileExists(atPath: input) {
        throw concatError("Фрагмент видео не найден")
      }
    }
    let outputURL = URL(fileURLWithPath: outputPath)
    try? fileManager.removeItem(at: outputURL)
    try? fileManager.createDirectory(
      at: outputURL.deletingLastPathComponent(),
      withIntermediateDirectories: true
    )

    let composition = AVMutableComposition()
    guard
      let videoTrack = composition.addMutableTrack(
        withMediaType: .video,
        preferredTrackID: kCMPersistentTrackID_Invalid
      )
    else {
      throw concatError("Не удалось создать видеодорожку")
    }
    let audioTrack = composition.addMutableTrack(
      withMediaType: .audio,
      preferredTrackID: kCMPersistentTrackID_Invalid
    )

    var cursor = CMTime.zero
    var videoTransform = CGAffineTransform.identity
    var hasTransform = false

    for input in inputs {
      let asset = AVURLAsset(url: URL(fileURLWithPath: input))
      guard let sourceVideo = asset.tracks(withMediaType: .video).first else {
        throw concatError("В записи нет видеодорожки")
      }
      let segmentDuration = sourceVideo.timeRange.duration
      guard segmentDuration > CMTime.zero else {
        continue
      }
      let videoRange = CMTimeRange(start: CMTime.zero, duration: segmentDuration)
      try videoTrack.insertTimeRange(videoRange, of: sourceVideo, at: cursor)
      if !hasTransform {
        videoTransform = sourceVideo.preferredTransform
        hasTransform = true
      }
      if let audioTrack = audioTrack,
        let sourceAudio = asset.tracks(withMediaType: .audio).first
      {
        let audioDuration = CMTimeMinimum(sourceAudio.timeRange.duration, segmentDuration)
        if audioDuration > CMTime.zero {
          let audioRange = CMTimeRange(start: CMTime.zero, duration: audioDuration)
          try? audioTrack.insertTimeRange(audioRange, of: sourceAudio, at: cursor)
        }
      }
      cursor = CMTimeAdd(cursor, segmentDuration)
    }

    if hasTransform {
      videoTrack.preferredTransform = videoTransform
    }

    guard
      let export = AVAssetExportSession(
        asset: composition,
        presetName: AVAssetExportPresetPassthrough
      )
    else {
      throw concatError("Не удалось подготовить экспорт видео")
    }
    export.outputURL = outputURL
    export.outputFileType = .mp4
    export.shouldOptimizeForNetworkUse = true

    let semaphore = DispatchSemaphore(value: 0)
    export.exportAsynchronously {
      semaphore.signal()
    }
    semaphore.wait()

    if export.status != .completed {
      try? fileManager.removeItem(at: outputURL)
      throw export.error ?? concatError("Не удалось склеить видео")
    }
    return outputPath
  }
}
