import UIKit
import AVFoundation
import CoreML
import Vision
import CoreMotion
import simd

/// Camera, lane lines and road users. Everything runs on the phone; no picture is stored or sent.
final class Eyes: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let preview = AVCaptureVideoPreviewLayer()
    var onSee: ((String) -> Void)?
    var onProblem: (() -> Void)?
    // Written on the main thread, read on the camera queue: single numbers only.
    var speed: Double = 0
    var height: Float = 1.25

    private let session = AVCaptureSession()
    private let q = DispatchQueue(label: "eyes", qos: .userInitiated)
    private let out = AVCaptureVideoDataOutput()
    private let motion = CMMotionManager()
    private var ready = false, wanted = false
    private var side: UIInterfaceOrientation = .portrait
    private var ctx = fs_new()
    private var model: VNCoreMLModel?
    private var laneModel: VNCoreMLModel?
    private var mask = [UInt8]()
    private var tSeg = 0.0, tLane = 0.0, tNet = 0.0, tSend = 0.0
    private var gPitch: Float = 0, gRoll: Float = 0, gSet = false, basePitch: Float = 0, baseRoll: Float = 0
    private var lane = FSLane()
    private var objs = [FSObj]()
    private static let nw: Int32 = 672, nh: Int32 = 384

    override init() {
        super.init()
        preview.session = session
        preview.videoGravity = .resizeAspectFill
        NotificationCenter.default.addObserver(self, selector: #selector(resume), name: .AVCaptureSessionInterruptionEnded, object: session)
    }

    func start(_ done: @escaping (Bool) -> Void) {
        wanted = true
        AVCaptureDevice.requestAccess(for: .video) { ok in
            guard ok else { DispatchQueue.main.async { done(false) }; return }
            self.q.async {
                if !self.ready { self.setup() }
                guard self.ready, self.wanted else { DispatchQueue.main.async { done(false) }; return }
                fs_free(self.ctx); self.ctx = fs_new(); self.gSet = false; self.objs = []; self.lane = FSLane()
                self.session.startRunning()
                DispatchQueue.main.async { self.gravity(); self.applyTurn(); done(true) }
            }
        }
    }
    func stop() {
        wanted = false
        motion.stopDeviceMotionUpdates()
        q.async { if self.session.isRunning { self.session.stopRunning() } }
    }
    @objc private func resume() { q.async { if self.wanted && !self.session.isRunning { self.session.startRunning() } } }

    private func setup() {
        guard let d = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let i = try? AVCaptureDeviceInput(device: d) else { DispatchQueue.main.async { self.onProblem?() }; return }
        session.beginConfiguration()
        session.sessionPreset = .hd1280x720
        guard session.canAddInput(i), session.canAddOutput(out) else { session.commitConfiguration(); return }
        session.addInput(i)
        out.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        out.alwaysDiscardsLateVideoFrames = true
        out.setSampleBufferDelegate(self, queue: q)
        session.addOutput(out)
        if let c = out.connection(with: .video) {
            if c.isCameraIntrinsicMatrixDeliverySupported { c.isCameraIntrinsicMatrixDeliveryEnabled = true }
            if c.isVideoStabilizationSupported { c.preferredVideoStabilizationMode = .off }
        }
        session.commitConfiguration()
        if (try? d.lockForConfiguration()) != nil {
            if d.isAutoFocusRangeRestrictionSupported { d.autoFocusRangeRestriction = .far }
            if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
            d.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 30)
            d.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 30)
            d.unlockForConfiguration()
        }
        let c = MLModelConfiguration()
        c.computeUnits = .all
        if let u = Bundle.main.url(forResource: "RoadNet", withExtension: "mlmodelc"), let m = try? MLModel(contentsOf: u, configuration: c) {
            model = try? VNCoreMLModel(for: m)
        }
        laneModel = Self.net("LaneNet", c)
        ready = true
    }

    private static func net(_ name: String, _ c: MLModelConfiguration) -> VNCoreMLModel? {
        guard let u = Bundle.main.url(forResource: name, withExtension: "mlmodelc"), let m = try? MLModel(contentsOf: u, configuration: c) else { return nil }
        return try? VNCoreMLModel(for: m)
    }

    /// Lane lines as the network sees them, drawn into a 640 pixel wide grey picture of the whole camera view.
    private func laneMask(_ px: CVPixelBuffer, _ w: Int, _ h: Int, _ mid: Float) -> Int? {
        guard let laneModel else { return nil }
        let nw = 640, nh = 384, bh = max(2, h * nw / w)
        let oh = min(Float(h), Float(w) * 0.6), oy = max(0, min(Float(h) - oh, mid - oh / 2))
        let r = VNCoreMLRequest(model: laneModel)
        r.imageCropAndScaleOption = .scaleFill
        r.regionOfInterest = CGRect(x: 0, y: CGFloat(max(0, 1 - (oy + oh) / Float(h))), width: 1, height: CGFloat(min(1, oh / Float(h))))
        try? VNImageRequestHandler(cvPixelBuffer: px, options: [:]).perform([r])
        guard let a = (r.results?.first as? VNCoreMLFeatureValueObservation)?.featureValue.multiArrayValue, a.count == 2 * nw * nh else { return nil }
        let v = MLShapedArray<Float>(converting: a).scalars
        mask = [UInt8](repeating: 0, count: nw * bh)
        v.withUnsafeBufferPointer { p in
            for y in 0..<bh {
                let fy = (Float(y) + 0.5) * Float(h) / Float(bh)
                guard fy >= oy, fy < oy + oh else { continue }
                let row = min(nh - 1, Int((fy - oy) / oh * Float(nh))) * nw
                for x in 0..<nw { mask[y * nw + x] = UInt8(max(0, min(1, (p[row + x] - 0.42) * 2)) * 255) }
            }
        }
        return bh
    }

    func turn(_ o: UIInterfaceOrientation) { if o != .unknown && o != side { side = o; applyTurn() } }
    private func applyTurn() {
        let v: AVCaptureVideoOrientation = side == .landscapeLeft ? .landscapeLeft : side == .landscapeRight ? .landscapeRight : .portrait
        if let c = preview.connection, c.isVideoOrientationSupported {
            c.videoOrientation = v
            if c.isVideoStabilizationSupported { c.preferredVideoStabilizationMode = .off }
        }
        let s = side
        q.async {
            if let c = self.out.connection(with: .video), c.isVideoOrientationSupported { c.videoOrientation = v }
            fs_free(self.ctx); self.ctx = fs_new(); self.gSet = false; self.now = s
        }
    }
    private var now: UIInterfaceOrientation = .portrait

    /// Gravity tells how the phone is tilted in its holder. The lane lines then refine it.
    private func gravity() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 0.05
        let oq = OperationQueue(); oq.underlyingQueue = q
        motion.startDeviceMotionUpdates(to: oq) { [weak self] m, _ in
            guard let self, let g = m?.gravity else { return }
            let gx: Double, gy: Double
            switch self.now {
            case .landscapeRight: gx = -g.y; gy = -g.x
            case .landscapeLeft: gx = g.y; gy = g.x
            default: gx = g.x; gy = -g.y
            }
            let p = Float(asin(max(-1, min(1, g.z)))), r = Float(atan2(-gx, gy))
            if !self.gSet {
                self.gSet = true; self.gPitch = p; self.gRoll = r; self.basePitch = p; self.baseRoll = r
                fs_calib(self.ctx, p, 0, 0)
            } else {
                self.gPitch += (p - self.gPitch) * 0.01; self.gRoll += (r - self.gRoll) * 0.01
                if abs(self.gPitch - self.basePitch) > 0.09 || abs(self.gRoll - self.baseRoll) > 0.09 { // the holder was moved
                    self.basePitch = self.gPitch; self.baseRoll = self.gRoll; fs_calib(self.ctx, self.gPitch, 0, 0)
                } else { fs_prior(self.ctx, self.gPitch) }
            }
        }
    }

    func captureOutput(_ o: AVCaptureOutput, didOutput b: CMSampleBuffer, from c: AVCaptureConnection) {
        guard wanted, gSet || !motion.isDeviceMotionAvailable, let px = CMSampleBufferGetImageBuffer(b) else { return }
        let t = CMSampleBufferGetPresentationTimeStamp(b).seconds
        let heat = ProcessInfo.processInfo.thermalState
        let hot = heat == .serious || heat == .critical
        guard t - tLane > (hot ? 0.14 : 0.06) else { return }
        let dt = Float(min(0.5, tLane == 0 ? 0.1 : t - tLane)); tLane = t

        var f = Float(max(CVPixelBufferGetWidth(px), CVPixelBufferGetHeight(px))) * 0.75
        if let d = CMGetAttachment(b, key: kCMSampleBufferAttachmentKey_CameraIntrinsicMatrix, attachmentModeOut: nil) as? Data, d.count >= MemoryLayout<matrix_float3x3>.size {
            let m = d.withUnsafeBytes { $0.loadUnaligned(as: matrix_float3x3.self) }
            if m.columns.0.x > 100 { f = m.columns.0.x }
        }
        look(px, f, t, dt, hot)
    }

    private func look(_ px: CVPixelBuffer, _ f: Float, _ t: Double, _ dt: Float, _ hot: Bool) {
        let w = Int32(CVPixelBufferGetWidth(px)), h = Int32(CVPixelBufferGetHeight(px))
        CVPixelBufferLockBaseAddress(px, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(px, .readOnly) }
        guard let y = CVPixelBufferGetBaseAddressOfPlane(px, 0)?.assumingMemoryBound(to: UInt8.self),
              let uv = CVPixelBufferGetBaseAddressOfPlane(px, 1)?.assumingMemoryBound(to: UInt8.self) else { return }
        let ys = Int32(CVPixelBufferGetBytesPerRowOfPlane(px, 0)), us = Int32(CVPixelBufferGetBytesPerRowOfPlane(px, 1))
        let horizon = Float(h) / 2 + f * tan(lane.pitch)
        if laneModel != nil {
            if t - tSeg > (hot ? 0.28 : 0.09) {
                let d = Float(min(0.5, tSeg == 0 ? 0.1 : t - tSeg)); tSeg = t
                if let bh = laneMask(px, Int(w), Int(h), horizon + Float(w) * 0.12) {
                    fs_lane(ctx, mask, 640, Int32(bh), 640, f * 640 / Float(w), height, gRoll, Float(speed), d, &lane)
                }
            }
        } else { fs_lane(ctx, y, w, h, ys, f, height, gRoll, Float(speed), dt, &lane) }

        if t - tNet > (hot ? 0.28 : 0.09), let model {
            tNet = t
            // full width, as high as the network's shape, centred on the horizon
            let ow = Float(w), oh = min(Float(h), ow / 1.75)
            let mid = Float(h) / 2 + f * tan(lane.pitch) + oh * 0.08
            let oy = max(0, min(Float(h) - oh, mid - oh / 2))
            let r = VNCoreMLRequest(model: model)
            r.imageCropAndScaleOption = .scaleFill
            r.regionOfInterest = CGRect(x: 0, y: CGFloat(max(0, 1 - (oy + oh) / Float(h))), width: 1, height: CGFloat(min(1, oh / Float(h))))
            try? VNImageRequestHandler(cvPixelBuffer: px, options: [:]).perform([r])
            if let a = (r.results?.first as? VNCoreMLFeatureValueObservation)?.featureValue.multiArrayValue, a.shape.count == 3 {
                let n = a.shape[2].int32Value
                let v = MLShapedArray<Float>(converting: a).scalars
                var det = [FSDet](repeating: FSDet(), count: 100)
                let k = v.withUnsafeBufferPointer { fs_decode($0.baseAddress, n, Self.nw, Self.nh, 0, oy, ow, oh, &det, 100) }
                var o = [FSObj](repeating: FSObj(), count: 48)
                let m = fs_track(ctx, det, k, y, ys, uv, us, w, h, f, height, gRoll, t, &o, 48)
                objs = Array(o.prefix(Int(m)))
            }
        }
        if t - tSend > 0.06 { tSend = t; send(w, h, f) }
    }

    private func send(_ w: Int32, _ h: Int32, _ f: Float) {
        func n(_ v: Float) -> String { v.isFinite ? String(format: "%.4f", v) : "0" }
        let l = lane
        let o = objs.map { "{id:\($0.id),k:\($0.k),light:\($0.light),age:\($0.age),x:\(n($0.x)),z:\(n($0.z)),vz:\(n($0.vz)),p:\(n($0.p)),bx:\(n($0.bx)),by:\(n($0.by)),bw:\(n($0.bw)),bh:\(n($0.bh))}" }.joined(separator: ",")
        onSee?("{w:\(w),h:\(h),f:\(n(f)),pitch:\(n(l.pitch)),yaw:\(n(l.yaw)),roll:\(n(gRoll)),lane:{on:\(l.on),l:\(n(l.l)),r:\(n(l.r)),th:\(n(l.th)),k:\(n(l.k)),conf:\(n(l.conf)),nl:\(n(l.nl)),nr:\(n(l.nr))},obj:[\(o)]}")
    }

    #if targetEnvironment(simulator)
    /// Runs the full camera path on one picture. Only used by the automatic test.
    func check(_ path: String, pitch: Float) -> String {
        guard let img = UIImage(contentsOfFile: path), let cg = img.cgImage else { return "no picture" }
        var pb: CVPixelBuffer?
        CVPixelBufferCreate(nil, cg.width, cg.height, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &pb)
        guard let px = pb else { return "no buffer" }
        CIContext().render(CIImage(cgImage: cg), to: px)
        let c = MLModelConfiguration(); c.computeUnits = .cpuOnly
        guard let u = Bundle.main.url(forResource: "RoadNet", withExtension: "mlmodelc") else { return "model missing" }
        do { model = try VNCoreMLModel(for: MLModel(contentsOf: u, configuration: c)) } catch { return "model: \(error)" }
        laneModel = Self.net("LaneNet", c)
        if laneModel == nil { return "lane model missing" }
        height = 1.35; speed = 25
        fs_calib(ctx, pitch, 0, 0)
        var last = ""
        onSee = { last = $0 }
        for i in 1...16 { tNet = 0; tSeg = 0; look(px, 1150, Double(i) * 0.1, 0.1, false) }
        onSee = nil
        return last
    }
    #endif
}
