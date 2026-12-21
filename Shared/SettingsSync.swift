import Foundation
import WatchConnectivity

/// Keeps settings the same on iPhone and Apple Watch.
///
/// Uses the application context: the system always delivers the latest copy,
/// even if the other device is asleep or the app isn't running. Whichever
/// copy was changed most recently wins.
@MainActor
final class SettingsSync: NSObject, ObservableObject {
    static let shared = SettingsSync()

    /// iPhone only: whether a watch is paired and has the app.
    @Published private(set) var isPaired = false
    @Published private(set) var isWatchAppInstalled = false

    /// Called after settings from the other device were applied.
    var onReceive: (() -> Void)?

    /// iPhone only: the watch's Fajr alarm was walked off. Carries that
    /// morning's sunrise, so the backup for it can be cancelled.
    var onFajrDone: ((Date) -> Void)?

    private var pushScheduled = false
    nonisolated private static let key = "settings"
    nonisolated private static let fajrDoneKey = "fajrDone"

    func activate() {
        guard WCSession.isSupported() else { return }
        AppSettings.shared.onLocalChange = { [weak self] in
            Task { @MainActor in self?.schedulePush() }
        }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Several settings often change together; send once.
    private func schedulePush() {
        guard !pushScheduled else { return }
        pushScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            MainActor.assumeIsolated {
                self?.pushScheduled = false
                self?.push()
            }
        }
    }

    private func push() {
        let session = WCSession.default
        guard session.activationState == .activated,
              let data = try? JSONEncoder().encode(AppSettings.shared.snapshot) else { return }
        #if os(iOS)
        guard session.isPaired, session.isWatchAppInstalled else { return }
        #endif
        try? session.updateApplicationContext([Self.key: data])
    }

    #if os(watchOS)
    /// Tells the iPhone it doesn't need to ring its backup this morning.
    func sendFajrDone(sunrise: Date) {
        let session = WCSession.default
        guard WCSession.isSupported(), session.activationState == .activated else { return }
        let message: [String: Any] = [Self.fajrDoneKey: sunrise]
        // Queued, so it arrives even if the phone is out of reach now.
        session.transferUserInfo(message)
        // Also straight away when possible: the backup rings within minutes.
        if session.isReachable {
            session.sendMessage(message, replyHandler: nil, errorHandler: nil)
        }
    }
    #endif

    private func receive(_ data: Data) {
        guard let incoming = try? JSONDecoder().decode(SyncedSettings.self, from: data) else { return }
        if AppSettings.shared.apply(incoming) {
            onReceive?()
        }
    }

    private func refreshStatus() {
        #if os(iOS)
        isPaired = WCSession.default.isPaired
        isWatchAppInstalled = WCSession.default.isWatchAppInstalled
        #endif
    }

    private func didActivate(received: Data?) {
        refreshStatus()
        if let received { receive(received) }
        // Send ours in case it's newer than what the other side has.
        push()
    }
}

extension SettingsSync: WCSessionDelegate {
    nonisolated func session(_ session: WCSession,
                             activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {
        let received = session.receivedApplicationContext[Self.key] as? Data
        Task { @MainActor in self.didActivate(received: received) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let data = applicationContext[Self.key] as? Data else { return }
        Task { @MainActor in self.receive(data) }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        fajrDone(userInfo)
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        fajrDone(message)
    }

    nonisolated private func fajrDone(_ message: [String: Any]) {
        guard let sunrise = message[Self.fajrDoneKey] as? Date else { return }
        Task { @MainActor in self.onFajrDone?(sunrise) }
    }

    #if os(iOS)
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        // The user switched watches. Start again with the new one.
        WCSession.default.activate()
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in
            self.refreshStatus()
            self.push()
        }
    }
    #endif
}
