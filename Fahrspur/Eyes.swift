import UIKit
import AVFoundation
import CoreML
import Vision
import CoreMotion
import simd

/// Camera, lane lines and road users. Everything runs on the phone; no picture is stored or sent.
final class Eyes: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let preview = AVCaptureVideoPreviewLayer()
    /// The camera picture with haze taken away and darkness lifted. Lies over the plain picture when it helps.
    let clear = AVSampleBufferDisplayLayer()
    var onSee: ((String) -> Void)?
    var onProblem: (() -> Void)?
    // Written on the main thread, read on the camera queue: single numbers only.
    var speed: Double = 0
    var height: Float = 1.25
    /// While the voice is being made, look less often.
    var calm = false

    private let session = AVCaptureSession()
    private let q = DispatchQueue(label: "eyes", qos: .userInitiated)
    private let out = AVCaptureVideoDataOutput()
    private let motion = CMMotionManager()
    // the camera's own queue: clears the picture and shows it, while the networks work on another one
    private let cq = DispatchQueue(label: "camera", qos: .userInteractive)
    private var busy = false, clr = fs_clear_new(), seen = FSView(), tClear = 0.0, tExp = 0.0, pool: CVPixelBufferPool?, poolSize = (0, 0), night: Float = 0, nightOn = false, dimmed = false, horizonAt: Float = 0, shown = false
    private weak var device: AVCaptureDevice?
    /// Written on the main thread: the camera picture is on the screen, and the driver wants it cleared.
    var showing = false, wantsClear = true
    // how the phone turns, and how it sits in the holder
    private let mq = OperationQueue(), lock = NSLock()
    private var turned = 0.0, rate = 0.0, rx = 0.0, ry = 0.0, tMove = 0.0
    private var ego = fs_ego_new(), aim = FSAim(), aimUsed = false, aimSaved: Int32 = 0
    private var env = "", warm = 1.0, looks = [0, 0, 0]
    private var ready = false, wanted = false
    private var side: UIInterfaceOrientation = .portrait
    private var ctx = fs_new()
    private var model: VNCoreMLModel?
    private var laneModel: VNCoreMLModel?
    private var signModel: VNCoreMLModel?
    private var readModel: VNCoreMLModel?
    private var tSign = 0.0, lights = [FSDet](), lightsAt = 0.0, wide = true
    var onSigns: ((String) -> Void)?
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
        clear.videoGravity = .resizeAspectFill
        clear.isHidden = true
        NotificationCenter.default.addObserver(self, selector: #selector(resume), name: .AVCaptureSessionInterruptionEnded, object: session)
    }

    func start(_ done: @escaping (Bool) -> Void) {
        wanted = true
        AVCaptureDevice.requestAccess(for: .video) { ok in
            guard ok else { DispatchQueue.main.async { done(false) }; return }
            self.q.async {
                if !self.ready { self.setup() }
                guard self.ready, self.wanted else { DispatchQueue.main.async { done(false) }; return }
                fs_free(self.ctx); self.ctx = fs_new(); self.gSet = false; self.objs = []; self.lane = FSLane(); self.newAim()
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
        device = d
        session.beginConfiguration()
        session.sessionPreset = .hd1280x720
        guard session.canAddInput(i), session.canAddOutput(out) else { session.commitConfiguration(); return }
        session.addInput(i)
        out.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        out.alwaysDiscardsLateVideoFrames = true
        out.setSampleBufferDelegate(self, queue: cq)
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
        signModel = Self.net("SignFind", c)
        readModel = Self.net("SignRead", c)
        ready = true
    }

    /// Vision refuses areas that reach outside the picture, even by a rounding error.
    private static func inside(_ r: CGRect) -> CGRect {
        let x = r.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        return x.isNull || x.width <= 0 || x.height <= 0 ? CGRect(x: 0, y: 0, width: 1, height: 1) : x
    }

    private static func net(_ name: String, _ c: MLModelConfiguration) -> VNCoreMLModel? {
        guard let u = Bundle.main.url(forResource: name, withExtension: "mlmodelc"), let m = try? MLModel(contentsOf: u, configuration: c) else { return nil }
        return try? VNCoreMLModel(for: m)
    }

    /// Finds signs and traffic lights, then reads each sign from its own close-up.
    private func readSigns(_ px: CVPixelBuffer, _ w: Int32, _ h: Int32, _ f: Float, _ horizon: Float, _ t: Double) {
        guard let signModel, let readModel else { return }
        let fw = Float(w), fh = Float(h), oh = min(fh, fw * 0.55), oy = max(0, min(fh - oh, horizon - oh * 0.62))
        let box = Self.inside(CGRect(x: 0, y: CGFloat(max(0, 1 - (oy + oh) / fh)), width: 1, height: CGFloat(min(1, oh / fh))))
        let r = VNCoreMLRequest(model: signModel); r.imageCropAndScaleOption = .scaleFill; r.regionOfInterest = box
        let hd = VNImageRequestHandler(cvPixelBuffer: px, options: [:])
        try? hd.perform([r])
        guard let a = (r.results?.first as? VNCoreMLFeatureValueObservation)?.featureValue.multiArrayValue, a.shape.count == 3 else { return }
        let n = a.shape[2].int32Value, v = MLShapedArray<Float>(converting: a).scalars
        var d = [FSDet](repeating: FSDet(), count: 40)
        let k = Int(v.withUnsafeBufferPointer { fs_decode2($0.baseAddress, n, 1280, 704, 0, oy, fw, oh, 0.25, &d, 40) })
        let all = d.prefix(k); lights = all.filter { $0.k == 6 && $0.p > 0.35 }; lightsAt = t
        let signs = all.filter { $0.k == 0 && $0.h >= 9 && $0.w >= 6 }.prefix(10)
        let rs: [VNCoreMLRequest] = signs.map { s in
            let q = VNCoreMLRequest(model: readModel); q.imageCropAndScaleOption = .scaleFill
            let m: Float = 0.14, x0 = max(0, (s.x - s.w * (0.5 + m)) / fw), x1 = min(1, (s.x + s.w * (0.5 + m)) / fw), y0 = max(0, (s.y - s.h * (0.5 + m)) / fh), y1 = min(1, (s.y + s.h * (0.5 + m)) / fh)
            q.regionOfInterest = Self.inside(CGRect(x: CGFloat(x0), y: CGFloat(1 - y1), width: CGFloat(max(0.002, x1 - x0)), height: CGFloat(max(0.002, y1 - y0))))
            return q
        }
        if !rs.isEmpty { try? hd.perform(rs) }
        func s4(_ v: Float) -> String { v.isFinite ? String(format: "%.3f", v) : "0" }
        var out = [String]()
        for (s, q) in zip(signs, rs) {
            guard let b = (q.results?.first as? VNCoreMLFeatureValueObservation)?.featureValue.multiArrayValue else { continue }
            let p = MLShapedArray<Float>(converting: b).scalars
            guard let i = p.indices.max(by: { p[$0] < p[$1] }) else { continue }
            out.append("{x:\(s4(s.x)),y:\(s4(s.y)),w:\(s4(s.w)),h:\(s4(s.h)),p:\(s4(s.p)),k:\(i),q:\(s4(p[i]))}")
        }
        onSigns?("{w:\(w),h:\(h),f:\(s4(f)),s:[\(out.joined(separator: ","))]}")
    }

    /// Lane lines as the network sees them, drawn into a 640 pixel wide grey picture of the whole camera view.
    private func laneMask(_ px: CVPixelBuffer, _ w: Int, _ h: Int, _ mid: Float) -> Int? {
        guard let laneModel else { return nil }
        let nw = 640, nh = 384, bh = max(2, h * nw / w)
        let oh = min(Float(h), Float(w) * 0.6), oy = max(0, min(Float(h) - oh, mid - oh / 2))
        let r = VNCoreMLRequest(model: laneModel)
        r.imageCropAndScaleOption = .scaleFill
        r.regionOfInterest = Self.inside(CGRect(x: 0, y: CGFloat(max(0, 1 - (oy + oh) / Float(h))), width: 1, height: CGFloat(min(1, oh / Float(h)))))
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

    /// How much a picture looks along a road: lane lines in its lower middle. Used to choose between street pictures.
    func along(_ g: CGImage, _ done: @escaping (Float) -> Void) {
        q.async {
            if self.laneModel == nil { let c = MLModelConfiguration(); c.computeUnits = .all; self.laneModel = Self.net("LaneNet", c) }
            var n: Float = 0
            if let m = self.laneModel {
                let r = VNCoreMLRequest(model: m); r.imageCropAndScaleOption = .scaleFill
                try? VNImageRequestHandler(cgImage: g, options: [:]).perform([r])
                if let a = (r.results?.first as? VNCoreMLFeatureValueObservation)?.featureValue.multiArrayValue, a.count == 2 * 640 * 384 {
                    let v = MLShapedArray<Float>(converting: a).scalars
                    // lines in the left half that lean right and lines in the right half that lean left meet in the middle: count both halves
                    var l: Float = 0, e: Float = 0
                    for y in stride(from: 200, to: 384, by: 2) { for x in stride(from: 60, to: 580, by: 2) where v[y * 640 + x] > 0.5 { if x < 320 { l += 1 } else { e += 1 } } }
                    n = min(l, e) * 2 + max(l, e) * 0.5
                }
            }
            DispatchQueue.main.async { done(n) }
        }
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
            fs_free(self.ctx); self.ctx = fs_new(); self.gSet = false; self.now = s; self.newAim()
        }
    }
    private var now: UIInterfaceOrientation = .portrait

    /// Gravity tells how the phone is tilted in its holder. The lane lines then refine it.
    private func gravity() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 0.02
        mq.maxConcurrentOperationCount = 1
        var n = 0
        motion.startDeviceMotionUpdates(to: mq) { [weak self] m, _ in
            guard let self, let m else { return }
            let w = m.rotationRate, d = m.gravity, len = max(0.1, (d.x * d.x + d.y * d.y + d.z * d.z).squareRoot())
            // turning around the plumb line, clockwise seen from above: that is the turning of the car
            let r = (w.x * d.x + w.y * d.y + w.z * d.z) / len
            self.lock.lock()
            if self.tMove > 0, m.timestamp - self.tMove < 0.5 { self.turned += r * (m.timestamp - self.tMove) }
            self.tMove = m.timestamp; self.rate += (r - self.rate) * 0.4
            switch self.now { // turning in the axes of the picture: to the right, and upwards
            case .landscapeRight: self.rx = -w.x; self.ry = -w.y
            case .landscapeLeft: self.rx = w.x; self.ry = w.y
            default: self.rx = -w.y; self.ry = w.x
            }
            self.lock.unlock()
            n += 1
            if n % 3 == 0 { self.q.async { self.tilt(d) } }
        }
    }
    private func tilt(_ g: CMAcceleration) {
        do {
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
                self.oldAim()
            } else {
                self.gPitch += (p - self.gPitch) * 0.01; self.gRoll += (r - self.gRoll) * 0.01
                if abs(self.gPitch - self.basePitch) > 0.09 || abs(self.gRoll - self.baseRoll) > 0.09 { // the holder was moved
                    self.basePitch = self.gPitch; self.baseRoll = self.gRoll; fs_calib(self.ctx, self.gPitch, 0, 0); self.newAim(); Log.add("the phone was moved in its holder")
                } else if !self.aimUsed { fs_prior(self.ctx, self.gPitch) }
            }
        }
    }

    func captureOutput(_ o: AVCaptureOutput, didOutput b: CMSampleBuffer, from c: AVCaptureConnection) {
        guard wanted, let px = CMSampleBufferGetImageBuffer(b) else { return }
        let t = CMSampleBufferGetPresentationTimeStamp(b).seconds
        let better = lighten(px, t)
        guard !busy else { return }
        let heat = ProcessInfo.processInfo.thermalState
        let hot = calm || heat == .serious || heat == .critical
        warm = heat == .fair ? 1.5 : 1
        guard t - tLane > (hot ? 0.14 : 0.06 * warm) else { return }
        let dt = Float(min(0.5, tLane == 0 ? 0.1 : t - tLane)); tLane = t

        var f = Float(max(CVPixelBufferGetWidth(px), CVPixelBufferGetHeight(px))) * 0.75
        if let d = CMGetAttachment(b, key: kCMSampleBufferAttachmentKey_CameraIntrinsicMatrix, attachmentModeOut: nil) as? Data, d.count >= MemoryLayout<matrix_float3x3>.size {
            let m = d.withUnsafeBytes { $0.loadUnaligned(as: matrix_float3x3.self) }
            if m.columns.0.x > 100 { f = m.columns.0.x }
        }
        busy = true
        let v = seen
        let e = String(format: "fog:%.2f,dark:%.2f,sharp:%.2f,glare:%.3f,clear:%d", v.fog, max(v.dark, night), v.sharp, v.glare, shown ? 1 : 0)
        q.async {
            self.lock.lock(); let turn = String(format: ",hd:%.4f,hr:%.4f,aim:%d", self.turned, self.rate, self.aim.n); let fresh = self.tMove > 0; self.lock.unlock()
            if self.gSet || !self.motion.isDeviceMotionAvailable { self.env = fresh ? e + turn : e; self.look(px, f, t, dt, hot, better) }
            self.cq.async { self.busy = false }
        }
    }

    /// Clears the picture. Gives it back for the networks only in fog: tests showed that they see more with it then, and not more at night.
    private func lighten(_ px: CVPixelBuffer, _ t: Double) -> CVPixelBuffer? {
        let w = CVPixelBufferGetWidth(px), h = CVPixelBufferGetHeight(px)
        CVPixelBufferLockBaseAddress(px, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(px, .readOnly) }
        guard let y = CVPixelBufferGetBaseAddressOfPlane(px, 0)?.assumingMemoryBound(to: UInt8.self), let uv = CVPixelBufferGetBaseAddressOfPlane(px, 1)?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let ys = Int32(CVPixelBufferGetBytesPerRowOfPlane(px, 0)), us = Int32(CVPixelBufferGetBytesPerRowOfPlane(px, 1))
        if t - tClear > 0.1 || tClear == 0 {
            fs_clear_look(clr, y, ys, uv, us, Int32(w), Int32(h), horizonAt > 0 ? horizonAt : Float(h) / 2, Float(min(0.5, tClear == 0 ? 0.1 : t - tClear)), &seen)
            tClear = t
        }
        if t - tExp > 0.7 { tExp = t; expose() }
        let ai = seen.fog > 0.35, show = showing && wantsClear && seen.amount > (shown ? 0.18 : 0.3)
        if show != shown { shown = show; DispatchQueue.main.async { self.clear.isHidden = !(show && self.showing) } }
        guard ai || show else { return nil }
        if pool == nil || poolSize != (w, h) {
            pool = nil; poolSize = (w, h)
            CVPixelBufferPoolCreate(nil, [kCVPixelBufferPoolMinimumBufferCountKey: 4] as CFDictionary, [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, kCVPixelBufferWidthKey: w, kCVPixelBufferHeightKey: h, kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary, &pool)
        }
        var made: CVPixelBuffer?
        guard let pool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made) == kCVReturnSuccess, let nx = made else { return nil }
        CVPixelBufferLockBaseAddress(nx, [])
        if let a = CVPixelBufferGetBaseAddressOfPlane(nx, 0)?.assumingMemoryBound(to: UInt8.self), let b = CVPixelBufferGetBaseAddressOfPlane(nx, 1)?.assumingMemoryBound(to: UInt8.self) {
            fs_clear_draw(clr, y, ys, uv, us, Int32(w), Int32(h), a, Int32(CVPixelBufferGetBytesPerRowOfPlane(nx, 0)), b, Int32(CVPixelBufferGetBytesPerRowOfPlane(nx, 1)))
        }
        CVPixelBufferUnlockBaseAddress(nx, [])
        CVBufferPropagateAttachments(px, nx)
        if show { put(nx) }
        return ai ? nx : nil
    }
    private func put(_ px: CVPixelBuffer) {
        var fd: CMVideoFormatDescription?, sb: CMSampleBuffer?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: px, formatDescriptionOut: &fd)
        guard let fd else { return }
        var ti = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()), decodeTimeStamp: .invalid)
        CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: px, formatDescription: fd, sampleTiming: &ti, sampleBufferOut: &sb)
        guard let sb else { return }
        if let a = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: true), CFArrayGetCount(a) > 0 {
            let d = unsafeBitCast(CFArrayGetValueAtIndex(a, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(d, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(), Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        if clear.status == .failed { clear.flush() }
        clear.enqueue(sb)
    }
    /// How dark it really is, from what the camera needs to see. At night: shorter exposure, so that signs and lights do not smear or burn out.
    private func expose() {
        guard let d = device, session.isRunning else { return }
        let s = d.exposureDuration.seconds, iso = d.iso
        guard s > 0, iso > 0 else { return }
        let ev = log2(Float(2.56 / s)) - log2(iso / 100)
        night += (max(0, min(1, (8 - ev) / 3)) - night) * 0.4
        let on = night > (nightOn ? 0.3 : 0.6), dim = on && seen.glare > (dimmed ? 0.004 : 0.012)
        guard on != nightOn || dim != dimmed, (try? d.lockForConfiguration()) != nil else { return }
        if on != nightOn {
            let want = CMTime(value: 1, timescale: 60), f = d.activeFormat
            d.activeMaxExposureDuration = on && CMTimeCompare(want, f.minExposureDuration) > 0 && CMTimeCompare(want, f.maxExposureDuration) < 0 ? want : .invalid
            Log.add("camera: \(on ? "night" : "day") mode, brightness \(String(format: "%.1f", ev))")
        }
        d.setExposureTargetBias(max(d.minExposureTargetBias, dim ? -1 : on ? -0.4 : 0), completionHandler: nil)
        nightOn = on; dimmed = dim
        d.unlockForConfiguration()
    }

    // MARK: the angle of the phone in its holder

    private var place: String { "aim\(now.rawValue)" }
    private func newAim() { fs_ego_free(ego); ego = fs_ego_new(); aim = FSAim(); aimUsed = false; aimSaved = 0 }
    /// The holder is where it was last time: start with the angle that was found then.
    private func oldAim() {
        guard let a = UserDefaults.standard.array(forKey: place) as? [Double], a.count == 4, abs(Double(gPitch) - a[2]) < 0.05, abs(Double(gRoll) - a[3]) < 0.05 else { return }
        fs_aim(ctx, Float(a[0] + Double(gPitch) - a[2]), Float(a[1]))
        Log.add(String(format: "holder as last time: %.1f up, %.1f sideways", a[0] * 57.3, a[1] * 57.3))
    }
    private func measure(_ y: UnsafePointer<UInt8>, _ w: Int32, _ h: Int32, _ s: Int32, _ f: Float, _ t: Double) {
        lock.lock(); let a = Float(rx), b = Float(ry); lock.unlock()
        guard fs_ego(ego, y, w, h, s, f, gRoll, Float(speed), a, b, t, &aim) == 1, aim.n >= 12, aim.n % 4 == 0, aim.spread < 0.035 else { return }
        // believed only if gravity agrees roughly; hills and springs stay below this
        guard abs(aim.pitch - gPitch) < 0.12 else { return }
        if !aimUsed { aimUsed = true; Log.add(String(format: "angle found: %.1f up, %.1f sideways, gravity says %.1f up", aim.pitch * 57.3, aim.yaw * 57.3, gPitch * 57.3)) }
        fs_aim(ctx, aim.pitch, aim.yaw)
        if aim.n > 60, aim.n - aimSaved > 150 { aimSaved = aim.n; UserDefaults.standard.set([Double(aim.pitch), Double(aim.yaw), Double(gPitch), Double(gRoll)], forKey: place) }
    }

    private var flip = false
    /// One look at a part of the picture, `cw` wide from `x0` on, around the height `mid`.
    private func roadUsers(_ model: VNCoreMLModel, _ px: CVPixelBuffer, _ w: Int32, _ h: Int32, _ x0: Float, _ cw: Float, _ mid: Float) -> (d: [FSDet], n: Int32)? {
        let fw = Float(w), fh = Float(h), ch = min(fh, cw / 1.75), oy = max(0, min(fh - ch, mid - ch / 2))
        let r = VNCoreMLRequest(model: model)
        r.imageCropAndScaleOption = .scaleFill
        r.regionOfInterest = Self.inside(CGRect(x: CGFloat(x0 / fw), y: CGFloat(max(0, 1 - (oy + ch) / fh)), width: CGFloat(min(1, cw / fw)), height: CGFloat(min(1, ch / fh))))
        try? VNImageRequestHandler(cvPixelBuffer: px, options: [:]).perform([r])
        guard let a = (r.results?.first as? VNCoreMLFeatureValueObservation)?.featureValue.multiArrayValue, a.shape.count == 3 else { return nil }
        let v = MLShapedArray<Float>(converting: a).scalars
        var d = [FSDet](repeating: FSDet(), count: 140)
        let n = v.withUnsafeBufferPointer { fs_decode($0.baseAddress, a.shape[2].int32Value, a.shape[1].int32Value - 4, Self.nw, Self.nh, x0, oy, cw, ch, &d, 100) }
        return (d, n)
    }

    // MARK: photos for the practice drive

    private var levels = [Float]()
    private var still = false, seq = "", tPhoto = 10.0
    private func load() {
        let c = MLModelConfiguration()
        #if targetEnvironment(simulator)
        c.computeUnits = .cpuOnly
        #else
        c.computeUnits = .all
        #endif
        model = Self.net("RoadNet", c); laneModel = Self.net("LaneNet", c); signModel = Self.net("SignFind", c); readModel = Self.net("SignRead", c)
    }
    /// Looks at one photo as if it came from the camera. Photos of the same car share the angle of its camera.
    func photo(_ g: CGImage, seq name: String, pano: Bool, turn: Double, _ done: @escaping (String?, String?, String?) -> Void) {
        q.async {
            if self.model == nil { self.load(); self.still = true; self.height = 1.3; self.speed = 10 }
            var c = g
            if pano { // the part of the round picture that looks along the road, 80 degrees wide
                let w = CGFloat(g.width), cw = w * 80 / 360, ch = min(CGFloat(g.height), cw * 0.5), x = (w / 2 + CGFloat(turn) / 360 * w - cw / 2).truncatingRemainder(dividingBy: w)
                if let k = g.cropping(to: CGRect(x: max(0, min(w - cw, x < 0 ? x + w : x)), y: CGFloat(g.height) / 2 - ch * 0.55, width: cw, height: ch)) { c = k }
            }
            let w = 1280, h = max(480, min(960, Int(1280.0 * Double(c.height) / Double(c.width)) / 2 * 2))
            var pb: CVPixelBuffer?
            CVPixelBufferCreate(nil, w, h, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &pb)
            guard let px = pb else { done(nil, nil, nil); return }
            let i = CIImage(cgImage: c), z = i.transformed(by: CGAffineTransform(scaleX: CGFloat(w) / CGFloat(c.width), y: CGFloat(h) / CGFloat(c.height)))
            Self.ci.render(z, to: px)
            let f = Float(w) * (pano ? 0.596 : 0.7)
            if name != self.seq { self.seq = name; fs_free(self.ctx); self.ctx = fs_new(); fs_calib(self.ctx, 0, 0, 0); self.lane = FSLane(); self.objs = []; self.levels = [] }
            fs_forget(self.ctx)
            var see: String?, signs: String?
            self.onSee = { see = $0 }; self.onSigns = { signs = $0 }
            for _ in 0..<2 { self.tPhoto += 0.2; self.tNet = 0; self.tSeg = 0; self.tSign = 0; self.tSend = 0; self.look(px, f, self.tPhoto, 0.2, false) }
            let jpg = Self.ci.createCGImage(CIImage(cvPixelBuffer: px), from: CGRect(x: 0, y: 0, width: w, height: h)).flatMap { UIImage(cgImage: $0).jpegData(compressionQuality: 0.82) }
            done(jpg?.base64EncodedString(), see, signs)
        }
    }
    private static let ci = CIContext()

    private func look(_ px: CVPixelBuffer, _ f: Float, _ t: Double, _ dt: Float, _ hot: Bool, _ better: CVPixelBuffer? = nil) {
        let w = Int32(CVPixelBufferGetWidth(px)), h = Int32(CVPixelBufferGetHeight(px))
        CVPixelBufferLockBaseAddress(px, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(px, .readOnly) }
        guard let y = CVPixelBufferGetBaseAddressOfPlane(px, 0)?.assumingMemoryBound(to: UInt8.self),
              let uv = CVPixelBufferGetBaseAddressOfPlane(px, 1)?.assumingMemoryBound(to: UInt8.self) else { return }
        let ys = Int32(CVPixelBufferGetBytesPerRowOfPlane(px, 0)), us = Int32(CVPixelBufferGetBytesPerRowOfPlane(px, 1))
        if !still { measure(y, w, h, ys, f, t) }
        let horizon = Float(h) / 2 + f * tan(lane.pitch)
        cq.async { self.horizonAt = horizon }
        let ax = better ?? px
        if laneModel != nil {
            if t - tSeg > (hot ? 0.28 : 0.1 * warm) {
                let d = Float(min(0.5, tSeg == 0 ? 0.1 : t - tSeg)); tSeg = t
                if let bh = laneMask(px, Int(w), Int(h), horizon + Float(w) * 0.12) {
                    fs_lane(ctx, mask, 640, Int32(bh), 640, f * 640 / Float(w), height, gRoll, Float(speed), d, &lane)
                }
            }
        } else { fs_lane(ctx, y, w, h, ys, f, height, gRoll, Float(speed), dt, &lane) }

        if t - tSign > (hot ? 0.45 : 0.2 * warm) { tSign = t; readSigns(ax, w, h, f, horizon, t) }
        if t - tNet > (hot ? 0.28 : 0.1 * warm), let model {
            tNet = t
            // full width, as high as the network's shape, centred on the horizon
            let ow = Float(w), oh = min(Float(h), ow / 1.75)
            if let first = roadUsers(model, ax, w, h, 0, ow, horizon + oh * 0.08) {
                var det = first.d, k = first.n
                // in town a closer look at the left and right half as well: small people, bicycles and trams
                if w > h, still || (speed < 17 && !hot && warm < 1.2) {
                    let cw = ow * 0.54, parts: [Float] = still ? [0, ow - cw] : [flip ? 0 : ow - cw]
                    flip.toggle()
                    for x in parts {
                        if let c = roadUsers(model, ax, w, h, x, cw, horizon + cw / 1.75 * 0.05) { k = fs_join(&det, k, c.d, c.n, x, x + cw, ow, 140) }
                    }
                }
                if signModel != nil, t - lightsAt < 0.5 { // the sign finder sees small lights better
                    let keep = det.prefix(Int(k)).filter { $0.k != 6 } + lights
                    k = Int32(min(140, keep.count)); for i in 0..<Int(k) { det[i] = keep[i] }
                }
                if still { // a photo: the tilt of that camera, averaged over the photos of the same car
                    var p: Float = 0
                    let m = fs_level(det, k, h, f, height, &p)
                    if m > 0, abs(p) < 0.4 { levels.append(contentsOf: Array(repeating: p, count: min(4, Int(m)))); if levels.count > 80 { levels.removeFirst(levels.count - 80) } }
                    if !levels.isEmpty { let s = levels.sorted(); fs_calib(ctx, s[s.count / 2], 0, 1); lane.pitch = s[s.count / 2] }
                }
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
        onSee?("{env:{\(env)},w:\(w),h:\(h),f:\(n(f)),pitch:\(n(l.pitch)),yaw:\(n(l.yaw)),roll:\(n(gRoll)),lane:{on:\(l.on),l:\(n(l.l)),r:\(n(l.r)),th:\(n(l.th)),k:\(n(l.k)),conf:\(n(l.conf)),nl:\(n(l.nl)),nr:\(n(l.nr))},obj:[\(o)]}")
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
        signModel = Self.net("SignFind", c); readModel = Self.net("SignRead", c)
        if laneModel == nil || signModel == nil || readModel == nil { return "a model is missing" }
        height = 1.35; speed = 25
        fs_calib(ctx, pitch, 0, 0)
        var last = ""
        onSee = { last = $0 }
        for i in 1...16 { tNet = 0; tSeg = 0; look(px, 1150, Double(i) * 0.1, 0.1, false) }
        var signs = ""
        onSigns = { signs = $0 }
        if let i2 = UIImage(contentsOfFile: path.replacingOccurrences(of: "road.png", with: "sign.png"))?.cgImage {
            CIContext().render(CIImage(cgImage: i2), to: px)
            for i in 20...24 { tNet = 0; tSeg = 0; tSign = 0; look(px, 1100, Double(i) * 0.1, 0.1, false) }
        }
        onSee = nil; onSigns = nil
        var fog = ""
        if let i3 = UIImage(contentsOfFile: path.replacingOccurrences(of: "road.png", with: "fog.png"))?.cgImage, let out = ProcessInfo.processInfo.environment["FS_OUT"] {
            CIContext().render(CIImage(cgImage: i3), to: px)
            showing = true; let t = Date(); var c: CVPixelBuffer?
            for i in 1...10 { c = lighten(px, 100 + Double(i) * 0.2) }
            fog = String(format: "%.2f fog, %.2f dark, %.1f ms each, cleared %d", seen.fog, seen.dark, Date().timeIntervalSince(t) * 100, c == nil ? 0 : 1)
            if let c, let g = CIContext().createCGImage(CIImage(cvPixelBuffer: c), from: CGRect(x: 0, y: 0, width: cg.width, height: cg.height)) { try? UIImage(cgImage: g).pngData()?.write(to: URL(fileURLWithPath: out + "/clear.png")) }
            showing = false
        }
        return "CLEAR " + fog + "\n" + last + "\n=== SIGNS " + signs
    }
    #endif
}
