import Flutter
import NidThirdPartyLogin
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
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "HaruChipReceiptOCR") else { return }
    let channel = FlutterMethodChannel(name: "com.haruchip.app/receipt_ocr", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      guard call.method == "recognize" else { result(FlutterMethodNotImplemented); return }
      guard let args = call.arguments as? [String: Any], let path = args["path"] as? String else {
        result(FlutterError(code: "INVALID_IMAGE", message: "이미지를 확인해 주세요.", details: nil)); return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let request = VNRecognizeTextRequest()
          request.recognitionLevel = .accurate
          let languages = try request.supportedRecognitionLanguages()
          guard languages.contains("ko-KR") else {
            DispatchQueue.main.async { result(FlutterError(code: "OCR_UNAVAILABLE", message: "한국어 인식을 지원하지 않는 기기입니다.", details: nil)) }
            return
          }
          request.recognitionLanguages = ["ko-KR", "en-US"]
          let handler = VNImageRequestHandler(url: URL(fileURLWithPath: path), options: [:])
          try handler.perform([request])
          let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
          DispatchQueue.main.async { result(text) }
        } catch {
          DispatchQueue.main.async { result(FlutterError(code: "OCR_FAILED", message: "이미지를 인식하지 못했습니다.", details: nil)) }
        }
      }
    }
  }
}

class SceneDelegate: FlutterSceneDelegate {
  // 네이버 앱에서 돌아오는 로그인 결과 처리 (flutter_naver_login 2.1+). 그 외 URL(카카오·구글)은 플러그인에 넘긴다.
  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    for context in URLContexts {
      if NidOAuth.shared.handleURL(context.url) == true {
        return
      }
    }
    super.scene(scene, openURLContexts: URLContexts)
  }
}
