# 開發與驗收

- `run.sh`：解析旗標、安裝、Gateway、Docker、專案 VPN 與指令派送。
- `settings.sh`：設定優先序、版本隔離、共用探測。`wizard.sh`：問答、狀態續接與手機提示。`api.sh`：API 綁定、私密金鑰與模型驗證。
- `healthcheck.sh`：從主機與容器檢查，預設不修復 DNS。`tests/`：隔離 HOME 和測試替身，不操作真實服務。
- `spec/startup.json` → Archify 互動圖 `spec/startup.html` → README 預覽 `img/startup.png`。修改決策分支時，同步更新圖、指令說明與測試。

```bash
./run.sh plan --native --local
./run.sh plan --conduit --tailscale
./run.sh test
uvx --from shellcheck-py shellcheck -x -S warning run.sh healthcheck.sh tests/*.sh
git diff --check
```

## 更新流程圖

使用 [Archify 3.4](https://github.com/tt-a1i/archify) 與 Chrome，在專案根目錄修改 `spec/startup.json` 後執行下列命令。`A` 指向已安裝的技能目錄。PNG 使用此機的 `workflow-png.py` 輔助匯出；其他環境可用 Archify Viewer 的圖片匯出功能，另存深色 PNG。產生的 HTML 請勿手改。

```bash
A="${HERMES_HOME:-$HOME/.hermes}/skills/creative/archify"
D=$(mktemp -d)
mkdir "$D/spec" && cp spec/startup.json "$D/spec/"
(
  cd "$D" || exit 1
  export TMPDIR="$D" ARCHIFY_UPDATE_CHECK_DISABLED=1
  node "$A/bin/archify.mjs" finalize workflow spec/startup.json spec/startup.html --quality showcase --out-dir review --json
) && cp "$D/spec/startup.html" spec/startup.html
# 若已安裝 PNG 輔助腳本：
TMPDIR="$D" python3 "$A/scripts/workflow-png.py" spec/startup.html "$D/startup.png" && cp "$D/startup.png" img/startup.png
```

整合測試另用隔離版本目錄、設定目錄與專用 Docker 名稱 / 資料卷；不要在使用中的 Gateway 做破壞性切換。確認登入可重跑、取消不換路由、舊版管理員建立前拒絕分享、API 能從容器驗證、手機重連後可延續對話。發布前檢查差異，不提交 `.env`、裝置碼、私人網址、服務紀錄或上游 checkout。
