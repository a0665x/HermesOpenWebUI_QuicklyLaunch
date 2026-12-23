# Hermes QuicklyLaunch · Linux

[Flowchart](README.md) · [繁體中文](README.zh-TW.md) · [Architecture](spec/ARCHITECTURE.md)

From the checkout run `./run.sh up` in an interactive terminal. Requires Bash, Git, Python 3, uv, curl, tar and setsid. Only the classic path needs Docker. Use a regular account, not sudo.

1. Pick **1** for Hermes v1.0.8 Webapp + Hermes Mobile or **2** for the isolated v0.23.6 API + Open WebUI + Conduit. Pick **1** to skip remote setup or **2** for private Tailscale Serve. Review the plan before confirming. Use `q` to leave.
2. Install missing components when prompted. Select a provider, authenticate and choose a model. Each version has its own home. `./run.sh model` changes the default; restart the selected gateway after active work ends. `./run.sh chat -m MODEL_ID` overrides one chat. Run any local inference server separately.
3. Native: `./run.sh open` opens a local login at port 9120. Classic: create the first admin at `http://127.0.0.1:3000`, keep authentication on and restrict signups. The launcher starts the authenticated API on the Docker bridge, not the LAN.
4. For remote access approve the **project** Tailscale node, not the system node. Approve Serve if prompted. Native also needs Nous OAuth; the wizard registers the callback and reloads the gateway. On interruption, rerun `./run.sh up`.
5. On the phone, connect to the same tailnet and enter only the **Project HTTPS** origin from `./run.sh status`. [Hermes Mobile](https://hermesagent.com/docs/user-guide/mobile): **Connect to a Self-Hosted Server → Direct → Browser → Connect**, then select agents. No Cloud subscription is required. Conduit uses the Open WebUI login instead.

## Operations

```bash
./run.sh plan --conduit --local   # preview without changing anything
./run.sh up --batch               # reuse saved choices, no wizard
./run.sh check                    # run checks in an optional second terminal
./run.sh api --conduit status     # verify authenticated /v1/models
./run.sh help
```

Port overrides persist independently: `OPENWEBUI_HOST_PORT=3888 ./run.sh start --conduit --local` for a new container, `WEBAPP_PORT` for native. Check with `./run.sh plan --conduit` in a new terminal. The project node remembers previously used ports, so reconnecting cannot rely solely on the current shell's override. A port change on an existing container requires a backed-up rebuild.

## Migration

Back up the old Docker volume and Hermes home. If an old Serve route still points to Open WebUI, disconnect the project node with `./run.sh tailscale-stop` from a local terminal before recreating the container. Confirm administrator setup locally before reconnecting. Classic defaults to `~/.hermes-conduit`; reauthorize your provider there. A stale container can retain old API credentials or publish on all interfaces. Confirm its data volume first, then use `./run.sh rebuild --conduit --local` to recreate the container. Verify saved connections in Open WebUI admin settings. Switching UI does not stop the other gateway or migrate history. Both modes share one project Serve origin; switching its target changes the mobile endpoint. `--local` skips Serve and does not remove existing routes. Use `./run.sh tailscale-stop` to disconnect the project node.
