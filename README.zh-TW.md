# Hermes QuicklyLaunch

[English](README.md) · **繁體中文** · [Archify Live 動態流程圖 ↗](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/?lang=zh-TW) · [完整指令與排錯](spec/RUNTIME.md) · [Graphify 程式關聯圖 ↗](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/graph.html) · [規格關聯圖 ↗](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/spec-graph.html)

在 Linux 上啟動原生 Hermes Webapp 或 Docker 版 Open WebUI，再選擇使用本機或透過 Tailscale 連上手機。兩套 Hermes 的版本、登入與對話紀錄彼此獨立。

## 快速開始

請使用一般帳號，先準備 Bash、Git、Python 3、[uv](https://docs.astral.sh/uv/)、curl、tar 和 setsid。只有 Open WebUI 需要 Docker。

```bash
git clone https://github.com/a0665x/HermesOpenWebUI_QuicklyLaunch.git
cd HermesOpenWebUI_QuicklyLaunch
./run.sh up
```

已有專案就直接在專案目錄執行最後一行。用 **← →** 選語言、介面和網路，按 **Enter** 確認。

| 介面 | 本機入口 | 手機端 |
| --- | --- | --- |
| Webapp · Hermes v1.0.8 | `./run.sh open` → Webapp 預設埠 `9120` | Hermes Mobile → Self-Hosted → Direct → Browser |
| Open WebUI · Hermes v0.23.6 | 先在 [Open WebUI](http://127.0.0.1:3000) 建立管理員 | Conduit → 使用 Open WebUI 帳號登入 |

## 啟動流程

**[開啟 Archify Live 動態流程圖 ↗](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/?lang=zh-TW)**

[![啟動流程：選擇介面與模型，決定是否透過 Tailscale 連線，最後檢查服務](img/startup.png)](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/?lang=zh-TW)

[流程圖原始資料](spec/startup.json) · [開發與驗收](spec/PROJECT_MAP.md)

## 終端 A：第一次啟動

在專案目錄執行 `./run.sh up`。每次先選語言，預設繁體中文。方括號標示目前選項，`q` 或 Esc 離開。確認後只記住介面與網路，下次重跑能繼續設定；不會回滾已完成的安裝或授權。設定完成後，可用 `./run.sh up --batch` 略過精靈。若不需要顏色，執行 `NO_COLOR=1 ./run.sh up`。Hermes 模型選單等外部工具可能仍以英文顯示。

1. **選介面**：原生 Webapp 搭配 Hermes Mobile，舊版 Open WebUI 搭配 Conduit。兩者各有模型、登入和記憶，不會把新版金鑰複製給舊版。
2. **選網路**：本機略過遠端設定，手機／遠端使用專案 Tailscale。第一次先看 `./run.sh plan` 也可以。本機若已有專案 VPN，精靈會問是否中斷；略過不等於撤銷既有分享。
3. **安裝及模型**：核對版本、路徑，確認安裝缺少的元件。未選模型時依提示選供應商、登入 OAuth 或輸入供應商 API Key、選模型。已有模型可按 Enter 保留。舊版首次需要可用的 `docker info`。
4. **本機登入**：原生執行 `./run.sh open`。Conduit 路線在 `http://127.0.0.1:3000` 建立第一位管理員，確認已啟用登入、限制註冊，再回終端繼續。API 和容器會自動在背景啟動。
5. **只在遠端模式**：若出現 Tailscale 網址，用瀏覽器核准專案節點，按 Enter。需要時核准 Serve / HTTPS。原生版再確認 Nous 授權、註冊回呼及 Gateway 重啟。未完成就重跑 `./run.sh up`。從另一個介面切換時，先核對畫面上的舊、新目的地再同意替換。

## 手機：用哪個登入？

手機 Tailscale 連入相同私人網路。伺服器欄只貼 `./run.sh status` 顯示的 **Project HTTPS**，例如 `https://<machine>.<tailnet>.ts.net`。不要加埠號、路徑、`#/local…` 或 `?profile=`。系統 VPN 與專案節點的網址可能不同。兩種介面共用專案網址，換轉發目的地會改變手機連到的服務。

- **Hermes Mobile**：[官方自架指南](https://hermesagent.com/docs/user-guide/mobile)。歡迎頁選 **Connect to a Self-Hosted Server → Direct → Browser → Connect**，用授權的 Nous 帳號登入，選 Agent。若只看到訂閱頁，先退回歡迎頁找自架入口。不必為自架連線訂閱 Cloud。
- **Conduit**：新增 Open WebUI 伺服器，填同一格式的 HTTPS 根網址，使用 Open WebUI 帳號。不要連 `:8642`，也不用供應商金鑰或 Nous 登入。

## 終端 B：選用，不必常駐

```bash
./run.sh plan         # 預覽設定，不啟動服務
./run.sh status       # 系統 vs 專案、HTTPS 轉發目的地
./run.sh check        # 原生：登入與 TLS；舊版：容器至 API
./run.sh logs         # 最近紀錄，分享前遮蔽私密資料
./run.sh chat         # 前景互動；另開終端可同時檢查狀態
```

精靈成功啟動後會列出模型、登入和服務管理指令，最後一行是本機或專案 HTTPS 網址。若本機要求一次性登入，執行 `./run.sh open`。最後在手機傳一則測試訊息，再重新開啟對話。健康檢查不會發送付費推論，也無法替你完成手機登入。

## 自訂 Port

第一次建舊版容器可用 `OPENWEBUI_HOST_PORT=3888 ./run.sh up --wizard`，選完語言後在介面選 Open WebUI。之後換終端不用再輸入埠號。原生版使用 `WEBAPP_PORT`，兩者分開記住。已存在的容器要換埠請先看[遷移與轉發保護](spec/RUNTIME.md#自訂-port-與跨版本切換)。

## 模型與 API

```bash
./run.sh model        # 變更所選版本的預設供應商與模型
./run.sh restart      # 等現有工作完成再重啟
./run.sh chat -m MODEL_ID  # 只切這次 CLI 對話，換成實際模型 ID
```

本機推論服務（如 Ollama）需自行先啟動；若以前景方式執行，另開終端並保持運行，再到 `model` 選該供應商。雲端模型不需要額外模型程序。若需補登，使用 `./run.sh cli auth add PROVIDER`。模型用量依供應商計費。模型供應商金鑰、API 伺服器金鑰、Nous 登入用途不同。請勿將授權連結、代碼或金鑰提交至 Git。

原生介面預設不需啟用 API。另有 OpenAI 相容客戶端才執行 `./run.sh api --native start`，以 `./run.sh api --native status` 驗證。Conduit 自動處理，手動檢查用 `./run.sh api --conduit status`。詳見[金鑰與遷移](spec/RUNTIME.md)。
