// the router: a url and where it came from in, a command to run or the reason it was turned down out.
// it runs nothing itself, so every decision is a value the tests can read.
import Foundation

/// where a url came from. only `.studioApp` and `.appIntent` may run a sensitive verb.
public enum RemoteOrigin: Sendable, Equatable {
    /// opened as a plain url: a link, `open`, `NSWorkspace.open`, onOpenURL, the `GURL` apple event.
    /// whoever sent it, launch services may have passed it on for someone else (islaaand opens a
    /// card's url, a browser opens a page's), so its sender proves nothing.
    case plainURL
    /// the laaabs remote apple event (`LaaabsRemoteEvent`), from a process whose running code was
    /// checked against the studio's signature; `bundleID` is the identifier in that signature.
    case studioApp(bundleID: String?)
    /// the laaabs remote apple event whose sender did not pass the check.
    case untrustedApp
    /// an app intent the app runs in its own process: the person asked for it in shortcuts,
    /// spotlight or siri.
    case appIntent
}

/// a verb the app knows, from someone allowed to ask for it.
public struct RemoteCommand: Sendable, Equatable {
    public let verb: RemoteVerb
    public let url: RemoteURL
    public let origin: RemoteOrigin

    public var object: String? { url.object }
    public subscript(parameter name: String) -> String? { url.parameters[name] }
}

/// what the router decided.
public enum RemoteDecision: Sendable, Equatable {
    case run(RemoteCommand)
    case rejected(RemoteRejection)
}

public enum RemoteRejection: Sendable, Equatable {
    /// not `<scheme>://<verb>[/<object>]`, or past the limits.
    case malformed
    /// a verb this app does not answer to.
    case unknownVerb(String)
    /// an object or a value the verb does not take, or no object where it needs one.
    case badArguments(String)
    /// a sensitive verb from a plain url or an app that did not pass the signature check.
    case notAllowed(String)
}

/// the laaabs remote router of one app.
public struct LaaabsRemote: Sendable {
    public let registry: RemoteRegistry

    public init(_ registry: RemoteRegistry) {
        self.registry = registry
    }

    public init(scheme: String, verbs: [RemoteVerb]) {
        self.init(RemoteRegistry(scheme: scheme, verbs: verbs))
    }

    public func decide(_ url: URL, from origin: RemoteOrigin) -> RemoteDecision {
        guard let parsed = RemoteURL(url, scheme: registry.scheme) else { return .rejected(.malformed) }
        guard let verb = registry.verb(parsed.verb) else { return .rejected(.unknownVerb(parsed.verb)) }
        guard verb.accepts(parsed) else { return .rejected(.badArguments(verb.name)) }
        guard Self.may(origin, run: verb.trust) else { return .rejected(.notAllowed(verb.name)) }
        return .run(RemoteCommand(verb: verb, url: parsed, origin: origin))
    }

    /// the whole security model in one place.
    public static func may(_ origin: RemoteOrigin, run trust: RemoteTrust) -> Bool {
        switch (trust, origin) {
        case (.harmless, _): return true
        case (.sensitive, .studioApp), (.sensitive, .appIntent): return true
        case (.sensitive, .plainURL), (.sensitive, .untrustedApp): return false
        }
    }
}
