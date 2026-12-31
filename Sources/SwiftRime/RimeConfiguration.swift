import Foundation

public struct RimeConfiguration: Sendable, Equatable {
    public let sharedDataDirectory: URL
    public let userDataDirectory: URL
    public let prebuiltDataDirectory: URL?
    public let stagingDirectory: URL?

    public init(sharedDataDirectory: URL, userDataDirectory: URL,
                prebuiltDataDirectory: URL? = nil, stagingDirectory: URL? = nil) {
        self.sharedDataDirectory = sharedDataDirectory
        self.userDataDirectory = userDataDirectory
        self.prebuiltDataDirectory = prebuiltDataDirectory
        self.stagingDirectory = stagingDirectory
    }

    private var prebuilt: URL { prebuiltDataDirectory ?? sharedDataDirectory.appendingPathComponent("build") }
    private var staging: URL { stagingDirectory ?? userDataDirectory.appendingPathComponent("build") }

    func validate() throws {
        let fm = FileManager.default
        let sources = [sharedDataDirectory, prebuiltDataDirectory].compactMap { $0 }
        for url in sources + [userDataDirectory, staging] {
            var directory: ObjCBool = false
            guard url.isFileURL, !url.path.utf8.contains(0),
                  fm.fileExists(atPath: url.path, isDirectory: &directory), directory.boolValue,
                  fm.isReadableFile(atPath: url.path) else {
                if url == staging && stagingDirectory == nil && !fm.fileExists(atPath: url.path) { continue }
                throw RimeError.invalidDirectory(url)
            }
        }
        for url in [userDataDirectory, staging] {
            let path = url.resolvingSymlinksInPath().path + "/"
            let protected = sources + [Bundle.main.bundleURL]
            guard !protected.contains(where: { path.hasPrefix($0.resolvingSymlinksInPath().path + "/") }),
                  !fm.fileExists(atPath: url.path) || fm.isWritableFile(atPath: url.path)
            else { throw RimeError.invalidDirectory(url) }
        }
    }

    func requireSources() throws {
        for name in ["default.yaml", "bopomofo.schema.yaml", "zhuyin.yaml", "terra_pinyin.schema.yaml",
                     "terra_pinyin.dict.yaml", "stroke.dict.yaml", "stroke.schema.yaml", "essay.txt"] {
            let file = sharedDataDirectory.appendingPathComponent(name)
            guard FileManager.default.isReadableFile(atPath: file.path) else { throw RimeError.missingData(file) }
        }
    }

    var built: Bool {
        ["default.yaml", "bopomofo.schema.yaml", "terra_pinyin.schema.yaml",
         "bopomofo.prism.bin", "terra_pinyin.prism.bin", "terra_pinyin.table.bin"].allSatisfy { name in
            [staging, prebuilt].contains { FileManager.default.isReadableFile(atPath: $0.appendingPathComponent(name).path) }
        }
    }
}
