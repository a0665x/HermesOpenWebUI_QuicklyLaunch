# 探測端點與信任條件

本表描述啟動器如何判斷就緒，不是上游完整 API 定義。

| 呼叫端 | 請求 | 接受條件 |
|---|---|---|
| `webapp_ready` | 原生 `/api/status` | `gateway_running` 為真；非 public 檢查 `bound_host` 為 loopback。remote 與 public 還需 `auth_required` 及非空 `auth_providers`。 |
| `openwebui_protected` | 本機舊版 `/api/config` | `features.auth` 為真且不能仍在 onboarding。無法確認時不開放；檢查歷史埠的 allow-closed 是特例。 |
| `api_ready` | `/health`、`/v1/models` | API 位址由所選拓撲推導。後者使用 Bearer 驗證，不能用首頁可達代替。 |
| `container_models` | 容器端模型清單 | 驗證 Docker 路徑；不將私人金鑰傳給任意指定的 URL。 |
| `serve_target` | 專案 socket 上的 Serve 狀態 | 精確比對主機的 443 與 `/`，辨識佔用、未知及 Funnel，不能拿第一個 proxy 當作答案。 |

使用 [維運手冊](../OPERATIONS.md) 逐段檢查。登入跳轉、Gateway 就緒、模型可列出以及手機能延續會話，分別是不同的驗收結果。
