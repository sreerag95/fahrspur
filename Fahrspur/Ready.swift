import ActivityKit
import AVFoundation
import Contacts
import CoreLocation
import EventKit
import Speech
import UIKit
import UserNotifications

/// What the phone allows, so that the page can show at one glance what is ready and what is missing.
enum Ready {
    /// 0: not asked yet, 1: yes, 2: no.
    static func tell(_ f: @escaping (String) -> Void) {
        UNUserNotificationCenter.current().getNotificationSettings { n in
            DispatchQueue.main.async {
                let m = CLLocationManager(), l = m.authorizationStatus
                var o = [String: Any]()
                o["loc"] = l == .notDetermined ? 0 : l == .authorizedWhenInUse || l == .authorizedAlways ? 1 : 2
                o["exact"] = m.accuracyAuthorization == .fullAccuracy
                o["cam"] = three(AVCaptureDevice.authorizationStatus(for: .video).rawValue)
                o["mic"] = AVAudioSession.sharedInstance().recordPermission == .granted ? 1 : AVAudioSession.sharedInstance().recordPermission == .denied ? 2 : 0
                o["speech"] = three(SFSpeechRecognizer.authorizationStatus().rawValue == 3 ? 3 : SFSpeechRecognizer.authorizationStatus() == .notDetermined ? 0 : 2)
                o["note"] = n.authorizationStatus == .notDetermined ? 0 : n.authorizationStatus == .denied || n.alertSetting == .disabled ? 2 : 1
                o["cal"] = three(EKEventStore.authorizationStatus(for: .event).rawValue)
                o["con"] = CNContactStore.authorizationStatus(for: .contacts).rawValue == 4 ? 1 : three(CNContactStore.authorizationStatus(for: .contacts).rawValue)
                if #available(iOS 16.2, *) { o["live"] = ActivityAuthorizationInfo().areActivitiesEnabled ? 1 : 2 }
                o["low"] = ProcessInfo.processInfo.isLowPowerModeEnabled
                o["waze"] = Beside.there; o["cut"] = Beside.shared.state
                let free = (try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? 0
                o["free"] = Double(free / 100_000_000) / 10
                f((try? JSONSerialization.data(withJSONObject: o)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}")
            }
        }
    }
    /// The states of Apple's frameworks: 0 not asked, 1 restricted, 2 denied, 3 allowed.
    private static func three(_ s: Int) -> Int { s == 0 ? 0 : s == 3 ? 1 : 2 }

    /// Asks once. What was refused before can only be changed in the settings of the phone.
    static func allow(_ k: String, _ done: @escaping () -> Void) {
        let end: () -> Void = { DispatchQueue.main.async(execute: done) }
        let settings = { DispatchQueue.main.async { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } } }
        switch k {
        case "cam" where AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined: AVCaptureDevice.requestAccess(for: .video) { _ in end() }
        case "mic" where AVAudioSession.sharedInstance().recordPermission == .undetermined || SFSpeechRecognizer.authorizationStatus() == .notDetermined:
            AVAudioSession.sharedInstance().requestRecordPermission { _ in SFSpeechRecognizer.requestAuthorization { _ in end() } }
        case "con" where CNContactStore.authorizationStatus(for: .contacts) == .notDetermined: CNContactStore().requestAccess(for: .contacts) { _, _ in end() }
        case "note":
            UNUserNotificationCenter.current().getNotificationSettings { n in
                if n.authorizationStatus == .notDetermined { UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in end() } } else { settings() }
            }
        default: settings()
        }
    }
}

/// The address book: a name is as good as an address. Nothing of it leaves the phone; the map search gets only the address that was chosen.
enum People {
    private static let store = CNContactStore(), q = DispatchQueue(label: "people", qos: .userInitiated)
    static func find(_ name: String, _ done: @escaping (String) -> Void) {
        let s = CNContactStore.authorizationStatus(for: .contacts), n = name.trimmingCharacters(in: .whitespaces)
        guard s == .authorized || s.rawValue == 4, n.count > 1 else { return done("[]") }
        q.async {
            let keys = [CNContactFormatter.descriptorForRequiredKeys(for: .fullName), CNContactOrganizationNameKey as CNKeyDescriptor, CNContactPostalAddressesKey as CNKeyDescriptor]
            let l = (try? store.unifiedContacts(matching: CNContact.predicateForContacts(matchingName: n), keysToFetch: keys)) ?? []
            var out = [[String: String]]()
            for c in l {
                let who = CNContactFormatter.string(from: c, style: .fullName) ?? c.organizationName
                for a in c.postalAddresses where out.count < 4 {
                    let v = a.value, street = v.street.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces), town = [v.postalCode, v.city].filter { !$0.isEmpty }.joined(separator: " ")
                    guard !town.isEmpty, !who.isEmpty else { continue }
                    out.append(["n": who, "a": [street, town].filter { !$0.isEmpty }.joined(separator: ", "), "k": a.label.map { CNLabeledValue<NSString>.localizedString(forLabel: $0) } ?? ""])
                }
            }
            let t = (try? JSONSerialization.data(withJSONObject: out)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
            DispatchQueue.main.async { done(t) }
        }
    }
}

/// An address that was copied in another app, and links of other maps.
enum Clip {
    private static let d = UserDefaults.standard
    /// Asks iOS only whether there is an address. Its words are read when the driver taps on it, and then iOS asks him.
    static func look(_ done: @escaping (Int) -> Void) {
        let p = UIPasteboard.general, n = p.changeCount
        if d.integer(forKey: "clip.n") != n { d.set(n, forKey: "clip.n"); d.set(Date().timeIntervalSince1970, forKey: "clip.at") }
        // offered for a quarter of an hour, and not again after it was used
        guard Date().timeIntervalSince1970 - d.double(forKey: "clip.at") < 900, p.hasStrings else { return done(0) }
        p.detectPatterns(for: [\UIPasteboard.DetectedValues.postalAddresses]) { r in
            let yes = (try? r.get())?.isEmpty == false
            DispatchQueue.main.async { done(yes ? 1 : 0) }
        }
    }
    static func get(_ done: @escaping (String?) -> Void) {
        let p = UIPasteboard.general; d.set(0, forKey: "clip.at")
        done(p.string.map { String($0.prefix(600)) })
    }
    /// A short link of a map leads to a long one that holds the place.
    static func follow(_ t: String, _ done: @escaping (String?) -> Void) {
        guard let u = URL(string: t), u.scheme == "https", let h = u.host?.lowercased(), ["maps.app.goo.gl", "goo.gl", "maps.apple.com", "maps.apple", "waze.com", "www.waze.com", "ul.waze.com"].contains(h) || h.range(of: "^((www|maps)\\.)?google\\.[a-z.]{2,6}$", options: .regularExpression) != nil else { return done(nil) }
        var r = URLRequest(url: u); r.timeoutInterval = 9
        URLSession.shared.dataTask(with: r) { _, a, _ in DispatchQueue.main.async { done(a?.url?.absoluteString) } }.resume()
    }
}
