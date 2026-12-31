import Foundation

public enum RimeSchema: String, CaseIterable, Sendable {
    case bopomofo
    case terraPinyin = "terra_pinyin"
}

public struct RimeSession: Hashable, Sendable {
    private let token = UUID()
    internal init() {}
}

public enum RimePageDirection: Sendable { case previous, next }

public enum RimeError: Error, Equatable {
    case notStarted, configurationConflict, apiUnavailable
    case invalidDirectory(URL), missingData(URL), deploymentFailed, deploymentRequired
    case sessionsActive, invalidSession, schemaUnavailable(actual: RimeSchema?)
    case invalidKey, staleCandidate, nativeFailure
    case snapshotFailedAfterCommit(text: String)
}

public struct RimeCandidate: Identifiable, Sendable {
    public struct ID: Hashable, Sendable {
        let session: RimeSession
        let version: UInt64
        let page: Int
        let index: Int
    }

    public let id: ID
    public let text: String
    public let comment: String?
    public var index: Int { id.index }
}

public struct RimeSnapshot: Sendable {
    public let session: RimeSession
    public let schema: RimeSchema
    public let version: UInt64
    public let isComposing: Bool
    public let preedit: String
    /// Zero-based UTF-8 byte offsets in preedit.
    public let cursor: Int
    public let selection: Range<Int>
    public let candidates: [RimeCandidate]
    public let page: Int
    public let pageSize: Int
    public let isLastPage: Bool
    public let highlightedCandidateID: RimeCandidate.ID?

    public func stringIndex(atUTF8Offset offset: Int) -> String.Index? {
        Self.index(in: preedit, offset: offset)
    }

    static func index(in text: String, offset: Int) -> String.Index? {
        let bytes = text.utf8
        guard offset >= 0,
              let i = bytes.index(bytes.startIndex, offsetBy: offset, limitedBy: bytes.endIndex)
        else { return nil }
        return String.Index(i, within: text)
    }
}

public struct RimeResult: Sendable {
    public let handled: Bool
    public let committedText: String?
    public let snapshot: RimeSnapshot

    internal init(handled: Bool, committedText: String?, snapshot: () throws -> RimeSnapshot) throws {
        self.handled = handled
        self.committedText = committedText
        do {
            self.snapshot = try snapshot()
        } catch {
            if let committedText { throw RimeError.snapshotFailedAfterCommit(text: committedText) }
            throw error
        }
    }
}
