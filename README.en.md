# Hermes QuicklyLaunch · Linux

[繁體中文](README.zh-TW.md) · [Quick start](README.md) · [Archify Live ↗](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/?lang=en) · [Architecture](spec/ARCHITECTURE.md) · [Graphify Code Graph ↗](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/graph.html) · [Spec Graph ↗](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/spec-graph.html)

From the checkout run `./run.sh up` in an interactive terminal. Requires Bash, Git, Python 3, uv, curl, tar and setsid. Only the classic path needs Docker. Use a regular account, not sudo.

Use **← →** to select Traditional Chinese (default) or English, then press **Enter**. Brackets mark the selected option. Use `NO_COLOR=1 ./run.sh up` for plain text. External tools such as the Hermes model picker may use their own language.

1. Choose Hermes Webapp for Hermes Mobile or Open WebUI for Conduit. Select Local or Remote (Tailscale). Review the selection before saving. Press `q` or Esc to leave.
2. Install missing components when prompted. Select a provider, authenticate and choose a model. Each version has its own home. `./run.sh model` changes the default; restart the selected gateway after active work ends. `./run.sh chat -m MODEL_ID` overrides one chat. Run any local inference server separately.
3. Native: `./run.sh open` opens a local login at port 9120. Classic: create the first admin at `http://127.0.0.1:3000`, keep authentication on and restrict signups. The launcher starts the authenticated API on the Docker bridge, not the LAN.
4. For remote access approve the **project** Tailscale node, not the system node. Approve Serve if prompted. Native also needs Nous OAuth; the wizard registers the callback and reloads the gateway. On interruption, rerun `./run.sh up`.
5. On the phone, connect to the same tailnet and enter only the **Project HTTPS** origin from `./run.sh status`. [Hermes Mobile](https://hermesagent.com/docs/user-guide/mobile): **Connect to a Self-Hosted Server → Direct → Browser → Connect**, then select agents. No Cloud subscription is required. Conduit uses the Open WebUI login instead.

After a successful guided start, the command table includes provider sign-in, model and service controls. The final line is the local URL or the private HTTPS origin. For a private local login run `./run.sh open`. On mobile omit ports, paths, `#/local…` and `?profile=`. Never commit login links, codes or keys. Model usage may incur provider charges.

## Startup flow

**[Open the animated flow in Archify Live ↗](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/?lang=en)**

[![Startup flow: choose an interface and model, use the local service or connect through Tailscale, then verify the route](img/startup.en.png)](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/?lang=en)

## Operations

```bash
./run.sh status                  # inspect Project HTTPS and the forwarding target
./run.sh plan --conduit --local   # preview without changing anything
./run.sh up --batch               # reuse saved choices, no wizard
./run.sh check                    # run checks in an optional second terminal
./run.sh api --conduit status     # verify authenticated /v1/models
./run.sh help
```

Port overrides persist independently: `OPENWEBUI_HOST_PORT=3888 ./run.sh start --conduit --local` for a new container, `WEBAPP_PORT` for native. Check with `./run.sh plan --conduit` in a new terminal. The project node remembers previously used ports, so reconnecting cannot rely solely on the current shell's override. A port change on an existing container requires a backed-up rebuild.

## Migration

Back up the old Docker volume and Hermes home. If an old Serve route still points to Open WebUI, disconnect the project node with `./run.sh tailscale-stop` from a local terminal before recreating the container. Confirm administrator setup locally before reconnecting. Classic defaults to `~/.hermes-conduit`; reauthorize your provider there. A stale container can retain old API credentials or publish on all interfaces. Confirm its data volume first, then use `./run.sh rebuild --conduit --local` to recreate the container. Verify saved connections in Open WebUI admin settings. Switching UI does not stop the other gateway or migrate history. Both modes share one project Serve origin; switching its target changes the mobile endpoint. `--local` skips Serve and does not remove existing routes. Use `./run.sh tailscale-stop` to disconnect the project node.
