// the two ways a url reaches an app on macOS, and the one way a studio app sends one.
//
// - `GURL` (kInternetEventClass / kAEGetURL): every plain url, from launch services. read as
//   `.plainURL` whoever sent it: launch services sends it from the process that opened the url, so a
//   studio app that opens a url it was handed (islaaand opening a card's action) would otherwise
//   lend its signature to whoever wrote the card.
// - `LaaabsRemoteEvent` (`lbRm` / `cmd `): the same url, sent on purpose by a studio app with
//   `RemoteClient`. its sender's audit token is checked; only then may a sensitive verb run.
#if os(macOS)
import AppKit
import Foundation

public enum LaaabsRemoteEvent {
    /// `lbRm`: the laaabs remote event class.
    public static let eventClass = AEEventClass(0x6C62_526D)
    /// `cmd `: run the url in the direct object.
    public static let eventID = AEEventID(0x636D_6420)
    /// `tokn`: keySenderAuditTokenAttr, the audit token of the process that sent the event.
    public static let senderAuditTokenAttribute = AEKeyword(0x746F_6B6E)
}

extension LaaabsRemote {
    /// reads an incoming apple event: its url and where it came from. `nil` for an event that is
    /// neither a `GURL` nor a laaabs remote event, or carries no url.
    public static func read(_ event: NSAppleEventDescriptor, check: any RemoteSenderCheck) -> (url: URL, origin: RemoteOrigin)? {
        read(event, check: check, senderAuditToken: event.attributeDescriptor(forKeyword: LaaabsRemoteEvent.senderAuditTokenAttribute)?.data)
    }

    /// `senderAuditToken` is apart for the tests: the apple event manager sets `tokn` on an event it
    /// delivers, and nobody else can, not even the sender.
    static func read(_ event: NSAppleEventDescriptor, check: any RemoteSenderCheck, senderAuditToken: Data?) -> (url: URL, origin: RemoteOrigin)? {
        guard let text = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let url = URL(string: text) else { return nil }
        switch (event.eventClass, event.eventID) {
        case (AEEventClass(kInternetEventClass), AEEventID(kAEGetURL)):
            return (url, .plainURL)
        case (LaaabsRemoteEvent.eventClass, LaaabsRemoteEvent.eventID):
            guard let token = senderAuditToken,
                  let sender = check.trustedSender(auditToken: token) else { return (url, .untrustedApp) }
            return (url, .studioApp(bundleID: sender.bundleID))
        default:
            return nil
        }
    }
}

/// installs the app's handlers for both events and hands every decision to `perform`. installing it
/// replaces any `GURL` handler of the app (and with it swiftui's onOpenURL and
/// `application(_:open:)` for urls): an app adopting laaabs remote takes every url through here.
@MainActor
public final class RemoteEventHandler: NSObject {
    public let remote: LaaabsRemote
    private let check: any RemoteSenderCheck
    private let perform: @MainActor (RemoteDecision) -> Void

    public init(remote: LaaabsRemote, check: any RemoteSenderCheck = TeamSignatureCheck(), perform: @escaping @MainActor (RemoteDecision) -> Void) {
        self.remote = remote
        self.check = check
        self.perform = perform
    }

    public func install() {
        let manager = NSAppleEventManager.shared()
        let selector = #selector(handle(_:reply:))
        manager.setEventHandler(self, andSelector: selector, forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
        manager.setEventHandler(self, andSelector: selector, forEventClass: LaaabsRemoteEvent.eventClass, andEventID: LaaabsRemoteEvent.eventID)
    }

    public func uninstall() {
        let manager = NSAppleEventManager.shared()
        manager.removeEventHandler(forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
        manager.removeEventHandler(forEventClass: LaaabsRemoteEvent.eventClass, andEventID: LaaabsRemoteEvent.eventID)
    }

    @objc private func handle(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let (url, origin) = LaaabsRemote.read(event, check: check) else {
            perform(.rejected(.malformed))
            return
        }
        perform(remote.decide(url, from: origin))
    }
}

/// what a studio app (paaad) sends to another. the sender needs the
/// `com.apple.security.automation.apple-events` entitlement and an `NSAppleEventsUsageDescription`;
/// macos asks the person once per pair of apps ("paaad wants to control caaapture").
public enum RemoteClient {
    public enum SendError: Error, Equatable {
        case notRunning
        case failed(Int)
    }

    /// the laaabs remote event for `url`, addressed to `bundleID`.
    public static func event(_ url: URL, to bundleID: String) -> NSAppleEventDescriptor {
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
        let event = NSAppleEventDescriptor(eventClass: LaaabsRemoteEvent.eventClass, eventID: LaaabsRemoteEvent.eventID,
                                           targetDescriptor: target, returnID: AEReturnID(kAutoGenerateReturnID),
                                           transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(NSAppleEventDescriptor(string: url.absoluteString), forKeyword: keyDirectObject)
        return event
    }

    /// sends `url` to the running app `bundleID`. a harmless verb can go as a plain url
    /// (`NSWorkspace.open`) and launch the app; a sensitive one only this way, to an app that runs.
    public static func send(_ url: URL, to bundleID: String, timeout: TimeInterval = 5) throws {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty else { throw SendError.notRunning }
        do {
            _ = try event(url, to: bundleID).sendEvent(options: [.waitForReply], timeout: timeout)
        } catch {
            throw SendError.failed((error as NSError).code)
        }
    }
}
#endif
