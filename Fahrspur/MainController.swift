import UIKit
import UserNotifications
import WebKit
import MapKit
import AVFoundation
import Speech

/// Camera picture at the back, the navigation page (transparent) in front of it.
final class MainController: UIViewController, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
    private var web: WKWebView!
    private let eyes = Eyes()
    private let place = Place()
    private let voice = Voice()
    private let ears = Ears()
    private let brain = Brain()
    private let cloud = Cloud()
    private let card = Card()
    private let scene = Scene()
    private let traffic = TrafficMap()
    private let street = Street()
    private let photos = Photos()
    private let sharper = Sharper()
    private var back = false
    private var loaded = false

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.08, green: 0.1, blue: 0.12, alpha: 1)
        eyes.preview.frame = view.bounds
        eyes.preview.isHidden = true
        view.layer.addSublayer(eyes.preview)
        eyes.clear.frame = view.bounds
        view.layer.addSublayer(eyes.clear)

        let c = WKWebViewConfiguration()
        c.setURLSchemeHandler(Files(), forURLScheme: "fahrspur")
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        c.userContentController.add(Weak(self), name: "fs")
        c.userContentController.addUserScript(WKUserScript(source: Self.shim, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        web = WKWebView(frame: view.bounds, configuration: c)
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.backgroundColor = .clear
        web.scrollView.isScrollEnabled = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.navigationDelegate = self
        web.uiDelegate = self
        traffic.view.frame = view.bounds
        traffic.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(traffic.view)
        view.addSubview(web)
        web.load(URLRequest(url: URL(string: "fahrspur://app/index.html")!))

        eyes.onSee = { [weak self] json in self?.js("window.fsSee&&fsSee(\(json))") }
        eyes.onPlate = { [weak self] t in self?.js("window.fsPlate&&fsPlate(\(t))") }
        Log.onShort = { [weak self] in OwnEar.shared.rest(); self?.js("window.fsMem&&fsMem()") }
        eyes.onHeight = { [weak self] h in self?.js("window.fsHeight&&fsHeight(\(h))") }
        eyes.onSigns = { [weak self] json in self?.js("window.fsSigns&&fsSigns(\(json))") }
        eyes.onText = { [weak self] json in self?.js("window.fsText&&fsText(\(json))") }
        eyes.onProblem = { [weak self] in self?.eyes.preview.isHidden = true }
        place.onFix = { [weak self] json in
            self?.js("window.__geo&&__geo.fix(\(json));window.fsBg&&fsBg()")
        }
        place.onError = { [weak self] code in self?.js("window.__geo&&__geo.err(\(code))") }
        eyes.onBump = { [weak self] p, r in self?.js(String(format: "window.fsBump&&fsBump(%.4f,%.4f)", p, r)) }
        place.onSpeed = { [weak self] v in self?.eyes.speed = v }
        ears.onText = { [weak self] text, done, words in
            let w = "[" + words.map { "[\(quote($0.0)),\($0.1)]" }.joined(separator: ",") + "]"
            self?.js("window.fsHeard&&fsHeard(\(quote(text)),\(done),\(w))")
        }
        ears.onAgain = { [weak self] text, more, en in self?.js("window.fsAgain&&fsAgain(\(quote(text)),[\(more.map(quote).joined(separator: ","))],[\(en.map(quote).joined(separator: ","))])") }
        street.judge = { [weak self] g, f in if let e = self?.eyes { e.along(g, f) } else { f(0) } }
        ears.onWake = { [weak self] in self?.voice.beep(1200, 1); self?.js("window.fsWake&&fsWake()") }
        ears.siren.onSiren = { [weak self] p in self?.js("window.fsSiren&&fsSiren(\(p))") }
        ears.siren.deaf = { [weak self] in self?.voice.active ?? false }
        voice.onQuiet = { [weak self] in self?.js("window.fsSpoke&&fsSpoke()") }
        voice.hearing = { [weak self] in self?.ears.active ?? false }
        Sound.shared.busy = { [weak self] in (self?.voice.active ?? false) || (self?.ears.active ?? false) }
        Sound.shared.busyListening = { [weak self] in self?.ears.active ?? false }
        Sound.shared.onBack = { [weak self] m in self?.js("window.fsBack&&fsBack(\(m))") }
        Sound.shared.onCall = { [weak self] on in self?.js("window.fsCall&&fsCall(\(on))") }
        Sound.shared.onCar = { [weak self] in self?.ears.carChanged() }
        NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.js("window.fsHeat&&fsHeat(\(ProcessInfo.processInfo.thermalState.rawValue))") }
        Sound.shared.onLost = { [weak self] in self?.voice.stop(); self?.ears.finish() }
        voice.natural.onWork = { [weak self] on in self?.eyes.calm = on }
        Parked.shared.onLeft = { [weak self] j in guard let self, self.loaded else { return false }; _ = Parked.shared.take(); self.js("window.fsParked&&fsParked(\(j))"); return true }
        NotificationCenter.default.addObserver(forName: Errand.note, object: nil, queue: .main) { [weak self] _ in self?.errands() }
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["waze"]); UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["waze"]); self?.errands() }
        Net.start()
        Net.onChange = { [weak self] up, dear in self?.js("window.fsNet&&fsNet(\(up),\(dear))") }
        NewEar.prepare()
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in self?.voice.refresh() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        eyes.preview.frame = view.bounds
        eyes.clear.frame = view.bounds
        CATransaction.commit()
        if let o = view.window?.windowScene?.interfaceOrientation { eyes.turn(o) }
    }

    /// What Siri, a notification or a shortcut wanted while the page was not there.
    private func errands() {
        guard loaded else { return }
        if let j = Parked.shared.take() { js("window.fsParked&&fsParked(\(j),1)") }
        if let e = Errand.take() { js("window.fsErrand&&fsErrand(\(e))") }
    }
    private func js(_ s: String) {
        if s.hasPrefix("window.fsSee") || s.hasPrefix("window.fsSigns") || s.hasPrefix("window.__geo") || s.hasPrefix("window.fsPlate") || s.hasPrefix("window.fsText") || s.hasPrefix("window.fsBump") || s.hasPrefix("window.fsHeight") || s.hasPrefix("window.fsHeat") || s.hasPrefix("window.fsCall") { Keep.shared.box(s) }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.loaded else { return }
            self.web.evaluateJavaScript(s, completionHandler: nil)
        }
    }

    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        loaded = true
        if back { back = false; js("window.fsResume&&fsResume()") } else if Log.shared.stopped { js("window.fsLast&&fsLast('')") }
        errands()
        #if targetEnvironment(simulator)
        selfTest()
        #endif
    }

    #if targetEnvironment(simulator)
    private func selfTest() {
        let e = ProcessInfo.processInfo.environment
        guard let out = e["FS_OUT"], let pic = e["FS_PIC"], let src = e["FS_JS"], let code = try? String(contentsOfFile: src, encoding: .utf8) else { return }
        CardShots.make(out)
        DispatchQueue.global().async {
            let seen = Eyes().check(pic, pitch: 0.035)
            Log.add("test: eyes done"); try? seen.write(toFile: out + "/eyes.txt", atomically: true, encoding: .utf8)
            let v = AVSpeechSynthesisVoice.speechVoices().filter { ["en-IN", "de-DE"].contains($0.language) }.map { "\($0.language) \($0.name) \($0.quality.rawValue) \($0.identifier)" }
            let speech = ["voices: " + v.joined(separator: ", "), "chosen: \(Voice.pick("en-IN")?.name ?? "-") \(Voice.pick("de-DE")?.name ?? "-")",
                          "ears: " + ["en-IN", "de-DE"].map { i in let r = SFSpeechRecognizer(locale: Locale(identifier: i)); return "\(i) \(r != nil) on phone \(r?.supportsOnDeviceRecognition ?? false)" }.joined(separator: ", "),
                          "wake: \(Ears.called("hey navi")) \(Ears.called("hey yatra")) \(Ears.called("hello navy take me")) \(Ears.called("the navigation"))", "model: \(Brain.ready)", self.voice.natural.check(out), "siren test:\n" + Siren.check(), "catch: \(FSCatch { NSException(name: .rangeException, reason: "test", userInfo: nil).raise() } ?? "missed")", "log: \((try? String(contentsOf: Log.shared.file()!, encoding: .utf8))?.count ?? 0) letters"].joined(separator: "\n")
            Log.add("test: speech done"); try? speech.write(toFile: out + "/speech.txt", atomically: true, encoding: .utf8)
            try? seen.write(toFile: out + "/eyes.txt", atomically: true, encoding: .utf8)
            DispatchQueue.main.async {
                self.web.callAsyncJavaScript(code, arguments: [:], in: nil, in: .page) { r in
                    let t: String
                    switch r { case .success(let v): t = "\(v)"; case .failure(let x): t = "FAILED \(x)" }
                    try? t.write(toFile: out + "/page.txt", atomically: true, encoding: .utf8)
                }
            }
        }
    }
    #endif

    func webViewWebContentProcessDidTerminate(_ w: WKWebView) {
        Log.add("PAGE STOPPED by iOS, app uses \(Log.memory) MB; loading it again")
        loaded = false; back = true; w.reload()
    }

    // MARK: Waze beside Yatra

    /// Opens the same destination in Waze. An app cannot come back to the front by itself: either a shortcut that the driver has made
    /// opens Waze and then Yatra again, or a note at the top of the screen brings him back with one tap.
    private func waze(_ b: [String: Any]) {
        guard let la = b["la"] as? Double, let lo = b["lo"] as? Double, let w = URL(string: "waze://?ll=\(la),\(lo)&navigate=yes"), UIApplication.shared.canOpenURL(w),
              UIApplication.shared.applicationState == .active else {
            Log.add("Waze not opened: not on this phone, or Yatra is not in front"); js("window.fsWaze&&fsWaze(false)"); return
        }
        let done: (Bool) -> Void = { [weak self] ok in Log.add("Waze opened: \(ok)"); self?.js("window.fsWaze&&fsWaze(\(ok))") }
        if b["back"] as? Bool == true, let x = w.absoluteString.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
           let u = URL(string: "shortcuts://run-shortcut?name=Yatra%20and%20Waze&input=text&text=\(x)") {
            UIApplication.shared.open(u) { ok in Log.add("shortcut for Waze: \(ok)"); done(ok) }; return
        }
        let c = UNUserNotificationCenter.current()
        c.requestAuthorization(options: [.alert, .sound]) { ok, _ in
            DispatchQueue.main.async {
                UIApplication.shared.open(w) { opened in
                    done(opened)
                    guard opened, ok else { return }
                    let n = UNMutableNotificationContent()
                    n.title = "Back to Yatra"; n.body = "Waze is running. Tap here."; n.interruptionLevel = .timeSensitive
                    c.add(UNNotificationRequest(identifier: "waze", content: n, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1.5, repeats: false)))
                }
            }
        }
    }

    // Links such as Street View open in the browser.
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let u = a.request.url, u.scheme == "https" || u.scheme == "http" {
            UIApplication.shared.open(u); decisionHandler(.cancel); return
        }
        decisionHandler(.allow)
    }

    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures f: WKWindowFeatures) -> WKWebView? {
        if let u = a.request.url { UIApplication.shared.open(u) }
        return nil
    }

    /// The pieces of each sentence, one list for one part.
    static func pieces(_ x: Any?, _ n: Int) -> [[[String]]] {
        let a = (x as? [[[String]]] ?? []).map { $0.allSatisfy { $0.count > 1 } ? $0 : [] }
        return a.count == n ? a : Array(repeating: [], count: n)
    }
    func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage) {
        guard let b = m.body as? [String: Any], let a = b["a"] as? String else { return }
        switch a {
        case "maps": // Apple Maps guides in CarPlay, Yatra goes on beside it
            guard let la = b["lat"] as? Double, let lo = b["lon"] as? Double else { break }
            let m = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: la, longitude: lo)))
            m.name = b["name"] as? String
            Log.add("Apple Maps opened: \(m.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving]))")
        case "drive":
            let on = b["on"] as? Bool ?? false
            if let h = b["hgt"] as? Double { eyes.height = Float(h) }
            UIApplication.shared.isIdleTimerDisabled = on
            place.driving(on)
            if on {
                UIDevice.current.isBatteryMonitoringEnabled = true
                let d = UIDevice.current, low = ProcessInfo.processInfo.isLowPowerModeEnabled, full = d.batteryState == .charging || d.batteryState == .full
                DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in self?.js("window.fsPower&&fsPower(\(low),\(Int(d.batteryLevel * 100)),\(full))") }
            }
            if on, b["keep"] as? Bool == true { Keep.shared.begin() } else if !on { Keep.shared.end() }
            if on {
                eyes.start { [weak self] ok in self?.eyes.preview.isHidden = !ok }
            } else { eyes.stop(); eyes.preview.isHidden = true; eyes.clear.isHidden = true }
        case "keep":
            let why = b["why"] as? String ?? "", info = b["info"] as? String ?? "", clip = b["clip"] as? Bool ?? false, c = WKSnapshotConfiguration()
            guard Keep.shared.on else { Log.add("moment not kept, saving is off: \(why.prefix(40))"); break }
            c.afterScreenUpdates = false; c.snapshotWidth = view.bounds.width > view.bounds.height ? 320 : 170
            web.takeSnapshot(with: c) { [weak self] i, _ in
                Log.add("moment: \(why.prefix(60))\(i == nil ? ", no screen picture" : "")")
                self?.eyes.keep(why, info, i, clip)
            }
        case "rideShare":
            Keep.shared.pack(Log.shared.file()) { [weak self] u in
                guard let self else { return }
                self.js("window.fsPacked&&fsPacked(\(u.count))")
                if !u.isEmpty { self.sheet(u) }
            }
        case "box": if let t = b["t"] as? String { Keep.shared.box(t) }
        case "rideWipe": Keep.shared.wipe()
        case "rideCount": Keep.shared.count { [weak self] r, p, c, mb in self?.js("window.fsRides&&fsRides(\(r),\(p),\(c),\(mb))") }
        #if targetEnvironment(simulator)
        case "rideTest":
            let c = WKSnapshotConfiguration(); c.snapshotWidth = 320; web.takeSnapshot(with: c) { [weak self] i, _ in self?.photos.record(b["l"] as? [String] ?? [], i) { self?.js("window.__recorded=1") } }
        case "ridePack": if let o = ProcessInfo.processInfo.environment["FS_OUT"] { Keep.shared.pack(Log.shared.file()) { u in for x in u { try? FileManager.default.copyItem(at: x, to: URL(fileURLWithPath: o).appendingPathComponent(x.lastPathComponent)) }; try? "\(u.count)".write(toFile: o + "/packed.txt", atomically: true, encoding: .utf8) } }
        #endif
        case "depth": eyes.wantsDepth = b["on"] as? Bool ?? false
        case "height": if let h = b["hgt"] as? Double { eyes.height = Float(h) }
        case "locate": place.start()
        case "unlocate": place.stop()
        case "say": voice.say(b["text"] as? String ?? "", lang: b["lang"] as? String ?? "en-GB")
        case "talk":
            let p = (b["p"] as? [[String]] ?? []).filter { $0.count == 4 }
            let g = Self.pieces(b["g"], p.count)
            voice.talk(p.enumerated().map { Voice.Part(lang: $1[0], text: $1[1], words: $1[2], accent: $1[3], pieces: g[$0]) }, voice: b["sid"] as? Int ?? 0)
        case "prep":
            let p = (b["p"] as? [[String]] ?? []).filter { $0.count == 4 }
            let g = Self.pieces(b["g"], p.count)
            voice.natural.prepare(p.enumerated().map { ($1[2], $1[3], g[$0]) }, b["sid"] as? Int ?? 0, later: b["later"] as? Bool ?? false)
        case "log": Log.add("page: " + (b["t"] as? String ?? ""))
        case "live": Sound.shared.hold = b["on"] as? Bool ?? false; card.show(b)
        case "cam": eyes.showing = b["on"] as? Bool ?? false; eyes.wantsClear = b["clear"] as? Bool ?? true; if !eyes.showing { eyes.clear.isHidden = true }
        case "words": eyes.wantsText = b["on"] as? Bool ?? false; eyes.names = b["names"] as? [String] ?? []
        case "street":
            let k = b["k"] as? String ?? ""
            street.picture(b["at"] as? [[Double]] ?? [], b["w"] as? Double ?? 360, b["h"] as? Double ?? 240) { [weak self] t in self?.js("window.fsStreet&&fsStreet(\(quote(k)),\(t.map { "\"" + $0 + "\"" } ?? "null"))") }
        case "streetOpen": street.open(b["lat"] as? Double ?? 0, b["lon"] as? Double ?? 0, self) { [weak self] in self?.js("window.fsNoStreet&&fsNoStreet()") }
        case "get":
            let id = b["id"] as? String ?? ""
            photos.text(b["url"] as? String ?? "") { [weak self] t in self?.js("window.fsGot&&fsGot(\(quote(id)),\(t.map(quote) ?? "null"))") }
        case "photo":
            let id = b["id"] as? String ?? ""
            photos.look(b["url"] as? String ?? "", b["seq"] as? String ?? "", b["pano"] as? Int == 1, b["turn"] as? Double ?? 0) { [weak self] p, see, signs in
                self?.js("window.fsPhoto&&fsPhoto(\(quote(id)),\(p.map { "\"data:image/jpeg;base64," + $0 + "\"" } ?? "null"),\(see ?? "null"),\(signs ?? "null"))")
            }
        case "pic":
            let id = b["id"] as? String ?? "", back: (String?) -> Void = { [weak self] t in self?.js("window.fsPic&&fsPic(\(quote(id)),\(t.map { "\"" + $0 + "\"" } ?? "null"))") }
            if let u = b["url"] as? String { photos.aerial(u, back) } else { photos.satellite(b["lat"] as? Double ?? 0, b["lon"] as? Double ?? 0, b["m"] as? Double ?? 200, back) }
        case "sharp":
            let id = b["id"] as? String ?? ""
            sharper.run(b["jpg"] as? String ?? "") { [weak self] t in
                if self?.sharper.off == true { self?.js("window.fsSharpOff&&fsSharpOff()") }
                self?.js("window.fsPic&&fsPic(\(quote(id)),\(t.map { "\"" + $0 + "\"" } ?? "null"))")
            }
        case "siren": ears.sirens(b["on"] as? Bool == true ? 1 : 0)
        case "photoEnd": photos.end()
        #if targetEnvironment(simulator)
        case "earTest":
            OwnEar.shared.test(URL(fileURLWithPath: (ProcessInfo.processInfo.environment["FS_OUT"] ?? "") + "/eartest.wav")) { [weak self] r in Log.add("own ear test: \(r.T), \(r.T2) and \(r.T3) steps, \(r.ms) ms, voice \(r.db) dB above the noise"); self?.js("window.__eart&&__eart(\(r.js))") }
        case "cloudTest":
            FakeGemini.test(cloud) { Log.add("gemini test: \($0)") }
            eyes.blurred { Log.add("gemini test: picture without camera \($0 == nil ? "none" : "some")") }
            brain.plan("take me home please", "Not driving now.", nil) { Log.add("plan test: \($0 ?? "no model here")") }
        case "simTurn": view.window?.windowScene?.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) { _ in }
        case "simReady": if let o = ProcessInfo.processInfo.environment["FS_OUT"] { 
            try? "ready".write(toFile: o + "/ready.txt", atomically: true, encoding: .utf8)
            Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] t in if FileManager.default.fileExists(atPath: o + "/go.txt") { t.invalidate(); self?.js("__fs.PH.need=0") } } }
        #endif
        case "apple": traffic.show(b)
        case "appleAt": traffic.follow(b)
        case "share": share()
        case "remind":
            Remind.shared.set(b["id"] as? String ?? "x", b["at"] as? Double ?? 0, b["title"] as? String ?? "", b["text"] as? String ?? "", early: b["early"] as? Double ?? 15) { [weak self] ok in self?.js("window.fsReminded&&fsReminded(\(ok))") }
        case "parkCfg": Parked.shared.set(on: b["on"] as? Bool ?? true, quiet: b["quiet"] as? [[Double]] ?? [], ask: b["ask"] as? Bool ?? false)
        case "parkMid": Parked.shared.mid = b["on"] as? Bool ?? false
        case "net": Net.tell()
        case "awake": UIApplication.shared.isIdleTimerDisabled = b["on"] as? Bool ?? false
        case "parkAsked": Parked.shared.asked()
        case "shortcuts": if let u = URL(string: "shortcuts://") { UIApplication.shared.open(u) }
        #if targetEnvironment(simulator)
        case "simPark": Parked.shared.left(after: 0.2, tries: 0)
        case "simSiri": Task { _ = try? await TakeMeHome().perform() }
        case "simSave": Task { let r = try? await SaveParkedCar().perform(); Log.add("shortcut save: \(r != nil)") }
        #endif
        case "remindOff": Remind.shared.clear(b["id"] as? String ?? "x")
        case "agenda": Remind.shared.agenda { [weak self] t in self?.js("window.fsAgenda&&fsAgenda(\(t))") }
        case "hush": voice.stop()
        case "beep": voice.beep(b["f"] as? Double ?? 880, b["n"] as? Int ?? 1)
        case "listen":
            voice.stop()
            OwnEar.shared.rise()
            ears.listen(b["names"] as? [String] ?? [])
        case "listenEnd": ears.finish()
        case "gemKey": Cloud.save((b["v"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)); UserDefaults.standard.removeObject(forKey: "gem.models"); cloud.warm()
        case "wakeWords": Ears.own = (b["l"] as? [String] ?? []).map { $0.lowercased() }
        case "warm": cloud.warm()
        case "earGet":
            OwnEar.shared.onState = { [weak self] s, p in self?.js("window.fsEarState&&fsEarState('\(s)',\(p))") }
            OwnEar.shared.get(now: b["now"] as? Bool == true)
        case "ear":
            let id = b["id"] as? Int ?? 0
            if let k = b["keep"] as? String, !k.isEmpty { ears.keep(k) }
            ears.own { [weak self] r in self?.js("fsEar(\(id),\(r.js))") }
        case "shareVoice":
            let L = OwnEar.recordings(); if L.isEmpty { share() } else { sheet(L) }
        case "cloud":
            let id = b["id"] as? Int ?? 0, body = b["body"] as? String ?? "", wav = b["wav"] as? Bool == true ? ears.recording : nil
            let send = { [weak self] (p: Data?) in
                self?.cloud.ask(body, wav: wav, pic: p, imgs: b["imgs"] as? [String] ?? [], quick: b["quick"] as? Bool == true, slow: b["prep"] as? Bool == true) { t, e, ms in
                    Log.add("Gemini asked: sound \((wav?.count ?? 0) / 1000) kB, picture \((p?.count ?? 0) / 1000) kB")
                    self?.js("window.fsCloud&&fsCloud(\(id),\(t.map(quote) ?? "null"),\(e.map(quote) ?? "null"),\(ms))")
                }
            }
            guard b["pic"] as? Bool == true else { send(nil); break }
            var gone = false
            eyes.blurred { p in if !gone { gone = true; send(p) } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { if !gone { gone = true; send(nil) } }
        case "plan":
            let q = b["q"] as? String ?? "", f = b["facts"] as? String ?? ""
            let run = { [weak self] (g: CGImage?) in self?.brain.plan(q, f, g) { t in self?.js("window.fsPlan&&fsPlan(\(t.map(quote) ?? "null"))") } }
            guard b["pic"] as? Bool == true else { run(nil); break }
            var gone = false
            eyes.snap { g in if !gone { gone = true; run(g) } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { if !gone { gone = true; run(nil) } }
        case "place":
            brain.place(b["heard"] as? [String] ?? [], b["near"] as? [String] ?? []) { [weak self] t in self?.js("window.fsPlace&&fsPlace(\(quote(t)))") }
        case "again": ears.hearAgain(from: b["from"] as? Double ?? 0, names: b["names"] as? [String] ?? [])
        case "beside": Sound.shared.beside2 = b["on"] as? Bool ?? false
        case "waze": waze(b)
        case "carVoice": Sound.shared.carWay = b["way"] as? Int ?? 0
        case "wake": ears.handsFree(b["on"] as? Bool ?? false)
        case "lookReady": js("window.fsLookReady&&fsLookReady(\(quote(Scene.state)))"); if Scene.ready { scene.warm() }
        case "look":
            let id = b["id"] as? Int ?? 0, ask = b["q"] as? String, facts = b["facts"] as? String ?? ""
            eyes.snap { [weak self] g in
                guard let self, let g, Scene.ready else { self?.js("window.fsLook&&fsLook(\(id),null)"); return }
                self.scene.look(g, ask, facts) { t in self.js("window.fsLook&&fsLook(\(id),\(t ?? "null"))") }
            }
        case "think":
            Log.add("asking the phone's language model")
            brain.ask(b["q"] as? String ?? "", b["facts"] as? String ?? "") { [weak self] t in
                self?.js("window.fsThink&&fsThink(\(t.map(quote) ?? "null"))")
            }
        default: break
        }
    }

    private func share() {
        if let u = Log.shared.file() { sheet([u]) }
    }
    private func sheet(_ u: [URL]) {
        let a = UIActivityViewController(activityItems: u, applicationActivities: nil)
        a.popoverPresentationController?.sourceView = view
        a.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        present(a, animated: true)
    }

    /// The page uses the normal web calls for position and speech; these hand them to the phone.
    private static let shim = """
    window.FSN=13;(()=>{const post=(a,o)=>webkit.messageHandlers.fs.postMessage({a,...o});
    const G=window.__geo={last:null,w:new Map(),q:[],id:1,
     fix(p){this.last=p;const o={coords:p,timestamp:p.t};for(const f of this.w.values())f[0](o);const q=this.q;this.q=[];q.forEach(f=>f[0](o));if(!this.w.size)post('unlocate')},
     err(c){const e={code:c,message:'location'};for(const f of this.w.values())f[1]&&f[1](e);const q=this.q;this.q=[];q.forEach(f=>f[1]&&f[1](e))}};
    Object.defineProperty(navigator,'geolocation',{configurable:true,value:{
     getCurrentPosition(ok,no,o){const l=G.last;if(l&&Date.now()-l.t<(o&&o.maximumAge||0))return setTimeout(()=>ok({coords:l,timestamp:l.t}));const f=[ok,no];G.q.push(f);post('locate');setTimeout(()=>{const i=G.q.indexOf(f);if(i>=0){G.q.splice(i,1);no&&no({code:3,message:'timeout'})}},o&&o.timeout||15000)},
     watchPosition(ok,no){const i=G.id++;G.w.set(i,[ok,no]);post('locate');return i},
     clearWatch(i){G.w.delete(i);if(!G.w.size)post('unlocate')}}});
    window.SpeechSynthesisUtterance=function(t){this.text=t;this.lang='en-GB'};
    Object.defineProperty(window,'speechSynthesis',{configurable:true,value:{speak(u){if(u.text&&u.text.trim())post('say',{text:u.text,lang:u.lang})},cancel(){post('hush')},getVoices(){return[]},addEventListener(){}}});})();
    """
}

func quote(_ s: String) -> String {
    guard let d = try? JSONSerialization.data(withJSONObject: [s]), let t = String(data: d, encoding: .utf8) else { return "\"\"" }
    return String(t.dropFirst().dropLast())
}

private final class Weak: NSObject, WKScriptMessageHandler {
    weak var to: WKScriptMessageHandler?
    init(_ t: WKScriptMessageHandler) { to = t }
    func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage) { to?.userContentController(u, didReceive: m) }
}

/// Serves the page from inside the app, so it opens without internet.
private final class Files: NSObject, WKURLSchemeHandler {
    func webView(_ w: WKWebView, start t: WKURLSchemeTask) {
        let url = t.request.url!
        let name = url.lastPathComponent.isEmpty || url.lastPathComponent == "/" ? "index.html" : url.lastPathComponent
        let type = ["html": "text/html; charset=utf-8", "woff2": "font/woff2", "png": "image/png", "jpg": "image/jpeg", "webp": "image/webp", "js": "text/javascript; charset=utf-8"][(name as NSString).pathExtension] ?? "application/octet-stream"
        guard let f = name == "pieces.txt" ? OwnEar.file(name) : Bundle.main.url(forResource: name, withExtension: nil, subdirectory: "web"), let d = try? Data(contentsOf: f) else {
            t.didReceive(HTTPURLResponse(url: url, statusCode: 404, httpVersion: "HTTP/1.1", headerFields: nil)!)
            t.didFinish(); return
        }
        t.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": type, "Content-Length": "\(d.count)", "Cache-Control": "no-store"])!)
        t.didReceive(d)
        t.didFinish()
    }
    func webView(_ w: WKWebView, stop t: WKURLSchemeTask) {}
}
