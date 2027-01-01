import Foundation
import Testing

@testable import SwiftRime

// MARK: - Methods -

@Test
internal
func keysAndOffsets() throws
{
    for (symbol, key) in zip("ㄅㄋㄧㄨㄩˉˊˇˋ˙", "1sujm 6347".utf8) {

        let input: RimeKey = RimeKey.bopomofo(symbol)
        let expectedCode = Int32(key)
        #expect(try input.code() == expectedCode)
    }

    #expect(throws: RimeError.invalidKey) {

        let key: RimeKey = RimeKey.ascii("你")
        _ = try key.code()
    }

    #expect(throws: RimeError.invalidKey) {

        let key: RimeKey = RimeKey.bopomofo("A")
        _ = try key.code()
    }

    let text = "a你b"
    #expect(RimeSnapshot.index(in: text, offset: 4) == text.index(before: text.endIndex))
    for offset in [-1, 2, 3, 6] {

        #expect(RimeSnapshot.index(in: text, offset: offset) == nil)
    }
}

@Test
internal
func duplicateTextAndSnapshotFailure()
{
    let session = RimeSession()
    let duplicates: Array<RimeCandidate> = (0...1).map {

        index in

        let identifier = RimeCandidate.ID(session: session, version: 2, page: 1, index: index)
        let entry = RimeCandidate(id: identifier, text: "你", comment: nil)

        return entry
    }

    #expect(duplicates[0].id != duplicates[1].id)
    let expectedError: RimeError = RimeError.snapshotFailedAfterCommit(text: "你")
    #expect(throws: expectedError) {

        _ = try RimeResult(handled: true, committedText: "你") {

            throw RimeError.nativeFailure
        }
    }
}

@Test
internal
func realEngine() async throws
{
    let engine: RimeEngine = RimeEngine.shared
    let fileManager: FileManager = FileManager.default
    let identifier = UUID()
    let root: URL = fileManager.temporaryDirectory.appendingPathComponent(identifier.uuidString)
    let user: URL = root.appendingPathComponent("user")
    try fileManager.createDirectory(at: user, withIntermediateDirectories: true)
    defer {

        try? fileManager.removeItem(at: root)
    }

    let data: URL = try #require(Bundle.module.url(forResource: "Data", withExtension: nil))
    let patchFile: URL = try #require(Bundle.module.url(forResource: "default.custom", withExtension: "yaml"))
    let patchURL: URL = user.appendingPathComponent("default.custom.yaml")
    try fileManager.copyItem(at: patchFile, to: patchURL)
    let configuration = RimeConfiguration(sharedDataDirectory: data, userDataDirectory: user)

    do {

        await #expect(throws: RimeError.notStarted) {

            try await engine.deploy()
        }

        let empty: URL = root.appendingPathComponent("empty")
        try fileManager.createDirectory(at: empty, withIntermediateDirectories: true)
        let invalidDirectory: RimeError = RimeError.invalidDirectory(data)
        await #expect(throws: invalidDirectory) {

            let invalidConfiguration = RimeConfiguration(sharedDataDirectory: data, userDataDirectory: data)
            try await engine.start(configuration: invalidConfiguration)
        }

        let emptyConfiguration = RimeConfiguration(sharedDataDirectory: empty, userDataDirectory: user)
        try await engine.start(configuration: emptyConfiguration)
        let missingFile: URL = empty.appendingPathComponent("default.yaml")
        let missingData: RimeError = RimeError.missingData(missingFile)
        await #expect(throws: missingData) {

            try await engine.deploy()
        }

        try await engine.shutdown()

        try await engine.start(configuration: configuration)
        try await engine.start(configuration: configuration)
        await #expect(throws: RimeError.configurationConflict) {

            let otherConfiguration = RimeConfiguration(sharedDataDirectory: data, userDataDirectory: root)
            try await engine.start(configuration: otherConfiguration)
        }

        await #expect(throws: RimeError.deploymentRequired) {

            _ = try await engine.openSession(schema: .bopomofo)
        }

        try await engine.deploy()

        let bopomofo: RimeSession = try await engine.openSession(schema: .bopomofo)
        let pinyin: RimeSession = try await engine.openSession(schema: .terraPinyin)
        await #expect(throws: RimeError.sessionsActive) {

            try await engine.deploy()
        }

        let emptyDelete: RimeResult = try await engine.process(.backspace, in: bopomofo)
        #expect(!emptyDelete.handled && emptyDelete.committedText == nil)
        try await checkSelection(in: bopomofo, otherSession: pinyin, schema: .bopomofo)
        try await checkSelection(in: pinyin, otherSession: bopomofo, schema: .terraPinyin)
        try await checkEditing(in: bopomofo)

        try await engine.closeSession(bopomofo)
        await #expect(throws: RimeError.invalidSession) {

            _ = try await engine.snapshot(in: bopomofo)
        }

        try await engine.shutdown()
        try await engine.shutdown()

        try await engine.start(configuration: configuration)
        await #expect(throws: RimeError.invalidSession) {

            _ = try await engine.snapshot(in: pinyin)
        }

        _ = try await engine.openSession(schema: .terraPinyin)
        try await engine.shutdown()
    } catch {

        try? await engine.shutdown()
        throw error
    }
}

// MARK: - Private Methods -

private
func checkSelection(in session: RimeSession, otherSession: RimeSession, schema: RimeSchema) async throws
{
    let engine: RimeEngine = RimeEngine.shared
    let keys: Array<RimeKey> = schema == .bopomofo
        ? [.bopomofo("ㄋ"), .bopomofo("ㄧ"), .bopomofo("ˇ")]
        : [.ascii("n"), .ascii("i"), .ascii(",")]

    for key in keys {

        let result: RimeResult = try await engine.process(key, in: session)
        #expect(result.committedText == nil)
    }

    let untouched: RimeSnapshot = try await engine.snapshot(in: otherSession)
    #expect(!untouched.isComposing)
    let initial: RimeSnapshot = try await engine.snapshot(in: session)
    let originalCandidateID: RimeCandidate.ID = try #require(initial.candidates.first?.id)
    await #expect(throws: RimeError.staleCandidate) {

        _ = try await engine.select(originalCandidateID, in: otherSession)
    }

    let nextPage: RimeResult = try await engine.changePage(.next, in: session)
    #expect(nextPage.snapshot.page == 1)
    let previous: RimeResult = try await engine.changePage(.previous, in: session)
    #expect(previous.snapshot.page == 0)
    await #expect(throws: RimeError.staleCandidate) {

        _ = try await engine.select(originalCandidateID, in: session)
    }

    func isTarget(_ candidate: RimeCandidate) -> Bool
    {
        let isMatch: Bool = candidate.text == "你"

        return isMatch
    }

    var page: RimeSnapshot = previous.snapshot

    while !page.candidates.contains(where: isTarget) && !page.isLastPage {

        let next: RimeResult = try await engine.changePage(.next, in: session)
        try #require(next.snapshot.page > page.page)
        page = next.snapshot
    }

    let candidate: RimeCandidate = try #require(page.candidates.reversed().first(where: isTarget))
    let reread: RimeSnapshot = try await engine.snapshot(in: session)
    #expect(reread.version == page.version)
    let selection: RimeResult = try await engine.select(candidate.id, in: session)

    if schema == .bopomofo {

        #expect(selection.snapshot.isComposing && selection.committedText == nil)
    }

    var commits: Array<String> = []

    if let text = selection.committedText {

        commits.append(text)
    }

    if selection.snapshot.isComposing, let text = try await engine.commit(in: session).committedText {

        commits.append(text)
    }

    #expect(commits == ["你"])
    let repeated: RimeResult = try await engine.commit(in: session)
    #expect(repeated.committedText == nil)
}

private
func checkEditing(in session: RimeSession) async throws
{
    let engine: RimeEngine = RimeEngine.shared
    let zhuyinKey: RimeKey = RimeKey.bopomofo("ㄋ")

    for _ in 0..<12 {

        _ = try await engine.process(zhuyinKey, in: session)
        let deleted: RimeResult = try await engine.process(.backspace, in: session)
        #expect(!deleted.snapshot.isComposing)
    }

    _ = try await engine.process(zhuyinKey, in: session)

    let switched: RimeSnapshot = try await engine.switchSchema(.terraPinyin, in: session)
    #expect(!switched.isComposing && switched.schema == .terraPinyin)
    let pinyinKey: RimeKey = RimeKey.ascii("n")
    let typing: RimeResult = try await engine.process(pinyinKey, in: session)
    #expect(typing.committedText == nil)
    let cleared: RimeSnapshot = try await engine.clear(in: session)
    #expect(cleared.candidates.isEmpty && cleared.highlightedCandidateID == nil)
}
