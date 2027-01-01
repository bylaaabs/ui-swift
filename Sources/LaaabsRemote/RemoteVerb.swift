// what an app answers to: each verb is harmless or sensitive, and says what object and values it takes.
import Foundation

/// how much a verb may do, and so who may ask for it.
public enum RemoteTrust: String, Sendable, Equatable {
    /// shows something and changes nothing that stays: the palette, settings, a window. closing it
    /// undoes it. any url may ask, from a browser, a note, a shortcut, another app.
    case harmless
    /// changes something that stays, or reaches the person's data: stop a recording, end a
    /// session, switch an account, paste. only a laaabs remote apple event from an app signed by
    /// the studio's team (or an app intent the person runs) may ask.
    case sensitive
}

/// whether a verb takes an object (`<verb>/<object>`).
public enum RemoteObjectRule: Sendable, Equatable {
    case none, optional, required
}

/// one verb an app answers to.
public struct RemoteVerb: Sendable, Equatable {
    public let name: String
    public let trust: RemoteTrust
    public let object: RemoteObjectRule
    /// the names of the values it takes; any other name turns the url down.
    public let parameters: Set<String>

    public init(_ name: String, _ trust: RemoteTrust, object: RemoteObjectRule = .none, parameters: Set<String> = []) {
        precondition(RemoteURL.isVerb(name), "a verb is lowercase letters, digits and -: \(name)")
        precondition(parameters.allSatisfy(RemoteURL.isVerb), "a value's name is lowercase letters, digits and -")
        self.name = name
        self.trust = trust
        self.object = object
        self.parameters = parameters
    }

    public static func harmless(_ name: String, object: RemoteObjectRule = .none, parameters: Set<String> = []) -> RemoteVerb {
        RemoteVerb(name, .harmless, object: object, parameters: parameters)
    }

    public static func sensitive(_ name: String, object: RemoteObjectRule = .none, parameters: Set<String> = []) -> RemoteVerb {
        RemoteVerb(name, .sensitive, object: object, parameters: parameters)
    }

    /// the url fits this verb: an object only when it takes one, only the values it names.
    func accepts(_ url: RemoteURL) -> Bool {
        switch (object, url.object) {
        case (.none, .some), (.required, .none): return false
        default: break
        }
        return Set(url.parameters.keys).isSubset(of: parameters)
    }
}

/// every verb one app answers to, under its scheme. a verb not here is not run, whoever asks.
public struct RemoteRegistry: Sendable {
    public let scheme: String
    public let verbs: [String: RemoteVerb]

    public init(scheme: String, verbs: [RemoteVerb]) {
        precondition(RemoteURL.isVerb(scheme), "a scheme is lowercase letters, digits and -: \(scheme)")
        var table: [String: RemoteVerb] = [:]
        for verb in verbs {
            precondition(table[verb.name] == nil, "a verb is registered once: \(verb.name)")
            table[verb.name] = verb
        }
        self.scheme = scheme
        self.verbs = table
    }

    public func verb(_ name: String) -> RemoteVerb? { verbs[name] }
}
