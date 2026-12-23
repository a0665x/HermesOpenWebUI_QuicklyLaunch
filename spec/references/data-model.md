# 本機狀態與寫入責任

狀態屬於執行環境，不是可複製到倉庫的範例資料。路徑以下列預設為準，實際選擇見 [操作手冊](../RUNTIME.md)。

| 資料 | 寫入與讀取 | 失敗時的處置 |
|---|---|---|
| `runtime/selection`（`QUICK_STATE`） | `save_selection` 記錄介面 `native` 或 `openwebui`、網路 `0` 或 `1`；`settings.sh` 只解析兩欄，不當程式執行 | 不合法時先留存原檔，檢查格式；選擇不是服務成功證明 |
| `TS_ROOT/quicklaunch-*.ports` | `remember_port` 鎖定、去重並替換檔案；`read_ports` 驗證每行十進位埠。首行優先、後續行提供歷史 | 先比對既有轉發與實際服務，再處理格式錯誤 |
| Tailscale 狀態與 socket | 專案 daemon 持有登入與轉發狀態；系統節點有獨立管理者 | 離線不等於空設定，不複製裝置身分 |
| 所選 Hermes home | 模型、登入及 API 設定隨版本隔離，`load_api_key` 只處理所選環境 | 禁止把真實 `.env` 送進文件、圖譜或 Git |
| Open WebUI volume | 容器重建可沿用同名卷，持久化資料獨立於容器生命週期 | 先核對名稱、備份及管理員狀態；不以 volume 存在推斷容器存在 |

指令列旗標的優先序不同於埠設定；參閱 [架構邊界](../ARCHITECTURE.md)。
