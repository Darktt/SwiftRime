internal import CRime

/// Serializes access to the process-wide librime engine and its sessions.
public
actor RimeEngine
{
    // MARK: - Properties -

    /// The single engine for this process.
    public static
    let shared = RimeEngine()

    private
    struct SessionState
    {
        // MARK: - Properties -

        let id: RimeSessionId
        var version: UInt64 = 0
    }

    private
    var api: RimeAPI?

    private
    var sessions: Dictionary<RimeSession, SessionState> = [:]
    private
    var isReady = false

    // MARK: - Methods -

    private
    init()
    {
    }

    // MARK: Lifecycle

    /// Starts librime. Reusing the same configuration is safe.
    ///
    /// - Parameter configuration: The read-only and writable data directories.
    /// - Throws: A configuration conflict, directory error, or native initialization error.
    public
    func start(configuration: RimeConfiguration) throws
    {
        if let api = self.api {

            guard api.configuration == configuration else {

                throw RimeError.configurationConflict
            }

            return
        }

        try configuration.validate()
        let native = try RimeAPI(configuration)
        let expectedSchemas = Set(RimeSchema.allCases)

        self.api = native
        self.isReady = configuration.hasBuiltData && native.schemas() == expectedSchemas
    }

    /// Builds the dictionaries and verifies both schemas. Close all sessions first.
    ///
    /// - Throws: An engine state, data, or deployment error.
    public
    func deploy() throws
    {
        guard let api = self.api else {

            throw RimeError.notStarted
        }

        guard self.sessions.isEmpty else {

            throw RimeError.sessionsActive
        }

        self.isReady = false
        try api.configuration.validate()
        try api.configuration.requireSources()

        api.table.deployer_initialize(nil)
        let didDeploy: Bool = api.table.deploy() != 0
        api.table.join_maintenance_thread()

        let expectedSchemas = Set(RimeSchema.allCases)

        guard didDeploy,
              api.configuration.hasBuiltData,
              api.schemas() == expectedSchemas
        else {

            throw RimeError.deploymentFailed
        }

        self.isReady = true
    }

    /// Releases all sessions and stops the engine. Repeated calls are safe.
    public
    func shutdown() throws
    {
        guard let api = self.api else {

            return
        }

        api.table.join_maintenance_thread()
        for state in self.sessions.values {

            _ = api.table.destroy_session(state.id)
        }

        self.sessions.removeAll()
        api.table.finalize()
        self.api = nil
        self.isReady = false
    }

    // MARK: Sessions

    /// Creates a session and verifies the selected schema.
    ///
    /// - Parameter schema: The initial input schema.
    /// - Returns: An opaque handle valid until the session closes or the engine stops.
    /// - Throws: An engine state, schema, or native session error.
    public
    func openSession(schema: RimeSchema) throws -> RimeSession
    {
        guard let api = self.api else {

            throw RimeError.notStarted
        }

        guard self.isReady else {

            throw RimeError.deploymentRequired
        }

        let sessionID: RimeSessionId = api.table.create_session()

        guard sessionID != 0 else {

            throw RimeError.nativeFailure
        }

        let session = RimeSession()
        let state = SessionState(id: sessionID)
        self.sessions[session] = state

        do {

            _ = try self.switchSchema(schema, in: session)

            return session
        } catch {

            self.sessions[session] = nil
            _ = api.table.destroy_session(sessionID)
            throw error
        }
    }

    /// Destroys the native session and invalidates its handle.
    ///
    /// - Parameter session: The session to close.
    /// - Throws: An engine state or session error.
    public
    func closeSession(_ session: RimeSession) throws
    {
        let (api, state): (RimeAPI, SessionState) = try self.resolve(session)

        guard api.table.destroy_session(state.id) != 0 else {

            throw RimeError.nativeFailure
        }

        self.sessions[session] = nil
    }

    /// Clears uncommitted input before changing the schema.
    ///
    /// - Parameters:
    ///   - schema: The requested schema.
    ///   - session: The session to update.
    /// - Returns: The verified state after switching.
    /// - Throws: A session error, a native error, or `RimeError.schemaUnavailable(actual:)`.
    public
    func switchSchema(_ schema: RimeSchema, in session: RimeSession) throws -> RimeSnapshot
    {
        let (api, state): (RimeAPI, SessionState) = try self.resolve(session)
        self.sessions[session]?.version += 1
        api.table.clear_composition(state.id)
        let didSelect: Bool = api.table.select_schema(state.id, schema.rawValue) != 0
        let actualSchema: RimeSchema = try api.status(state.id).schema

        guard didSelect, actualSchema == schema else {

            throw RimeError.schemaUnavailable(actual: actualSchema)
        }

        let snapshot: RimeSnapshot = try self.snapshot(in: session)

        return snapshot
    }

    /// Reads the current state without consuming commits or invalidating candidates.
    ///
    /// - Parameter session: The session to inspect.
    /// - Returns: An immutable copy of the composition and current candidate page.
    /// - Throws: An engine state, session, schema, or native read error.
    public
    func snapshot(in session: RimeSession) throws -> RimeSnapshot
    {
        let (api, state): (RimeAPI, SessionState) = try self.resolve(session)
        let snapshot: RimeSnapshot = try api.snapshot(state.id, session: session, version: state.version)

        return snapshot
    }

    // MARK: Input

    /// Sends one key to the input engine.
    ///
    /// - Parameters:
    ///   - key: A key in the active input scheme.
    ///   - session: The session receiving the key.
    /// - Returns: The handling decision, any committed text, and updated state.
    /// - Throws: An invalid key, session error, or native operation error.
    public
    func process(_ key: RimeKey, in session: RimeSession) throws -> RimeResult
    {
        let code: Int32 = try key.code()
        let result: RimeResult = try self.perform(session) {

            table, sessionID in

            let handled: Int32 = table.process_key(sessionID, code, 0)

            return handled
        }

        return result
    }

    /// Selects a candidate using its original position on the current page.
    ///
    /// - Parameters:
    ///   - candidate: An ID from the current snapshot.
    ///   - session: The session that produced the candidate.
    /// - Returns: The selection result. Partial selection can leave the composition active.
    /// - Throws: `RimeError.staleCandidate` for an outdated ID, or a session or native error.
    public
    func select(_ candidate: RimeCandidate.ID, in session: RimeSession) throws -> RimeResult
    {
        let current: RimeSnapshot = try self.snapshot(in: session)

        guard current.candidates.indices.contains(candidate.index),
              current.candidates[candidate.index].id == candidate
        else {

            throw RimeError.staleCandidate
        }

        let result: RimeResult = try self.perform(session) {

            table, sessionID in

            let handled: Int32 = table.select_candidate_on_current_page(sessionID, candidate.index)

            return handled
        }

        return result
    }

    /// Requests a different candidate page.
    ///
    /// - Parameters:
    ///   - direction: The direction to move.
    ///   - session: The session whose menu should change.
    /// - Returns: The handling decision and updated page.
    /// - Throws: A session or native operation error.
    public
    func changePage(_ direction: RimePageDirection, in session: RimeSession) throws -> RimeResult
    {
        let result: RimeResult = try self.perform(session) {

            table, sessionID in

            let handled: Int32 = table.change_page(sessionID, direction == .previous ? 1 : 0)

            return handled
        }

        return result
    }

    /// Requests confirmation of the current composition.
    ///
    /// - Parameter session: The session to confirm.
    /// - Returns: Any committed text and the remaining composition.
    /// - Throws: A session or native operation error.
    public
    func commit(in session: RimeSession) throws -> RimeResult
    {
        let result: RimeResult = try self.perform(session) {

            table, sessionID in

            let handled: Int32 = table.commit_composition(sessionID)

            return handled
        }

        return result
    }

    /// Discards the composition without committing it.
    ///
    /// - Parameter session: The session to clear.
    /// - Returns: The state after clearing.
    /// - Throws: A session or native operation error.
    public
    func clear(in session: RimeSession) throws -> RimeSnapshot
    {
        let (api, state): (RimeAPI, SessionState) = try self.resolve(session)
        self.sessions[session]?.version += 1
        api.table.clear_composition(state.id)
        let snapshot: RimeSnapshot = try self.snapshot(in: session)

        return snapshot
    }
}

// MARK: - Private Methods -

private
extension RimeEngine
{
    private
    func resolve(_ session: RimeSession) throws -> (RimeAPI, SessionState)
    {
        guard let api = self.api else {

            throw RimeError.notStarted
        }

        guard let state = self.sessions[session], api.table.find_session(state.id) != 0 else {

            self.sessions[session] = nil
            throw RimeError.invalidSession
        }

        let resolvedSession = (api, state)

        return resolvedSession
    }

    func perform(
        _ session: RimeSession,
        operation: (RimeApi, RimeSessionId) -> Int32
    ) throws -> RimeResult
    {
        let (api, state): (RimeAPI, SessionState) = try self.resolve(session)
        let wasHandled: Bool = operation(api.table, state.id) != 0
        self.sessions[session]?.version += 1

        // Drain the commit before reading the snapshot so it can be recovered if that read fails.
        let text: String? = api.takeCommit(state.id)
        let result = try RimeResult(handled: wasHandled, committedText: text) {

            [unowned self] in

            let snapshot: RimeSnapshot = try self.snapshot(in: session)

            return snapshot
        }

        return result
    }
}
