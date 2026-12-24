# 專案交接

## 2026-12-24｜啟動精靈

`./run.sh up` 以左右鍵選語言、介面、網路和確認動作。精簡說明並以方括號標示選取項，成功後依模式列出指令表，最後顯示本機或專案 HTTPS 網址。語言只在本次有效，原有模式檔和批次入口不變。見[介面與驗收](UI.md)。本次以隔離替身驗證，未切換正式服務。

## 2026-12-23｜雙語 README 與 Archify Live

- `bd9537c`：英文首頁頂端切換繁中。各版點圖開啟 [英文](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/?lang=en) 或 [繁中](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/?lang=zh-TW) 動態圖。Pages 發布 `main` 的 `/docs`；改圖請看 [專案地圖](PROJECT_MAP.md)。
- [部署成功](https://github.com/a0665x/HermesOpenWebUI_QuicklyLaunch/actions/runs/51274047062)。Chrome 實測三份 README 的圖片連結、雙語動態線條、暫停、恢復、切換語言和減少動態效果。`./run.sh test` 四組隔離回歸與 ShellCheck warning 通過，未更改正式服務或 VPN。

## 2026-12-23｜補齊開發文件與 Graphify 導航

- 基線：`main` 的 `49b8c18`，啟動器已區分原生、Conduit 及共用轉發的保護條件。本批重點為文件、圖譜和可重複驗證的維護入口，沒有變更服務啟動邏輯。
- 本批實測：`./run.sh test` 的四組隔離回歸通過；`./run.sh plan --native --local` 與 `./run.sh plan --conduit --tailscale` 分別顯示原生 Webapp 和舊版 Docker 路徑。ShellCheck warning 層級通過。測試邊界見 [TESTING.md](TESTING.md)。
- 接手時：先 `git status -sb`、`git log -3 --oneline` 和 `python3 spec/scripts/graph.py status`。讀 [專案地圖](PROJECT_MAP.md) 的任務列。圖譜建置結果與兩個視圖的指紋請查 `graphify-out/state.json`，不要從本行時間推論新鮮度。
- 待實機驗證：手機登入、選 Agent、斷線後續接對話。這批未切換正式 VPN、重啟 Gateway 或重新部署。需要驗收時依 [維運](OPERATIONS.md) 和 [操作手冊](RUNTIME.md) 分層測試。

## 先前工作線索

`18275ca` 處理暫態 NoState；`3a21cac` 區分系統與專案節點；`49b8c18` 加入雙介面精靈與埠歷史保護。用 `git show --stat <commit>` 追查差異；更早的驗收不代表目前主機狀態。

## Graphify 公開快照

[圖譜維護](GRAPHIFY.md)說明如何重建查詢索引與發布兩張圖。GitHub Pages 是指定提交的快照，節點連結指向該版來源；本機修改後仍須執行 `python3 spec/scripts/graph.py status`。
