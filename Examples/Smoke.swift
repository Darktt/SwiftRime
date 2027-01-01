import Foundation

import SwiftRime

@main
internal
struct Smoke
{
    // MARK: - Methods -

    internal static
    func main() async throws
    {
        let engine: RimeEngine = RimeEngine.shared
        let fileManager: FileManager = FileManager.default
        let identifier = UUID()
        let userDirectory: URL = fileManager.temporaryDirectory.appendingPathComponent(identifier.uuidString)
        try fileManager.createDirectory(at: userDirectory, withIntermediateDirectories: true)
        defer {

            try? fileManager.removeItem(at: userDirectory)
        }

        let patch = URL(fileURLWithPath: CommandLine.arguments[2])
        let patchURL: URL = userDirectory.appendingPathComponent("default.custom.yaml")
        try fileManager.copyItem(at: patch, to: patchURL)

        let sharedDirectory = URL(fileURLWithPath: CommandLine.arguments[1])
        let configuration = RimeConfiguration(
            sharedDataDirectory: sharedDirectory,
            userDataDirectory: userDirectory
        )

        do {

            try await engine.start(configuration: configuration)
            try await engine.deploy()
            let session: RimeSession = try await engine.openSession(schema: .bopomofo)

            for schema in RimeSchema.allCases {

                try await Self.verify(schema, in: session)
            }

            try await engine.closeSession(session)
            try await engine.shutdown()
            print("Both schemas passed")
        } catch {

            try? await engine.shutdown()
            throw error
        }
    }
}

// MARK: - Private Methods -

private
extension Smoke
{
    static
    func verify(_ schema: RimeSchema, in session: RimeSession) async throws
    {
        let engine: RimeEngine = RimeEngine.shared
        _ = try await engine.switchSchema(schema, in: session)
        let keys: Array<RimeKey> = schema == .bopomofo
            ? [.bopomofo("ㄋ"), .bopomofo("ㄧ"), .bopomofo("ˇ")]
            : [.ascii("n"), .ascii("i"), .ascii(",")]
        for key in keys {

            _ = try await engine.process(key, in: session)
        }

        let candidate: RimeCandidate = try await Self.findCandidate("你", in: session)
        let result: RimeResult = try await engine.select(candidate.id, in: session)
        var text: String? = result.committedText

        if text == nil, result.snapshot.isComposing {

            text = try await engine.commit(in: session).committedText
        }

        guard text == "你" else {

            throw RimeError.nativeFailure
        }

        _ = try await engine.clear(in: session)
    }

    static
    func findCandidate(_ text: String, in session: RimeSession) async throws -> RimeCandidate
    {
        func matches(_ candidate: RimeCandidate) -> Bool
        {
            let isMatch: Bool = candidate.text == text

            return isMatch
        }

        let engine: RimeEngine = RimeEngine.shared
        var page: RimeSnapshot = try await engine.snapshot(in: session)

        while true {

            if let candidate = page.candidates.first(where: matches) {

                return candidate
            }

            guard !page.isLastPage else {

                throw RimeError.nativeFailure
            }

            let next: RimeResult = try await engine.changePage(.next, in: session)

            guard next.snapshot.page > page.page else {

                throw RimeError.nativeFailure
            }
            page = next.snapshot
        }
    }
}
