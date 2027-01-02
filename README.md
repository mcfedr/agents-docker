# agents-docker

A containerised development environment that bundles multiple AI coding assistants and everyday dev tools into a single Docker image. Run `agents` from any project directory to drop into an interactive shell with everything pre-configured.

## Why use this?

**One image, every tool.** Claude CLI, Antigravity CLI, and OpenAI Codex are installed and ready to use alongside Node.js, Python, Go, AWS CLI, database clients, and more. No need to install or update each tool individually on your host machine.

**Isolated from your host.** The environment runs inside a container so tool versions, global packages, and shell configuration never conflict with your local setup. Upgrade or rebuild the image without touching your system.

**Your credentials, your project.** The `agents` script mounts your current working directory, SSH keys, git config, AWS credentials, and CLI auth tokens into the container automatically. Credentials are mounted read-only where possible. You work on your own files with your own accounts — nothing is copied into the image.

**Separate state per context.** AI tool state (Claude settings, Codex config, AWS credentials) is stored in dedicated host directories (`~/.claude_agents`, `~/.codex_agents`, `~/.aws_agents`) so the containerised tools don't interfere with your native installations.

**Comfortable shell.** Zsh with starship prompt, atuin history search, fnm for automatic Node version switching, direnv for per-project env vars, and iTerm2 integration including tab colouring so you can tell at a glance when you're inside the container.

## Networking

The container runs with `--net=host`, sharing the host's network stack directly. This means dev servers started inside the container (e.g. `npm run dev` on port 3000) are accessible on the host at `localhost:3000` without any port mapping, and the container can reach host-local services like databases or API servers as if it were running natively.

## Docker

The host's Docker socket is mounted into the container and the docker CLI (plus
`compose` and `buildx`) is installed, so `docker` inside the container drives the
**host** daemon. There is no nested daemon: images you build are host images,
`docker ps` lists the host's containers — including the `agents` container you
are typing in.

Because the working directory is mounted at *the same path* it has on the host,
bind mounts and build contexts resolve correctly — `docker run -v $(pwd):/app`
and `docker compose up` in a mounted project both work, since the daemon sees
the same path. Anything **outside** the mounted directory (e.g. `~/somewhere-else`)
is not visible in the container and will not mount as you expect.

Registry credentials live in `~/.docker_agents` rather than your host `~/.docker`,
so a `docker login` inside the container does not touch your host config. The
host's `credsStore: desktop` helper does not exist in the container, which is why
the config is kept separate.

`make install` seeds each context's `config.json` with credential helpers, so ECR
and Artifact Registry pulls work without an explicit `docker login`:

| Registry | Helper | Context |
|---|---|---|
| `864514156870.dkr.ecr.us-east-2.amazonaws.com` | `ecr-login` | smartsuite |
| `691282246055.dkr.ecr.us-east-1.amazonaws.com` | `ecr-login` | ekreative |
| `europe-west1-docker.pkg.dev`, `us-east1-docker.pkg.dev` | `gcloud` | all (only these for edrone and kidslox) |

Each helper reads the *same per-context state the rest of the tooling uses* —
`ecr-login` picks up the context's `~/.aws` mount and `docker-credential-gcloud`
its `~/.config/gcloud` mount — so the smartsuite context authenticates to ECR as
the smartsuite account without any extra configuration. Whatever makes `aws` and
`gcloud` work in that shell makes the registry pull work too.

The `docker-credhelpers` target merges into any existing `config.json` rather than
replacing it, so a `docker login` you did inside the container survives a re-run.
It only ever adds entries — removing a registry means editing the file by hand.

> **Security:** access to the Docker socket is equivalent to root on the host.
> The AI assistants running in this container can start privileged containers and
> mount any host path. Drop the `-v /var/run/docker.sock` line from the `agents`
> script if you don't want that.

## Prerequisites

- Docker (with support for `--cap-add=SYS_ADMIN` and `--net=host` — needed for Claude CLI's bubblewrap sandbox and host network access)

## Getting started

```bash
# Add the agents command to your PATH
make install

# Launch the environment from any project directory
cd ~/my-project
agents
```

This opens a zsh shell inside the container with `~/my-project` mounted at its original path. All changes you make to files are reflected on the host immediately.

The container runs the latest [release](https://github.com/mcfedr/agents-docker/releases), `ghcr.io/mcfedr/agents-docker:latest`,
which is pulled each time a container is created, so `agents restart` picks up a new release. To try a Dockerfile change
before it is released, `make build` and run `AGENTS_IMAGE=mcfedr/agents agents restart`.

## What's included

| Category | Tools |
|---|---|
| AI assistants | Claude CLI, Antigravity CLI (`agy`), OpenAI Codex |
| Languages & runtimes | Node.js, npm, pnpm, fnm (with corepack), Python 3, uv, Go |
| Cloud & infrastructure | OpenTofu (`tofu`), Terraform, Terragrunt (uses Terraform; set `TG_TF_PATH=tofu` for OpenTofu), AWS CLI, Azure CLI (az), Teams CLI (teams), Google Cloud CLI (gcloud, gsutil, bq), GitHub CLI (gh), GitLab CLI (glab), Atlassian CLI (acli) |
| Containers | docker CLI, docker compose, docker buildx (all driving the **host** daemon), docker-credential-ecr-login |
| Kubernetes | kubectl, gke-gcloud-auth-plugin |
| Databases | MySQL client, PostgreSQL 18 client, libpq headers, Cloud SQL Auth Proxy (cloud-sql-proxy) |
| Geospatial | GDAL 3.13 + gdal-tools (`gdalinfo`, `ogr2ogr`), GEOS, PROJ, and their headers |
| Linters & formatters | hadolint, shellcheck, shfmt, golangci-lint, trivy (Terraform/IaC misconfiguration scanning) |
| Shell & productivity | zsh, starship, atuin, direnv, tmux, ripgrep, difftastic, jq, nano |

## Python native extensions

The image carries the development headers native builds need (GDAL, GEOS, PROJ,
ICU, libpq, libcurl, protobuf), installed from apt so they match the shared
libraries on the runtime linker path. A plain `uv venv` works without
`--system-site-packages`.

GDAL's Python bindings must match the system library exactly, so pin the version:

```bash
uv venv && source .venv/bin/activate
uv pip install "gdal==$(gdal-config --version)"    # compiles against system GDAL
```

`rasterio`, `fiona`, `shapely`, `pyproj`, `psycopg2-binary` and `psycopg[binary]`
install from manylinux wheels.

## Installing more tools

Homebrew lives at `/home/linuxbrew/.linuxbrew` and is owned by the `agent` user,
so `brew install <formula>` works inside a running container. Anything installed
that way is lost when the container is recreated; add it to the `brew install`
in the `Dockerfile` to keep it.

The brew layer is not refreshed by a plain `make build`; use
`make build-no-cache` to pick up new tool versions.

## Browser automation with Chrome DevTools MCP

The [`chrome-devtools-mcp`](https://github.com/ChromeDevTools/chrome-devtools-mcp) server lets the AI assistants drive a real browser — navigate pages, inspect the DOM, read console and network logs, run Lighthouse, and take screenshots.

The browser has to run on the **host** (it needs a real browser binary and a display, which the container doesn't have), but the MCP server does not: each agent runs its own `chrome-devtools-mcp` inside the container and attaches to the host's Chrome over the DevTools protocol. This is the arrangement the upstream [advanced usage guide](https://github.com/ChromeDevTools/chrome-devtools-mcp/blob/main/docs/advanced-usage.md#connecting-to-a-running-chrome-instance) recommends for sandboxed clients, and it is what makes several agents usable at once: nothing in the container ever *launches* Chrome, so nothing contends for the single-writer lock on its profile directory.

**1. Start Chrome on the host** (leave it running, or use `make chrome-start` to background it under launchd):

```bash
make chrome
```

This starts Chrome with `--remote-debugging-port=9333` on a dedicated profile at `~/.cache/chrome-devtools-mcp/chrome-profile` — the same directory `chrome-devtools-mcp` used to launch for itself, so existing logins and cookies carry over, and log into a site once and it stays logged in. The profile has to be a non-default one: since Chrome 136 the remote debugging port is [ignored on the default profile](https://developer.chrome.com/blog/remote-debugging-port). It starts with `--no-startup-window`, so the browser sits in the background with its debugging port open and no window on screen; the first agent to open a page gets one, and closing it leaves Chrome running. Swap in `--headless=new` in the `chrome` target if you would rather never see it, giving up interactive logins and watching the agent work. The port is 9333 rather than the conventional 9222 because other Chromium builds claim 9222 — Brave does by default. That clash fails silently and confusingly: the browser that binds first takes IPv4 loopback, ours falls back to `[::1]`, and `host.docker.internal` only resolves to IPv4, so every request from a container reaches the wrong browser. To drive Brave (or another Chromium build), override `CHROME_BIN`:

```bash
make chrome CHROME_BIN="/Applications/Brave Browser.app/Contents/MacOS/Brave Browser"
```

**2. Register it with Claude inside the container** (once — this persists in `~/.claude_agents.json`):

```bash
claude mcp add chrome-devtools --scope user -- chrome-devtools-mcp-host
```

For OpenCode (once per context — this persists in `~/.config/opencode/opencode.json`):

```bash
opencode mcp add chrome-devtools --global -- chrome-devtools-mcp-host
```

`chrome-devtools-mcp-host` is a wrapper shipped in the image. It puts a `socat` bridge on the container's `127.0.0.1:9333` forwarding to `host.docker.internal:9333`, then runs `chrome-devtools-mcp --browser-url http://127.0.0.1:9333`. The bridge exists because Chrome rejects any DevTools request whose `Host` header isn't `localhost` or a bare IP (DNS-rebinding protection), so pointing `--browser-url` straight at `host.docker.internal` returns 403.

Restart `claude` and the `chrome-devtools` tools become available. If the [marketplace plugin](https://github.com/ChromeDevTools/chrome-devtools-mcp) is also enabled, disable it — it runs a bare `chrome-devtools-mcp` with no `--browser-url`, which tries to launch a browser that isn't in the container.

**Why stdio rather than an HTTP gateway.** Running the MCP on the host behind an HTTP gateway is the obvious alternative, but Claude Code applies much tighter deadlines to HTTP servers than to stdio ones: a per-request 60-second first-byte timer (which `lighthouse_audit` and trace recording routinely blow through) and a 5-minute idle window, against no per-request timer and a 30-minute idle window for stdio. A gateway also has to keep a session per client, which is another thing to expire out from under a long-thinking agent.

One trade-off: the opt-in extension and PWA tool categories need a pipe connection and are unavailable over `--browser-url`.

> **Security:** the debugging port gives full control of that Chrome profile to anything that can reach it. It binds to the host's `127.0.0.1`, reachable from containers only via Docker Desktop's `host.docker.internal` route. Don't browse anything sensitive in that profile.

## Running agents as services

`agent-service` runs an agent as a long-lived service, for example in Kubernetes:

| Command | Service |
|---|---|
| `agent-service claude` (default) | [Claude Code Remote Control](https://code.claude.com/docs/en/remote-control), driven from claude.ai/code or the Claude mobile app. Needs a TTY and stdin. |
| `agent-service opencode` | [OpenCode](https://opencode.ai) server and web UI on port 4096. Needs `OPENCODE_PASSWORD`; the user is `opencode`. |

Other arguments go to `claude remote-control` or `opencode serve`, e.g. `agent-service --permission-mode=auto`.

```bash
docker run -it --entrypoint tini -v claude-home:/home/agent -v "$PWD":/work -w /work \
    ghcr.io/mcfedr/agents-docker -- agent-service claude
```

`/home/agent` holds logins, settings and history, so it must persist; give each service its own. The first start
installs the current Node LTS and stable Rust there. OpenCode also reads `/etc/opencode/instructions/*.md`, if mounted.

> **Security:** anyone with the OpenCode password can run commands in the container, as OpenCode allows nearly all
> actions without asking by default.

To deploy OpenCode, set the image tag in `k8s/opencode.yaml` to a [release](https://github.com/mcfedr/agents-docker/releases), then:

```bash
kubectl -n claude-dev create secret generic opencode --from-literal=password="$(openssl rand -hex 24)"
kubectl apply -f k8s/opencode.yaml
kubectl -n claude-dev exec -it opencode-0 -- opencode auth login
```

## Releases

GitHub Actions builds the image for arm64 and amd64 on every push, as `ghcr.io/mcfedr/agents-docker:<commit SHA>`. Builds of `main`
that pass the smoke test are [released](https://github.com/mcfedr/agents-docker/releases), as `:v1.2.3` and `:latest`.
Release tags never move, so use those in deployments.

[git-cliff](https://git-cliff.org) picks the version and writes the notes from the
[conventional commits](https://www.conventionalcommits.org) since the last release: `feat:` is a minor version, `feat!:`
a major one, anything else a patch. `main` is also rebuilt every Monday to update the tools, as a patch release.

`main` only takes squashed pull requests, and their titles have to be conventional commits.

## Customisation

- **Tab colour** — Set the `IT2_TAB_COLOR` environment variable to a hex colour code (e.g. `FF0000` for red). The container defaults to red so you can visually distinguish it from host terminal tabs.
- **Node versions** — fnm is pre-installed with corepack enabled. Add a `.node-version` or `.nvmrc` file to your project and the correct version is activated on `cd`.
- **Per-project env** — direnv is hooked into zsh. Add a `.envrc` to any project directory for automatic environment variable loading.

## Volume mounts

The `agents` script mounts these host paths into the container:

| Host path | Container path | Mode |
|---|---|---|
| Current directory | Same path | read-write (delegated) |
| `~/.claude_agents` | `~/.claude` | read-write |
| `~/.claude.json` | `~/.claude.json` | read-write |
| `~/.codex_agents` | `~/.codex` | read-write |
| `~/.gemini_agents` | `~/.gemini` (Antigravity CLI) | read-write |
| `~/.aws_agents` | `~/.aws` | read-write |
| `~/.docker_agents` | `~/.docker` | read-write |
| `/var/run/docker.sock` | `/var/run/docker.sock` | read-write |
| `~/.ssh_agents` | `~/.ssh` | read-only |
| `~/.gitconfig_agents` | `~/.gitconfig` | read-only |
| `~/.npmrc` | `~/.npmrc` | read-only |
| `~/.netrc` | `~/.netrc` | read-only |
| `~/.config/gh` | `~/.config/gh` | read-only |
| `~/.config/glab-cli` | `~/.config/glab-cli` | read-only |
| `~/.kube_agents` | `~/.kube` | read-write |
| `~/.config/gcloud_agents` | `~/.config/gcloud` | read-write |
| `~/.azure_agents` | `~/.azure` | read-write |
| `~/.config/teams-cli_agents` | `~/.config/teams-cli` | read-write |
| `~/.config/acli` | `~/.config/acli` | read-only |
| `~/.config/atuin_agents` | `~/.config/atuin` | read-write |
| `~/.config/starship.toml` | `~/.config/starship.toml` | read-only |
| `~/.config/direnv` | `~/.config/direnv` | read-only |
| `~/.local/share/atuin_agents` | `~/.local/share/atuin` | read-write |
| `~/.local/share/direnv` | `~/.local/share/direnv` | read-write |

Several of these are per-context: the `agents` script picks a `_smartsuite`, `_edrone`, `_kidslox` or `_ekreative` suffixed variant (e.g. `~/.aws_agents_smartsuite`, `~/.kube_agents_ekreative`) based on the working directory (`~/projects/smartsuite`, `~/projects/edrone`, `~/projects/kidslox`, then the rest of `~/projects`), falling back to the unsuffixed path shown above. `make install` creates every variant. Each context's `~/.ssh_agents_*` should hold only that context's keys, with its git key as the default `id_ed25519` (plus its own `config` and `known_hosts`), so an agent in one project cannot use another project's keys. Likewise each `~/.gitconfig_agents_*` is a complete standalone config with that context's identity.

Make sure these host paths exist before running `agents`, or remove the corresponding `-v` lines from the script for any you don't need.
