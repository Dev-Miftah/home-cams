import Flutter
import UIKit
import Vision

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "HomeCamsPersonDetector") {
      PersonDetector.register(messenger: registrar.messenger())
    }
  }
}

// On-device person detection for motion events (Dart side: person_detector.dart),
// the same as macos/Runner/MainFlutterWindow.swift. Upper-body mode so people seen
// only from the chest or head up still count.
enum PersonDetector {
  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "home_cams/vision", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "detectHumans",
            let args = call.arguments as? [String: Any],
            let pixels = args["bgra"] as? FlutterStandardTypedData,
            let width = args["width"] as? Int,
            let height = args["height"] as? Int,
            let stride = args["stride"] as? Int
      else {
        result(FlutterMethodNotImplemented)
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        let people = detect(pixels.data, width: width, height: height, stride: stride)
        DispatchQueue.main.async { result(people) }
      }
    }
  }

  private static func detect(_ data: Data, width: Int, height: Int, stride: Int) -> [[String: Double]] {
    // mpv frames are BGRX bytes: 32-bit little-endian with the unused byte first.
    let info = CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue)
    guard let provider = CGDataProvider(data: data as CFData),
          let image = CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: stride,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info, provider: provider,
            decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    else { return [] }

    let request = VNDetectHumanRectanglesRequest()
    request.upperBodyOnly = true
    do {
      try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
    } catch {
      return []
    }
    // Vision boxes are normalised with the origin at the bottom-left; flip to top-left.
    return (request.results ?? []).map { o in
      let b = o.boundingBox
      return ["x": Double(b.minX), "y": Double(1 - b.maxY), "w": Double(b.width), "h": Double(b.height), "c": Double(o.confidence)]
    }
  }
}
