# Graphify：索引與視圖維護

在倉庫根目錄操作。`graphify-out/graph.json` 是本機唯一查詢索引；`graph.html` 看全圖，`spec-graph.html` 從規格追到程式與測試，`GRAPH_REPORT.md` 看群集。本機 `graphify-out/` 不放 Git，也不是常駐服務。公開的是兩張可互動的 HTML 快照。Archify 的 `docs/startup.*.html` 是另一種用途的啟動流程圖。

## 先判斷能否信任

```bash
python3 spec/scripts/graph.py status
graphify explain 'guard_saved_routes'
graphify query 'remember_port' --depth 1 --budget 1000
graphify section 'spec/RUNTIME.md::自訂 Port 與跨版本切換' --max-chars 1200
```

`fresh` 代表本次範圍與指紋相符，不是部署保證。`missing`、`stale`、`unknown` 或未完成的階段都應先看待辦，未更新前請直接核對原始檔。EXTRACTED 是擷取證據，INFERRED 是推論。相鄰不等於已執行、已授權或已通過測試。

## 重建與增量維護

首次安裝用 `uv tool install --python 3.10 graphifyy==0.9.110`，已有安裝先核對版本。首次建置從 unpkg 下載並驗證 vis-network，之後可用本機快取。請勿直接執行圖譜資料夾內記錄的解譯器。

```bash
G="$(uv tool dir)/graphifyy/bin/python"
"$G" -B spec/scripts/graph.py scan
"$G" -B spec/scripts/graph.py build
python3 spec/scripts/graph.py status
```

1. `scan` 從原工作樹偵測程式、測試及 Markdown；比對內容而非只看提交或 mtime。排除第三方 checkout、執行資料、秘密、圖片和生成物。未涵蓋的新格式先評估再調整，不能靜默當作已處理。
2. **文件語意**：新 checkout 若 Markdown 指紋符合 `spec/graph-seed.json`，`build` 自動讀取審閱過的相對路徑資料，無須模型。若有文件變動或缺少種子，以 `/project-spec-graph-onboarding` 配合 Graphify 的 `references/extraction-spec.md` 完整閱讀 `graphify-out/pending.json` 列出的文件。將語意片段寫入 `graphify-out/incoming.json`，含 `nodes`、`edges`、`hyperedges`、`coverage`（絕對檔名對實際行數），使用原始檔路徑與唯一 ID。若分批，先合併並核對所有待處理檔；來源改動時重跑 scan。不要填造語意或用標題替代決策與關係。此步由代理執行，腳本不外送文本。
3. `build` 合併已核對的片段和未變更內容，重抽程式結構，產生章節及明確引用，輸出兩個視圖和清單。只改程式時不需要提交新的 Markdown 片段。刪檔或節點數減少須先審核，再用 `build --allow-shrink`。不要把單獨 `graphify update .` 視為完整語意更新。
4. 檢查 `state.json`、`manifest.json`、兩個 HTML 和上述查詢。失敗時保留前版，排除原因後重新 scan 與 build。以 [測試手冊](TESTING.md) 驗證來源。再執行 `python3 -B tests/test_graph.py`。

來源軟連結與未授權的外部資料不屬於預設範圍。此處不啟用上傳、監控、Git hook 或外部模型後端。

## GitHub Pages 快照

[Code Graph](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/graph.html) 顯示程式、測試和文件。[Spec Graph](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/spec-graph.html) 只顯示文件、概念及相鄰節點。兩圖來自同一份索引。搜尋 `guard_saved_routes` 後按 Enter，點選來源回到快照對應的 GitHub 版本，或選擇相鄰節點追查規格。這不是即時監控。

1. 依上節完成重建，審核並逐一暫存要發布的來源。執行 `python3 spec/scripts/graph.py seed`，檢視 `spec/graph-seed.json` 的相對路徑、語意、文件指紋與來源行號，和來源一起提交。不要提交 `graphify-out/`。
2. 在乾淨工作樹執行 `python3 spec/scripts/graph.py pages`。只產生 `docs/graph.html` 與 `docs/spec-graph.html`，將來源連結固定至目前提交。此指令不連 GitHub，也不會部署。原本的本機視圖仍可離線開啟。
3. 檢查兩張快照沒有金鑰、私人網址或本機路徑。以 `python3 -m http.server 8000 --bind 127.0.0.1 --directory docs` 驗證搜尋與來源連結。單獨提交兩張快照，再將兩次提交一起推到 `main`；Pages 從 `/docs` 發布。從 README 開圖驗證，確認頁面顯示的版本是來源提交。
