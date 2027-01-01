// laaabs remote (a proposal, not adopted by any app yet): `<app>://<verb>[/<object>][?name=value]`.
// one verb, at most one object, a few named values. anything else is not a laaabs remote url and is
// turned down whole, never half read.
import Foundation

/// a url read as `<app>://<verb>[/<object>]`, with its named values.
public struct RemoteURL: Equatable, Sendable {
    public let scheme: String
    public let verb: String
    public let object: String?
    public let parameters: [String: String]

    /// the most a url may carry; a longer one is turned down before it is read.
    public static let maxLength = 512
    /// the most named values a url may carry.
    public static let maxParameters = 4

    public init(scheme: String, verb: String, object: String? = nil, parameters: [String: String] = [:]) {
        self.scheme = scheme
        self.verb = verb
        self.object = object
        self.parameters = parameters
    }

    /// `nil` for anything that is not exactly `<scheme>://<verb>[/<object>][?name=value...]`:
    /// another scheme, a user, a password, a port, a fragment, a deeper path, a name given twice,
    /// a character out of the sets below.
    public init?(_ url: URL, scheme expected: String) {
        guard url.absoluteString.utf8.count <= Self.maxLength,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased(), scheme == expected.lowercased(),
              components.user == nil, components.password == nil, components.port == nil, components.fragment == nil,
              let verb = components.host?.lowercased(), Self.isVerb(verb) else { return nil }
        let parts = components.path.split(separator: "/", omittingEmptySubsequences: false).dropFirst()
        let object: String?
        switch parts.count {
        case 0: object = nil
        case 1 where parts.first == "": object = nil
        case 1:
            guard let part = parts.first, let decoded = String(part).removingPercentEncoding, Self.isObject(decoded) else { return nil }
            object = decoded
        default: return nil
        }
        let items = components.queryItems ?? []
        guard items.count <= Self.maxParameters, Set(items.map(\.name)).count == items.count else { return nil }
        var parameters: [String: String] = [:]
        for item in items {
            guard Self.isVerb(item.name), let value = item.value, Self.isValue(value) else { return nil }
            parameters[item.name] = value
        }
        self.init(scheme: scheme, verb: verb, object: object, parameters: parameters)
    }

    /// the url again, in its one written form.
    public var url: URL? {
        var components = URLComponents()
        components.scheme = scheme
        components.host = verb
        if let object { components.path = "/" + object }
        if !parameters.isEmpty {
            components.queryItems = parameters.keys.sorted().map { URLQueryItem(name: $0, value: parameters[$0]) }
        }
        return components.url
    }

    /// a verb, and a value's name: lowercase letters, digits and "-", starting with a letter, at most 32.
    static func isVerb(_ text: String) -> Bool {
        guard let first = text.unicodeScalars.first, text.unicodeScalars.count <= 32, ("a"..."z").contains(first) else { return false }
        return text.unicodeScalars.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-" }
    }

    /// an object: an id or a name, ascii letters, digits, ".", "_" and "-", at most 128.
    static func isObject(_ text: String) -> Bool {
        guard !text.isEmpty, text.unicodeScalars.count <= 128, text != ".", text != ".." else { return false }
        return text.unicodeScalars.allSatisfy { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || ".-_".unicodeScalars.contains($0)) }
    }

    /// a value: printable ascii, at most 128.
    static func isValue(_ text: String) -> Bool {
        text.unicodeScalars.count <= 128 && text.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value < 0x7f }
    }
}
