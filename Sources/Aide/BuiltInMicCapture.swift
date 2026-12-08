@preconcurrency import AVFoundation
import AideCore

/// 특정 마이크(내장)를 직접 연다 — 시스템 기본 입력(블루투스 이어폰)은 건드리지 않아서 이어폰이 통화 모드로 안 바뀐다.
/// AVAudioEngine 에서 입력 장치를 바꾸는 방식은 갤럭시 Buds 등에서 형식 불일치·-10868 로 실패해서 이걸 쓴다.
final class BuiltInMicCapture: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "com.chogunhwy.Aide.builtin-mic", qos: .userInitiated)
    private var onBuffer: ((AVAudioPCMBuffer) -> Void)?
    private var cachedDesc: CMFormatDescription?
    private var cachedFormat: AVAudioFormat?

    func start(uid: String, onBuffer: @escaping (AVAudioPCMBuffer) -> Void) -> Bool {
        guard let dev = AVCaptureDevice(uniqueID: uid) ?? AVCaptureDevice.default(for: .audio),
              let input = try? AVCaptureDeviceInput(device: dev) else { return false }
        self.onBuffer = onBuffer
        session.beginConfiguration()
        guard session.canAddInput(input) else { session.commitConfiguration(); return false }
        session.addInput(input)
        let out = AVCaptureAudioDataOutput()
        out.audioSettings = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: true,
        ]
        out.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(out) else { session.commitConfiguration(); return false }
        session.addOutput(out)
        session.commitConfiguration()
        session.startRunning()
        return session.isRunning
    }

    func stop() {
        session.stopRunning()
        onBuffer = nil
        cachedDesc = nil
        cachedFormat = nil
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sb: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let desc = CMSampleBufferGetFormatDescription(sb) else { return }
        let fmt: AVAudioFormat
        if let cDesc = cachedDesc, let cFmt = cachedFormat, CMFormatDescriptionEqual(cDesc, otherFormatDescription: desc) {
            fmt = cFmt
        } else {
            fmt = AVAudioFormat(cmAudioFormatDescription: desc)
            cachedDesc = desc
            cachedFormat = fmt
        }
        let frames = AVAudioFrameCount(CMSampleBufferGetNumSamples(sb))
        guard frames > 0, let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: frames) else { return }
        buf.frameLength = frames
        guard CMSampleBufferCopyPCMDataIntoAudioBufferList(sb, at: 0, frameCount: Int32(frames), into: buf.mutableAudioBufferList) == noErr else { return }
        onBuffer?(buf)
    }
}
