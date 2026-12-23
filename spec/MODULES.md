# 模組與修改入口

從使用者操作找負責的函式，再沿著引用找到讀寫狀態的一方。下列檔案都相對於倉庫根目錄。

| 變更 | 主要入口 | 邊界與對應測試 |
|---|---|---|
| 啟動順序 | `run.sh` 的 `start_stack` | 先 `start_hermes`，舊版再 `ensure_openwebui`。遠端才 `start_node`、必要時 `configure_mobile`，最後 `ensure_tailscale_serve`。見 `tests/test_ui_modes.sh`。 |
| 問答與取消 | `wizard.sh` 的 `choose_mode`、`wizard_prepare`、`save_selection`、`next_steps` | `settings.sh` 在推導版本路徑前選模式。`tests/test_wizard.sh` 區分預覽、取消與實際寫入。 |
| 容器與埠 | `run.sh` 的 `guard_openwebui_launch`、`remember_port`、`rebuild_openwebui_container` | `settings.sh` 的 `read_ports` 與 `validate_port` 讀回記錄。不要以同名 volume 推斷容器存在。 |
| VPN 與轉發 | `run.sh` 的 `guard_saved_routes`、`get_settled_ts_status_json`、`ensure_tailscale_serve` | `settings.sh` 的 `serve_target` 取得目標，`openwebui_port_private` 檢查曝露。`tests/test_tailscale_transient_nostate.sh` 檢查暫態，`tests/test_status_dual_tailscale.sh` 區分節點。 |
| API | `api.sh` 的 `api_address`、`load_api_key`、`api_ready` | `settings.sh` 的 `container_models` 從容器側檢查。不要用上游模型登入取代本機 API 驗證。 |
| 健康檢查 | `healthcheck.sh` 的 `check_webapp`、`check_openwebui`、`check_tailscale` | 入口回應和服務就緒是兩種證據。檢查不應依賴外部 OAuth 頁能完整下載。 |

## 修改邊界

`run.sh` 是使用者入口，其他腳本不是互相獨立的服務。版本路徑、埠號和 `HERMES_UI` 需一致；新增旗標同步檢查用法說明、[操作手冊](RUNTIME.md) 和 [測試](TESTING.md)。更新互動分支時沿用 [Archify 流程](PROJECT_MAP.md#更新流程圖)。知識圖譜的 `spec/scripts/graph.py` 僅供開發，不加入啟動路徑。
