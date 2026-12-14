import AVFoundation

enum MediaDeviceAccess {
    static func prepareForWebCapture() async {
        await requestAccess(for: .video)
        await requestAccess(for: .audio)
    }

    private static func requestAccess(for mediaType: AVMediaType) async {
        switch AVCaptureDevice.authorizationStatus(for: mediaType) {
        case .authorized:
            return
        case .notDetermined:
            _ = await AVCaptureDevice.requestAccess(for: mediaType)
        case .denied, .restricted:
            return
        @unknown default:
            return
        }
    }
}
