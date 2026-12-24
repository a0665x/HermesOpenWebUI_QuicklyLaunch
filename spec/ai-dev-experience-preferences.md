# 本專案協作偏好

下列偏好來自 2026-12-23 至 2026-12-24 使用者對此啟動器的明確要求，不套用至其他專案。

| ID／狀態 | 觸發與偏好 | 如何確認 |
|---|---|---|
| P01 · active | 調整啟動流程時讓 `./run.sh up` 先選繁中或英文。用左右鍵與顏色標示選擇，選項名稱直接說明動作，避免重複按鍵教學。成功時列出指令表，最後提供可開啟的網址。自動化保留批次入口 | 核對 [UI](UI.md)、`tests/test_wizard.sh` 及 `plan` 提示 |
| P02 · active | 首頁維持簡短、英文為主，頂端連到繁中；兩種語言的 Archify 圖均可點到對應的 GitHub Pages Live 動態圖，細節留在操作手冊 | 比對 [README](../README.md)、流程圖與 [操作手冊](RUNTIME.md) 的路線 |
| P03 · active | 切換版本時保留自訂埠，避免新終端忘記舊入口 | [D2 設計理由](references/decisions.md)；執行 `tests/test_ui_modes.sh` 的非預設埠案例 |
| P04 · active | 建立 Graphify 時一起維護原 `spec/` 文本，避免只有圖沒有接手說明 | 檢查 [專案地圖](PROJECT_MAP.md) 連結與 [Graphify](GRAPHIFY.md) 的文件覆蓋 |
| P05 · active | README 同時提供 Archify Live、Graphify 全圖與規格圖，公開可重建腳本與規格，不上傳整個本機索引 | 驗證兩張 Pages 快照的搜尋、來源連結及乾淨 checkout 的重建；排除本機路徑與私密資料 |
