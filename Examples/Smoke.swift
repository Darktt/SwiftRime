import Foundation
import SwiftRime

@main
struct Smoke {
    static func main() async throws {
        let engine = RimeEngine.shared
        let user = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: user) }
        try FileManager.default.copyItem(at: URL(fileURLWithPath: CommandLine.arguments[2]),
                                         to: user.appendingPathComponent("default.custom.yaml"))
        let config = RimeConfiguration(sharedDataDirectory: URL(fileURLWithPath: CommandLine.arguments[1]),
                                       userDataDirectory: user)
        do {
            try await engine.start(configuration: config)
            try await engine.deploy()
            let session = try await engine.openSession(schema: .bopomofo)
            for schema in RimeSchema.allCases {
                _ = try await engine.switchSchema(schema, in: session)
                let keys: [RimeKey] = schema == .bopomofo
                    ? [.bopomofo("ㄋ"), .bopomofo("ㄧ"), .bopomofo("ˇ")]
                    : [.ascii("n"), .ascii("i"), .ascii(",")]
                for key in keys { _ = try await engine.process(key, in: session) }
                var page = try await engine.snapshot(in: session)
                while !page.candidates.contains(where: { $0.text == "你" }) && !page.isLastPage {
                    let next = try await engine.changePage(.next, in: session)
                    guard next.snapshot.page > page.page else { break }
                    page = next.snapshot
                }
                guard let match = page.candidates.first(where: { $0.text == "你" }) else {
                    throw RimeError.nativeFailure
                }
                let result = try await engine.select(match.id, in: session)
                var text = result.committedText
                if text == nil, result.snapshot.isComposing {
                    text = try await engine.commit(in: session).committedText
                }
                guard text == "你" else { throw RimeError.nativeFailure }
                _ = try await engine.clear(in: session)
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
