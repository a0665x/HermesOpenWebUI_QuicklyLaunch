# 終端精靈與手機入口

這是啟動器的操作流程，不是 Hermes Webapp 前端原始碼。初次使用可搭配 [繁中互動流程圖](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/?lang=zh-TW)或[英文版](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/?lang=en)。

## 選擇與取消

在互動終端執行 `./run.sh up`。`choose_mode` 每次先選繁體中文（預設）或 English，再選原生或舊版、本機或私人網路。`pick_pair` 用左右方向鍵切換，Enter 確認方括號內的選項。`show_plan` 摘要列出介面、版本與網路。未確認前按 `q` 或 Esc 離開，不應改寫選擇。`save_selection` 完成後，後續安裝或授權仍可能失敗；用 `status` 查現況，再用 `check` 驗證。

## 對應畫面

- **原生**：本機使用 `./run.sh open`。遠端由 `configure_mobile` 引導瀏覽器授權，手機選 Connect to a Self-Hosted Server → Direct → Browser，登入後選 Agent。
- **舊版**：先在本機 Open WebUI 建立管理員，確認已啟用登入，才把入口交給 Conduit。不要把首次管理員建立畫面當成可分享的登入頁。
- **切換**：`ensure_tailscale_serve` 針對原代理進行確認。覆蓋根路徑會改變手機看到的服務，並非資料搬移。手機只填 Project HTTPS 根網址。

## 語言、顏色與結尾

語言只用於本次啟動器問答，保留兩欄模式檔。選框直接提示方向，不重複按鍵說明。只保留選項差異與重要影響。確認預設為取消、沿用或否。終端支援 CSI 和 SS3 方向鍵。非終端的 `--wizard` 仍相容既有逐行輸入。模型選單由 Hermes CLI 控制。終端自動上色，重導向預設純文字，`NO_COLOR=1` 可停用顏色。

成功時 `next_steps` 依模式顯示 `command_table` 和連線說明。最後一行只放實際本機根網址或驗證轉發後的專案 HTTPS 根網址。原生一次性連結由 `./run.sh open` 另行取得。失敗、取消不印成功表。批次不顯示問答和表格。以 `tests/test_ui_modes.sh` 核對四條路徑、登入提示、網址及自訂埠。

授權過程留在終端 A。想看狀態才開終端 B；變更提示文字後跑 `tests/test_wizard.sh` 並比對 [繁中指南](../README.zh-TW.md)。
