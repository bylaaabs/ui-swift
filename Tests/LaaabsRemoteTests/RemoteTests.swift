import Foundation
import Testing
@testable import LaaabsRemote

private func url(_ text: String) -> URL { URL(string: text)! }

private let caaapture = LaaabsRemote(scheme: "caaapture", verbs: [
    .harmless("menu"),
    .harmless("settings", object: .optional),
    .sensitive("stop", object: .required),
    .sensitive("capture", object: .required, parameters: ["delay"]),
])

// MARK: parsing

@Test func aVerbAloneIsRead() {
    #expect(RemoteURL(url("caaapture://menu"), scheme: "caaapture") == RemoteURL(scheme: "caaapture", verb: "menu"))
    #expect(RemoteURL(url("caaapture://menu/"), scheme: "caaapture") == RemoteURL(scheme: "caaapture", verb: "menu"))
    #expect(RemoteURL(url("CAAAPTURE://MENU"), scheme: "caaapture") == RemoteURL(scheme: "caaapture", verb: "menu"))
}

@Test func aVerbWithAnObjectAndValuesIsRead() {
    let read = RemoteURL(url("caaapture://capture/screen?delay=3"), scheme: "caaapture")
    #expect(read == RemoteURL(scheme: "caaapture", verb: "capture", object: "screen", parameters: ["delay": "3"]))
    #expect(RemoteURL(url("swaaap://switch/work%2Dmail"), scheme: "swaaap")?.object == "work-mail")
}

@Test func anythingElseIsTurnedDownWhole() {
    let bad = [
        "awaaake://menu",                       // another scheme
        "caaapture://user:pw@menu",             // a user and a password
        "caaapture://menu:8080",                // a port
        "caaapture://menu#top",                 // a fragment
        "caaapture://stop/recording/now",       // a deeper path
        "caaapture://stop/..",                  // a path step
        "caaapture://stop/a%2Fb",               // a slash hidden in the object
        "caaapture://capture/x?delay=1&delay=2",// a name given twice
        "caaapture://capture/x?Delay=1",        // a name out of the set
        "caaapture://capture/x?delay",          // a name with no value
        "caaapture://1menu",                    // a verb that does not start with a letter
        "caaapture:///stop",                    // no verb
        "caaapture://capture/x?a=1&b=2&c=3&d=4&e=5", // too many values
        "caaapture://menu/" + String(repeating: "a", count: 600),
        "caaapture://stop/%C3%A9",              // an object out of ascii
        "caaapture://capture/x?delay=%0A",      // a control character in a value
    ]
    for text in bad {
        #expect(RemoteURL(url(text), scheme: "caaapture") == nil, "\(text)")
    }
}

@Test func aURLIsWrittenBackInOneForm() {
    let remote = RemoteURL(scheme: "caaapture", verb: "capture", object: "screen", parameters: ["delay": "3"])
    #expect(remote.url?.absoluteString == "caaapture://capture/screen?delay=3")
    #expect(RemoteURL(remote.url!, scheme: "caaapture") == remote)
}

// MARK: the registry and the router

@Test func aHarmlessVerbRunsFromAnywhere() {
    for origin in [RemoteOrigin.plainURL, .untrustedApp, .studioApp(bundleID: "com.laaabs.paaad"), .appIntent] {
        guard case .run(let command) = caaapture.decide(url("caaapture://menu"), from: origin) else {
            Issue.record("menu from \(origin)"); continue
        }
        #expect(command.verb.trust == .harmless)
        #expect(command.origin == origin)
    }
}

@Test func aSensitiveVerbRunsOnlyFromTheStudioOrAnIntent() {
    let stop = url("caaapture://stop/recording")
    #expect(caaapture.decide(stop, from: .plainURL) == .rejected(.notAllowed("stop")))
    #expect(caaapture.decide(stop, from: .untrustedApp) == .rejected(.notAllowed("stop")))
    guard case .run(let command) = caaapture.decide(stop, from: .studioApp(bundleID: "com.laaabs.paaad")) else {
        Issue.record("stop from paaad"); return
    }
    #expect(command.object == "recording")
    if case .run = caaapture.decide(stop, from: .appIntent) {} else { Issue.record("stop from an intent") }
}

@Test func theVerbMustBeKnownAndItsArgumentsFit() {
    let paaad = RemoteOrigin.studioApp(bundleID: "com.laaabs.paaad")
    #expect(caaapture.decide(url("caaapture://delete/all"), from: paaad) == .rejected(.unknownVerb("delete")))
    #expect(caaapture.decide(url("caaapture://menu/x"), from: paaad) == .rejected(.badArguments("menu")))
    #expect(caaapture.decide(url("caaapture://stop"), from: paaad) == .rejected(.badArguments("stop")))
    #expect(caaapture.decide(url("caaapture://menu?delay=1"), from: paaad) == .rejected(.badArguments("menu")))
    #expect(caaapture.decide(url("islaaand://menu"), from: paaad) == .rejected(.malformed))
    guard case .run(let command) = caaapture.decide(url("caaapture://capture/window?delay=5"), from: paaad) else {
        Issue.record("capture with a delay"); return
    }
    #expect(command[parameter: "delay"] == "5")
}

@Test func theRulesAreOneTable() {
    #expect(LaaabsRemote.may(.plainURL, run: .harmless))
    #expect(!LaaabsRemote.may(.plainURL, run: .sensitive))
    #expect(!LaaabsRemote.may(.untrustedApp, run: .sensitive))
    #expect(LaaabsRemote.may(.studioApp(bundleID: nil), run: .sensitive))
    #expect(LaaabsRemote.may(.appIntent, run: .sensitive))
}

// MARK: apple events and the signature

#if os(macOS)
import AppKit

private struct FakeCheck: RemoteSenderCheck {
    let passes: Bool
    func trustedSender(auditToken: Data) -> TrustedSender? {
        passes && auditToken.count == 32 ? TrustedSender(bundleID: "com.laaabs.paaad") : nil
    }
}

private func getURLEvent(_ text: String) -> NSAppleEventDescriptor {
    let event = NSAppleEventDescriptor(eventClass: AEEventClass(kInternetEventClass), eventID: AEEventID(kAEGetURL),
                                       targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID),
                                       transactionID: AETransactionID(kAnyTransactionID))
    event.setParam(NSAppleEventDescriptor(string: text), forKeyword: keyDirectObject)
    return event
}

private let token = Data(count: 32)

@Test func aGetURLEventIsAPlainURLWhoeverSentIt() {
    let read = LaaabsRemote.read(getURLEvent("caaapture://stop/recording"), check: FakeCheck(passes: true), senderAuditToken: token)
    #expect(read?.origin == .plainURL)
    #expect(caaapture.decide(read!.url, from: read!.origin) == .rejected(.notAllowed("stop")))
}

@Test func theRemoteEventCarriesTheSenderItWasCheckedFor() {
    let event = RemoteClient.event(url("caaapture://stop/recording"), to: "com.laaabs.caaapture")
    #expect(event.eventClass == LaaabsRemoteEvent.eventClass)
    #expect(LaaabsRemote.read(event, check: FakeCheck(passes: true), senderAuditToken: token)?.origin == .studioApp(bundleID: "com.laaabs.paaad"))
    #expect(LaaabsRemote.read(event, check: FakeCheck(passes: false), senderAuditToken: token)?.origin == .untrustedApp)
    // with no audit token on it (an event never delivered), nobody can be checked
    #expect(LaaabsRemote.read(event, check: FakeCheck(passes: true))?.origin == .untrustedApp)
    // and a sender cannot put one on itself: `tokn` is the event manager's to set
    event.setAttribute(NSAppleEventDescriptor(descriptorType: typeData, data: token)!, forKeyword: LaaabsRemoteEvent.senderAuditTokenAttribute)
    #expect(event.attributeDescriptor(forKeyword: LaaabsRemoteEvent.senderAuditTokenAttribute) == nil)
}

@Test func theRequirementNamesTheTeam() {
    #expect(TeamSignatureCheck().requirement == "anchor apple generic and certificate leaf[subject.OU] = \"3862GT8D5W\"")
    #expect(TeamSignatureCheck(bundleIDs: ["com.laaabs.paaad", "com.laaabs.islaaand"]).requirement
        == "anchor apple generic and certificate leaf[subject.OU] = \"3862GT8D5W\" and (identifier \"com.laaabs.islaaand\" or identifier \"com.laaabs.paaad\")")
}

/// this test runner is not signed by the studio: its own audit token must not pass, and a token of
/// the wrong size or of no process must not either.
@Test func theRealCheckTurnsDownWhatIsNotTheStudio() throws {
    var token = audit_token_t()
    var count = mach_msg_type_number_t(MemoryLayout<audit_token_t>.size / MemoryLayout<natural_t>.size)
    let result = withUnsafeMutablePointer(to: &token) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_AUDIT_TOKEN), $0, &count) }
    }
    try #require(result == KERN_SUCCESS)
    let data = withUnsafeBytes(of: &token) { Data($0) }
    let check = TeamSignatureCheck()
    #expect(check.trustedSender(auditToken: data) == nil)
    #expect(check.trustedSender(auditToken: Data(count: 16)) == nil)
    #expect(check.trustedSender(auditToken: Data(count: 32)) == nil)
}
#endif
