import Foundation

/// Local directories used by the engine for deployment and input.
public
struct RimeConfiguration: Sendable, Equatable
{
    // MARK: - Properties -

    /// Read-only schemas, dictionaries, and conversion data.
    public
    let sharedDataDirectory: URL

    /// Writable directory for customizations and user data.
    public
    let userDataDirectory: URL

    /// Optional override for the read-only compiled dictionaries.
    public
    let prebuiltDataDirectory: URL?

    /// Optional override for writable deployment output.
    public
    let stagingDirectory: URL?

    private
    var prebuilt: URL {

        let directory: URL = self.prebuiltDataDirectory ?? self.sharedDataDirectory.appendingPathComponent("build")

        return directory
    }

    private
    var staging: URL {

        let directory: URL = self.stagingDirectory ?? self.userDataDirectory.appendingPathComponent("build")

        return directory
    }

    internal
    var hasBuiltData: Bool {

        let requiredFiles: Array<String> = [
            "default.yaml", "bopomofo.schema.yaml", "terra_pinyin.schema.yaml",
            "bopomofo.prism.bin", "terra_pinyin.prism.bin", "terra_pinyin.table.bin"
        ]
        let directories: Array<URL> = [self.staging, self.prebuilt]
        let hasAllFiles: Bool = requiredFiles.allSatisfy {

            name in

            let isAvailable: Bool = directories.contains {

                directory in

                let file: URL = directory.appendingPathComponent(name)
                let isReadable: Bool = FileManager.default.isReadableFile(atPath: file.path)

                return isReadable
            }

            return isAvailable
        }

        return hasAllFiles
    }

    // MARK: - Methods -

    /// Describes the data layout. The engine validates directories at startup.
    ///
    /// - Parameters:
    ///   - sharedDataDirectory: The directory containing shared resources.
    ///   - userDataDirectory: An existing writable directory outside the shared resources.
    ///   - prebuiltDataDirectory: Defaults to the shared directory’s `build` subdirectory.
    ///   - stagingDirectory: Defaults to the user directory’s `build` subdirectory.
    public
    init(
        sharedDataDirectory: URL,
        userDataDirectory: URL,
        prebuiltDataDirectory: URL? = nil,
        stagingDirectory: URL? = nil
    )
    {
        self.sharedDataDirectory = sharedDataDirectory
        self.userDataDirectory = userDataDirectory
        self.prebuiltDataDirectory = prebuiltDataDirectory
        self.stagingDirectory = stagingDirectory
    }

    internal
    func validate() throws
    {
        let fileManager: FileManager = FileManager.default
        var sources: Array<URL> = [self.sharedDataDirectory]

        if let directory = self.prebuiltDataDirectory {

            sources.append(directory)
        }

        let destinations: Array<URL> = [self.userDataDirectory, self.staging]

        for url in sources + destinations {

            var isDirectory: ObjCBool = false

            guard url.isFileURL, !url.path.utf8.contains(0),
                  fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue,
                  fileManager.isReadableFile(atPath: url.path)
            else {

                // librime creates its default staging directory on first deployment.
                if url == self.staging, self.stagingDirectory == nil, !fileManager.fileExists(atPath: url.path) {

                    continue
                }

                throw RimeError.invalidDirectory(url)
            }
        }

        let protectedPaths: Array<String> = (sources + [Bundle.main.bundleURL]).map {

            directory in

            let path: String = directory.resolvingSymlinksInPath().path + "/"

            return path
        }

        for url in destinations {

            let path: String = url.resolvingSymlinksInPath().path + "/"

            guard !protectedPaths.contains(where: path.hasPrefix),
                  !fileManager.fileExists(atPath: url.path) || fileManager.isWritableFile(atPath: url.path)
            else {

                throw RimeError.invalidDirectory(url)
            }
        }
    }

    internal
    func requireSources() throws
    {
        let requiredFiles: Array<String> = [
            "default.yaml", "bopomofo.schema.yaml", "zhuyin.yaml", "terra_pinyin.schema.yaml",
            "terra_pinyin.dict.yaml", "stroke.dict.yaml", "stroke.schema.yaml", "essay.txt"
        ]
        for name in requiredFiles {

            let file: URL = self.sharedDataDirectory.appendingPathComponent(name)

            guard FileManager.default.isReadableFile(atPath: file.path) else {

                throw RimeError.missingData(file)
            }
        }
    }
}
