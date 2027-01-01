import Foundation

/// An input schema supported by the engine.
public
enum RimeSchema: String, CaseIterable, Sendable
{
    /// Zhuyin input with the standard Dachen layout.
    case bopomofo

    /// Terra Pinyin with optional tone keys.
    case terraPinyin = "terra_pinyin"
}

/// An opaque handle issued by the engine for one session.
public
struct RimeSession: Hashable, Sendable
{
    // MARK: - Properties -

    private
    let token = UUID()

    // MARK: - Methods -

    internal
    init()
    {
    }
}

/// The direction to move through the candidate menu.
public
enum RimePageDirection: Sendable
{
    /// Move to the preceding page.
    case previous

    /// Move to the following page.
    case next
}

/// An error encountered while configuring or operating librime.
public
enum RimeError: Error, Equatable
{
    /// The engine has not been started.
    case notStarted

    /// The running engine uses a different configuration.
    case configurationConflict

    /// The native function table is missing required entries.
    case apiUnavailable

    /// A directory is unavailable or cannot be used for its intended purpose.
    case invalidDirectory(URL)

    /// A required source file is missing or unreadable.
    case missingData(URL)

    /// The build failed or its output could not be verified.
    case deploymentFailed

    /// The engine needs compiled dictionaries before opening a session.
    case deploymentRequired

    /// All sessions must be closed before deployment.
    case sessionsActive

    /// The engine no longer recognizes this session.
    case invalidSession

    /// The requested schema is unavailable. The associated value reports the actual schema when known.
    case schemaUnavailable(actual: RimeSchema?)

    /// The key has no supported native representation.
    case invalidKey

    /// The candidate belongs to a different session, revision, or page.
    case staleCandidate

    /// A native operation failed or returned invalid data.
    case nativeFailure

    /// Deliver `text` once and request another snapshot without replaying the operation.
    case snapshotFailedAfterCommit(text: String)
}

/// A selectable entry on the current page.
public
struct RimeCandidate: Identifiable, Sendable
{
    /// Identifies an entry by session, revision, page, and original position.
    public
    struct ID: Hashable, Sendable
    {
        // MARK: - Properties -

        internal
        let session: RimeSession

        internal
        let version: UInt64
        internal
        let page: Int

        internal
        let index: Int
    }

    // MARK: - Properties -

    /// The identity to keep when reordering candidates for display.
    public
    let id: ID

    /// The candidate text shown in the menu.
    public
    let text: String

    /// An optional annotation supplied by the schema.
    public
    let comment: String?

    /// The zero-based position in the original page.
    public
    var index: Int {

        let index: Int = self.id.index

        return index
    }
}

/// A copy of a session’s composition and candidate menu.
public
struct RimeSnapshot: Sendable
{
    // MARK: - Properties -

    /// The session that produced this snapshot.
    public
    let session: RimeSession

    /// The active input schema.
    public
    let schema: RimeSchema

    /// The session revision used to validate candidate IDs.
    public
    let version: UInt64

    /// Whether the engine has an active composition.
    public
    let isComposing: Bool

    /// Uncommitted text for display.
    public
    let preedit: String

    /// The cursor position in UTF-8 bytes from the start of `preedit`.
    public
    let cursor: Int

    /// The selected range of UTF-8 byte offsets in `preedit`.
    public
    let selection: Range<Int>

    /// The current page in the engine’s original order.
    public
    let candidates: Array<RimeCandidate>

    /// The zero-based page number.
    public
    let page: Int

    /// The maximum number of entries on a page.
    public
    let pageSize: Int

    /// Whether the current page is the final page.
    public
    let isLastPage: Bool

    /// The highlighted entry, if the engine reports a valid position.
    public
    let highlightedCandidateID: RimeCandidate.ID?

    // MARK: - Methods -

    /// Converts a byte offset to a character boundary in `preedit`.
    ///
    /// - Parameter offset: A zero-based UTF-8 byte offset.
    /// - Returns: A valid index, or `nil` for an out-of-bounds or partial character offset.
    public
    func stringIndex(atUTF8Offset offset: Int) -> String.Index?
    {
        let index: String.Index? = Self.index(in: self.preedit, offset: offset)

        return index
    }

    internal static
    func index(in text: String, offset: Int) -> String.Index?
    {
        let bytes: String.UTF8View = text.utf8

        guard offset >= 0,
              let byteIndex = bytes.index(bytes.startIndex, offsetBy: offset, limitedBy: bytes.endIndex)
        else {

            let invalidIndex: String.Index? = nil

            return invalidIndex
        }

        let index = String.Index(byteIndex, within: text)

        return index
    }
}

/// The outcome of one input operation.
public
struct RimeResult: Sendable
{
    // MARK: - Properties -

    /// Whether librime consumed the request.
    public
    let handled: Bool

    /// Text to deliver once, if the engine committed any input.
    public
    let committedText: String?

    /// The state immediately after the operation.
    public
    let snapshot: RimeSnapshot

    // MARK: - Methods -

    internal
    init(handled: Bool, committedText: String?, snapshot: () throws -> RimeSnapshot) throws
    {
        self.handled = handled
        self.committedText = committedText

        do {

            self.snapshot = try snapshot()
        } catch {

            if let committedText = committedText {

                throw RimeError.snapshotFailedAfterCommit(text: committedText)
            }

            throw error
        }
    }
}
