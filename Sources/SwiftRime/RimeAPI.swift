import Foundation

internal import CRime

/// Confined to RimeEngine. The function table belongs to librime.
internal final
class RimeAPI
{
    // MARK: - Properties -

    internal
    let table: RimeApi

    internal
    let configuration: RimeConfiguration

    // Keep the C strings alive until the engine has finalized.
    private
    var ownedStrings: Array<UnsafeMutablePointer<CChar>> = []

    // MARK: - Methods -

    internal
    init(_ configuration: RimeConfiguration) throws
    {
        guard let api = checkedRimeAPI() else {

            throw RimeError.apiUnavailable
        }

        self.table = api.pointee
        self.configuration = configuration

        var traits: RimeTraits = makeRimeTraits()
        traits.shared_data_dir = try self.copyCString(configuration.sharedDataDirectory.path)
        traits.user_data_dir = try self.copyCString(configuration.userDataDirectory.path)
        if let prebuiltDirectory = configuration.prebuiltDataDirectory {

            traits.prebuilt_data_dir = try self.copyCString(prebuiltDirectory.path)
        }

        if let stagingDirectory = configuration.stagingDirectory {

            traits.staging_dir = try self.copyCString(stagingDirectory.path)
        }

        traits.app_name = try self.copyCString("rime.swiftrime")
        self.table.setup(&traits)
        self.table.initialize(&traits)
    }

    deinit
    {
        for pointer in self.ownedStrings {

            free(pointer)
        }
    }

    // MARK: Engine and session state

    internal
    func schemas() -> Set<RimeSchema>
    {
        var list = RimeSchemaList()

        guard self.table.get_schema_list(&list) != 0 else {

            let emptySchemas = Set<RimeSchema>()

            return emptySchemas
        }

        defer {

            self.table.free_schema_list(&list)
        }

        guard let items = list.list, (1...4096).contains(list.size) else {

            let emptySchemas = Set<RimeSchema>()

            return emptySchemas
        }

        let schemas: Array<RimeSchema> = (0..<list.size).compactMap {

            index -> RimeSchema? in

            guard let identifier = items[index].schema_id else {

                let missingSchema: RimeSchema? = nil

                return missingSchema
            }

            let name = String(cString: identifier)
            let schema = RimeSchema(rawValue: name)

            return schema
        }

        let availableSchemas = Set(schemas)

        return availableSchemas
    }

    internal
    func status(_ id: RimeSessionId) throws -> (schema: RimeSchema, isComposing: Bool)
    {
        var status: RimeStatus = makeRimeStatus()

        guard self.table.get_status(id, &status) != 0 else {

            throw RimeError.nativeFailure
        }

        defer {

            _ = self.table.free_status(&status)
        }

        guard let identifier = status.schema_id, status.is_disabled == 0 else {

            throw RimeError.schemaUnavailable(actual: nil)
        }

        let name = String(cString: identifier)

        guard let schema = RimeSchema(rawValue: name) else {

            throw RimeError.schemaUnavailable(actual: nil)
        }

        let isComposing: Bool = status.is_composing != 0
        let sessionStatus = (schema: schema, isComposing: isComposing)

        return sessionStatus
    }

    internal
    func takeCommit(_ id: RimeSessionId) -> String?
    {
        var commit: RimeCommit = makeRimeCommit()

        guard self.table.get_commit(id, &commit) != 0 else {

            let noCommit: String? = nil

            return noCommit
        }

        defer {

            _ = self.table.free_commit(&commit)
        }

        guard let text = commit.text, text.pointee != 0 else {

            let noCommit: String? = nil

            return noCommit
        }

        let committedText = String(cString: text)

        return committedText
    }

    // MARK: Snapshot conversion

    internal
    func snapshot(_ id: RimeSessionId, session: RimeSession, version: UInt64) throws -> RimeSnapshot
    {
        let status: (schema: RimeSchema, isComposing: Bool) = try self.status(id)
        var context: RimeContext = makeRimeContext()

        guard self.table.get_context(id, &context) != 0 else {

            throw RimeError.nativeFailure
        }

        defer {

            _ = self.table.free_context(&context)
        }

        let composition: RimeComposition = context.composition
        let preedit: String = composition.preedit.map(Self.string) ?? ""
        let cursor = Int(composition.cursor_pos)
        let start = Int(composition.sel_start)
        let end = Int(composition.sel_end)

        guard start <= end,
              RimeSnapshot.index(in: preedit, offset: cursor) != nil,
              RimeSnapshot.index(in: preedit, offset: start) != nil,
              RimeSnapshot.index(in: preedit, offset: end) != nil
        else {

            throw RimeError.nativeFailure
        }

        let menu: RimeMenu = context.menu
        let candidates: Array<RimeCandidate> = try self.candidates(in: menu, session: session, version: version)
        let highlight = Int(menu.highlighted_candidate_index)
        let highlightedID: RimeCandidate.ID? = candidates.indices.contains(highlight) ? candidates[highlight].id : nil

        let page = Int(menu.page_no)
        let pageSize = Int(menu.page_size)
        let selection: Range<Int> = start..<end
        let snapshot = RimeSnapshot(
            session: session,
            schema: status.schema,
            version: version,
            isComposing: status.isComposing,
            preedit: preedit,
            cursor: cursor,
            selection: selection,
            candidates: candidates,
            page: page,
            pageSize: pageSize,
            isLastPage: menu.is_last_page != 0,
            highlightedCandidateID: highlightedID
        )

        return snapshot
    }
}

// MARK: - Private Methods -

private
extension RimeAPI
{
    func copyCString(_ text: String) throws -> UnsafePointer<CChar>
    {
        guard let pointer = strdup(text) else {

            throw RimeError.nativeFailure
        }

        self.ownedStrings.append(pointer)
        let stringPointer = UnsafePointer(pointer)

        return stringPointer
    }

    static
    func string(from pointer: UnsafeMutablePointer<CChar>) -> String
    {
        let string = String(cString: pointer)

        return string
    }

    func candidates(
        in menu: RimeMenu,
        session: RimeSession,
        version: UInt64
    ) throws -> Array<RimeCandidate>
    {
        let page = Int(menu.page_no)
        let count = Int(menu.num_candidates)

        guard page >= 0, count >= 0, count <= menu.page_size, count <= 4096 else {

            throw RimeError.nativeFailure
        }

        let candidates: Array<RimeCandidate> = try (0..<count).map {

            index in

            guard let item = menu.candidates?[index], let word = item.text else {

                throw RimeError.nativeFailure
            }

            let comment: String? = item.comment.map(Self.string)
            let identifier = RimeCandidate.ID(session: session, version: version, page: page, index: index)
            let text = String(cString: word)
            let candidate = RimeCandidate(id: identifier, text: text, comment: comment == "" ? nil : comment)

            return candidate
        }

        return candidates
    }
}
