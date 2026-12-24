# shellcheck shell=bash
# Keep language session-local. The saved selection stays compatible with batch jobs.
WIZ_LANG=zh
GREEN='' YELLOW='' RED='' BLUE='' CYAN='' BOLD='' NC=''
if [[ -z ${NO_COLOR:-} && ( ${FORCE_COLOR:-0} == 1 || ( -t 1 && ${TERM:-} != dumb ) ) ]]; then
  GREEN=$'\033[32m'; YELLOW=$'\033[33m'; RED=$'\033[31m'; BLUE=$'\033[1;34m'
  CYAN=$'\033[36m'; BOLD=$'\033[1m'; NC=$'\033[0m'
fi

word() {
  if [[ $WIZ_LANG == en ]]; then printf '%s' "$2"; else printf '%s' "$1"; fi
}
say() { printf '%s\n' "$(word "$1" "$2")"; }
heading() { printf '\n%s%s%s\n' "$BLUE" "$(word "$1" "$2")" "$NC"; }
tip() { printf '  %s%s%s %s\n' "$GREEN" "$(word '建議' 'Tip')" "$NC" "$(word "$1" "$2")"; }
input_ended() {
  say '輸入已結束，未繼續。' 'Input ended. Stopping here.' >&2
  exit 2
}

# Keep prompts on stderr. Bash restores the terminal after each silent read.
ask() {
  printf '%s%s%s ' "$YELLOW" "$1" "$NC" >&2
  IFS= read -r REPLY || input_ended
  if [[ $REPLY == [qQ] ]]; then exit 0; fi
}

draw_pair() {
  local left=$1 right=$2
  if [[ $REPLY == left ]]; then
    left="$BOLD$GREEN[ $left ]$NC"
    right="  $right  "
  else
    left="  $left  "
    right="$BOLD$GREEN[ $right ]$NC"
  fi
  # Both states occupy the same number of columns, including without color.
  if [[ -t 2 ]]; then printf '\r' >&2; fi
  printf '  %s←%s  %s   %s  %s→%s' "$CYAN" "$NC" "$left" "$right" "$CYAN" "$NC" >&2
}

pick_pair() {
  local left=$1 right=$2 key prefix direction
  REPLY=$3
  if [[ ! -t 0 ]]; then
    # Compatibility with existing line-based --wizard automation only.
    while :; do
      IFS= read -r key || input_ended
      case $key in
        '') break ;;
        [qQ]) exit 0 ;;
        *$'\e[D'|*$'\eOD') REPLY=left; break ;;
        *$'\e[C'|*$'\eOC') REPLY=right; break ;;
      esac
      case ${4:-menu}:${key,,} in
        menu:1|confirm:n|confirm:no|confirm:否) REPLY=left; break ;;
        menu:2|confirm:y|confirm:yes|confirm:是) REPLY=right; break ;;
      esac
      say '選項無效，請重試。' 'Invalid choice. Try again.' >&2
    done
    draw_pair "$left" "$right"
    printf '\n' >&2
    return 0
  fi
  while :; do
    draw_pair "$left" "$right"
    IFS= read -rsn1 key || input_ended
    case $key in
      ''|$'\r') break ;;
      [qQ]) printf '\n' >&2; exit 0 ;;
      $'\e')
        # Normal terminals send CSI, application cursor mode sends SS3.
        if ! IFS= read -rsn1 -t 0.3 prefix; then printf '\n' >&2; exit 0; fi
        [[ $prefix == '[' || $prefix == O ]] || continue
        IFS= read -rsn1 -t 0.3 direction || continue
        case $direction in
          D) REPLY=left ;;
          C) REPLY=right ;;
        esac ;;
    esac
  done
  printf '\n' >&2
}

confirm() {
  printf '\n%s%s%s\n' "$YELLOW" "$(word "$1" "$2")" "$NC" >&2
  pick_pair "${3:-$(word 否 No)}" "${4:-$(word 是 Yes)}" left confirm
  [[ $REPLY == right ]]
}

choose_mode() {
  local current=left net=left
  [[ $HERMES_UI != openwebui ]] || current=right
  [[ $TS_ENABLED != 1 ]] || net=right
  printf '%sHermes%s  ·  語言 / Language\n' "$BLUE" "$NC"
  pick_pair 繁體中文 English left
  if [[ $REPLY == right ]]; then WIZ_LANG=en; fi
  heading '介面' 'Interface'
  say 'Webapp 適合初次使用。Conduit 需要 Open WebUI 和 Docker。' \
      'Webapp is recommended. Conduit needs Open WebUI and Docker.'
  pick_pair 'Hermes Webapp' 'Open WebUI' "$current"
  if [[ $REPLY == left ]]; then HERMES_UI=native; else HERMES_UI=openwebui; fi
  heading '網路' 'Network'
  say '本機直接使用。手機連線需要 Tailscale。' 'Local needs no VPN. Phone access uses Tailscale.'
  pick_pair "$(word 本機 Local)" "$(word 手機／遠端 Remote)" "$net"
  if [[ $REPLY == left ]]; then TS_ENABLED=0; else TS_ENABLED=1; fi
}

show_plan() {
  local net=local
  [[ $TS_ENABLED == 0 ]] || net=tailscale
  if [[ $GUIDED == 1 ]]; then
    local ui='Hermes Webapp' access
    [[ $HERMES_UI == native ]] || ui='Open WebUI'
    access=$(word 本機 Local)
    [[ $TS_ENABLED == 0 ]] || access='Tailscale HTTPS'
    printf '\n%s%s%s  ·  %s  ·  %s\n' "$BOLD" "$ui" "$NC" "$HERMES_REF" "$access"
    return 0
  fi
  printf 'Hermes %s | ui=%s | network=%s\n%s  %s\n' "$HERMES_REF" "$HERMES_UI" "$net" "$(word 設定目錄 'Settings directory')" "$HERMES_HOME"
  if [[ $HERMES_UI == native ]]; then
    echo "Webapp → $WEBAPP_URL"
    if [[ $TS_ENABLED == 1 ]]; then
      say 'Hermes Mobile → 專案 VPN → Nous 授權 → HTTPS' 'Hermes Mobile → project VPN → Nous sign-in → HTTPS'
    fi
  else
    echo "Conduit → Open WebUI $OPENWEBUI_LOCAL_URL → Docker bridge API :8642/v1"
    say '沿用 Docker 資料卷，模型與金鑰分開設定。' 'Reuses the Docker volume. Set up models and keys separately.'
  fi
  say '在終端 A 完成設定。終端 B 可選用 ./run.sh status 或 ./run.sh logs。' \
      'Continue in terminal A. In terminal B you can run ./run.sh status or ./run.sh logs.'
  say '切換不會停止另一套服務。本機模式會保留既有 HTTPS。' \
      'Switching leaves the other service running. Local mode keeps existing HTTPS routes.'
}
save_selection() {
  local file
  mkdir -p "$(dirname "$QUICK_STATE")"
  file=$(mktemp "${QUICK_STATE}.XXXXXX")
  printf '%s %s\n' "$HERMES_UI" "$TS_ENABLED" >"$file"
  mv -f -- "$file" "$QUICK_STATE"
}

configure_mobile() {
  if webapp_ready remote && [[ $(cli config get webapp.public_url) == "https://$TS_DNS" ]]; then
    ok "$(word '沿用已驗證的 Webapp 登入設定。' 'Reusing verified Webapp sign-in settings.')"
    return 0
  fi
  if [[ $GUIDED == 1 ]]; then
    confirm '授權 Nous 並重啟 Gateway 以啟用手機登入？' 'Authorize Nous and restart the gateway for mobile access?' || { warn "$(word '稍後執行' 'Run later') $0 up"; exit 2; }
    if ! cli auth list nous 2>/dev/null | grep -i 'oauth' >/dev/null; then
      step "$(word '在瀏覽器授權 Nous，再回到這裡。請勿分享一次性連結。' 'Authorize Nous in the browser, then return here. Keep one-use links private.')"
      cli auth add nous || fail "$(word '登入未完成，請依序執行' 'Sign-in incomplete. Run') $0 login → $0 up"
    fi
  fi
  cli webapp register --public-url "https://$TS_DNS" || fail "$(word '請依序執行' 'Run') $0 login → $0 connect"
  start_hermes restart
}

choose_model() {
  tip 'ChatGPT 帳號用 Codex Subscription，API 金鑰用 OpenAI API。' \
      'ChatGPT account → Codex Subscription · API key → OpenAI API'
  cli model
  START_ACTION=restart
}

wizard_prepare() {
  show_plan
  pick_pair "$(word 取消 Cancel)" "$(word 儲存並繼續 'Save and continue')" left confirm
  [[ $REPLY == right ]] || exit 0
  if [[ $TS_ENABLED == 0 && -S $TS_SOCKET ]]; then
    if confirm '共用 VPN 仍在執行，中斷會讓手機離線。' 'Disconnecting the shared VPN takes phones offline.' \
        "$(word 保持連線 'Stay connected')" "$(word 中斷 Disconnect)"; then
      "$TS_BIN" --socket="$TS_SOCKET" down || fail "$(word '中斷失敗，請檢查' 'Disconnect failed. Check') $0 tailscale-status"
    else
      warn "$(word '已保留原有 VPN 連線。' 'Existing VPN connection kept.')"
    fi
  fi
  save_selection
  if [[ $HERMES_UI == openwebui ]]; then
    require_command docker
    docker info >/dev/null || fail "$(word '請啟動 Docker 並檢查權限，再執行' 'Start Docker and check permissions, then run') $0 up"
  fi
  if [[ ! -x $HERMES_CLI ]]; then
    confirm "下載並安裝 Hermes $HERMES_REF？" "Download and install Hermes $HERMES_REF?" || { warn "$0 install"; exit 2; }
    install_hermes_repo
  fi
  if [[ $TS_ENABLED == 1 && ( ! -x $TS_BIN || ! -x $TSD_BIN ) ]]; then
    confirm '下載專案專用 Tailscale？' 'Download Tailscale for this project?' || exit 2
    install_tailscale_static
  fi
  heading '模型' 'Model'
  local model='' provider=''
  model=$(cli config get model.default 2>/dev/null) || model=''
  provider=$(cli config get model.provider 2>/dev/null) || provider=''
  if [[ -z $model || $model == null || $model == 'Config key not set:'* ]]; then
    choose_model
    model=$(cli config get model.default 2>/dev/null) || model=''
    [[ -n $model && $model != null && $model != 'Config key not set:'* ]] || fail "$(word '尚未選擇模型，請執行' 'No model selected. Run') $0 model"
  else
    printf '  %s%s / %s%s\n' "$CYAN" "${provider:-auto}" "$model" "$NC"
    pick_pair "$(word 沿用 Keep)" "$(word 更換並重啟 'Change and restart')" left confirm
    if [[ $REPLY == right ]]; then choose_model; fi
  fi
  heading '啟動服務' 'Starting services'
  if [[ $HERMES_UI == openwebui ]]; then
    say '首次會下載 Open WebUI，請先在本機建立管理員。' 'On first use, download Open WebUI and create the admin account locally.'
  fi
}

command_row() {
  printf '  %s%-36s%s │ %s\n' "$CYAN" "./run.sh $1" "$NC" "$(word "$2" "$3")"
}

command_table() {
  heading '常用指令' 'Quick reference'
  printf '  %s%s%s│ %s\n' "$BOLD" "$(word '指令                                 ' 'Command                              ')" "$NC" "$(word 用途 Action)"
  printf '  ─────────────────────────────────────┼──────────────────────────────────\n'
  command_row up "重選語言、介面和網路" "Choose language, UI and network"
  command_row "up --batch" "沿用設定，略過問答" "Reuse choices without prompts"
  command_row plan "預覽版本、路徑和網路" "Preview version, paths and network"
  command_row open '開啟本機登入或顯示網址' 'Open local login or show the URL'
  command_row 'cli setup' '完整設定精靈' 'Run full Hermes setup'
  command_row model '選模型與供應商' 'Choose model and provider'
  command_row 'cli auth list' '檢查登入狀態' 'Inspect provider sign-ins'
  command_row 'cli auth add PROVIDER' '將 PROVIDER 換成供應商代號' 'Replace PROVIDER with provider ID'
  if [[ $HERMES_UI == native ]]; then
    command_row 'cli auth add openai-codex' '以 ChatGPT 登入 Codex' 'Sign in to Codex with ChatGPT'
    command_row 'cli auth add nous' '授權 Nous（同 login）' 'Authorize Nous (same as login)'
    command_row 'connect --tailscale' '設定手機 HTTPS，會重啟' 'Set up mobile HTTPS and restart'
  else
    command_row 'docker-logs' '檢查容器紀錄' 'View container logs'
    command_row 'docker-restart' '重啟 Open WebUI' 'Restart Open WebUI'
  fi
  command_row chat '在終端對話' 'Chat in the terminal'
  command_row 'api status' '檢查相容 API' 'Check the compatible API'
  command_row 'api start' '啟用 API，可能重啟' 'Enable API (may restart gateway)'
  command_row status '查看服務與轉發網址' 'Show services and routes'
  command_row check '執行健康檢查' 'Run health checks'
  command_row doctor '檢查安裝環境' 'Check dependencies'
  command_row logs '讀取紀錄，避免公開' 'View logs. Keep them private'
  command_row restart '更換模型後重啟' 'Restart after model changes'
  command_row tailscale-stop '中斷共用專案 VPN' 'Disconnect shared project VPN'
  command_row install-autostart '桌面登入時自動啟動' 'Start at desktop login'
  command_row update '同步指定版本並重啟' 'Sync pinned release and restart'
  command_row rebuild "同步版本，舊版會重建容器" "Sync and recreate classic container"
  command_row stop '停止選定服務' 'Stop selected services'
  command_row help '列出所有指令與選項' 'List commands and flags'
}

next_steps() {
  local url=$OPENWEBUI_LOCAL_URL
  if [[ $GUIDED == 1 ]]; then command_table; fi
  printf '\n'
  if [[ $HERMES_UI == native ]]; then
    url=$WEBAPP_URL
    if [[ $TS_ENABLED == 0 ]]; then say '本機登入  ./run.sh open' 'Local sign-in  ./run.sh open'; fi
  else
    say "使用 Open WebUI 帳號登入。" "Sign in with your Open WebUI account."
  fi
  if [[ $TS_ENABLED == 1 ]]; then
    url="https://$TS_DNS"
    say '手機請連上相同的 Tailscale 網路。' 'Join the same tailnet on your phone.'
    if [[ $HERMES_UI == native ]]; then
      echo 'Hermes Mobile → Connect to a Self-Hosted Server → Direct → Browser → Connect'
    else
      say 'Conduit → 新增 Open WebUI 伺服器 → 使用 Open WebUI 帳號登入。' 'Conduit → Add Open WebUI server → Sign in with your Open WebUI account.'
    fi
  fi
  # A stable root is safe to copy. Never print a private launch token here.
  printf '\n%s%s%s\n%s%s%s\n' "$BOLD" "$(word '開啟網址' 'Open this URL')" "$NC" "$GREEN" "$url" "$NC"
}
