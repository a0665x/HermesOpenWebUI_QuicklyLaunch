# 終端精靈與手機入口

這是啟動器的操作流程，不是 Hermes Webapp 前端原始碼。初次使用可搭配 [繁中互動流程圖](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/?lang=zh-TW)或[英文版](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/?lang=en)。

## 選擇與取消

在互動終端執行 `./run.sh up`。`choose_mode` 先選原生或舊版，再選本機或私人網路；`show_plan` 顯示實際版本與入口。未確認前輸入 `q` 離開，不應改寫選擇。`save_selection` 完成後，後續安裝或授權仍可能失敗；用 `status` 查現況，再用 `check` 驗證。

## 對應畫面

- **原生**：本機使用 `./run.sh open`。遠端由 `configure_mobile` 引導瀏覽器授權，手機選 Connect to a Self-Hosted Server → Direct → Browser，登入後選 Agent。
- **舊版**：先在本機 Open WebUI 建立管理員，確認已啟用登入，才把入口交給 Conduit。不要把首次管理員建立畫面當成可分享的登入頁。
- **切換**：`ensure_tailscale_serve` 針對原代理進行確認。覆蓋根路徑會改變手機看到的服務，並非資料搬移。手機只填 Project HTTPS 根網址。

授權過程留在終端 A。想看狀態才開終端 B；變更提示文字後跑 `tests/test_wizard.sh` 並比對 [繁中指南](../README.zh-TW.md)。
