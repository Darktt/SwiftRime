# 第三方來源及授權

[鎖定清單](Scripts/sources.lock) 依序記錄 GitHub 倉庫、版本或 commit 和下載封存檔的 SHA-256。下載網址為 `https://codeload.github.com/<owner>/<repo>/tar.gz/<revision>`。原生相依版本對應 librime 1.19.1 的子模組。建置使用上游原始碼，自訂 CMake 專案與 C 橋接標頭另外存放在 Scripts。

| 原生元件 | 授權 | 用途 |
| --- | --- | --- |
| [librime](https://github.com/rime/librime/tree/1.19.1) | BSD-3-Clause | 核心、字典、輸入及部署模組 |
| [Boost 1.88.0](https://archives.boost.io/release/1.88.0/source/boost_1_88_0.tar.bz2) | BSL-1.0 | 僅使用標頭，SHA-256 見 prepare.sh |
| [LevelDB](https://github.com/google/leveldb) | BSD-3-Clause | 資料庫 |
| [yaml-cpp](https://github.com/jbeder/yaml-cpp) | MIT | YAML 解析 |
| [marisa-trie 0.3.1](https://github.com/s-yata/marisa-trie) | BSD-2-Clause 或 LGPL-2.1-or-later，採 BSD | 與 OpenCC 共用索引庫 |
| [OpenCC](https://github.com/BYVoid/OpenCC) | Apache-2.0 | 字形轉換及轉換資料 |

上游附帶的標頭包括 librime 的 Darts-clone、UTF8-CPP、X11 keysym，以及 OpenCC 的 Darts-clone 與 RapidJSON。各自的聲明見 librime/include、OpenCC/deps 內的授權檔及標頭。散布二進位時請一併保留適用的著作權、授權和免責聲明。原始授權保留於 `.build-rime/<來源>/` 的 LICENSE、LICENSE_1_0.txt 或 COPYING.md。

## 僅供整合測試的資料

下列來源隨附 LGPL-3.0 授權，原始檔與 LICENSE 均由 prepare.sh 解壓到各自目錄。

- [rime-prelude](https://github.com/rime/rime-prelude) 提供共用 YAML。
- [rime-bopomofo](https://github.com/rime/rime-bopomofo) 提供大千注音方案及鍵碼。
- [rime-terra-pinyin](https://github.com/rime/rime-terra-pinyin) 提供地球拼音方案及共用字典。
- [rime-essay](https://github.com/rime/rime-essay) 提供 essay.txt。
- [rime-stroke](https://github.com/rime/rime-stroke) 提供筆畫反查。僅在測試副本將相依方案與反查字典改為 terra_pinyin。

OpenCC 的 t2s、t2tw、t2hk 與相關字典取自鎖定清單中的同一份 OpenCC。測試副本改用文字字典，TSCharactersExt 由上游 extract_tofu_risk.py 產生。測試資料和自訂方案清單不會打包進 SwiftRime 產品。
