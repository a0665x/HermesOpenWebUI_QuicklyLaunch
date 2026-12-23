# Hermes QuicklyLaunch

在 Linux 上用 `./run.sh up` 選擇 **Hermes Mobile** 或 **Conduit**，再決定只用本機或開啟私人 HTTPS。兩套 Hermes 分開安裝，不用降級現有主機。

[繁體中文操作指南](README.zh-TW.md) · [English](README.en.md) · [自訂 Port、指令與故障排除](spec/RUNTIME.md) · [開發](spec/PROJECT_MAP.md)

```bash
git clone https://github.com/a0665x/HermesOpenWebUI_QuicklyLaunch.git
cd HermesOpenWebUI_QuicklyLaunch
./run.sh up
```

已有專案就直接在目錄內執行最後一行。需要 Bash、Git、Python 3、[uv](https://docs.astral.sh/uv/)、curl、tar、setsid；只有 Conduit 需要 Docker。請使用一般帳號。

| 介面 | 本機入口 | 手機端 |
|---|---|---|
| 1 · Hermes v1.0.8 | `./run.sh open`，Webapp `:9120` | Hermes Mobile → **Connect to a Self-Hosted Server** → Direct → Browser |
| 2 · Hermes v0.23.6 | Open WebUI `http://127.0.0.1:3000` | Conduit → Open WebUI 帳號；先在本機建立管理員 |

![啟動決策圖：選介面、模型與網路，完成登入並驗證](img/startup.png)

[Archify 互動圖](spec/startup.html)（下載後用瀏覽器開啟） · [圖檔原始資料](spec/startup.json)

**手機只填 `./run.sh status` 的 Project HTTPS 根網址**，不加埠號、`#/local…` 或 `?profile=`。不要把授權連結、代碼或金鑰放進 Git。自架連線不須購買 Nous Cloud；模型用量依供應商計費。

```bash
./run.sh plan           # 只看設定，不啟動
./run.sh up --batch     # 沿用精靈選擇
./run.sh model          # 選供應商、登入、切換模型；已在跑請再 restart
./run.sh check          # 驗證所選路線
./run.sh help           # 完整命令
```
