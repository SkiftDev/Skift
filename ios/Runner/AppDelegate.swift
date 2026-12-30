import CommonCrypto
import AVFoundation
import Flutter
import Photos
import Security
import UIKit

// One job per visible track. Files stay local and only the overview is sent to Flutter.
private final class WaveformJob {
  let id: Int
  private let lock = NSLock()
  private var stopped = false
  init(_ id: Int) { self.id = id }

  func cancel() {
    lock.lock()
    stopped = true
    lock.unlock()
  }

  private var cancelled: Bool {
    lock.lock()
    defer { lock.unlock() }
    return stopped
  }

  func scan(path: String, start: Int, length: Int, bins: Int) -> FlutterStandardTypedData? {
    guard !cancelled, path.hasPrefix("/"), (0...2147483647).contains(start),
          (1...7200000).contains(length), (1...8192).contains(bins),
          let file = try? AVAudioFile(forReading: URL(fileURLWithPath: path),
                                      commonFormat: .pcmFormatFloat32, interleaved: false) else { return nil }
    let format = file.processingFormat
    let rate = format.sampleRate
    let channels = min(Int(format.channelCount), 2)
    guard rate >= 8000, rate <= 384000, channels > 0,
          let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) else { return nil }
    let offset = Int64(Double(start) * rate / 1000)
    guard offset < file.length else { return nil }
    file.framePosition = offset
    let total = Int(Double(length) * rate / 1000)
    let a = 1 - exp(-2 * Double.pi * 200 / rate)
    let b = 1 - exp(-2 * Double.pi * 2200 / rate)
    var low = [0.0, 0.0], smooth = [0.0, 0.0]
    var peaks = [Double](repeating: 0, count: bins)
    var energy = peaks, bass = peaks, mids = peaks, highs = peaks
    var counts = [Int](repeating: 0, count: bins)
    var frame = 0
    let deadline = ProcessInfo.processInfo.systemUptime + 60
    while frame < total {
      guard !cancelled, ProcessInfo.processInfo.systemUptime < deadline else { return nil }
      do { try file.read(into: buffer, frameCount: AVAudioFrameCount(min(4096, total - frame))) }
      catch { return nil }
      guard buffer.frameLength > 0, let pcm = buffer.floatChannelData else { break }
      for i in 0..<Int(buffer.frameLength) {
        let k = frame * bins / total
        for ch in 0..<channels {
          let value = Double(pcm[ch][i])
          guard value.isFinite else { return nil }
          let x = min(1, max(-1, value))
          low[ch] += a * (x - low[ch])
          smooth[ch] += b * (x - smooth[ch])
          let mid = smooth[ch] - low[ch], high = x - smooth[ch]
          bass[k] += low[ch] * low[ch]
          mids[k] += mid * mid
          highs[k] += high * high
          peaks[k] = max(peaks[k], abs(x))
          energy[k] += x * x
          counts[k] += 1
        }
        frame += 1
      }
    }
    guard counts.filter({ $0 > 0 }).count * 100 >= bins * 95 else { return nil }
    var result = Data(count: bins * 4)
    for k in 0..<bins where counts[k] > 0 {
      let power = bass[k] + mids[k] + highs[k] + 1e-18
      result[k*4] = UInt8((255 * peaks[k]).rounded())
      result[k*4+1] = UInt8((255 * sqrt(energy[k] / Double(counts[k]))).rounded())
      result[k*4+2] = UInt8(255 * bass[k] / power)
      result[k*4+3] = UInt8(255 * highs[k] / power)
    }
    return FlutterStandardTypedData(bytes: result)
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var deskPowerObserver: NSObjectProtocol?
  private var previousMonitoring = false
  private var previousIdle = false

  private func syncDeskPower() {
    let state = UIDevice.current.batteryState
    UIApplication.shared.isIdleTimerDisabled = previousIdle || state == .charging || state == .full
  }

  private func watchDeskPower(_ enabled: Bool) {
    guard enabled != (deskPowerObserver != nil) else { return }
    if enabled {
      previousMonitoring = UIDevice.current.isBatteryMonitoringEnabled
      previousIdle = UIApplication.shared.isIdleTimerDisabled
      UIDevice.current.isBatteryMonitoringEnabled = true
      deskPowerObserver = NotificationCenter.default.addObserver(
        forName: UIDevice.batteryStateDidChangeNotification, object: nil, queue: .main
      ) { [weak self] _ in self?.syncDeskPower() }
      syncDeskPower()
    } else if let observer = deskPowerObserver {
      NotificationCenter.default.removeObserver(observer)
      deskPowerObserver = nil
      UIApplication.shared.isIdleTimerDisabled = previousIdle
      UIDevice.current.isBatteryMonitoringEnabled = previousMonitoring
    }
  }

  private static func automixWindow(_ path: String, _ start: Int, _ length: Int) -> FlutterStandardTypedData? {
    guard let file = try? AVAudioFile(forReading: URL(fileURLWithPath: path),
                                      commonFormat: .pcmFormatFloat32, interleaved: false) else { return nil }
    let format = file.processingFormat
    let rate = format.sampleRate
    let channels = Int(format.channelCount)
    guard rate >= 8000, rate <= 384000, (1...16).contains(channels),
          let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) else { return nil }
    let offset = Int64(Double(start) * rate / 1000)
    guard offset < file.length else { return nil }
    file.framePosition = offset
    var samples = [Float](repeating: 0, count: length * 8)
    var counts = [Int](repeating: 0, count: samples.count)
    var frame = 0
    let total = Int(Double(length) * rate / 1000)
    while frame < total {
      do { try file.read(into: buffer, frameCount: AVAudioFrameCount(min(4096, total - frame))) }
      catch { return nil }
      guard buffer.frameLength > 0, let data = buffer.floatChannelData else { break }
      for i in 0..<Int(buffer.frameLength) {
        let bin = Int(Double(frame) * 8000 / rate)
        for ch in 0..<channels { samples[bin] += data[ch][i] }
        counts[bin] += channels
        frame += 1
      }
    }
    guard frame >= total * 95 / 100 else { return nil }
    for i in samples.indices { samples[i] /= Float(max(1, counts[i])) }
    return samples.withUnsafeBytes { FlutterStandardTypedData(bytes: Data($0)) }
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    if let controller = window?.rootViewController as? FlutterViewController {
      let desk = FlutterMethodChannel(name: "com.skift.app/window_focus", binaryMessenger: controller.binaryMessenger)
      desk.setMethodCallHandler { [weak self] call, result in
        guard call.method == "watchDeskPower" else { result(FlutterMethodNotImplemented); return }
        self?.watchDeskPower(call.arguments as? Bool ?? false)
        result(true)
      }
      let worker = DispatchQueue(label: "com.skift.app.waveform", qos: .utility)
      let waveform = FlutterMethodChannel(
        name: "com.skift.app/waveform", binaryMessenger: controller.binaryMessenger
      )
      var current: WaveformJob?
      waveform.setMethodCallHandler { call, result in
        guard let args = call.arguments as? [String: Any], let id = args["job"] as? Int
        else { result(nil); return }
        if call.method == "cancel" {
          if current?.id == id { current?.cancel() }
          result(nil)
          return
        }
        guard call.method == "analyze", let path = args["path"] as? String,
              let start = args["startMs"] as? Int, let length = args["lengthMs"] as? Int,
              let bins = args["bins"] as? Int else { result(nil); return }
        current?.cancel()
        let job = WaveformJob(id)
        current = job
        worker.async {
          let overview = job.scan(path: path, start: start, length: length, bins: bins)
          DispatchQueue.main.async { result(overview) }
        }
      }
      let analysis = DispatchQueue(label: "com.skift.app.automix", qos: .utility)
      let automix = FlutterMethodChannel(
        name: "com.skift.app/automix", binaryMessenger: controller.binaryMessenger
      )
      automix.setMethodCallHandler { call, result in
        guard call.method == "window", let args = call.arguments as? [String: Any],
              let path = args["path"] as? String, path.hasPrefix("/"),
              let start = args["startMs"] as? Int, start >= 0,
              let length = args["lengthMs"] as? Int, (1...16000).contains(length)
        else { result(nil); return }
        analysis.async {
          let pcm = AppDelegate.automixWindow(path, start, length)
          DispatchQueue.main.async { result(pcm) }
        }
      }
      let launcher = FlutterMethodChannel(
        name: "com.skift.app/launcher", binaryMessenger: controller.binaryMessenger
      )
      launcher.setMethodCallHandler { call, result in
        switch call.method {
        case "current":
          result(application.alternateIconName ?? "original")
        case "apply":
          guard application.supportsAlternateIcons,
                let icon = call.arguments as? String,
                ["original", "snow", "arctic", "amethyst", "coral", "matcha"].contains(icon) else {
            result(FlutterError(code: "ICON", message: "Icon unavailable", details: nil))
            return
          }
          application.setAlternateIconName(icon == "original" ? nil : icon) { error in
            DispatchQueue.main.async {
              if let error = error {
                result(FlutterError(code: "ICON", message: error.localizedDescription, details: nil))
              } else {
                result(nil)
              }
            }
          }
        default:
          result(FlutterMethodNotImplemented)
        }
      }

      let deviceIdentityChannel = FlutterMethodChannel(
        name: "com.skift.app/device_identity",
        binaryMessenger: controller.binaryMessenger
      )
      deviceIdentityChannel.setMethodCallHandler { call, result in
        guard call.method == "getHardwareIdentity" else {
          result(FlutterMethodNotImplemented)
          return
        }
        result(AppDelegate.resolvePersistentIosIdentity())
      }

      let shareChannel = FlutterMethodChannel(
        name: "com.skift.app/share",
        binaryMessenger: controller.binaryMessenger
      )
      shareChannel.setMethodCallHandler { [weak controller] call, result in
        if call.method == "saveImageToGallery" {
          guard let args = call.arguments as? [String: Any],
                let bytes = args["bytes"] as? FlutterStandardTypedData else {
            result(false)
            return
          }
          PHPhotoLibrary.shared().performChanges({
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: .photo, data: bytes.data, options: nil)
          }) { success, error in
            DispatchQueue.main.async {
              if success {
                result("photos")
              } else {
                result(FlutterError(code: "SAVE_IMAGE_ERROR", message: error?.localizedDescription, details: nil))
              }
            }
          }
          return
        }
        if call.method == "openUrl" {
          guard
            let args = call.arguments as? [String: Any],
            let rawUrl = (args["url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
            let url = URL(string: rawUrl),
            let scheme = url.scheme?.lowercased(),
            (scheme == "https" || scheme == "http"),
            url.host != nil
          else {
            result(false)
            return
          }
          DispatchQueue.main.async {
            UIApplication.shared.open(url, options: [:]) { opened in
              result(opened)
            }
          }
          return
        }
        guard call.method == "shareText" else {
          result(FlutterMethodNotImplemented)
          return
        }
        guard
          let args = call.arguments as? [String: Any],
          let text = (args["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
          !text.isEmpty,
          let host = controller
        else {
          result(false)
          return
        }
        let subject = (args["subject"] as? String) ?? ""
        let activityVC = UIActivityViewController(
          activityItems: [text],
          applicationActivities: nil
        )
        if !subject.isEmpty {
          activityVC.setValue(subject, forKey: "subject")
        }
        if let popover = activityVC.popoverPresentationController {
          popover.sourceView = host.view
          popover.sourceRect = CGRect(
            x: host.view.bounds.midX,
            y: host.view.bounds.midY,
            width: 1,
            height: 1
          )
          popover.permittedArrowDirections = []
        }
        host.present(activityVC, animated: true) {
          result(true)
        }
      }
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private static let keychainService = "com.skift.app.device_identity"
  private static let keychainAccount = "persistent_device_uid_v1"

  private static func resolvePersistentIosIdentity() -> [String: Any?] {
    var uid = readKeychainUid()
    if uid == nil {
      let seed = (UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString)
        + ":" + UUID().uuidString
      let derived = "lrb_ios_" + String(sha256Hex(seed).prefix(32))
      if writeKeychainUid(derived) {
        uid = derived
      } else {
        uid = derived
      }
    }
    var anchors: [String] = []
    if let resolvedUid = uid {
      anchors.append("ios:" + String(sha256Hex("larrbi:anchor:ios:v1:" + resolvedUid).prefix(32)))
    }
    if let idfv = UIDevice.current.identifierForVendor?.uuidString, !idfv.isEmpty {
      anchors.append("idfv:" + String(sha256Hex("larrbi:anchor:idfv:v1:" + idfv).prefix(32)))
    }
    return [
      "platform": "ios",
      "canonicalDeviceUid": uid,
      "anchors": anchors,
      "hasKeychain": uid != nil,
    ]
  }

  private static func readKeychainUid() -> String? {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: keychainService,
      kSecAttrAccount as String: keychainAccount,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    guard status == errSecSuccess, let data = item as? Data,
      let value = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
      value.count >= 6
    else {
      return nil
    }
    return value
  }

  @discardableResult
  private static func writeKeychainUid(_ value: String) -> Bool {
    guard let data = value.data(using: .utf8) else { return false }
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: keychainService,
      kSecAttrAccount as String: keychainAccount,
    ]
    let attrs: [String: Any] = [
      kSecValueData as String: data,
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    ]
    let updateStatus = SecItemUpdate(query as CFDictionary, attrs as CFDictionary)
    if updateStatus == errSecSuccess {
      return true
    }
    var addQuery = query
    addQuery[kSecValueData as String] = data
    addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    return SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess
  }

  private static func sha256Hex(_ input: String) -> String {
    let data = Data(input.utf8)
    var hash = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
    data.withUnsafeBytes { bytes in
      _ = CC_SHA256(bytes.baseAddress, CC_LONG(data.count), &hash)
    }
    return hash.map { String(format: "%02x", $0) }.joined()
  }
}
