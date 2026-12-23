# Runtime boundaries

| Route | Checkout → home | Request path |
|---|---|---|
| Native | `hermes-agent/` → `~/.hermes` | Browser or Hermes Mobile → optional Tailscale Serve → loopback Webapp `9120` → Gateway → provider |
| Classic | `hermes-agent-classic/` → `~/.hermes-conduit` | Browser or Conduit → optional Serve → `127.0.0.1:3000` → Open WebUI container `8080` → Docker bridge `8642/v1` → classic Gateway → provider |

The installer verifies the Git commits of [v1.0.8](https://github.com/NousResearch/hermes-agent/tree/v1.0.8) and [v0.23.6](https://github.com/NousResearch/hermes-agent/tree/v0.23.6). Hermes PM provisions each checkout. The classic route is a pre-1.0 release, not a claim to reproduce the historical floating `main` commit. Keep `CLASSIC_HOME` outside the native Hermes root to avoid shared gateway ownership. Separate homes are not an OS sandbox. Both run with the invoking account’s permissions.

Port preferences and Conduit history are stored beside the project node, separately from the wizard selection. The launcher records the classic port before starting a container. On reconnect, a live node can rule out unforwarded ports; otherwise historical ports must be closed or protected.

`runtime/selection` is a validated pair of enums, not a shell script or secrets store. Network changes affect one shared userspace Tailscale daemon and its state under `~/.local/tailscale`. A project-specific socket avoids overwriting the system node. Existing Serve settings can return on reconnect. Restrict access with tailnet policy; anyone signed in to the agent can operate the host.

Before setting HTTPS, check the exact host and root, reject Funnel, and verify the resulting target. Native requires local loopback, sign-in and a matching public URL. Only the public status response may omit the bind address. Classic requires authentication and completed first-admin onboarding. Container model checks never forward a bearer token to arbitrary configured URLs.

[Runbook](RUNTIME.md) · [Flowchart](../README.md)
