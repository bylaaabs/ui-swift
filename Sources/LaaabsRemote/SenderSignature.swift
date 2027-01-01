// who sent an apple event, checked against the running code and not a path or a name (as awaaake
// checks the peer of its socket, `SocketPeerCheck.swift`): the sender's audit token gives its SecCode,
// and the code must satisfy a requirement that names the studio's team.
#if os(macOS)
import Foundation
import Security

/// decides whether the process behind an audit token may run sensitive verbs.
public protocol RemoteSenderCheck: Sendable {
    /// the bundle id of the checked sender, or `nil` when it does not pass.
    func trustedSender(auditToken: Data) -> TrustedSender?
}

public struct TrustedSender: Sendable, Equatable {
    public let bundleID: String?
    public init(bundleID: String?) { self.bundleID = bundleID }
}

/// an app signed with a developer id (or the app store) by the studio's team.
public struct TeamSignatureCheck: RemoteSenderCheck {
    /// the laaabs. apple developer team.
    public static let studioTeam = "3862GT8D5W"

    public let requirement: String

    /// `bundleIDs`: when given, only these identifiers pass (for example only paaad and islaaand).
    public init(team: String = Self.studioTeam, bundleIDs: Set<String>? = nil) {
        requirement = Self.requirement(team: team, bundleIDs: bundleIDs)
    }

    public static func requirement(team: String, bundleIDs: Set<String>? = nil) -> String {
        precondition(team.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) && $0.isASCII }, "a team id is letters and digits")
        var text = "anchor apple generic and certificate leaf[subject.OU] = \"\(team)\""
        if let bundleIDs, !bundleIDs.isEmpty {
            precondition(bundleIDs.allSatisfy { $0.unicodeScalars.allSatisfy { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || ".-".unicodeScalars.contains($0)) } })
            text += " and (" + bundleIDs.sorted().map { "identifier \"\($0)\"" }.joined(separator: " or ") + ")"
        }
        return text
    }

    public func trustedSender(auditToken: Data) -> TrustedSender? {
        guard auditToken.count == 32 else { return nil }
        var parsed: SecRequirement?
        guard SecRequirementCreateWithString(requirement as CFString, [], &parsed) == errSecSuccess, let parsed else { return nil }
        // the running process: its code, as the kernel knows it, must satisfy the requirement now
        var code: SecCode?
        let attributes = [kSecGuestAttributeAudit: auditToken] as CFDictionary
        guard SecCodeCopyGuestWithAttributes(nil, attributes, [], &code) == errSecSuccess, let code,
              SecCodeCheckValidity(code, [], parsed) == errSecSuccess else { return nil }
        // and the code on disk behind it, whole: every architecture, every nested piece, strictly
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return nil }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        guard SecStaticCodeCheckValidity(staticCode, flags, parsed) == errSecSuccess else { return nil }
        var info: CFDictionary?
        _ = SecCodeCopySigningInformation(staticCode, [], &info)
        let identifier = (info as? [String: Any])?[kSecCodeInfoIdentifier as String] as? String
        return TrustedSender(bundleID: identifier)
    }
}
#endif
