import Foundation
import Testing
@testable import SwiftRime

@Test func keysAndOffsets() throws {
    for (symbol, key) in zip("ㄅㄋㄧㄨㄩˉˊˇˋ˙", "1sujm 6347".utf8) {
        #expect(try RimeKey.bopomofo(symbol).code() == Int32(key))
    }
    #expect(throws: RimeError.invalidKey) { try RimeKey.ascii("你").code() }
    #expect(throws: RimeError.invalidKey) { try RimeKey.bopomofo("A").code() }
    let text = "a你b"
    #expect(RimeSnapshot.index(in: text, offset: 4) == text.index(before: text.endIndex))
    for offset in [-1, 2, 3, 6] { #expect(RimeSnapshot.index(in: text, offset: offset) == nil) }
}

@Test func duplicateTextAndSnapshotFailure() {
    let session = RimeSession()
    let duplicates = (0...1).map {
        RimeCandidate(id: .init(session: session, version: 2, page: 1, index: $0), text: "你", comment: nil)
    }
    #expect(duplicates[0].id != duplicates[1].id)
    #expect(throws: RimeError.snapshotFailedAfterCommit(text: "你")) {
        try RimeResult(handled: true, committedText: "你") { throw RimeError.nativeFailure }
    }
}

@Test func realEngine() async throws {
    let engine = RimeEngine.shared
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let user = root.appendingPathComponent("user")
    try fm.createDirectory(at: user, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: root) }
    let data = try #require(Bundle.module.url(forResource: "Data", withExtension: nil))
    let patch = try #require(Bundle.module.url(forResource: "default.custom", withExtension: "yaml"))
    try fm.copyItem(at: patch, to: user.appendingPathComponent("default.custom.yaml"))
    let config = RimeConfiguration(sharedDataDirectory: data, userDataDirectory: user)
    do {
        await #expect(throws: RimeError.notStarted) { try await engine.deploy() }
        let empty = root.appendingPathComponent("empty")
        try fm.createDirectory(at: empty, withIntermediateDirectories: true)
        await #expect(throws: RimeError.invalidDirectory(data)) {
            try await engine.start(configuration: .init(sharedDataDirectory: data, userDataDirectory: data))
        }
        try await engine.start(configuration: .init(sharedDataDirectory: empty, userDataDirectory: user))
        await #expect(throws: RimeError.missingData(empty.appendingPathComponent("default.yaml"))) {
            try await engine.deploy()
        }
        try await engine.shutdown()
        try await engine.start(configuration: config)
        try await engine.start(configuration: config)
        await #expect(throws: RimeError.configurationConflict) {
            try await engine.start(configuration: .init(sharedDataDirectory: data, userDataDirectory: root))
        }
        await #expect(throws: RimeError.deploymentRequired) { try await engine.openSession(schema: .bopomofo) }
        try await engine.deploy()
        let first = try await engine.openSession(schema: .bopomofo)
        let second = try await engine.openSession(schema: .terraPinyin)
        await #expect(throws: RimeError.sessionsActive) { try await engine.deploy() }
        let emptyDelete = try await engine.process(.backspace, in: first)
        #expect(!emptyDelete.handled && emptyDelete.committedText == nil)
        let sequences: [(RimeSession, [RimeKey])] = [
            (first, [.bopomofo("ㄋ"), .bopomofo("ㄧ"), .bopomofo("ˇ")]),
            (second, [.ascii("n"), .ascii("i"), .ascii(",")])
        ]
        for (session, keys) in sequences {
            for key in keys {
                let result = try await engine.process(key, in: session)
                #expect(result.committedText == nil)
            }
            let other = session == first ? second : first
            let untouched = try await engine.snapshot(in: other)
            #expect(!untouched.isComposing)
            let initial = try await engine.snapshot(in: session)
            let old = try #require(initial.candidates.first?.id)
            await #expect(throws: RimeError.staleCandidate) { try await engine.select(old, in: other) }
            let next = try await engine.changePage(.next, in: session)
            #expect(next.snapshot.page == 1)
            let previous = try await engine.changePage(.previous, in: session)
            #expect(previous.snapshot.page == 0)
            await #expect(throws: RimeError.staleCandidate) { try await engine.select(old, in: session) }
            var page = previous.snapshot
            while !page.candidates.contains(where: { $0.text == "你" }) && !page.isLastPage {
                let next = try await engine.changePage(.next, in: session)
                try #require(next.snapshot.page > page.page)
                page = next.snapshot
            }
            let candidate = try #require(page.candidates.reversed().first { $0.text == "你" })
            let reread = try await engine.snapshot(in: session)
            #expect(reread.version == page.version)
            let selection = try await engine.select(candidate.id, in: session)
            if session == first {
                #expect(selection.snapshot.isComposing && selection.committedText == nil)
            }
            var commits = [selection.committedText].compactMap { $0 }
            if selection.snapshot.isComposing {
                if let text = try await engine.commit(in: session).committedText { commits.append(text) }
            }
            #expect(commits == ["你"])
            let repeated = try await engine.commit(in: session)
            #expect(repeated.committedText == nil)
        }
        for _ in 0..<12 {
            _ = try await engine.process(.bopomofo("ㄋ"), in: first)
            let deleted = try await engine.process(.backspace, in: first)
            #expect(!deleted.snapshot.isComposing)
        }
        _ = try await engine.process(.bopomofo("ㄋ"), in: first)
        let switched = try await engine.switchSchema(.terraPinyin, in: first)
        #expect(!switched.isComposing && switched.schema == .terraPinyin)
        let typing = try await engine.process(.ascii("n"), in: first)
        #expect(typing.committedText == nil)
        let cleared = try await engine.clear(in: first)
        #expect(cleared.candidates.isEmpty && cleared.highlightedCandidateID == nil)
        try await engine.closeSession(first)
        await #expect(throws: RimeError.invalidSession) { try await engine.snapshot(in: first) }
        try await engine.shutdown()
        try await engine.shutdown()
        try await engine.start(configuration: config)
        await #expect(throws: RimeError.invalidSession) { try await engine.snapshot(in: second) }
        _ = try await engine.openSession(schema: .terraPinyin)
        try await engine.shutdown()
    } catch {
        try? await engine.shutdown()
        throw error
    }
}
