# SwiftRime

Swift 6 的 librime 1.19.1 橋接套件。提供單一 `SwiftRime` 產品，支援 iOS 18 以上的 arm64 裝置與模擬器。另附 macOS 13 以上的 arm64 版本供本機測試。執行期間無須網路，程式庫不含詞庫。

## 透過 Swift Package Manager 安裝

在 Xcode 選擇 **File → Add Package Dependencies**，輸入 `https://github.com/Darktt/SwiftRime.git`，選擇從 `0.1.0` 開始的版本範圍，將 `SwiftRime` 產品加入目標後即可使用 `import SwiftRime`。

如果使用 Package.swift，請在套件的 dependencies 加入

```swift
.package(url: "https://github.com/Darktt/SwiftRime.git", from: "0.1.0")
```

在需要的 target 的 dependencies 加入

```swift
.product(name: "SwiftRime", package: "SwiftRime")
```

SwiftPM 會自動從 [GitHub Releases](https://github.com/Darktt/SwiftRime/releases) 下載 `CRime.xcframework.zip`，並以 Package.swift 內的 SHA-256 校驗。原生授權聲明附於 XCFramework 根目錄。使用端無須安裝 CMake 或 Ninja，請另外提供方案和詞庫。

### 既有使用者

倉庫已遷移至 SHA-1 Git 物件格式，原有提交與標籤的物件 ID 已更新。若持有舊的 SHA-256 複本，請先備份本機變更並重新 clone。若 Xcode 曾快取舊倉庫而無法解析，可使用 **File → Packages → Reset Package Caches** 後再解析相依套件。已使用本機相依的專案可改用以上遠端網址。

## 開發與測試

從倉庫執行整合測試前，先執行 `Scripts/prepare.sh --data-only` 產生測試資料，再執行 `swift test`。此模式會略過 Boost 和編譯專用的原始碼。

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

### GitHub Actions

[找出測試結果或手動執行 Test](https://github.com/Darktt/SwiftRime/actions/workflows/test.yml)。每次推送至 main 或建立、更新 pull request 時，Test 都會在 arm64 macOS 上準備測試詞庫，以 Package.swift 指定的已發布 XCFramework 執行 `swift test`。

#### 手動發布新版

1. 開啟 [Release](https://github.com/Darktt/SwiftRime/actions/workflows/release.yml)，按 **Run workflow**，選擇 `main`。
2. 輸入高於目前版本的三段式版本號，例如 `0.1.1`，不加 `v`。不需要事先建立 tag 或修改 Package.swift。
3. 預設勾選 `dry_run`，只建置、測試、打包並驗證新版 manifest。可在執行結果下載保留七天的 ZIP。確認後以相同版本重新執行並取消勾選，才會正式發布。

每次執行都會從原始碼重建三個 arm64 平台，使用新程式庫執行 Swift 測試及 iOS 真機架構連結檢查。正式發布時會重新建置，以該次產生的 ZIP 校驗碼更新 Package.swift。流程會先上傳至草稿並比對 SHA-256，接著將提交和 tag 一起推送，最後公開 Release。

僅發布工作具有 `contents: write` 權限，使用 GitHub 內建的 token。若 main 在建置期間有變更，請從最新 main 重跑。若上傳後中斷，先查看執行紀錄中的草稿 ID 及遠端 tag。若已推送 tag，請核對該版本 Package.swift 的 checksum 與草稿 ZIP，確認一致後發布該草稿。請勿覆寫已發布的標籤或資產。

## 使用方式

呼叫端提供唯讀共用資料及獨立的可寫目錄。首次使用完整原始詞庫時，將 [default.custom.yaml](Fixtures/default.custom.yaml) 複製至使用者目錄後部署。已有自訂檔時請合併 schema_list，避免覆寫其他設定。預設會讀取共用目錄的 build，並將部署結果寫到使用者目錄的 build。明確指定的目錄須事先存在。

```swift
import Foundation

import SwiftRime

func example(shared: URL, user: URL, needsDeployment: Bool) async throws -> String?
{
    func isTarget(_ candidate: RimeCandidate) -> Bool
    {
        let isMatch: Bool = candidate.text == "你"

        return isMatch
    }

    let engine: RimeEngine = RimeEngine.shared
    let configuration = RimeConfiguration(sharedDataDirectory: shared, userDataDirectory: user)
    try await engine.start(configuration: configuration)

    do {

        if needsDeployment {

            try await engine.deploy()
        }

        let session: RimeSession = try await engine.openSession(schema: .bopomofo)

        for symbol in "ㄋㄧˇ" {

            let key: RimeKey = RimeKey.bopomofo(symbol)
            _ = try await engine.process(key, in: session)
        }

        let page: RimeSnapshot = try await engine.snapshot(in: session)
        var output: String?

        if let candidate = page.candidates.first(where: isTarget) {

            let result: RimeResult = try await engine.select(candidate.id, in: session)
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
