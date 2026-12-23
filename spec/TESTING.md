# 測試與驗收

在專案根目錄執行。先確認預期會改變的行為，再確認不能改變的狀態。

```bash
./run.sh plan --native --local
./run.sh plan --conduit --tailscale
./run.sh test
uvx --from shellcheck-py shellcheck -x -S warning run.sh healthcheck.sh tests/*.sh
git diff --check
```

## 隔離回歸

| 風險 | 可觀察結果 | 單獨執行 |
|---|---|---|
| 選單寫入錯誤 | 四種組合的計畫可預覽；取消不覆蓋偏好，不執行設定中的指令 | `bash tests/test_wizard.sh` |
| 版本切換後恢復不安全轉發 | 舊版使用 3888，之後換成 3988 或未再次指定時，`guard_saved_routes` 在 VPN 恢復前攔截未初始化服務；離線保存狀態也要測 | `bash tests/test_ui_modes.sh` |
| 同機兩個節點被混淆 | `status` 分列系統與專案，失敗或 Funnel 不得報成未設定 | `bash tests/test_status_dual_tailscale.sh` |
| daemon 初始化被當成登出 | 短暫 NoState 後恢復就緒，不要求重新登入 | `bash tests/test_tailscale_transient_nostate.sh` |

## 整合測試邊界

上述腳本使用替身，通過不表示實體手機已連上。實機測試必須隔離 HOME、HERMES_HOME、CLASSIC_HOME、TS_ROOT、QUICK_STATE、容器、volume 與埠。先確認未佔用並記錄哪些資源由本次建立；只清理這些資源。

手機驗收要在同一私人網路中登入自架入口、選 Agent、送出可辨識訊息，關閉並重連後確認同一對話可續接。只看到 OAuth 跳轉不能算通過。另見[維運](OPERATIONS.md)。

## 文件與索引驗收

依[圖譜維護](GRAPHIFY.md)核對變更檔、相對連結、語意覆蓋與來源行號。以 `guard_saved_routes` 和「自訂 Port 與跨版本切換」各查一次；在副本修改 Markdown 不更新語意時應顯示待處理，不能僅靠 AST 或重新匯出視圖消除警告。
