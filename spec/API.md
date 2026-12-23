# 模型 API 與 Gateway

啟動器不是獨立的 API 伺服器。`api.sh` 選擇所屬 Gateway 的綁定位址、讀取本機金鑰並驗證模型清單。手機使用 UI 的 HTTPS 根網址，不直接連 8642。

## 從哪裡連線

- 原生：`api_address` 使用 `127.0.0.1:8642`。需另用 API 時，先在主機執行 `./run.sh api --native status`。
- 舊版：`docker_api_host` 取得私人 Docker bridge IPv4，拒絕未指定位址與 loopback。`./run.sh api --conduit status` 檢查主機端，還須以 `container_models` 檢查容器路徑。

## 讀取與變更的差別

`api_command` 的 `status` 不建立憑證。`prepare_api` 會持久化所選 Gateway 的主機和埠；`load_api_key` 在建立模式下才補入缺少的金鑰，重複或格式錯誤時中止。`start_api` 發現服務未就緒或收到 restart 時會重啟共用 Gateway，先確認此版本沒有進行中的會話。

`api_ready` 先讀 `/health`，再以 Bearer 呼叫 `/v1/models`，要求 JSON 的 `data` 為陣列。這不保證特定模型能完成推論。請分開核對模型供應商登入、Gateway 本機金鑰與 UI 登入，切勿將其中一種憑證用作另一種。

詳見[探測協定](references/protocol-details.md)、[維運分流](OPERATIONS.md)與[測試邊界](TESTING.md)。
