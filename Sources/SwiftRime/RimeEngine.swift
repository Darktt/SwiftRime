internal import CRime

public actor RimeEngine {
    public static let shared = RimeEngine()
    private init() {}

    private struct State {
        let id: RimeSessionId
        var version: UInt64 = 0
    }

    private var api: RimeAPI?
    private var sessions: [RimeSession: State] = [:]
    private var ready = false

    public func start(configuration: RimeConfiguration) throws {
        if let api {
            guard api.configuration == configuration else { throw RimeError.configurationConflict }
            return
        }
        try configuration.validate()
        let native = try RimeAPI(configuration)
        api = native
        ready = configuration.built && native.schemas() == Set(RimeSchema.allCases)
    }

    public func deploy() throws {
        guard let api else { throw RimeError.notStarted }
        guard sessions.isEmpty else { throw RimeError.sessionsActive }
        ready = false
        try api.configuration.validate()
        try api.configuration.requireSources()
        api.table.deployer_initialize(nil)
        let success = api.table.deploy() != 0
        api.table.join_maintenance_thread()
        guard success, api.configuration.built, api.schemas() == Set(RimeSchema.allCases)
        else { throw RimeError.deploymentFailed }
        ready = true
    }

    public func shutdown() throws {
        guard let api else { return }
        api.table.join_maintenance_thread()
        for state in sessions.values { _ = api.table.destroy_session(state.id) }
        sessions.removeAll()
        api.table.finalize()
        self.api = nil
        ready = false
    }

    public func openSession(schema: RimeSchema) throws -> RimeSession {
        guard let api else { throw RimeError.notStarted }
        guard ready else { throw RimeError.deploymentRequired }
        let id = api.table.create_session()
        guard id != 0 else { throw RimeError.nativeFailure }
        let session = RimeSession()
        sessions[session] = State(id: id)
        do {
            _ = try switchSchema(schema, in: session)
            return session
        } catch {
            sessions[session] = nil
            _ = api.table.destroy_session(id)
            throw error
        }
    }

    private func resolve(_ session: RimeSession) throws -> (RimeAPI, State) {
        guard let api else { throw RimeError.notStarted }
        guard let state = sessions[session], api.table.find_session(state.id) != 0 else {
            sessions[session] = nil
            throw RimeError.invalidSession
        }
        return (api, state)
    }

    public func closeSession(_ session: RimeSession) throws {
        let (api, state) = try resolve(session)
        guard api.table.destroy_session(state.id) != 0 else { throw RimeError.nativeFailure }
        sessions[session] = nil
    }

    public func switchSchema(_ schema: RimeSchema, in session: RimeSession) throws -> RimeSnapshot {
        let (api, state) = try resolve(session)
        sessions[session]?.version += 1
        api.table.clear_composition(state.id)
        let selected = api.table.select_schema(state.id, schema.rawValue)
        let actual = try api.status(state.id).0
        guard selected != 0, actual == schema else { throw RimeError.schemaUnavailable(actual: actual) }
        return try snapshot(in: session)
    }

    public func snapshot(in session: RimeSession) throws -> RimeSnapshot {
        let (api, state) = try resolve(session)
        return try api.snapshot(state.id, session: session, version: state.version)
    }

    private func perform(_ session: RimeSession, operation: (RimeApi, RimeSessionId) -> Int32) throws -> RimeResult {
        let (api, state) = try resolve(session)
        let handled = operation(api.table, state.id) != 0
        sessions[session]?.version += 1
        let text = api.takeCommit(state.id)
        return try RimeResult(handled: handled, committedText: text) { try snapshot(in: session) }
    }

    public func process(_ key: RimeKey, in session: RimeSession) throws -> RimeResult {
        let code = try key.code()
        return try perform(session) { $0.process_key($1, code, 0) }
    }

    public func select(_ candidate: RimeCandidate.ID, in session: RimeSession) throws -> RimeResult {
        let current = try snapshot(in: session)
        guard current.candidates.indices.contains(candidate.index),
              current.candidates[candidate.index].id == candidate else { throw RimeError.staleCandidate }
        return try perform(session) { $0.select_candidate_on_current_page($1, candidate.index) }
    }

    public func changePage(_ direction: RimePageDirection, in session: RimeSession) throws -> RimeResult {
        try perform(session) { $0.change_page($1, direction == .previous ? 1 : 0) }
    }

    public func commit(in session: RimeSession) throws -> RimeResult {
        try perform(session) { $0.commit_composition($1) }
    }

    public func clear(in session: RimeSession) throws -> RimeSnapshot {
        let (api, state) = try resolve(session)
        sessions[session]?.version += 1
        api.table.clear_composition(state.id)
        return try snapshot(in: session)
    }
}
