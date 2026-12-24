# Hermes QuicklyLaunch

**English** · [繁體中文](README.zh-TW.md) · [Setup guide](README.en.md) · [Archify Live ↗](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/?lang=en) · [Graphify Code Graph ↗](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/graph.html) · [Spec Graph ↗](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/spec-graph.html)

Run Hermes on Linux with its native Webapp or with Open WebUI in Docker. The launcher keeps the two Hermes versions, credentials and conversation histories separate.

## Quick start

Use a regular account with Bash, Git, Python 3, [uv](https://docs.astral.sh/uv/), curl, tar and setsid. Only Open WebUI requires Docker.

```bash
git clone https://github.com/a0665x/HermesOpenWebUI_QuicklyLaunch.git
cd HermesOpenWebUI_QuicklyLaunch
./run.sh up
```

Use **← →** and **Enter** to pick a language, interface and connection. Choose Local for this computer or Remote for Tailscale HTTPS. Confirm the plan, then follow the prompts to install missing components and select a model. On success, the wizard prints a command table and ends with the URL to open.

| Interface | On this computer | On your phone |
| --- | --- | --- |
| Webapp · Hermes v1.0.8 | `./run.sh open` → Webapp on port `9120` | Hermes Mobile → Self-Hosted → Direct → Browser |
| Open WebUI · Hermes v0.23.6 | Create the first admin at [Open WebUI](http://127.0.0.1:3000) | Conduit → sign in with your Open WebUI account |

For mobile access, join the same tailnet and paste only the **Project HTTPS** origin from `./run.sh status`. Omit ports, paths, `#/local…` and `?profile=`. Both interfaces share one project URL. Local mode skips new forwarding; it does **not** remove existing routes.

## Startup flow

**[Open the animated flow in Archify Live ↗](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/?lang=en)**

[![Startup flow: choose an interface and model, use the local service or connect through Tailscale, then verify the route](img/startup.en.png)](https://a0665x.github.io/HermesOpenWebUI_QuicklyLaunch/?lang=en)

```bash
./run.sh plan         # Preview the selected setup without starting it
./run.sh up --batch   # Reuse saved choices without the wizard
./run.sh model        # Change provider or model; restart the active gateway afterwards
./run.sh check        # Verify the selected route
./run.sh help         # List commands
```

[Ports and migration](README.en.md#operations) · [Troubleshooting (繁中)](spec/RUNTIME.md) · [Development (繁中)](spec/PROJECT_MAP.md) · [Diagram source](spec/startup.en.json)
