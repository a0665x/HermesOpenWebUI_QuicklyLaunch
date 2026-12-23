# 操作手冊

## 如何選模式

`./run.sh 指令 [--native|--conduit] [--local|--tailscale] [參數]`。優先順序：當次旗標 → 已匯出的 `HERMES_UI=native|openwebui`、`TS_ENABLED=0|1` → `runtime/selection` → 原生、本機（已有專案 socket 時預選遠端）。不讀取專案 `.env`。只有精靈確認後會寫入選擇，並不表示啟動成功。`plan` 看意圖，`status` 看現況，`check` 驗證連線。

| 指令 | 操作 |
|---|---|
| `up` / `up --wizard` | 終端問答 / 強制問答。接受安裝後在目前終端完成模型與瀏覽器授權。 |
| `up --batch` / `start` / `local` | 無精靈、沿用選擇 / 直接啟動 / 本次略過 VPN。帶模式旗標時要問答請加 `--wizard`。 |
| `install`（別名 `setup`、`bootstrap`） / `doctor` | 安裝所選版本及依賴 / 檢查環境。`cli setup` 才是上游設定精靈。 |
| `open` / `login` / `connect` | 本機入口 / Nous 裝置授權 / 已授權後註冊或沿用原生 HTTPS。 |
| `model` / `chat` / `cli …` | 互動選模型 / 前景對話 / 直接呼叫對應版本。`cli config get model.default` 查看預設。 |
| `api start` / `api restart` / `api status` | 啟用、重載、驗證 API。Gateway 也服務 UI，停用整個程序用 `hermes-stop`。 |
| `status` / `check` / `logs` | 查看服務與轉發 / 執行 `healthcheck.sh` / 最近日誌。 |
| `restart` / `stop`（`down`） | 重啟或停止選定服務。遠端模式停止時也停共用專案節點；只停舊服務可用 `stop --conduit --local`。 |
| `hermes-start` / `hermes-stop` / `hermes-restart` | 只操作所選 Gateway，舊版包含其 API。 |
| `tailscale-start` / `tailscale-status` / `tailscale-stop` | 啟用專案節點及轉發、查節點、斷開專案 VPN。Serve 設定會保留，下次節點上線可恢復。 |
| `install-openwebui` / `docker-start` / `docker-restart` / `docker-stop` / `docker-logs` | 舊版安裝、啟動或重啟含 API 的本機服務、僅停容器、查容器紀錄。 |
| `update` / `rebuild` | 重裝固定 ref、重啟；後者在 Conduit 模式重建容器，保留同名資料卷。不是自動升到最新版本。 |
| `install-autostart` / `install-cli` | 寫入桌面登入啟動器（記住當下模式，使用 `up --batch`） / 安裝原生 CLI 連結。 |
| `up-ngrok --conduit`（`start-ngrok`） | 選用的公開隧道，需自備 ngrok；前景佔用終端。不要用於公司或私人操作。 |
| `test` / `help` | 語法與回歸測試 / 快速索引。 |

## 自訂 Port 與跨版本切換

```bash
# 新建舊版容器：只需在首次啟動指定埠
OPENWEBUI_HOST_PORT=3888 ./run.sh start --conduit --local
./run.sh open --conduit       # 新終端也會顯示 http://127.0.0.1:3888
./run.sh check --conduit --local
# 只預覽，不會改寫記錄
WEBAPP_PORT=9220 ./run.sh plan --native
```

已存在的容器不會自動換埠。先備份、確認 volume 並中斷指向舊版的專案 VPN，再用 `OPENWEBUI_HOST_PORT=3888 ./run.sh rebuild --conduit --local`。確認本機管理員已設定，再由 `./run.sh up` 恢復手機入口。手機始終使用 HTTPS 根網址，不加本機 Port。

兩版各自保留埠號。優先序是明確環境變數 → 上次記錄 → 內建值。可用範圍 1–65535，仍須確認埠未被佔用且有權限綁定。記錄位於專案節點的 `TS_ROOT`（預設 `~/.local/tailscale`）下的 `quicklaunch-native.ports` 與 `quicklaunch-openwebui.ports`，第一行為偏好埠，其餘為過去使用的埠。只存十進位埠號，不存憑證。即使不開 VPN，建立或啟動舊版容器前仍須登記埠號，以免中途失敗後遺漏轉發。不要在仍有舊路由時清除記錄或更換 `TS_ROOT`。

若 VPN 已停、無法讀取路由，重新連線前會檢查舊版歷史埠與預設 `3000`。有未建立管理員、未開登入、逾時或無法確認的服務時，先停下來處理。已開機且能檢查路由時，略過未轉發的埠。升級前就已存在、未加入記錄的自訂舊埠，請先用原 `OPENWEBUI_HOST_PORT` 啟動本機舊版並完成管理員設定，再開遠端。

## 無精靈部署

以下範例的旗標只套用一行；不要在重啟或排程時漏掉。全新安裝仍需由本人完成模型及帳號授權。

```bash
# 1. 原生 + 手機
./run.sh install --native --tailscale
./run.sh model --native
./run.sh local --native
./run.sh login --native
./run.sh connect --native --tailscale  # 若要求核准節點，核准後重跑此行
./run.sh check --native --tailscale

# 2. 舊版 + Conduit（另一條路線，不必接著執行）
./run.sh install --conduit --tailscale
./run.sh model --conduit
./run.sh up --conduit --local
# 在本機建立 Open WebUI 管理員及檢查註冊政策
./run.sh up --conduit --tailscale
./run.sh check --conduit --tailscale
```

## API 與舊版遷移

- `./run.sh api --native start` 選用 `http://127.0.0.1:8642/v1`。舊版自動啟動 `http://host.docker.internal:8642/v1`，主機端綁 Docker bridge IPv4。兩者啟用時都會透過 Hermes 儲存位址與埠、視需要產生 `API_SERVER_KEY`；後續重啟仍可能啟用。勿對外轉發 API。
- `api status` 不建立金鑰，以該版本 `.env` 的 Bearer 金鑰查 `/v1/models`。這是操作主機的權限，不是供應商 API Key。其他 OpenAI 相容客戶端如需連入，請從所選 Hermes 家目錄的 `.env` 在本機安全設定，不要貼進聊天。不要把示範用空 key 複製進去。
- 遷移前備份 `~/.hermes`、`~/.hermes-conduit` 及 Docker volume。舊容器沿用原金鑰、綁定位址與資料庫；遇到不符，先檢查掛載及帳號，再執行 `./run.sh rebuild --conduit --local`。若模型沒出現，核對 Open WebUI 管理員的 Connections；資料庫設定可能優先於環境值。
- 只換前端不會同步對話或關閉另一版。兩種版本共用一個專案 HTTPS 根路由；精靈僅針對已知的兩個目的地詢問切換。自動化切換前先看 `status`，逐次提供原目的地，如 `TS_REPLACE_PROXY=http://127.0.0.1:3000 ./run.sh up --native --tailscale`。請勿盲目覆蓋其他服務。

## 失敗後從哪裡繼續

| 現象 | 處理 |
|---|---|
| 缺少 CLI、模型或 Docker | `doctor` → `up`；舊版確認 `docker info` 成功。兩版各自跑 `model`。 |
| `NeedsLogin` 或等待核准（退出碼 2） | 核准終端顯示的專案節點，重跑 `up`。系統 `sudo tailscale up` 不是必要步驟；Snap 不要再加 `--socket`。 |
| `Local only` / `not logged into Nous Portal` | 原生版 `login --native` → `connect --native --tailscale`。`open` 不是 OAuth。 |
| Serve / HTTPS 未核准 | 核准 Tailscale HTTPS 後重跑；不要開 Funnel。Gateway 有工作時等它結束，不強制中斷。 |
| 主機無法解析網域 | 系統節點的 DNS 與專案 socket 不同。先從手機同一 tailnet 測試；`check` 仍會如實回報主機解析失敗。 |
| 舊轉發仍指向 Open WebUI | 先確認有主機端終端可用。`./run.sh tailscale-stop` 會讓手機離線，再執行 `./run.sh up --conduit --local`，本機完成管理員與登入設定後才重跑 `./run.sh up` 選遠端。 |
| 切回原生時仍被要求建立舊版管理員 | 兩版共用同一個專案 VPN，重新上線可能先還原舊路由。先在主機完成 Open WebUI 管理員設定，或 `./run.sh docker-stop` 停止不用的舊容器，再重跑精靈。 |
| `Funnel` 或無法判斷路由 | 先停用專案分享並查明現有 443 用途，不要強制替換；系統節點可能有另一套服務。 |
| 舊版 `401` / 模型空白 | `api --conduit status` → `check --conduit --local` → 核對上段連線及舊容器設定。 |
