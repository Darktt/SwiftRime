# SwiftRime

Swift 6 的 librime 1.19.1 橋接套件。提供單一 `SwiftRime` 產品，支援 iOS 18 以上的 arm64 裝置與模擬器。另附 macOS 13 以上的 arm64 版本供本機測試。執行期間無須網路，程式庫不含詞庫。

## 以本機 Swift Package 安裝

1. 使用已有的 SwiftRime 工作目錄，或下載 [0.1.0 原始碼 ZIP](https://github.com/Darktt/SwiftRime/archive/refs/tags/0.1.0.zip)，解壓縮後將資料夾命名為 `SwiftRime`。
2. 在 Xcode 選擇 **File → Add Package Dependencies → Add Local**，選取含有 `Package.swift` 的 SwiftRime 目錄，並將 `SwiftRime` 產品加入需要的 target。
3. 使用 `import SwiftRime`。首次解析時需要網路，SwiftPM 會自動從 [GitHub Releases](https://github.com/Darktt/SwiftRime/releases/tag/0.1.0) 下載 `CRime.xcframework.zip`，並以 Package.swift 內的 SHA-256 校驗。原生授權聲明附於 XCFramework 根目錄。

使用端無須執行建置腳本、下載 C++ 原始碼或手動解壓 XCFramework。請另外提供方案和詞庫。本機套件的 Swift 原始碼由使用端自行更新。

如果使用另一個 Package.swift，且兩個套件目錄並列，在套件的 dependencies 加入

```swift
.package(path: "../SwiftRime")
```

在需要的 target 的 dependencies 加入

```swift
.product(name: "SwiftRime", package: "SwiftRime")
```

### Git 版本解析限制

此倉庫使用 SHA-256 Git 物件格式。在 Xcode 27.3 隨附的 SwiftPM 中，直接用遠端 Git URL 解析 0.1.0 會出現 `unexpected tree entry`。以上本機相依方式可略過 Git 版本解析，保留原生 ZIP 的下載及校驗。已用不包含 Artifacts 和建置快取的本機套件，在獨立專案驗證下載、連結與兩種方案的輸入。

## 開發與測試

從倉庫執行整合測試前，先執行 `Scripts/prepare.sh` 產生測試資料，再執行 `swift test`。這個準備步驟也會下載原生建置來源，僅供開發使用。

### 從原始碼建置原生程式庫

在 Apple Silicon Mac 安裝完整 Xcode、Python 3、CMake 3.25 至 3.31 和 Ninja。若未安裝建置工具，可以在倉庫根目錄使用隔離環境。

```sh
python3 -m venv .build-rime/tools
source .build-rime/tools/bin/activate
python3 -m pip install cmake==3.31.6 ninja==1.13.2
Scripts/prepare.sh
Scripts/build-librime.sh
shasum -a 256 -c Artifacts/SHA256SUMS
SWIFTRIME_USE_LOCAL=1 swift package describe
SWIFTRIME_USE_LOCAL=1 swift test
```

`prepare.sh` 校驗下載檔後才解壓，並產生測試資料。若校驗失敗，刪除錯誤訊息指定的單一快取檔再試。原生建置使用 C++17、Release、`-fapplication-extension`，關閉 librime 日誌與外掛載入。以 libtool 合併每個平台的靜態庫，再由 xcodebuild 建立 `Artifacts/CRime.xcframework`。SwiftPM 連結系統 libc++。可設定 `JOBS=4` 降低平行編譯數。

使用 `SWIFTRIME_USE_LOCAL=1` 時，SwiftPM 會改用已建置的本機 XCFramework。省略此環境變數即可驗證已發布的版本。下載版本與雜湊見 [來源清單](Scripts/sources.lock) 和 [相依授權](THIRD_PARTY.md)。

### 發布新版

1. 完成本機原生建置與測試，執行 `Scripts/package-release.sh`。腳本會檢查檔案雜湊、附上第三方聲明，產生 `Artifacts/CRime.xcframework.zip` 並印出 SwiftPM checksum。
2. 將 Package.swift 中的下載網址與 checksum 更新為新版本，提交後使用同一個版本標籤建立 GitHub Release，附上剛才產生的 ZIP。保留舊版本檔案，以免影響已鎖定的相依套件。
3. 在全新專案中以本機相依方式加入該版本的原始碼，確認 SwiftPM 能自動下載、校驗並連結。

## 使用方式

呼叫端提供唯讀共用資料及獨立的可寫目錄。首次使用完整原始詞庫時，將 [default.custom.yaml](Fixtures/default.custom.yaml) 複製至使用者目錄後部署。已有自訂檔時請合併 schema_list，避免覆寫其他設定。預設會讀取共用目錄的 build，並將部署結果寫到使用者目錄的 build。明確指定的目錄須事先存在。

```swift
import Foundation
import SwiftRime

func example(shared: URL, user: URL, needsDeployment: Bool) async throws -> String? {
    let engine = RimeEngine.shared
    try await engine.start(configuration: .init(sharedDataDirectory: shared, userDataDirectory: user))
    do {
        if needsDeployment { try await engine.deploy() }
        let session = try await engine.openSession(schema: .bopomofo)
        for symbol in "ㄋㄧˇ" {
            _ = try await engine.process(.bopomofo(symbol), in: session)
        }
        let page = try await engine.snapshot(in: session)
        var output: String?
        if let candidate = page.candidates.first(where: { $0.text == "你" }) {
            let result = try await engine.select(candidate.id, in: session)
            output = result.committedText
            if output == nil && result.snapshot.isComposing {
                output = try await engine.commit(in: session).committedText
            }
        }
        _ = try await engine.clear(in: session)
        try await engine.closeSession(session)
        try await engine.shutdown()
        return output
    } catch {
        try? await engine.shutdown()
        throw error
    }
}
```

此例獨占引擎且只查當頁。[完整範例](Examples/Smoke.swift) 示範翻頁及地球拼音。一般鍵盤應保留引擎、按順序處理每次操作的結果，並遵守以下原則。

- 只寫入 `committedText`。部分選字可以繼續組字，是否確認整段由使用者決定。遇到 `snapshotFailedAfterCommit(text:)` 時寫入一次，僅重讀快照，不重送按鍵。
- 空白及退格先送引擎。僅當 `handled == false` 且無提交時，才執行一次原本操作。
- 候選重排時保存原 ID。每次按鍵、選字、翻頁、確認、清除與切換都更新版本。游標與選取範圍用 UTF-8 位元組表示，透過 `stringIndex(atUTF8Offset:)` 轉換。
- 由宿主管理資料版本及跨程序寫入。部署前關閉所有 Session。大型部署宜在主程式完成，啟動時會檢查已建置資料和方案清單。不同程序各自持有引擎。

## 驗證

以下 smoke.sh 命令使用本機建置的 XCFramework。

```sh
swift test --sanitize=address
Scripts/smoke.sh macosx
Scripts/smoke.sh iphoneos
# 先啟動一台 arm64 iOS 模擬器，或用 SIMULATOR_UDID 指定已啟動的裝置
Scripts/smoke.sh iphonesimulator
```

實測使用 Xcode 27.3、Swift 6.4.4、CMake 3.31.6、Ninja 1.13.2。兩個單元測試涵蓋鍵碼、混合文字索引、重複候選及模擬提交後讀取失敗。macOS 真實引擎測試涵蓋部署、重啟、雙 Session、編輯、翻頁、過期 ID 和兩方案單次提交。macOS 與 iOS 27.3 模擬器均執行最小範例，注音與地球拼音皆可選出「你」。iOS 真機目標完成編譯與連結，尚未在實機或鍵盤擴充功能中執行。

Swift 測試通過 Address Sanitizer。原生靜態庫使用 Release 建置，未做完整原生記憶體洩漏分析。未驗證 Intel、其他方案、所有 OpenCC 轉換及跨程序並行更新。
