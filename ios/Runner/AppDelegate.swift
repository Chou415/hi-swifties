import Flutter
import UIKit
import Photos
import PhotosUI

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
    // registrar(forPlugin:) 返回可选值，必须解包后再注册
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "HiSwiftiesNative") {
      HiSwiftiesNative.register(with: registrar)
    }
  }
}

/// iOS 侧补齐 `hi_swifties/native` 通道。
///
/// 之前这些方法在 iOS 上一个都没实现，Dart 侧拿到的永远是 null，
/// 界面表现就是「点了没反应」——保存到相册、存图、选图都受影响。
final class HiSwiftiesNative: NSObject, FlutterPlugin, PHPickerViewControllerDelegate {
  private var pendingPick: FlutterResult?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "hi_swifties/native",
      binaryMessenger: registrar.messenger()
    )
    let instance = HiSwiftiesNative()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "pickImage":
      presentPicker(result: result)
    case "saveToGallery":
      let args = call.arguments as? [String: Any]
      saveToGallery(args: args ?? [:], result: result)
    case "saveLocalImage":
      let args = call.arguments as? [String: Any]
      if let path = args?["path"] as? String {
        result(copyToDocuments(path: path))
      } else {
        result(nil)
      }
    case "saveImage":
      let args = call.arguments as? [String: Any]
      if let b64 = args?["base64"] as? String, let data = Data(base64Encoded: b64) {
        result(writeToDocuments(data: data, name: "img_\(Int(Date().timeIntervalSince1970)).png"))
      } else {
        result(nil)
      }
    case "openUrl":
      let args = call.arguments as? [String: Any]
      guard let raw = args?["url"] as? String, let url = URL(string: raw) else {
        result(false)
        return
      }
      UIApplication.shared.open(url, options: [:]) { ok in result(ok) }
    case "updateDir", "installApk", "canInstallApk", "openInstallSettings":
      // iOS 没有侧载安装这条链路，明确返回不可用，别让上层误会成成功
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - 选图

  private func presentPicker(result: @escaping FlutterResult) {
    guard pendingPick == nil else {
      result(FlutterError(code: "already_active", message: "相册还没关掉", details: nil))
      return
    }
    guard let host = Self.topViewController() else {
      result(FlutterError(code: "no_host", message: "找不到可用的界面", details: nil))
      return
    }
    var config = PHPickerConfiguration(photoLibrary: PHPhotoLibrary.shared())
    config.filter = .images
    config.selectionLimit = 1
    let picker = PHPickerViewController(configuration: config)
    picker.delegate = self
    pendingPick = result
    host.present(picker, animated: true)
  }

  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    guard let provider = results.first?.itemProvider,
          provider.canLoadObject(ofClass: UIImage.self) else {
      finishPick(nil)
      return
    }
    provider.loadObject(ofClass: UIImage.self) { [weak self] object, error in
      guard let self else { return }
      guard let image = object as? UIImage,
            let data = Self.jpegData(image, maxEdge: 1600, quality: 0.82) else {
        DispatchQueue.main.async {
          self.finishPick(FlutterError(
            code: "decode_failed",
            message: error?.localizedDescription ?? "图片读取失败",
            details: nil
          ))
        }
        return
      }
      let path = Self.writeTemp(data: data, suffix: ".jpg")
      DispatchQueue.main.async { self.finishPick(path) }
    }
  }

  private func finishPick(_ value: Any?) {
    guard let pending = pendingPick else { return }
    pendingPick = nil
    if let err = value as? FlutterError {
      pending(err)
    } else {
      pending(value)
    }
  }

  // MARK: - 保存到相册

  private func saveToGallery(args: [String: Any], result: @escaping FlutterResult) {
    var data: Data?
    if let b64 = args["base64"] as? String {
      data = Data(base64Encoded: b64)
    } else if let path = args["path"] as? String {
      data = try? Data(contentsOf: URL(fileURLWithPath: path))
    }
    guard let imageData = data, let image = UIImage(data: imageData) else {
      result(FlutterError(code: "no_image", message: "没有可保存的图片", details: nil))
      return
    }
    PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
      guard status == .authorized || status == .limited else {
        DispatchQueue.main.async {
          result(FlutterError(code: "denied", message: "没有相册写入权限", details: nil))
        }
        return
      }
      PHPhotoLibrary.shared().performChanges {
        PHAssetChangeRequest.creationRequestForAsset(from: image)
      } completionHandler: { ok, error in
        DispatchQueue.main.async {
          if ok {
            result(true)
          } else {
            result(FlutterError(
              code: "save_failed",
              message: error?.localizedDescription ?? "保存失败",
              details: nil
            ))
          }
        }
      }
    }
  }

  // MARK: - 文件与图像

  static func jpegData(_ image: UIImage, maxEdge: CGFloat, quality: CGFloat) -> Data? {
    let size = image.size
    guard size.width > 0, size.height > 0 else { return nil }
    let scale = min(1, maxEdge / max(size.width, size.height))
    if scale >= 1 {
      return image.jpegData(compressionQuality: quality)
    }
    let target = CGSize(width: floor(size.width * scale), height: floor(size.height * scale))
    let format = UIGraphicsImageRendererFormat.default()
    format.scale = 1
    let renderer = UIGraphicsImageRenderer(size: target, format: format)
    let redrawn = renderer.image { _ in
      image.draw(in: CGRect(origin: .zero, size: target))
    }
    return redrawn.jpegData(compressionQuality: quality)
  }

  static func writeTemp(data: Data, suffix: String) -> String? {
    let name = "hs_pick_\(UUID().uuidString)\(suffix)"
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
    do {
      try data.write(to: url, options: .atomic)
      return url.path
    } catch {
      return nil
    }
  }

  private func copyToDocuments(path: String) -> String? {
    let src = URL(fileURLWithPath: path)
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let ext = src.pathExtension.isEmpty ? "jpg" : src.pathExtension
    let dst = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("img_\(UUID().uuidString).\(ext)")
    do {
      try FileManager.default.copyItem(at: src, to: dst)
      return dst.path
    } catch {
      return nil
    }
  }

  private func writeToDocuments(data: Data, name: String) -> String? {
    let dst = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
      .appendingPathComponent(name)
    do {
      try data.write(to: dst, options: .atomic)
      return dst.path
    } catch {
      return nil
    }
  }

  static func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let window = scenes.flatMap { $0.windows }.first { $0.isKeyWindow }
      ?? scenes.first?.windows.first
    var top = window?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }
}
