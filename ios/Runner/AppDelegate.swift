import AVFAudio
import Flutter
import UIKit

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
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "TalkbackInput") else {
      return
    }
    FlutterMethodChannel(name: "xiaotai/audio_input", binaryMessenger: registrar.messenger())
      .setMethodCallHandler { call, result in
        guard call.method == "inspect" else {
          result(FlutterMethodNotImplemented)
          return
        }
        let session = AVAudioSession.sharedInstance()
        // Never activate or reroute the playback session for a probe. Before
        // an input route exists zero channels alone do not indicate failure.
        guard [.record, .playAndRecord, .multiRoute].contains(session.category),
              session.sampleRate > 0 else {
          result(nil)
          return
        }
        if !session.currentRoute.inputs.isEmpty {
          result(["devices": session.currentRoute.inputs.count,
                  "channels": session.inputNumberOfChannels])
        } else if let inputs = session.availableInputs, inputs.isEmpty,
                  !session.isInputAvailable, session.maximumInputNumberOfChannels == 0 {
          result(["devices": 0])
        } else {
          result(nil)
        }
      }
  }
}
