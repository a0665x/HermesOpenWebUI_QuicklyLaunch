# shellcheck shell=bash
# Read prompts on stdin, not /dev/tty: batch jobs must never wait for input.
ask() {
  printf '%s ' "$1" >&2
  IFS= read -r REPLY || { echo '輸入已結束，未繼續。' >&2; exit 2; }
  if [[ $REPLY == q ]]; then exit 0; fi
}
confirm() {
  ask "$1 [y/N]"
  [[ $REPLY == [yY] || $REPLY == yes ]]
}
choose_mode() {
  local current=1 net=1
  [[ $HERMES_UI != openwebui ]] || current=2
  [[ $TS_ENABLED != 1 ]] || net=2
  echo 'Hermes · 啟動精靈    Enter 接受預設值，q 離開'
  echo '1  原生 Webapp / Hermes Mobile     2  舊版 Open WebUI / Conduit（Docker）'
  while :; do
    ask "介面 [$current]："
    case ${REPLY:-$current} in
      1) HERMES_UI=native; break ;;
      2) HERMES_UI=openwebui; break ;;
    esac
  done
  echo '1  本機（不新增遠端入口）          2  手機 / 遠端（專案 Tailscale）'
  while :; do
    ask "網路 [$net]："
    case ${REPLY:-$net} in
      1) TS_ENABLED=0; break ;;
      2) TS_ENABLED=1; break ;;
    esac
  done
}
show_plan() {
  local net=local
  [[ $TS_ENABLED == 0 ]] || net=tailscale
  printf 'Hermes %s | ui=%s | network=%s\n設定：%s\n' "$HERMES_REF" "$HERMES_UI" "$net" "$HERMES_HOME"
  if [[ $HERMES_UI == native ]]; then
    echo "Webapp → $WEBAPP_URL（不需要 Docker 或額外 API）"
    if [[ $TS_ENABLED == 1 ]]; then echo 'Hermes Mobile → 專案 VPN → Nous 授權 → HTTPS'; fi
  else
    echo "Conduit → Open WebUI $OPENWEBUI_LOCAL_URL → Docker bridge API :8642/v1"
    echo '獨立模型與金鑰；沿用指定 Docker volume，不會複製新版憑證。'
  fi
  echo '終端 A：安裝 / 模型 / 啟動。終端 B（選用）：./run.sh status 或 ./run.sh logs'
  echo '切換模式不會自動停止另一套服務；本機模式不會撤除既有 HTTPS。'
}
save_selection() {
  local file
  mkdir -p "$(dirname "$QUICK_STATE")"
  file=$(mktemp "${QUICK_STATE}.XXXXXX")
  printf '%s %s\n' "$HERMES_UI" "$TS_ENABLED" >"$file"
  mv -f -- "$file" "$QUICK_STATE"
}
# Avoid changing credentials on a rerun that already has a working sign-in.
configure_mobile() {
  if webapp_ready remote && [[ $(cli config get webapp.public_url) == "https://$TS_DNS" ]]; then
    ok '沿用已驗證的 Webapp 登入設定。'
    return 0
  fi
  if [[ $GUIDED == 1 ]]; then
    echo '需要瀏覽器授權及 Gateway 重啟。請先完成其他對話；不需訂閱 Nous Cloud。'
    confirm '現在設定 Nous 登入與專案 HTTPS？' || { warn "稍後執行 $0 up"; exit 2; }
    if ! cli auth list nous 2>/dev/null | grep -i 'oauth' >/dev/null; then
      step '瀏覽器：授權 Nous，回到此終端等待完成。請勿轉貼一次性連結。'
      cli auth add nous || fail "登入未完成：$0 login，然後 $0 up"
    fi
  fi
  cli webapp register --public-url "https://$TS_DNS" || fail "先執行 $0 login，再執行 $0 connect"
  start_hermes restart
}

wizard_prepare() {
  show_plan
  if [[ $TS_ENABLED == 0 && -S $TS_SOCKET ]]; then
    warn "專案節點仍在執行。若要中斷先前的手機連線，請先執行 $0 tailscale-stop。"
  fi
  confirm '記住此選擇並繼續？' || exit 0
  if [[ $TS_ENABLED == 0 && -S $TS_SOCKET ]]; then
    if confirm '中斷專案 VPN？兩種介面共用它，手機會斷線（不改系統 VPN）。'; then
      "$TS_BIN" --socket="$TS_SOCKET" down || fail '未能中斷專案 VPN，請檢查 tailscale-status。'
    else
      warn '保留既有連線；此操作只略過 VPN 啟動。'
    fi
  fi
  save_selection
  if [[ $HERMES_UI == openwebui ]]; then
    require_command docker
    docker info >/dev/null || fail "請先啟動 Docker 並確認目前帳號有權限，再執行 $0 up"
  fi
  if [[ ! -x $HERMES_CLI ]]; then
    confirm "尚未安裝 $HERMES_REF，下載並安裝？" || { warn "稍後執行 $0 install"; exit 2; }
    install_hermes_repo
  fi
  if [[ $TS_ENABLED == 1 && ( ! -x $TS_BIN || ! -x $TSD_BIN ) ]]; then
    confirm '下載專案專用 Tailscale？不需 sudo，不會修改系統 VPN。' || exit 2
    install_tailscale_static
  fi
  local model='' provider=''
  model=$(cli config get model.default 2>/dev/null) || model=''
  provider=$(cli config get model.provider 2>/dev/null) || provider=''
  if [[ -z $model || $model == null || $model == 'Config key not set:'* ]]; then
    step "首次設定：$0 model → 選供應商 → 依提示登入或輸入供應商 API Key → 選模型。"
    cli model
    model=$(cli config get model.default 2>/dev/null) || model=''
    [[ -n $model && $model != null && $model != 'Config key not set:'* ]] || fail "模型尚未選定，執行 $0 model 後重試。"
    START_ACTION=restart
  else
    echo "目前模型：${provider:-auto} / $model"
    if confirm '切換模型或供應商並重啟此 Gateway？'; then
      cli model
      START_ACTION=restart
    fi
  fi
  if [[ $HERMES_UI == openwebui ]]; then
    echo '接著啟動 Gateway API 和 Docker。首次會下載 Open WebUI，請在本機先建立管理員。'
  fi
}

next_steps() {
  if [[ $HERMES_UI == native ]]; then
    echo "電腦：$0 open （本機登入，不是 Nous 授權）"
  else
    echo "電腦：$OPENWEBUI_LOCAL_URL → 登入 Open WebUI 並選擇 Hermes。"
  fi
  if [[ $TS_ENABLED == 1 ]]; then
    echo "手機：開啟同一 tailnet 的 VPN。伺服器只填 https://$TS_DNS"
    if [[ $HERMES_UI == native ]]; then
      echo 'Hermes Mobile → Connect to a Self-Hosted Server → Direct → Browser → Connect → 選 Agent。'
      echo '不要填 :9120 或 #/local…；若出現訂閱頁，回到歡迎頁選自架入口。'
    else
      echo 'Conduit → 新增 Open WebUI 伺服器 → 用 Open WebUI 帳號登入，不要填 API Key。'
    fi
  fi
  echo "服務在背景，不必另開終端。選用終端 B：$0 check ｜ $0 chat ｜ $0 logs"
}
