import Cocoa
import FlutterMacOS
import Vision

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    // First launch: a size that fits two 16:9 cameras side by side. After that
    // macOS restores whatever size and position the window was left at.
    let autosaveName = "HomeCamsMainWindow"
    if !self.setFrameUsingName(autosaveName) {
      self.setContentSize(NSSize(width: 1280, height: 440))
      self.center()
    }
    self.setFrameAutosaveName(autosaveName)
    self.backgroundColor = NSColor.black

    RegisterGeneratedPlugins(registry: flutterViewController)
    PersonDetector.register(messenger: flutterViewController.engine.binaryMessenger)
    SystemActions.register(messenger: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}

// Small macOS helpers (Dart side: app_folders.dart).
enum SystemActions {
  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "home_cams/system", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any]
      switch call.method {
      case "reveal":
        guard let path = args?["path"] as? String else { return result(FlutterMethodNotImplemented) }
        result(NSWorkspace.shared.open(URL(fileURLWithPath: path, isDirectory: true)))
      case "openUrl":
        // Only web links (setup guides); never arbitrary file or app URLs.
        guard let text = args?["url"] as? String, let url = URL(string: text), url.scheme == "https"
        else { return result(false) }
        result(NSWorkspace.shared.open(url))
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

// On-device person detection for motion events (Dart side: person_detector.dart).
// Upper-body mode so people seen only from the chest or head up still count.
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
