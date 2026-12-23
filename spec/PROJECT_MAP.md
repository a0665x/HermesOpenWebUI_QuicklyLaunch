# 開發與驗收

- `run.sh`：解析旗標、安裝、Gateway、Docker、專案 VPN 與指令派送。
- `settings.sh`：設定優先序、版本隔離、共用探測。`wizard.sh`：問答、狀態續接與手機提示。`api.sh`：API 綁定、私密金鑰與模型驗證。
- `healthcheck.sh`：從主機與容器檢查，預設不修復 DNS。`tests/`：隔離 HOME 和測試替身，不操作真實服務。
- `spec/startup*.json` → Archify 互動圖 `docs/startup.*.html` → README 預覽 `img/startup*.png`。修改決策分支時，同步更新圖、指令說明與測試。

```bash
./run.sh plan --native --local
./run.sh plan --conduit --tailscale
./run.sh test
uvx --from shellcheck-py shellcheck -x -S warning run.sh healthcheck.sh tests/*.sh
git diff --check
```

## 更新流程圖

[英文首頁](../README.md)和[英文詳解](../README.en.md)使用 `img/startup.en.png`，[繁體中文](../README.zh-TW.md)使用 `img/startup.png`。點圖開啟 GitHub Pages 的 `?lang=en` 或 `?lang=zh-TW`。Pages 來源為 `main` 的 `/docs`，只放公開圖檔與入口，不放執行資料。`docs/index.html` 預設啟用 Live，尊重減少動態效果與本次瀏覽的暫停選擇。

同步修改 `spec/startup.en.json` 和 `spec/startup.json`（繁中），維持相同節點與分支。原始碼有變動時更新 `meta.repository.revision` 與行號。使用 [Archify 3.4](https://github.com/tt-a1i/archify)、Chrome 和 `workflow-png.py`，在專案根目錄執行。不要手改產生的 HTML。

```bash
(
  set -eu
  A="${HERMES_HOME:-$HOME/.hermes}/skills/creative/archify"
  R="$PWD"
  D=$(mktemp -d)
  mkdir "$D/spec" "$D/docs" "$D/img"
  cp spec/startup*.json "$D/spec/"
  cd "$D"
  for lang in en zh-TW; do
    stem=startup
    if [ "$lang" = en ]; then stem=startup.en; fi
    html="docs/startup.$lang.html"
    node "$A/bin/archify.mjs" finalize workflow "spec/$stem.json" "$html" --repo-root "$R" --quality showcase --out-dir "review-$lang" --json
    TMPDIR="${TMPDIR:-$D}" python3 "$A/scripts/workflow-png.py" "$html" "img/$stem.png"
  done
  cp docs/startup.*.html "$R/docs/"
  cp img/startup*.png "$R/img/"
)
```

用 `python3 -m http.server 8000 --bind 127.0.0.1 --directory docs` 預覽。確認兩種語言可切換、動態線條會移動且能暫停，並從兩版 README 點圖驗證正式網址。若更新 Archify，另確認 `#btn-motion` 和 `aria-pressed` 仍可用。

整合測試另用隔離版本目錄、設定目錄與專用 Docker 名稱 / 資料卷；不要在使用中的 Gateway 做破壞性切換。確認登入可重跑、取消不換路由、舊版管理員建立前拒絕分享、API 能從容器驗證、手機重連後可延續對話。發布前檢查差異，不提交 `.env`、裝置碼、私人網址、服務紀錄或上游 checkout。
