# 維運與故障分流

先確認選定版本與網路，再判斷故障在哪一段。`plan` 是意圖，`status` 是觀察，`check` 是當次測試；三者不可互相替代。

## 從本機到手機

1. 終端 A 執行 `./run.sh up` 並完成互動。有提示才到瀏覽器授權，回到原終端等候。不需要另開終端維持背景服務。
2. 終端 B 可執行 `./run.sh status`、`./run.sh check --native --local` 或 `./run.sh check --conduit --local`。比對所選版本與實際 listener；舊版還要查容器內的模型清單。
3. 本機正常才檢查遠端。用 `./run.sh tailscale-status` 分辨節點，對選定介面執行帶 `--tailscale` 的 `check`。核對 Project HTTPS 的主機、根路徑、代理目標、登入與 DNS；不開 Funnel。手機只用 HTTPS 根網址。
4. `./run.sh logs` 與 `./run.sh docker-logs` 僅在本機看需要的片段，對外分享前移除憑證、授權連結、私人主機與訊息內容。

## 異常處理

| 現象 | 先查什麼 | 避免 |
|---|---|---|
| 本機能開、遠端失敗 | `webapp_ready` 的登入條件、public URL、專案節點 DNS 與 Serve 目標 | 把系統節點當成專案節點、關閉登入或直接開公網 |
| 切回新版仍要求管理員 | `guard_saved_routes` 可能發現舊埠仍在監聽。先在本機完成管理員設定，或確認不用後停止舊容器 | 刪除埠歷史以繞過檢查 |
| API 失敗 | `./run.sh api --conduit status`、Docker bridge、容器到主機的可達性及金鑰是否一致 | 將 API 綁到所有介面，或把金鑰貼進命令列 |
| 正在使用中，無法重啟 | 保留會話，等背景工作結束，確認維護窗口 | 強制停止 Gateway |

## 回復與資料保護

切換前記錄原 UI、代理目標及資料卷，備份所選 Hermes home 和舊版 volume，備份不放 Git。需要中斷遠端時確認共享 VPN 的影響再執行 `./run.sh tailscale-stop`。依 [操作手冊](RUNTIME.md) 在本機驗證原組合，再透過精靈確認轉發。回復程式版本不會自動回復設定、資料庫或裝置授權；此處沒有宣稱已演練過資料還原。
