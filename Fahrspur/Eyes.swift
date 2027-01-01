import UIKit
import AVFoundation
import CoreML
import Vision
import VideoToolbox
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
    /// Things without a name, found by the depth network. Only on request: they were wrong each time in the drives, and cost a tenth of the power.
    var wantsDepth = false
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
    // is the phone fixed in the car, or does somebody hold it? Turning that a car cannot make tells it
    private var leanX = 0.0, leanY = 0.0, leanZ = 0.0, shake = 0.0, looseAt = 0.0, loose = false, bump = 0.0, bumpR = 0.0, bumpSent = (0.0, 0.0), tBump = 0.0
    /// 0: sees something, 1: black, 2: points away from the road
    /// The tilt at this moment, also while a hand holds the phone. `gPitch` is the tilt in a holder.
    /// Colours of the vehicles, and the lines of my lane: solid or broken, white or yellow. Both calmed over time.
    private var tints = [Int32: (Float, Float, Float, Double)](), marks: [Float] = [-1, -1, -1, -1], tMarks = 0.0
    private var livePitch: Float = 0, liveRoll: Float = 0
    private var blind = 0, darkSince = 0.0, tBlind = 0.0, bonnet: Float = 1
    /// Small movements of the phone between two looks of the networks, so that what is drawn stays on the road.
    var onBump: ((Double, Double) -> Void)?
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
    private var lightModel: VNCoreMLModel?, arrowModel: MLModel?
    private var tLight = 0.0, tArrow = 0.0, painted = "", tText = 0.0
    private var reading = false, readSince = Date(), readHung = 0
    /// The next camera picture, small enough for the language model. Set on the main thread, answered there.
    private var snaps = [(CGImage?) -> Void]()
    /// One picture for the assistant outside the phone: heads and number plates cannot be read.
    private var blurs = [(Data?) -> Void]()
    func blurred(_ f: @escaping (Data?) -> Void) { q.async { if self.session.isRunning { self.blurs.append(f) } else { DispatchQueue.main.async { f(nil) } } } }
    func snap(_ f: @escaping (CGImage?) -> Void) { q.async { if self.session.isRunning { self.snaps.append(f) } else { DispatchQueue.main.async { f(nil) } } } }
    /// Words on signs, read near a junction. Written on the main thread.
    var wantsText = false, names = [String]()
    var onText: ((String) -> Void)?
    private var tSign = 0.0, lights = [FSDet](), lightsAt = 0.0, wide = true
    var onSigns: ((String) -> Void)?
    private var mask = [UInt8](), ground = [UInt8]()
    private var tSeg = 0.0, tLane = 0.0, tNet = 0.0, tSend = 0.0
    /// How the phone sits in the holder, against the road. German roads fall 2 to 3 % to the right, and gravity feels that; `gRoll` follows it, this one does not.
    private var seat: Float = 0, seatN: Float = 0
    private var gPitch: Float = 0, gRoll: Float = 0, gSet = false, basePitch: Float = 0, baseRoll: Float = 0
    private var lane = FSLane()
    // the calibration: what is known so far, and what it is based on
    private var carLevel = [Float](), carPitch: Float?, highs = [Float](), highAt = 0, road = "", movedSeen: Int32 = 0, moves = 0, calSaid = 0, calStart = 0.0
    private var gFast: (Float, Float) = (0, 0), touchAt = 0.0, touchFrom: (Float, Float)?, touching = false, twist = 0.0
    var onHeight: ((Float) -> Void)?
    /// Moments to keep, waiting for the next picture. Used on the camera queue only.
    private var wish = [(why: String, info: String, over: UIImage?, clip: Bool)]()
    func keep(_ why: String, _ info: String, _ over: UIImage?, _ clip: Bool) { q.async { if self.wish.count < 4 { self.wish.append((why, info, over, clip)) } } }
    private var objs = [FSObj]()
    /// Everything found in the last two looks, also what is not certain yet: only for making heads and number plates unreadable.
    private var found = [[FSDet]]()
    private var hidden: [FSDet] { found.flatMap { $0 } }
    private func scaled(_ l: [FSDet], _ k: Float) -> [FSDet] { k == 1 ? l : l.map { var d = $0; d.x *= k; d.y *= k; d.w *= k; d.h *= k; return d } }
    private static let nw: Int32 = 672, nh: Int32 = 384

    override init() {
        super.init()
        preview.session = session
        preview.videoGravity = .resizeAspectFill
        clear.videoGravity = .resizeAspectFill
        clear.isHidden = true
        NotificationCenter.default.addObserver(self, selector: #selector(resume), name: .AVCaptureSessionInterruptionEnded, object: session)
        let n = NotificationCenter.default
        n.addObserver(forName: .AVCaptureSessionWasInterrupted, object: session, queue: nil) { m in Log.add("camera interrupted, reason \(m.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int ?? 0)") }
        // the camera service of iOS can break down: then it starts again by itself
        n.addObserver(forName: .AVCaptureSessionRuntimeError, object: session, queue: nil) { [weak self] m in
            Log.add("camera stopped: \((m.userInfo?[AVCaptureSessionErrorKey] as? Error)?.localizedDescription ?? "?")")
            self?.q.asyncAfter(deadline: .now() + 0.7) { self?.resume() }
        }
        n.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { [weak self] _ in self?.resume() }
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
        // the camera may never touch the sound: it would stop the music
        session.automaticallyConfiguresApplicationAudioSession = false
        session.usesApplicationAudioSession = false
        session.beginConfiguration()
        session.sessionPreset = d.supportsSessionPreset(.hd1920x1080) && session.canSetSessionPreset(.hd1920x1080) ? .hd1920x1080 : .hd1280x720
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
        more(c)
        ready = true
    }

    private func more(_ c: MLModelConfiguration) {
        lightModel = Self.net("LightRead", c)
        if let u = Bundle.main.url(forResource: "ArrowRead", withExtension: "mlmodelc") { arrowModel = try? MLModel(contentsOf: u, configuration: c) }
        if lightModel == nil || arrowModel == nil { Log.add("light or arrow reader missing") }
    }
    /// Which colour and which arrow the nearest traffic lights show.
    private func readLights(_ px: CVPixelBuffer, _ w: Int32, _ h: Int32, _ t: Double) {
        guard let lightModel else { return }
        let l = objs.filter { $0.k == 6 && $0.bh >= 10 && $0.bh > $0.bw * 0.8 && abs($0.x) < 16 }.sorted { abs($0.x) + $0.z * 0.15 < abs($1.x) + $1.z * 0.15 }.prefix(5)
        guard !l.isEmpty else { return }
        let fw = CGFloat(w), fh = CGFloat(h)
        let rs: [VNCoreMLRequest] = l.map { o in
            let q = VNCoreMLRequest(model: lightModel); q.imageCropAndScaleOption = .scaleFill
            let bh = CGFloat(o.bh) * 1.12, bw = bh / 2
            q.regionOfInterest = Self.inside(CGRect(x: (CGFloat(o.bx) - bw / 2) / fw, y: 1 - (CGFloat(o.by) + bh / 2) / fh, width: bw / fw, height: bh / fh))
            return q
        }
        try? VNImageRequestHandler(cvPixelBuffer: px, options: [:]).perform(rs)
        for (o, q) in zip(l, rs) {
            guard let a = (q.results?.first as? VNCoreMLFeatureValueObservation)?.featureValue.multiArrayValue, a.count == 12 else { continue }
            let p = MLShapedArray<Float>(converting: a).scalars
            let s = (0..<8).max { p[$0] < p[$1] }!, d = (8..<12).max { p[$0] < p[$1] }! // 7: this is no traffic light
            fs_read(ctx, o.id, Int32(s), p[s], Int32(d - 8), p[d], t)
        }
    }
    /// Arrows painted on my lane and on the lanes beside it.
    private func readArrows(_ y: UnsafePointer<UInt8>, _ ys: Int32, _ w: Int32, _ h: Int32, _ f: Float) {
        guard let arrowModel, let x = try? MLMultiArray(shape: [27, 1, 80, 80], dataType: .float32) else { return }
        let rows = 240, p = x.dataPointer.assumingMemoryBound(to: Float.self)
        var strip = [UInt8](repeating: 0, count: rows * 80), seen = [Bool](repeating: false, count: 3)
        for k in 0..<3 {
            seen[k] = fs_above(&lane, Int32(k - 1), y, ys, w, h, f, height, seat, 5, Int32(rows), &strip) > 0.55
            for i in 0..<9 { strip.withUnsafeBufferPointer { fs_even($0.baseAddress! + i * 20 * 80, p + (k * 9 + i) * 6400) } }
        }
        guard let r = try? arrowModel.prediction(from: MLDictionaryFeatureProvider(dictionary: ["road": x])), let a = r.featureValue(for: "arrow")?.multiArrayValue, a.count == 27 * 8 else { return }
        let v = MLShapedArray<Float>(converting: a).scalars
        var out = [String]()
        for k in 0..<3 where seen[k] {
            var c = [(i: Int, k: Int, p: Float)]()
            for i in 0..<9 { let q = v[(k * 9 + i) * 8..<(k * 9 + i + 1) * 8]; let b = q.indices.max { q[$0] < q[$1] }!; if b - q.startIndex > 0, q[b] > 0.7 { c.append((i, b - q.startIndex, q[b])) } }
            var used = [Int]()
            for e in c.sorted(by: { $0.p > $1.p }) where !used.contains(where: { abs($0 - e.i) < 4 }) {
                used.append(e.i); out.append(String(format: "[%d,%.1f,%d,%.2f]", k - 1, 5 + Float(rows - e.i * 20 - 40) * 0.1, e.k, e.p))
            }
        }
        painted = "[" + out.joined(separator: ",") + "]"
    }
    /// Reads the words on signs above the horizon, for comparing with the names on the route.
    private func readText(_ px: CVPixelBuffer, _ horizon: Float) {
        if reading { if Date().timeIntervalSince(readSince) > 12, readHung < 3 { readHung += 1; reading = false; Log.add("reading words does not answer") }; return }
        let w = CGFloat(CVPixelBufferGetWidth(px)), h = CGFloat(CVPixelBufferGetHeight(px)), low = min(h, max(h * 0.2, CGFloat(horizon) + h * 0.05)).rounded(), nm = names
        // a picture of its own, so that the camera gets its memory back at once
        guard let g = Self.ci.createCGImage(CIImage(cvPixelBuffer: px), from: CGRect(x: 0, y: h - low, width: w, height: low)) else { return }
        reading = true; readSince = Date()
        Words.shared.read(g, nm, small: Float(0.014 * h / low)) { l, _ in
            let t: [String] = l.prefix(40).compactMap { o in
                guard o.sure > 0.29, o.text.count > 1 else { return nil }
                let b = o.box
                return String(format: "[%@,%.0f,%.0f,%.0f,%.0f,%.2f]", quote(o.text), b.midX * w, (1 - b.midY) * low, b.width * w, b.height * low, o.sure)
            }
            self.onText?("{w:\(Int(w)),h:\(Int(h)),t:[\(t.joined(separator: ","))]}")
            self.q.async { self.reading = false }
        }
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
    private var boards = [FSDet]()
    /// Two signs one above the other look like a signal from far away: where a sign was found, there is none.
    private static func board(_ l: FSDet, _ s: [FSDet]) -> Bool {
        var a: Float = 0
        for b in s {
            let w = min(l.x + l.w / 2, b.x + b.w / 2) - max(l.x - l.w / 2, b.x - b.w / 2), h = min(l.y + l.h / 2, b.y + b.h / 2) - max(l.y - l.h / 2, b.y - b.h / 2)
            if w > 0, h > 0 { a += w * h }
        }
        return a > l.w * l.h * 0.35
    }
    /// Small lamps on a lorry, a bus or a car are no signal.
    private static func onRoof(_ l: FSDet, _ v: [FSDet]) -> Bool {
        v.contains { abs(l.x - $0.x) < $0.w * 0.52 && abs(l.y - $0.y) < $0.h * 0.56 && l.h < $0.h * 0.3 }
    }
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
        let all = d.prefix(k); boards = all.filter { $0.k == 0 && $0.p > 0.45 }; lights = all.filter { $0.k == 6 && $0.p > 0.35 && !Self.board($0, boards) }; lightsAt = t
        let signs = all.filter { $0.k == 0 && $0.h >= 9 && $0.w >= 6 }.prefix(14)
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
            if i == p.count - 1, p[i] > 0.4, s.h > 11 { plate(px, s, fw, fh, t) }
            out.append("{x:\(s4(s.x)),y:\(s4(s.y)),w:\(s4(s.w)),h:\(s4(s.h)),p:\(s4(s.p)),k:\(i),q:\(s4(p[i]))}")
        }
        onSigns?("{w:\(w),h:\(h),f:\(s4(f)),s:[\(out.joined(separator: ","))]}")
    }

    private var tPlate = 0.0, plating = false
    var onPlate: ((String) -> Void)?
    /// Reads the words on the small white plate below a sign, on the phone. One plate at a time.
    private func plate(_ px: CVPixelBuffer, _ s: FSDet, _ fw: Float, _ fh: Float, _ t: Double) {
        guard !plating, t - tPlate > 0.45 else { return }
        plating = true; tPlate = t
        let x0 = max(0, (s.x - s.w * 0.62) / fw), x1 = min(1, (s.x + s.w * 0.62) / fw), y0 = max(0, (s.y - s.h * 0.7) / fh), y1 = min(1, (s.y + s.h * 0.7) / fh)
        let box = CGRect(x: CGFloat(x0), y: CGFloat(1 - y1), width: CGFloat(x1 - x0), height: CGFloat(y1 - y0))
        // small letters are read much better when they are enlarged first
        let i = CIImage(cvPixelBuffer: px), e = i.extent, c = CGRect(x: box.minX * e.width, y: box.minY * e.height, width: box.width * e.width, height: box.height * e.height).integral, k = min(6, max(1, 220 / max(8, c.height)))
        let g = Self.ci.createCGImage(i.cropped(to: c).applyingFilter("CILanczosScaleTransform", parameters: ["inputScale": k, "inputAspectRatio": 1]), from: CGRect(x: c.minX * k, y: c.minY * k, width: c.width * k, height: c.height * k).integral)
        guard let g else { plating = false; return }
        let known = ["Anlieger", "frei", "Anwohner", "Bewohner", "werktags", "Mo-Fr", "bei", "Nässe", "Schule", "Lkw", "Busse", "Linienverkehr", "Radfahrer", "Lieferverkehr", "Land- u. forstw. Verkehr", "Uhr", "km", "Staugefahr", "Straßenschäden", "Rollsplitt", "Lärmschutz", "Kinder", "Seitenstreifen", "Baustelle", "Ausfahrt"]
        Words.shared.read(g, known) { l, how in
            self.q.async { self.plating = false }
            let w = l.sorted { $0.box.midY > $1.box.midY }.filter { $0.sure > 0.28 }.map { $0.text }
            if !w.isEmpty { self.onPlate?("{x:\(Int(s.x)),y:\(Int(s.y)),w:\(Int(s.w)),h:\(Int(s.h)),t:\(quote(w.joined(separator: " ")))}") }
        }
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
        mask = [UInt8](repeating: 0, count: nw * bh); ground = mask
        v.withUnsafeBufferPointer { p in
            var top = [Float](repeating: 1, count: 40)
            fs_road(p.baseAddress! + nw * nh, Int32(nw), Int32(nh), oy / Float(h), oh / Float(h), 40, &top)
            road = top.map { String(format: "%.3f", $0) }.joined(separator: ",")
            // where the own bonnet begins: the lowest row of road in the middle
            var low = 0; for y in stride(from: nh - 1, to: nh / 3, by: -1) { var n = 0; for x in stride(from: nw * 3 / 10, to: nw * 7 / 10, by: 4) where p[nw * nh + y * nw + x] > 0.5 { n += 1 }; if n > 30 { low = y; break } }
            if low > 0 { let b = low > nh - 4 ? 1 : (oy + oh * Float(low) / Float(nh)) / Float(h); bonnet += (b - bonnet) * 0.06 }
            for y in 0..<bh {
                let fy = (Float(y) + 0.5) * Float(h) / Float(bh)
                guard fy >= oy, fy < oy + oh else { continue }
                let row = min(nh - 1, Int((fy - oy) / oh * Float(nh))) * nw
                for x in 0..<nw { mask[y * nw + x] = UInt8(max(0, min(1, (p[row + x] - 0.42) * 2)) * 255) }
                let road = row + nw * nh; for x in 0..<nw where p[road + x] > 0.5 { ground[y * nw + x] = 255 }
            }
        }
        return bh
    }

    /// How much a picture looks along a road: lane lines in its lower middle. Used to choose between street pictures.
    func along(_ g: CGImage, _ done: @escaping (Float) -> Void) {
        q.async {
            if self.laneModel == nil { let c = MLModelConfiguration(); c.computeUnits = .cpuAndNeuralEngine; self.laneModel = Self.net("LaneNet", c) }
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

    /// The camera gives full HD for the screen and for reading signs. Finding roads, cars and angles needs less: a smaller copy, made by the picture hardware.
    private var squeeze: VTPixelTransferSession?, smalls: CVPixelBufferPool?, smallSize = (0, 0), slow = false, told = false
    private func small_(_ p: CVPixelBuffer) -> Int { CVPixelBufferGetWidth(p) }
    private func shrink(_ big: CVPixelBuffer) -> CVPixelBuffer {
        let W = CVPixelBufferGetWidth(big), H = CVPixelBufferGetHeight(big), m = max(W, H)
        guard m > 1300 else { return big }
        let w = W * 1280 / m / 2 * 2, h = H * 1280 / m / 2 * 2
        if squeeze == nil { VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &squeeze); if let squeeze { VTSessionSetProperty(squeeze, key: kVTPixelTransferPropertyKey_RealTime, value: kCFBooleanTrue) } }
        if smalls == nil || smallSize != (w, h) {
            smalls = nil; smallSize = (w, h)
            CVPixelBufferPoolCreate(nil, [kCVPixelBufferPoolMinimumBufferCountKey: 4] as CFDictionary, [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, kCVPixelBufferWidthKey: w, kCVPixelBufferHeightKey: h, kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary, &smalls)
        }
        var o: CVPixelBuffer?; let t0 = CACurrentMediaTime()
        guard let squeeze, let smalls, CVPixelBufferPoolCreatePixelBuffer(nil, smalls, &o) == kCVReturnSuccess, let o, VTPixelTransferSessionTransferImage(squeeze, from: big, to: o) == noErr else {
            if !told { told = true; Log.add("camera \(W)x\(H), no small copy") }
            return big
        }
        if !told { told = true; Log.add(String(format: "camera %dx%d, small copy %dx%d in %.1f ms", W, H, w, h, (CACurrentMediaTime() - t0) * 1000)) }
        return o
    }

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
            let up = self.ry
            self.lock.unlock()
            let all = w.x * w.x + w.y * w.y + w.z * w.z, side = (max(0, all - r * r)).squareRoot(), now = m.timestamp
            // sum up the leaning of the last three seconds. A car leans one or two degrees, a hand much more
            let k = exp(-0.02 / 3)
            self.leanX = (self.leanX + (w.x - r * d.x / len) * 0.02) * k; self.leanY = (self.leanY + (w.y - r * d.y / len) * 0.02) * k; self.leanZ = (self.leanZ + (w.z - r * d.z / len) * 0.02) * k
            self.shake += (side - self.shake) * 0.02
            let lean = (self.leanX * self.leanX + self.leanY * self.leanY + self.leanZ * self.leanZ).squareRoot()
            if side > 1.0 || abs(r) > 1.35 || lean > 0.1 || self.shake > 0.3 {
                self.looseAt = now
                if !self.loose { self.loose = true; self.twist = 0; Log.add(String(format: "the phone moves by itself: lean %.1f, shake %.2f", lean * 57.3, self.shake)) }
            }
            if self.loose { if abs(r) > 0.7 { self.twist += r * 0.02 }
                if now - self.looseAt > 4 { self.loose = false; self.leanX = 0; self.leanY = 0; self.leanZ = 0; let tw = self.twist; self.q.async { self.settled(d, tw) } } }
            // bumps: only what is quicker than a second
            let kb = exp(-0.02 / 0.9)
            self.bump = (self.bump + up * 0.02) * kb
            if self.showing, !self.loose, now - self.tBump > 0.04, abs(self.bump - self.bumpSent.0) > 0.0015 { self.tBump = now; self.bumpSent.0 = self.bump; self.onBump?(self.bump, 0) }
            let a = m.userAcceleration, calmCar = abs(r) < 0.04 && a.x * a.x + a.y * a.y + a.z * a.z < 0.006
            n += 1
            let lo = self.loose; if n % 3 == 0 { self.q.async { self.tilt(d, lo, calmCar) } }
        }
    }
    private func angles(_ g: CMAcceleration) -> (Float, Float) {
        let gx: Double, gy: Double
        switch now {
        case .landscapeRight: gx = -g.y; gy = -g.x
        case .landscapeLeft: gx = g.y; gy = g.x
        default: gx = g.x; gy = -g.y
        }
        return (Float(asin(max(-1, min(1, g.z)))), Float(atan2(-gx, gy)))
    }
    /// After a strong jerk: did the phone stay as it was? If not, start from the new tilt and measure again.
    private func settled(_ g: CMAcceleration, _ tw: Double) {
        guard gSet else { return }
        let (p, r) = angles(g), dp = p - gPitch, dr = r - gRoll
        guard abs(dp) > 0.022 || abs(dr) > 0.022 || abs(tw) > 0.35 else { Log.add("phone is still again, as it was before"); return }
        gPitch = p; gRoll = r; basePitch = p; baseRoll = r; seat = r; seatN = 60; moves += 1
        fs_calib(ctx, p, 0, 0); newAim()
        Log.add(String(format: "phone is still again: %.1f up, %.1f roll, turned %.0f. Measuring again", dp * 57.3, dr * 57.3, tw * 57.3))
    }
    private func tilt(_ g: CMAcceleration, _ loose: Bool, _ calmCar: Bool) {
        do {
            let (p, r) = angles(g)
            livePitch += (p - livePitch) * 0.35; liveRoll = r
            if !self.gSet {
                self.gSet = true; self.gPitch = p; self.gRoll = r; self.basePitch = p; self.baseRoll = r; self.seat = r; self.seatN = 60
                fs_calib(self.ctx, p, 0, 0)
                self.oldAim()
            } else if loose { // nothing to rely on; `settled` compares with the tilt from before
                return
            } else if abs(p) > 0.75 || blind > 0 && abs(p - gPitch) < 0.3 { // lies on the seat, or sees nothing: nothing to measure
                if abs(p - gPitch) > 0.3 { gPitch = p; gRoll = r; basePitch = p; baseRoll = r; seat = r; seatN = 60 }
                return
            } else if calmCar { // in bends and while braking the plumb line is wrong
                self.gPitch += (p - self.gPitch) * 0.01; self.gRoll += (r - self.gRoll) * 0.01
                let rr = r + (self.speed > 8 ? 0.022 : 0.006); self.seatN = min(1600, self.seatN + 1); self.seat += (rr - self.seat) / self.seatN
                if abs(self.gPitch - self.basePitch) > 0.09 || abs(self.gRoll - self.baseRoll) > 0.09 { // the holder was moved
                    self.basePitch = self.gPitch; self.baseRoll = self.gRoll; self.seat = self.gRoll; self.seatN = 60; fs_calib(self.ctx, self.gPitch, 0, 0); self.newAim(); self.moves += 1; Log.add("the phone was moved in its holder")
                } else if !self.aimUsed { fs_prior(self.ctx, self.horizon) }
            }
        }
    }

    func captureOutput(_ o: AVCaptureOutput, didOutput b: CMSampleBuffer, from c: AVCaptureConnection) {
        guard wanted, let big = CMSampleBufferGetImageBuffer(b) else { return }
        let t = CMSampleBufferGetPresentationTimeStamp(b).seconds, px = shrink(big)
        let better = lighten(px, big, t)
        guard !busy else { return }
        let heat = ProcessInfo.processInfo.thermalState
        let hot = calm || heat == .serious || heat == .critical
        warm = heat == .fair ? 1.5 : 1
        guard t - tLane > (hot ? 0.14 : 0.06 * warm) else { return }
        let dt = Float(min(0.5, tLane == 0 ? 0.1 : t - tLane)); tLane = t

        var f = Float(max(CVPixelBufferGetWidth(px), CVPixelBufferGetHeight(px))) * 0.75
        if let d = CMGetAttachment(b, key: kCMSampleBufferAttachmentKey_CameraIntrinsicMatrix, attachmentModeOut: nil) as? Data, d.count >= MemoryLayout<matrix_float3x3>.size {
            let m = d.withUnsafeBytes { $0.loadUnaligned(as: matrix_float3x3.self) }
            if m.columns.0.x > 100 { f = m.columns.0.x * Float(CVPixelBufferGetWidth(px)) / Float(CVPixelBufferGetWidth(big)) }
        }
        busy = true
        let v = seen
        let e = String(format: "fog:%.2f,dark:%.2f,sharp:%.2f,glare:%.3f,clear:%d", v.fog, max(v.dark, night), v.sharp, v.glare, shown ? 1 : 0)
        q.async {
            self.lock.lock(); let turn = String(format: ",hd:%.4f,hr:%.4f,aim:%d", self.turned, self.rate, self.aim.n); let fresh = self.tMove > 0; self.lock.unlock()
            if self.gSet || !self.motion.isDeviceMotionAvailable { self.env = fresh ? e + turn : e; self.look(px, f, t, dt, hot, better, big) }
            self.cq.async { self.busy = false }
        }
    }

    // night: a small network makes the picture clear. Only while the camera picture is on the screen
    private var nightModels = [Bool: VNCoreMLModel](), nightTried = Set<Bool>(), nightFade: Float = 0, nightLift: Float = 8, nightBlack: Float = 0, tNight = 0.0, nightMs = 0.0, nightN = 0
    private func nightNet(_ px: CVPixelBuffer, _ w: Int, _ h: Int) -> [Float]? {
        let wide = w > h
        if !nightTried.contains(wide) {
            nightTried.insert(wide)
            let c = MLModelConfiguration()
            #if targetEnvironment(simulator)
            c.computeUnits = .cpuOnly
            #else
            c.computeUnits = .cpuAndNeuralEngine
            #endif
            nightModels[wide] = Self.net(wide ? "NightWide" : "NightTall", c)
            Log.add("night vision \(nightModels[wide] == nil ? "missing" : "ready")")
        }
        guard let m = nightModels[wide] else { return nil }
        let r = VNCoreMLRequest(model: m); r.imageCropAndScaleOption = .scaleFill
        try? VNImageRequestHandler(cvPixelBuffer: px, options: [:]).perform([r])
        guard let a = (r.results?.first as? VNCoreMLFeatureValueObservation)?.featureValue.multiArrayValue, a.count == 3 * 512 * 288 else { return nil }
        return MLShapedArray<Float>(converting: a).scalars
    }

    /// Clears the picture. Gives it back for the networks only in fog: tests showed that they see more with it then, and not more at night.
    private func lighten(_ small: CVPixelBuffer, _ big: CVPixelBuffer, _ t: Double) -> CVPixelBuffer? {
        if t - tClear > 0.1 || tClear == 0 {
            CVPixelBufferLockBaseAddress(small, .readOnly)
            if let y = CVPixelBufferGetBaseAddressOfPlane(small, 0)?.assumingMemoryBound(to: UInt8.self), let uv = CVPixelBufferGetBaseAddressOfPlane(small, 1)?.assumingMemoryBound(to: UInt8.self) {
                let h = CVPixelBufferGetHeight(small)
                fs_clear_look(clr, y, Int32(CVPixelBufferGetBytesPerRowOfPlane(small, 0)), uv, Int32(CVPixelBufferGetBytesPerRowOfPlane(small, 1)), Int32(CVPixelBufferGetWidth(small)), Int32(h), horizonAt > 0 ? horizonAt : Float(h) / 2, Float(min(0.5, tClear == 0 ? 0.1 : t - tClear)), &seen)
            }
            CVPixelBufferUnlockBaseAddress(small, .readOnly)
            tClear = t
        }
        // the full picture is cleared for the screen; the small one when the phone is hot or too slow
        let px = slow || ProcessInfo.processInfo.thermalState == .serious || ProcessInfo.processInfo.thermalState == .critical ? small : big
        let w = CVPixelBufferGetWidth(px), h = CVPixelBufferGetHeight(px)
        CVPixelBufferLockBaseAddress(px, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(px, .readOnly) }
        guard let y = CVPixelBufferGetBaseAddressOfPlane(px, 0)?.assumingMemoryBound(to: UInt8.self), let uv = CVPixelBufferGetBaseAddressOfPlane(px, 1)?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let ys = Int32(CVPixelBufferGetBytesPerRowOfPlane(px, 0)), us = Int32(CVPixelBufferGetBytesPerRowOfPlane(px, 1))
        if t - tExp > 0.7 { tExp = t; expose() }
        guard blind == 0 else { if shown { shown = false; DispatchQueue.main.async { self.clear.isHidden = true } }; return nil }
        let ai = seen.fog > 0.35, show = showing && wantsClear && (seen.amount > (shown ? 0.18 : 0.3) || seen.dark > (shown ? 0.3 : 0.45) || night > (shown ? 0.4 : 0.6))
        if show != shown { shown = show; DispatchQueue.main.async { self.clear.isHidden = !(show && self.showing) } }
        guard ai || show else { return nil }
        // at night 20 pictures a second are enough, and fewer when the phone is hot
        let heat = ProcessInfo.processInfo.thermalState, dark = show && !ai && (seen.dark > 0.35 || night > 0.5) && heat != .critical
        if dark { guard t - tNight > (heat == .serious ? 0.1 : 0.045) else { return nil }; tNight = t }
        if pool == nil || poolSize != (w, h) {
            pool = nil; poolSize = (w, h)
            CVPixelBufferPoolCreate(nil, [kCVPixelBufferPoolMinimumBufferCountKey: 4] as CFDictionary, [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, kCVPixelBufferWidthKey: w, kCVPixelBufferHeightKey: h, kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary, &pool)
        }
        var made: CVPixelBuffer?
        guard let pool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made) == kCVReturnSuccess, let nx = made else { return nil }
        CVPixelBufferLockBaseAddress(nx, [])
        if let a = CVPixelBufferGetBaseAddressOfPlane(nx, 0)?.assumingMemoryBound(to: UInt8.self), let b = CVPixelBufferGetBaseAddressOfPlane(nx, 1)?.assumingMemoryBound(to: UInt8.self) {
            let ao = Int32(CVPixelBufferGetBytesPerRowOfPlane(nx, 0)), bo = Int32(CVPixelBufferGetBytesPerRowOfPlane(nx, 1)), t0 = CACurrentMediaTime()
            if dark, let net = nightNet(px, w, h) {
                let nw: Int32 = w > h ? 512 : 288, nh: Int32 = w > h ? 288 : 512
                var bp: Float = 0; let k = fs_night_lift(net, nw, nh, &bp)
                nightLift = nightFade == 0 ? k : nightLift + (k - nightLift) * 0.06 // slowly, so that nothing flickers
                nightBlack = nightFade == 0 ? bp : nightBlack + (bp - nightBlack) * 0.06
                nightFade = min(1, nightFade + 0.08)
                let m709 = (CVBufferCopyAttachment(px, kCVImageBufferYCbCrMatrixKey, nil) as? String) == (kCVImageBufferYCbCrMatrix_ITU_R_709_2 as String)
                fs_night_draw(y, ys, uv, us, Int32(w), Int32(h), net, nw, nh, nightFade, nightLift, nightBlack, m709 ? 1 : 0, a, ao, b, bo)
                nightMs += (CACurrentMediaTime() - t0) * 1000; nightN += 1
                if nightN == 100 { Log.add(String(format: "night vision: %.1f ms for a picture %d wide", nightMs / 100, w)); if nightMs > 3800, w > small_(small) { slow = true }; nightN = 0; nightMs = 0 }
            } else { nightFade = 0; fs_clear_draw(clr, y, ys, uv, us, Int32(w), Int32(h), a, ao, b, bo) }
        }
        CVPixelBufferUnlockBaseAddress(nx, [])
        CVBufferPropagateAttachments(px, nx)
        if show { put(nx) }
        #if targetEnvironment(simulator)
        keep?(nx)
        #endif
        return ai ? nx : nil
    }
    #if targetEnvironment(simulator)
    private var keep: ((CVPixelBuffer) -> Void)?
    #endif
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
    private func newAim() { off = 0; offKnown = false; fs_ego_free(ego); ego = fs_ego_new(); aim = FSAim(); aimUsed = false; aimSaved = 0; carLevel = []; carPitch = nil; highs = []; highAt = 0; movedSeen = 0; calSaid = 0; calStart = 0 }
    /// The holder is where it was last time: start with the angle that was found then.
    private func oldAim() {
        guard let a = UserDefaults.standard.array(forKey: place) as? [Double], a.count == 4, abs(Double(gPitch) - a[2]) < 0.06, abs(Double(gRoll) - a[3]) < 0.05 else { return }
        off = max(-0.05, min(0.05, Float(a[0] - a[2]))); offKnown = true
        fs_aim(ctx, gPitch + off, Float(a[1]))
        Log.add(String(format: "holder as last time: %.1f up, %.1f sideways", a[0] * 57.3, a[1] * 57.3))
    }
    /// The angle between the road and the plumb line, measured from the moving picture and kept for this holder. Together with gravity it says
    /// at every moment where the horizon must be. Cars around and the depth picture were wrong by up to seven degrees here: they may not decide.
    private var off: Float = 0, offKnown = false
    private var horizon: Float { gPitch + off }
    private func measure(_ y: UnsafePointer<UInt8>, _ w: Int32, _ h: Int32, _ s: Int32, _ f: Float, _ t: Double) {
        lock.lock(); let a = Float(rx), b = Float(ry); lock.unlock()
        let got = fs_ego(ego, y, w, h, s, f, seat, Float(speed), a, b, t, &aim), mv = fs_ego_moved(ego)
        if mv != movedSeen { movedSeen = mv; highs = []; Log.add(String(format: "picture says the phone was turned: now %.1f up, %.1f sideways", aim.pitch * 57.3, aim.yaw * 57.3)) }
        if calStart == 0 { calStart = t }
        if calSaid < 1, aim.n >= 120 { calSaid = 1; Log.add(String(format: "calibration done after %.0f s: %.2f up, %.2f sideways, roll %.2f, spread %.2f, height %.2f", t - calStart, aim.pitch * 57.3, aim.yaw * 57.3, gRoll * 57.3, aim.spread * 57.3, height)) }
        if calSaid < 2, t - calStart > 120 { calSaid = 2; Log.add(String(format: "after two minutes: %d measurements, %.2f up, %.2f sideways, height %.2f", aim.n, aim.pitch * 57.3, aim.yaw * 57.3, height)) }
        guard got == 1, aim.n >= 12, aim.n % 4 == 0, aim.spread < 0.035 else { return }
        // believed only if gravity agrees roughly; hills and springs stay below this
        guard abs(aim.pitch - gPitch) < 0.12 else { return }
        if !aimUsed { aimUsed = true; Log.add(String(format: "angle found: %.1f up, %.1f sideways, gravity says %.1f up", aim.pitch * 57.3, aim.yaw * 57.3, gPitch * 57.3)) }
        off = offKnown ? off + (max(-0.05, min(0.05, aim.pitch - gPitch)) - off) * (aim.n < 60 ? 0.3 : 0.12) : max(-0.05, min(0.05, aim.pitch - gPitch)); offKnown = true
        fs_aim(ctx, aim.pitch, aim.yaw)
        if aim.n > 60, aim.n - aimSaved > 150 { aimSaved = aim.n; UserDefaults.standard.set([Double(aim.pitch), Double(aim.yaw), Double(gPitch), Double(gRoll)], forKey: place) }
    }

    private var flip = false
    /// One look at a part of the picture, `cw` wide from `x0` on, around the height `mid`.
    private func roadUsers(_ model: VNCoreMLModel, _ px: CVPixelBuffer, _ w: Int32, _ h: Int32, _ x0: Float, _ cw: Float, _ mid: Float) -> (d: [FSDet], n: Int32)? {
        let t0 = CACurrentMediaTime(); defer { cost.4 += CACurrentMediaTime() - t0; cost.5 += 1 }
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

    // MARK: how far everything is, also what has no name

    private var nearer = 0
    #if targetEnvironment(simulator)
    private var depthTest = "nothing"
    #endif
    private var depthModel: VNCoreMLModel?, depthTried = false, tDepth = 0.0, depthMs = 0.0, depthN = 0, tilts = [Float](), rolls = [Float](), near = [Int32: Float](), blocks = "", depthMoves = 0
    /// The tilt against the road, measured by the depth network itself. Known after a second or two, without driving first.
    /// Depth Anything V2 Small, on the phone: nearness of every point. The road in front gives the scale.
    private func depthLook(_ px: CVPixelBuffer, _ w: Int32, _ h: Int32, _ f: Float, _ t: Double, _ gap: Double) {
        guard t - tDepth > gap else { return }
        tDepth = t
        if !depthTried {
            depthTried = true
            let c = MLModelConfiguration()
            #if targetEnvironment(simulator)
            c.computeUnits = .cpuOnly
            #else
            c.computeUnits = .cpuAndNeuralEngine
            #endif
            depthModel = Self.net("DepthSee", c); Log.add("depth vision \(depthModel == nil ? "missing" : "ready")")
        }
        guard let depthModel else { return }
        let t0 = CACurrentMediaTime(), dw = 518, dh = 294, fw = Float(w), fh = Float(h), oh = min(fh, fw * Float(dh) / Float(dw)), oy = w > h ? (fh - oh) / 2 : max(0, min(fh - oh, fh / 2 + f * tan(lane.pitch) - oh * 0.45)) // upright phone: the strip around the horizon
        let r = VNCoreMLRequest(model: depthModel); r.imageCropAndScaleOption = .scaleFill
        r.regionOfInterest = Self.inside(CGRect(x: 0, y: CGFloat(oy / fh), width: 1, height: CGFloat(oh / fh)))
        try? VNImageRequestHandler(cvPixelBuffer: px, options: [:]).perform([r])
        guard let a = (r.results?.first as? VNCoreMLFeatureValueObservation)?.featureValue.multiArrayValue, a.count == dw * dh else { return }
        let v = MLShapedArray<Float>(converting: a).scalars
        if depthMoves != moves { depthMoves = moves; tilts = []; rolls = [] }
        let things = objs.filter { $0.k != 6 && $0.k != 7 }, box = things.flatMap { [$0.bx, $0.by, $0.bw, $0.bh] } + [Float](repeating: 0, count: 4)
        var zd = [Float](repeating: 0, count: max(1, things.count)), o = FSDepth()
        guard fs_depth(v, Int32(dw), Int32(dh), 0, oy, fw, oh, w, h, f, height, lane.pitch, lane.yaw, 0, [Float](repeating: 0, count: 4), box, Int32(things.count), &zd, &o) == 1 else { near = [:]; blocks = ",blk2:[]"; return }
        #if targetEnvironment(simulator)
        depthTest = String(format: "horizon %.0f, roll %.3f, road fits %.2f, ", o.mid, o.roll, o.share) + zip(things, zd).map { String(format: "%.0f,%.0f is %.1f m", $0.bx, $0.by, $1) }.joined(separator: "; ")
        #endif
        near = [:]; for (q, z) in zip(things, zd) where z > 0 { near[Int32(q.id)] = z }
        let b = withUnsafeBytes(of: o.b) { Array($0.bindMemory(to: FSBlock.self)) }.prefix(Int(o.n))
        blocks = ",blk2:[" + b.map { String(format: "[%.2f,%.1f,%.2f,%.2f,%.2f]", $0.x, $0.z, $0.w, $0.h, $0.area) }.joined(separator: ",") + "]"
        // the horizon and the tilt of the phone against the road
        let p = atan((o.mid - fh / 2) / f)
        if o.share > 0.8, abs(p - gPitch) < 0.14, abs(o.roll) < 0.12 {
            tilts.append(p); rolls.append(o.roll); if tilts.count > 21 { tilts.removeFirst(); rolls.removeFirst() }
            if tilts.count >= 5 { let a = tilts.sorted(), b = rolls.sorted(), first = tilts.count == 5
                seat = max(gRoll - 0.035, min(gRoll + 0.035, b[b.count / 2])); seatN = 1600
                if first { Log.add(String(format: "tilt from the depth network: %.1f up, %.1f to the side; gravity says %.1f", a[a.count / 2] * 57.3, seat * 57.3, gPitch * 57.3)) }
            }
        }
        depthMs += (CACurrentMediaTime() - t0) * 1000; depthN += 1
        if depthN == 40 { Log.add(String(format: "depth vision: %.0f ms for a look", depthMs / 40)); depthN = 0; depthMs = 0 }
    }

    // MARK: photos for the practice drive

    private var levels = [Float]()
    /// Only for the test: street photos go into the recorder like camera pictures.
    var recording = false
    private var still = false, seq = "", tPhoto = 10.0
    private func load() {
        let c = MLModelConfiguration()
        #if targetEnvironment(simulator)
        c.computeUnits = .cpuOnly
        #else
        c.computeUnits = .cpuAndNeuralEngine // the graphics chip belongs to the map: with the camera on, the map ran at half its speed in every drive
        #endif
        model = Self.net("RoadNet", c); laneModel = Self.net("LaneNet", c); signModel = Self.net("SignFind", c); readModel = Self.net("SignRead", c); more(c)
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
    /// What each network costs: time and number of looks for lanes, signs and road users. Once a minute it goes into the diary.
    private var cost = (0.0, 0, 0.0, 0, 0.0, 0), costAt = 0.0
    private func spent(_ t: Double) {
        if costAt == 0 || t < costAt { costAt = t; return }
        guard t - costAt > 60 else { return }
        let c = cost, ms = { (s: Double, n: Int) in n > 0 ? String(format: "%.0f ms x %.1f a second", s / Double(n) * 1000, Double(n) / (t - self.costAt)) : "none" }
        Log.add("networks: lanes \(ms(c.0, c.1)), signs \(ms(c.2, c.3)), road users \(ms(c.4, c.5))")
        cost = (0, 0, 0, 0, 0, 0); costAt = t
    }

    private func look(_ px: CVPixelBuffer, _ f: Float, _ t: Double, _ dt: Float, _ hot: Bool, _ better: CVPixelBuffer? = nil, _ fine: CVPixelBuffer? = nil) {
        let w = Int32(CVPixelBufferGetWidth(px)), h = Int32(CVPixelBufferGetHeight(px))
        CVPixelBufferLockBaseAddress(px, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(px, .readOnly) }
        guard let y = CVPixelBufferGetBaseAddressOfPlane(px, 0)?.assumingMemoryBound(to: UInt8.self),
              let uv = CVPixelBufferGetBaseAddressOfPlane(px, 1)?.assumingMemoryBound(to: UInt8.self) else { return }
        let ys = Int32(CVPixelBufferGetBytesPerRowOfPlane(px, 0)), us = Int32(CVPixelBufferGetBytesPerRowOfPlane(px, 1))
        if !still {
            if sightless(y, Int(w), Int(h), Int(ys), t) {
                if !snaps.isEmpty { let f = snaps; snaps = []; DispatchQueue.main.async { f.forEach { $0(nil) } } }
                if !blurs.isEmpty { let f = blurs; blurs = []; DispatchQueue.main.async { f.forEach { $0(nil) } } }
                wish = []
                if t - tSend > 0.5 { tSend = t; send(w, h, f, CACurrentMediaTime() - t) }
                return
            }
            if !loose { measure(y, w, h, ys, f, t) }
        }
        let hand = loose && !still
        let horizon = Float(h) / 2 + f * tan(hand ? livePitch : lane.pitch)
        cq.async { self.horizonAt = horizon }
        defer { spent(t) }
        let ax = better ?? px, bx = better ?? fine ?? px // bx: every pixel the camera gave, for signs, words and lights far away
        if laneModel != nil {
            if t - tSeg > (hot ? 0.28 : 0.1 * warm) {
                let d = Float(min(0.5, tSeg == 0 ? 0.1 : t - tSeg)); tSeg = t
                let t0 = CACurrentMediaTime(); defer { cost.0 += CACurrentMediaTime() - t0; cost.1 += 1 }
                if let bh = laneMask(px, Int(w), Int(h), horizon + Float(w) * 0.12) {
                    fs_lane2(ctx, mask, ground, 640, Int32(bh), 640, f * 640 / Float(w), height, seat, Float(speed), d, &lane)
                }
            }
        } else { fs_lane(ctx, y, w, h, ys, f, height, seat, Float(speed), dt, &lane) }

        if t - tSign > (hot ? 0.4 : (speed > 20 ? 0.13 : 0.18) * warm) { tSign = t; let t0 = CACurrentMediaTime(); readSigns(bx, w, h, f, horizon, t); cost.2 += CACurrentMediaTime() - t0; cost.3 += 1 }
        if t - tNet > (hot ? 0.28 : 0.1 * warm), let model {
            tNet = t
            // full width, as high as the network's shape, centred on the horizon
            let ow = Float(w), oh = min(Float(h), ow / 1.75)
            if let first = roadUsers(model, ax, w, h, 0, ow, horizon + oh * 0.08) {
                var det = first.d, k = first.n
                // a closer look as well: in town at the left or the right half (people, bicycles, trams), on a fast road at the middle, where the cars are small. A hot phone does it every second time
                nearer += 1
                if w > h || !still, still || !hot || nearer % 2 == 0 {
                    let cw = ow * 0.54, town = speed < 17 && w > h, parts: [Float] = still ? [0, ow - cw] : town ? [flip ? 0 : ow - cw] : [(ow - cw) / 2]
                    flip.toggle()
                    for x in parts {
                        if let c = roadUsers(model, bx, w, h, x, cw, horizon + cw / 1.75 * 0.05) { k = fs_join(&det, k, c.d, c.n, x, x + cw, ow, 140) }
                    }
                }
                found.append(Array(det.prefix(Int(k)))); if found.count > 2 { found.removeFirst() }
                if signModel != nil, t - lightsAt < 0.5 { // both networks look for signals: each sees some that the other one misses
                    let big = det.prefix(Int(k)).filter { ($0.k == 4 || $0.k == 5 || $0.k == 2) && $0.p > 0.5 }
                    let mine = det.prefix(Int(k)).filter { $0.k != 6 || !Self.board($0, boards) && !Self.onRoof($0, big) }, more = lights.filter { l in !Self.onRoof(l, big) && !mine.contains { $0.k == 6 && abs($0.x - l.x) < max($0.w, l.w) * 0.8 && abs($0.y - l.y) < max($0.h, l.h) * 0.6 } }
                    let keep = mine + more
                    k = Int32(min(140, keep.count)); for i in 0..<Int(k) { det[i] = keep[i] }
                }
                if still { // a photo: the tilt of that camera, averaged over the photos of the same car
                    var p: Float = 0
                    let m = fs_level(det, k, h, f, height, &p)
                    if m > 0, abs(p) < 0.4 { levels.append(contentsOf: Array(repeating: p, count: min(4, Int(m)))); if levels.count > 80 { levels.removeFirst(levels.count - 80) } }
                    if !levels.isEmpty { let s = levels.sorted(); fs_calib(ctx, s[s.count / 2], 0, 1); lane.pitch = s[s.count / 2] }
                }
                if !still {
                    if !aimUsed {
                        var p: Float = 0; let m = fs_level(det, k, h, f, height, &p)
                        if m > 0, abs(p - gPitch) < 0.16 { carLevel.append(p); if carLevel.count > 60 { carLevel.removeFirst() }
                            if carLevel.count >= 12 { let s = carLevel.sorted(); if s[s.count * 3 / 4] - s[s.count / 4] < 0.05 { let m = s[s.count / 2]; if carPitch == nil { Log.add(String(format: "cars around say %.1f up, gravity %.1f", m * 57.3, gPitch * 57.3)) }; carPitch = m } } }
                    } else if aim.n > 60, highs.count < 400 {
                        var v = [Float](repeating: 0, count: 16); let m = Int(fs_high(det, k, w, h, f, lane.pitch, &v, 16))
                        if m > 0 { highs.append(contentsOf: v.prefix(m)); if highs.count >= 90, highs.count - highAt >= 60 { highAt = highs.count; let s = highs.sorted(), a = min(2.3, max(0.95, s[s.count / 2]))
                            if s[s.count * 3 / 4] - s[s.count / 4] < 0.45, abs(a - height) > 0.03 { Log.add(String(format: "camera height from %d cars: %.2f m, was %.2f", s.count, a, height)); height += max(-0.25, min(0.25, a - height)); let x = height; DispatchQueue.main.async { self.onHeight?(x) } } } }
                    }
                }
                var o = [FSObj](repeating: FSObj(), count: 48)
                let m = fs_track(ctx, det, k, y, ys, uv, us, w, h, f, height, seat, t, &o, 48)
                objs = Array(o.prefix(Int(m)))
                if !still, !loose, wantsDepth { depthLook(ax, w, h, f, t, hot ? 1.2 : (speed > 22 ? 0.8 : 0.4) * warm) }
                if night < 0.55, seen.dark < 0.6 { // at night a colour would only be the colour of the lamps
                    for q in objs where (q.k >= 2 && q.k <= 5 && q.k != 3) || q.k == 8 {
                        var b = FSDet(x: q.bx, y: q.by, w: q.bw, h: q.bh, p: q.p, k: q.k)
                        let c = fs_tint(&b, y, ys, uv, us, w, h); if c < 0 { continue }
                        let n = (Float(c >> 16 & 255), Float(c >> 8 & 255), Float(c & 255)), e = tints[Int32(q.id)], a: Float = e == nil ? 1 : 0.12
                        tints[Int32(q.id)] = ((e?.0 ?? 0) + (n.0 - (e?.0 ?? 0)) * a, (e?.1 ?? 0) + (n.1 - (e?.1 ?? 0)) * a, (e?.2 ?? 0) + (n.2 - (e?.2 ?? 0)) * a, t)
                    }
                }
                if tints.count > 60 { tints = tints.filter { t - $0.value.3 < 3 } }
            }
        }
        if !loose, lane.on == 1, lane.conf > 0.4, t - tMarks > 0.2 { tMarks = t
            var v: [Float] = [-1, -1, -1, -1]; var l = lane
            fs_lines(&l, y, ys, uv, us, w, h, f, height, seat, &v)
            for i in 0..<4 where v[i] >= 0 { marks[i] = marks[i] < 0 ? v[i] : marks[i] + (v[i] - marks[i]) * 0.15 }
        } else if lane.on != 1 { marks = [-1, -1, -1, -1] }
        if still || t - tLight > (hot ? 0.4 : 0.15 * warm) { tLight = t; readLights(fine ?? px, w, h, t) }
        if lane.on == 1, lane.conf > 0.35, still || (speed > 0.8 && t - tArrow > (hot ? 0.7 : 0.3 * warm)) { tArrow = t; readArrows(y, ys, w, h, f) }
        if wantsText, !hot, t - tText > 1.1 * warm { tText = t; readText(bx, horizon * Float(CVPixelBufferGetHeight(bx)) / Float(h)) }
        if !snaps.isEmpty {
            let i = CIImage(cvPixelBuffer: ax), k = 896 / max(i.extent.width, i.extent.height), s = i.transformed(by: CGAffineTransform(scaleX: k, y: k))
            let g = Self.ci.createCGImage(s, from: s.extent.integral), f = snaps; snaps = []
            DispatchQueue.main.async { f.forEach { $0(g) } }
        }
        if !blurs.isEmpty {
            let f = blurs; blurs = []
            // if nothing was looked at yet, nothing is known about heads and plates: no picture then
            let d = found.isEmpty ? nil : Keep.shared.safe(ax, scaled(hidden, Float(CVPixelBufferGetWidth(ax)) / Float(w)), 1024).flatMap { UIImage(cgImage: $0).jpegData(compressionQuality: 0.6) }
            DispatchQueue.main.async { f.forEach { $0(d) } }
        }
        if !wish.isEmpty {
            let a = wish; wish = []
            let things: [String] = objs.map { (o: FSObj) -> String in "\(o.k):\(Int(o.bx)),\(Int(o.by)),\(Int(o.bw)),\(Int(o.bh)),z\(Int(o.z.isFinite ? o.z : 0))" }
            var s = "pitch \(lane.pitch) yaw \(lane.yaw) roll \(seat) gravity \(gPitch) f \(f) size \(w)x\(h)"
            s += " n \(aim.n) spread \(aim.spread) height \(height) lane \(lane.on) \(lane.l) \(lane.r) \(lane.th)"
            s += " road [\(road)] things " + things.joined(separator: " ")
            for x in a { Keep.shared.moment(px, hidden, t, why: x.why, info: x.info, see: s, over: x.over, clip: x.clip) }
        }
        if still ? recording : ProcessInfo.processInfo.thermalState != .critical { Keep.shared.feed(px, hidden, t, hot ? 0.45 : 0.19) } // a warm phone keeps fewer pictures, but not none
        if t - tSend > 0.06 { tSend = t; send(w, h, f, CACurrentMediaTime() - t) }
    }

    /// Does the camera see anything at all? In a pocket, on the seat or behind a cover the networks only make the phone hot.
    private func sightless(_ y: UnsafePointer<UInt8>, _ w: Int, _ h: Int, _ s: Int, _ t: Double) -> Bool {
        var n = 0, all = 0
        for j in stride(from: 0, to: h, by: 16) { let r = y + j * s; for i in stride(from: 0, to: w, by: 16) { all += 1; if r[i] > 28 { n += 1 } } }
        let away = gSet && abs(livePitch) > 0.75
        if Double(n) < Double(all) * 0.003 || away { if darkSince == 0 { darkSince = t } } else { darkSince = 0 }
        let b = darkSince > 0 && (t - darkSince > 2 || blind > 0) ? (away ? 2 : 1) : 0
        if b != blind { blind = b; Log.add(["the camera sees again", "the camera sees nothing, picture recognition rests", "the camera points away from the road, picture recognition rests"][b]); if b > 0 { objs = []; lane.on = 0; lane.conf = 0; road = "" } }
        if b == 0 { covered(y, w, h, s, t) } else { cover = 0 }
        return b > 0
    }

    /// Does the holder or something else stand in front of one side of the lens? Such a thing is always blurred,
    /// while the other side of the picture shows sharp edges again and again.
    private var cover = 0, coverAt = 0.0, coverFrom = 0.0, alive = [Double](repeating: 0, count: 128)
    private func covered(_ y: UnsafePointer<UInt8>, _ w: Int, _ h: Int, _ s: Int, _ t: Double) {
        if t - coverAt < 0.35 { return }
        if t - coverAt > 5 { coverFrom = t; alive = [Double](repeating: t, count: 128) }
        coverAt = t
        let cw = w / 16, y0 = h * 35 / 100, ch = h * 5 / 100, k = max(2, w * 3 / 1280)
        for r in 0..<8 { for c in 0..<16 {
            var n = 0
            for j in stride(from: y0 + r * ch, to: min(h - 2, y0 + (r + 1) * ch), by: 4) {
                let a = y + j * s, b = a + s
                for i in stride(from: c * cw, to: min(w - k - 1, (c + 1) * cw), by: 1) where abs(Int(a[i]) + Int(b[i]) - Int(a[i + k]) - Int(b[i + k])) > 31 { n += 1 }
            }
            if n > 6 { alive[r * 16 + c] = t }
        } }
        guard t - coverFrom > 30 else { return }
        func dead(_ c: ClosedRange<Int>) -> Double { var n = 0; for r in 0..<8 { for x in c where t - alive[r * 16 + x] > 25 { n += 1 } }; return Double(n) / Double(8 * c.count) }
        let v = dead(12...15) > 0.9 && dead(0...8) < 0.3 ? 2 : dead(0...3) > 0.9 && dead(7...15) < 0.3 ? 1 : 0
        if v != cover { cover = v; Log.add(["nothing stands in front of the camera any more", "something covers the left side of the camera", "something covers the right side of the camera"][v]) }
    }

    private func tint(_ id: Int32) -> Int { guard let c = tints[id] else { return -1 }; return Int(c.0) << 16 | Int(c.1) << 8 | Int(c.2) }

    private func send(_ w: Int32, _ h: Int32, _ f: Float, _ age: Double) {
        func n(_ v: Float) -> String { v.isFinite ? String(format: "%.4f", v) : "0" }
        let l = lane
        let st = still || aim.n >= 120 ? 3 : aimUsed ? 2 : carPitch != nil ? 1 : 0
        let cal = "hand:\(loose && !still ? 1 : 0),blk:\(still ? 0 : blind),bon:\(n(bonnet)),cov:\(cover),cal:\(st),calp:\(st == 3 ? 100 : st == 2 ? 20 + Int(aim.n) * 80 / 120 : st == 1 ? 12 : 4),mv:\(moves)"
        let o = objs.map { "{id:\($0.id),k:\($0.k),light:\($0.light),age:\($0.age),x:\(n($0.x)),z:\(n($0.z)),vz:\(n($0.vz)),p:\(n($0.p)),bx:\(n($0.bx)),by:\(n($0.by)),bw:\(n($0.bw)),bh:\(n($0.bh)),ar:\($0.arrow),bl:\($0.blink),col:\(tint($0.id))\(near[Int32($0.id)].map { ",zd:\(n($0))" } ?? "")}" }.joined(separator: ",")
        onSee?("{env:{\(env.isEmpty ? "" : env + ",")\(cal)},road:[\(road)],ag:\(n(Float(age))),w:\(w),h:\(h),f:\(n(f)),pitch:\(n(loose && !still ? livePitch : l.pitch)),yaw:\(n(l.yaw)),roll:\(n(seat)),lane:{on:\(l.on),l:\(n(l.l)),r:\(n(l.r)),th:\(n(l.th)),k:\(n(l.k)),conf:\(n(l.conf)),nl:\(n(l.nl)),nr:\(n(l.nr)),\(l.wm > 0 ? "wm:\(l.wm),wl:\(n(l.wl)),wr:\(n(l.wr)),wth:\(n(l.wth)),wk:\(n(l.wk)),wq:\(n(l.wq))," : "")ls:[\((marks + [l.l, l.r]).map { n($0) }.joined(separator: ","))]},obj:[\(o)]\(painted.isEmpty ? "" : ",arr:" + painted)\(blocks)}")
        painted = ""; near = [:]; blocks = ""
    }

    #if targetEnvironment(simulator)
    private static func testSign(w: Int, h: Int) -> CIImage? {
        let g = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }()).image { c in
            UIColor.lightGray.setFill(); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
            UIColor(red: 0, green: 0.27, blue: 0.62, alpha: 1).setFill(); c.fill(CGRect(x: 380, y: 90, width: 460, height: 170))
            for (i, t) in ["Würzburg", "Hanau  A 45"].enumerated() { (t as NSString).draw(at: CGPoint(x: 400, y: 105 + 70 * i), withAttributes: [.font: UIFont.systemFont(ofSize: 44, weight: .medium), .foregroundColor: UIColor.white]) }
        }
        return g.cgImage.map { CIImage(cgImage: $0) }
    }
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
        Log.add("test: models ready"); height = 1.35; speed = 25
        fs_calib(ctx, pitch, 0, 0)
        var last = ""
        onSee = { last = $0 }
        for i in 1...16 { tNet = 0; tSeg = 0; look(px, 1150, Double(i) * 0.1, 0.1, false) }
        Log.add("test: road done, depth: \(depthTest)"); var signs = ""
        onSigns = { signs = $0 }
        if let i2 = UIImage(contentsOfFile: path.replacingOccurrences(of: "road.png", with: "sign.png"))?.cgImage {
            CIContext().render(CIImage(cgImage: i2), to: px)
            for i in 20...24 { tNet = 0; tSeg = 0; tSign = 0; look(px, 1100, Double(i) * 0.1, 0.1, false) }
        }
        if let i6 = UIImage(contentsOfFile: path.replacingOccurrences(of: "road.png", with: "plate.png"))?.cgImage {
            var read = [String](), found = ""; let old = onPlate; onPlate = { t in read.append(t) }; onSigns = { found = $0 }
            CIContext().render(CIImage(cgImage: i6), to: px); let hz = lane.pitch
            var i = 30.0; let t = Date()
            while read.isEmpty, Date().timeIntervalSince(t) < 50 { i += 1; tSign = 0; tPlate = 0; readSigns(px, Int32(cg.width), Int32(cg.height), 1100, Float(cg.height) * 0.6, i); Thread.sleep(forTimeInterval: 1.5); plating = false }
            Log.add(String(format: "test: PLATES %d after %.0f s ", read.count, Date().timeIntervalSince(t)) + "\(read.last ?? "nothing") hz \(hz) \(found.prefix(300))"); onPlate = old
        }
        onSee = nil; onSigns = nil
        var fog = ""
        if let i3 = UIImage(contentsOfFile: path.replacingOccurrences(of: "road.png", with: "fog.png"))?.cgImage, let out = ProcessInfo.processInfo.environment["FS_OUT"] {
            CIContext().render(CIImage(cgImage: i3), to: px)
            showing = true; let t = Date(); var c: CVPixelBuffer?
            for i in 1...10 { c = lighten(px, px, 100 + Double(i) * 0.2) }
            fog = String(format: "%.2f fog, %.2f dark, %.1f ms each, cleared %d", seen.fog, seen.dark, Date().timeIntervalSince(t) * 100, c == nil ? 0 : 1)
            if let c, let g = CIContext().createCGImage(CIImage(cvPixelBuffer: c), from: CGRect(x: 0, y: 0, width: cg.width, height: cg.height)) { try? UIImage(cgImage: g).pngData()?.write(to: URL(fileURLWithPath: out + "/clear.png")) }
            showing = false
            if let i5 = UIImage(contentsOfFile: path.replacingOccurrences(of: "road.png", with: "night.png"))?.cgImage {
                CIContext().render(CIImage(cgImage: i5), to: px); CVPixelBufferLockBaseAddress(px, .readOnly); showing = true; clr = fs_clear_new(); var d: CVPixelBuffer?; seen = FSView(); let t1 = Date()
                for i in 1...14 { seen.dark = 1; seen.fog = 0; keep = { d = $0 }; _ = lighten(px, px, 200 + Double(i) * 0.05) }
                keep = nil; showing = false; CVPixelBufferUnlockBaseAddress(px, .readOnly)
                fog += String(format: "; night %.0f ms each, made %d", Date().timeIntervalSince(t1) * 1000 / 14, d == nil ? 0 : 1)
                if let d, let g = CIContext().createCGImage(CIImage(cvPixelBuffer: d), from: CGRect(x: 0, y: 0, width: cg.width, height: cg.height)) { try? UIImage(cgImage: g).pngData()?.write(to: URL(fileURLWithPath: out + "/nightvision.png")) }
            }
        }
        Log.add("test: fog done"); more(c); Log.add("test: new models ready"); names = ["Würzburg", "Hanau"]
        var words = "", art = ""
        if let i4 = Self.testSign(w: cg.width, h: cg.height) {
            CIContext().render(i4, to: px)
            let g = DispatchSemaphore(value: 0); onText = { words = $0; g.signal() }
            readText(px, Float(cg.height) * 0.6)
            if g.wait(timeout: .now() + 45) == .timedOut { words = "no answer in 45 s"; onText = nil }
        }
        Log.add("test: words \(words)"); var made: CVPixelBuffer?
        CVPixelBufferCreate(nil, cg.width, cg.height, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &made)
        if let i2 = UIImage(contentsOfFile: path)?.cgImage, let px = made {
            CIContext().render(CIImage(cgImage: i2), to: px)
            CVPixelBufferLockBaseAddress(px, .readOnly)
            let t0 = Date(); painted = ""; lane.on = 1; lane.l = -1.7; lane.r = 1.7; lane.pitch = pitch
            readArrows(CVPixelBufferGetBaseAddressOfPlane(px, 0)!.assumingMemoryBound(to: UInt8.self), Int32(CVPixelBufferGetBytesPerRowOfPlane(px, 0)), Int32(cg.width), Int32(cg.height), 1150)
            art = "arrows \(painted) in \(Int(Date().timeIntervalSince(t0) * 1000)) ms"; painted = ""
            CVPixelBufferUnlockBaseAddress(px, .readOnly)
        }
        onText = nil
        let dir = (path as NSString).deletingLastPathComponent
        if let g = UIImage(contentsOfFile: dir + "/lights.png")?.cgImage, let m = lightModel {
            var r = [String]()
            for i in 0..<(g.width / 40) {
                guard let c = g.cropping(to: CGRect(x: i * 40, y: 0, width: 40, height: 80)) else { continue }
                let q = VNCoreMLRequest(model: m); q.imageCropAndScaleOption = .scaleFill; try? VNImageRequestHandler(cgImage: c, options: [:]).perform([q])
                guard let a = (q.results?.first as? VNCoreMLFeatureValueObservation)?.featureValue.multiArrayValue else { r.append("-"); continue }
                let p = MLShapedArray<Float>(converting: a).scalars; r.append("\((0..<8).max { p[$0] < p[$1] }!)\((8..<12).max { p[$0] < p[$1] }! - 8)")
            }
            art += "\nLIGHTS " + r.joined(separator: " ")
        }
        if let g = UIImage(contentsOfFile: dir + "/arrows.png")?.cgImage, let m = arrowModel, let x = try? MLMultiArray(shape: [27, 1, 80, 80], dataType: .float32) {
            var b = [UInt8](repeating: 0, count: g.width * 80), one = [UInt8](repeating: 0, count: 6400); let w = g.width
            b.withUnsafeMutableBytes { CGContext(data: $0.baseAddress, width: w, height: 80, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)?.draw(g, in: CGRect(x: 0, y: 0, width: w, height: 80)) }
            let p = x.dataPointer.assumingMemoryBound(to: Float.self)
            for i in 0..<27 { for y in 0..<80 { for k in 0..<80 { one[y * 80 + k] = b[y * w + i * 80 + k] } }; fs_even(one, p + i * 6400) }
            if let a = try? m.prediction(from: MLDictionaryFeatureProvider(dictionary: ["road": x])).featureValue(for: "arrow")?.multiArrayValue {
                let v = MLShapedArray<Float>(converting: a).scalars
                art += "\nARROWS " + (0..<27).map { i in "\((0..<8).max { v[i * 8 + $0] < v[i * 8 + $1] }!)" }.joined(separator: " ")
            }
        }
        Log.add("test: \(art)"); return "WORDS " + words + "\n" + art + "\nCLEAR " + fog + "\n" + last + "\n=== SIGNS " + signs
    }
    #endif
}
