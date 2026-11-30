import Flutter
import UIKit

#if canImport(FoundationModels)
import FoundationModels
#endif

@main
@objc class AppDelegate: FlutterAppDelegate {
  private let hybridAiChannelName = "com.outside.outside/hybrid_ai"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: hybridAiChannelName,
        binaryMessenger: controller.binaryMessenger
      )
      channel.setMethodCallHandler { [weak self] call, result in
        self?.handleHybridAiCall(call: call, result: result)
      }
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func handleHybridAiCall(call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "checkOnDeviceStatus":
      result(checkAppleFoundationModelStatus())

    case "generateHybridContent":
      guard let args = call.arguments as? [String: Any],
            let prompt = args["prompt"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing prompt", details: nil))
        return
      }
      let systemInstruction = args["systemInstruction"] as? String
      let mode = args["mode"] as? String ?? "prefer_on_device"

      if mode == "only_in_cloud" {
        result(FlutterError(
          code: "CLOUD_REQUESTED",
          message: "Cloud-only mode requested; routing to Firebase AI Logic cloud SDK.",
          details: nil
        ))
        return
      }

      runAppleFoundationModel(
        prompt: prompt,
        systemInstruction: systemInstruction,
        result: result
      )

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func checkAppleFoundationModelStatus() -> [String: Any] {
    #if canImport(FoundationModels)
    if #available(iOS 26.0, *) {
      switch SystemLanguageModel.default.availability {
      case .available:
        return [
          "available": true,
          "engine": "Apple Foundation Models",
          "platform": "ios",
          "detail": "Apple Intelligence on-device model is ready (with Firebase AI Logic cloud fallback)."
        ]
      case .unavailable(let reason):
        return [
          "available": false,
          "engine": "Gemini Cloud (Fallback)",
          "platform": "ios",
          "detail": "Apple Foundation Models unavailable (\(reason)); Firebase AI Logic cloud fallback active."
        ]
      @unknown default:
        return [
          "available": false,
          "engine": "Gemini Cloud (Fallback)",
          "platform": "ios",
          "detail": "Unknown on-device status; Firebase AI Logic cloud fallback active."
        ]
      }
    }
    #endif

    return [
      "available": false,
      "engine": "Gemini Cloud (Fallback)",
      "platform": "ios",
      "detail": "Requires iOS 26+ with Apple Intelligence for on-device model; Firebase AI Logic cloud fallback active."
    ]
  }

  private func runAppleFoundationModel(
    prompt: String,
    systemInstruction: String?,
    result: @escaping FlutterResult
  ) {
    #if canImport(FoundationModels)
    if #available(iOS 26.0, *) {
      guard case .available = SystemLanguageModel.default.availability else {
        result(FlutterError(
          code: "ON_DEVICE_UNAVAILABLE",
          message: "Apple Foundation Models unavailable on this device.",
          details: nil
        ))
        return
      }

      let startTime = Date()
      Task {
        do {
          let session: LanguageModelSession
          if let instruction = systemInstruction, !instruction.isEmpty {
            session = LanguageModelSession(instructions: instruction)
          } else {
            session = LanguageModelSession()
          }

          let response = try await session.respond(to: prompt)
          let elapsedMs = Int(Date().timeIntervalSince(startTime) * 1000)

          DispatchQueue.main.async {
            result([
              "text": response.content,
              "inferenceSource": "ON_DEVICE",
              "engine": "Apple Foundation Models",
              "latencyMs": elapsedMs
            ])
          }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(
              code: "ON_DEVICE_FAILED",
              message: error.localizedDescription,
              details: nil
            ))
          }
        }
      }
      return
    }
    #endif

    result(FlutterError(
      code: "ON_DEVICE_UNAVAILABLE",
      message: "Apple Foundation Models requires iOS 26+ with Apple Intelligence.",
      details: nil
    ))
  }
}
