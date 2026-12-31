internal import CRime
import Foundation

/// Confined to RimeEngine. The function table belongs to librime.
final class RimeAPI {
    let table: RimeApi
    let configuration: RimeConfiguration
    private var strings: [UnsafeMutablePointer<CChar>] = []

    init(_ config: RimeConfiguration) throws {
        guard let api = checkedRimeAPI() else { throw RimeError.apiUnavailable }
        table = api.pointee
        configuration = config
        var traits = makeRimeTraits()
        traits.shared_data_dir = try copy(config.sharedDataDirectory.path)
        traits.user_data_dir = try copy(config.userDataDirectory.path)
        traits.prebuilt_data_dir = try config.prebuiltDataDirectory.map { try copy($0.path) }
        traits.staging_dir = try config.stagingDirectory.map { try copy($0.path) }
        traits.app_name = try copy("rime.swiftrime")
        table.setup(&traits)
        table.initialize(&traits)
    }

    private func copy(_ text: String) throws -> UnsafePointer<CChar> {
        guard let pointer = strdup(text) else { throw RimeError.nativeFailure }
        strings.append(pointer)
        return UnsafePointer(pointer)
    }

    deinit { strings.forEach { free($0) } }

    func schemas() -> Set<RimeSchema> {
        var list = RimeSchemaList()
        guard table.get_schema_list(&list) != 0 else { return [] }
        defer { table.free_schema_list(&list) }
        guard let items = list.list, (1...4096).contains(list.size) else { return [] }
        return Set((0..<list.size).compactMap { i in
            guard let id = items[i].schema_id else { return nil }
            return RimeSchema(rawValue: String(cString: id))
        })
    }

    func status(_ id: RimeSessionId) throws -> (RimeSchema, Bool) {
        var status = makeRimeStatus()
        guard table.get_status(id, &status) != 0 else { throw RimeError.nativeFailure }
        defer { _ = table.free_status(&status) }
        guard let name = status.schema_id, let schema = RimeSchema(rawValue: String(cString: name)),
              status.is_disabled == 0 else { throw RimeError.schemaUnavailable(actual: nil) }
        return (schema, status.is_composing != 0)
    }

    func takeCommit(_ id: RimeSessionId) -> String? {
        var commit = makeRimeCommit()
        guard table.get_commit(id, &commit) != 0 else { return nil }
        defer { _ = table.free_commit(&commit) }
        guard let text = commit.text, text.pointee != 0 else { return nil }
        return String(cString: text)
    }

    func snapshot(_ id: RimeSessionId, session: RimeSession, version: UInt64) throws -> RimeSnapshot {
        let (schema, composing) = try status(id)
        var context = makeRimeContext()
        guard table.get_context(id, &context) != 0 else { throw RimeError.nativeFailure }
        defer { _ = table.free_context(&context) }
        let c = context.composition
        let text = c.preedit.map { String(cString: $0) } ?? ""
        let cursor = Int(c.cursor_pos), start = Int(c.sel_start), end = Int(c.sel_end)
        let menu = context.menu
        let page = Int(menu.page_no), count = Int(menu.num_candidates)
        guard start <= end, [cursor, start, end].allSatisfy({ RimeSnapshot.index(in: text, offset: $0) != nil }),
              page >= 0, count >= 0, count <= menu.page_size, count <= 4096
        else { throw RimeError.nativeFailure }

        let candidates = try (0..<count).map { index -> RimeCandidate in
            guard let item = menu.candidates?[index], let word = item.text else { throw RimeError.nativeFailure }
            let comment = item.comment.map { String(cString: $0) }
            return RimeCandidate(id: .init(session: session, version: version, page: page, index: index),
                                 text: String(cString: word), comment: comment == "" ? nil : comment)
        }
        let highlight = Int(menu.highlighted_candidate_index)
        return RimeSnapshot(session: session, schema: schema, version: version, isComposing: composing,
                            preedit: text, cursor: cursor, selection: start..<end, candidates: candidates,
                            page: page, pageSize: Int(menu.page_size), isLastPage: menu.is_last_page != 0,
                            highlightedCandidateID: candidates.indices.contains(highlight) ? candidates[highlight].id : nil)
    }
}
