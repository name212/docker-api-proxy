# docker-api-proxy

Docker Engine API reverse proxy with token-based authentication and role-based path/method access control (RBAC).

Acts as an HTTP/Unix-socket proxy in front of `/run/docker.sock` (or a TCP Docker endpoint), stripping the `/vX.YY` API version prefix and checking each request against allow-list regular expressions assigned to a user's roles.

## Features

- **Token authentication** via the `X-Auth-Token` HTTP header (compatible with `DOCKER_CUSTOM_HEADERS`).
- **Role-based access control (RBAC)** with built-in roles (`root`, `composeDeployer`, `healthChecker`) and custom regex-based roles with inheritance.
- **Flexible listener & upstream:** listens on a Unix socket (`unixSocketPath`) or TCP address (`bindAddress`), and proxies to either a local Unix socket or remote TCP Docker daemon (`dockerAddress`).
- **Health probes:** unauthenticated `/_healthz` (liveness) and `/_readyz` (upstream Docker `/_ping` check) endpoints.
- **Strict security checks:** enforces `root:root` ownership and `0600` permissions on configuration files at startup.

---

## Download

Pre-built release bundles (containing the `docker-api-proxy` binary, `install.sh`, `docker-api-proxy-prepare-user.sh`, systemd service, and default configs) are available on the [Releases](https://github.com/name212/docker-api-proxy/releases "docker-api-proxy GitHub Releases") page:

- [**Linux amd64:**](https://github.com/name212/docker-api-proxy/releases/download/v0.4.0/docker-api-proxy-linux-amd64.tar.gz) - `https://github.com/name212/docker-api-proxy/releases/download/v0.4.0/docker-api-proxy-linux-amd64.tar.gz`
- [**Linux arm64:**](https://github.com/name212/docker-api-proxy/releases/download/v0.4.0/docker-api-proxy-linux-arm64.tar.gz) - `https://github.com/name212/docker-api-proxy/releases/download/v0.4.0/docker-api-proxy-linux-arm64.tar.gz`

---

## Installation & Upgrade

> **Default user notice:** Out of the box, the bundled `/etc/docker-api-proxy/users.conf.yaml` only configures the `Checker` user (`healthChecker` role) with a placeholder token. You must edit `users.conf.yaml` to set strong tokens (minimum 16 characters) and add your own users/roles (such as `composeDeployer` or `root`).

### 1. Download and extract the release bundle (as `root`)

```bash
VERSION="v0.4.0"
ARCH="amd64" # or arm64

mkdir -p /tmp/docker-api-proxy
curl -fsSL "https://github.com${VERSION}/docker-api-proxy-linux-${ARCH}.tar.gz" \
  | tar -xz -C /tmp/docker-api-proxy
cd /tmp/docker-api-proxy
```

### 2. Run the installer

By default, `./install.sh` interactively prompts for confirmation before creating directories, copying files, setting permissions (`root:root`, `0600`/`0700`), and restarting systemd:

```bash
sudo ./install.sh
```

To answer `yes` to all prompts automatically (non-interactive mode), pass `FORCE_DO=true`:

```bash
sudo FORCE_DO=true ./install.sh
```

> **Upgrading:** When upgrading an existing installation, `./install.sh` automatically stops `docker-api-proxy.service`, updates `/usr/local/bin/docker-api-proxy`, `/usr/local/bin/docker-api-proxy-prepare-user`, and the systemd unit, **skips overwriting existing `*.conf.yaml` files**, and restarts the service.

### 3. Configure users and tokens

Edit `/etc/docker-api-proxy/users.conf.yaml` (must remain owned by `root:root` with mode `0600`).

**Note:** Whenever you modify the application config (`/etc/docker-api-proxy/app.conf.yaml`) or the users/roles config (`/etc/docker-api-proxy/users.conf.yaml`), you must restart the systemd service for the changes to take effect:

```bash
sudo chmod 600 /etc/docker-api-proxy/users.conf.yaml
sudo systemctl restart docker-api-proxy.service
```


### 4. View service logs

To check proxy logs (including authentication and access denials):

```bash
sudo journalctl -u docker-api-proxy.service -f
```

## Configuration

### Proxy Config (`/etc/docker-api-proxy/app.conf.yaml`)

```yaml
# Listen on Unix socket (mutually exclusive with bindAddress)
unixSocketPath: "/run/docker-api-proxy/docker-proxy.socket"

# Or listen on TCP address
# bindAddress: "127.0.0.1:8081"

# Upstream Docker daemon address (default: /run/docker.sock)
# dockerAddress: "/run/docker.sock"

# Path to users & roles config (required; must be root:root and 0600)
usersConfigPath: "/etc/docker-api-proxy/users.conf.yaml"

# Optional PID file
# pidFile: "/run/docker-api-proxy/docker-api-proxy.pid"

# Logging: DEBUG | INFO | WARN | ERROR (default: DEBUG)
logLevel: "INFO"

# Log format: json | text (default: json)
logFormat: "json"
```

### Built-in Roles

| Role | Description |
| :--- | :--- |
| `healthChecker` | Allows `GET` and `HEAD` on `/_ping` (required by Docker CLI before executing commands). |
| `composeDeployer` | Minimal privileges for `docker compose` deployments (inherits `healthChecker`). Allows daemon `/version` & `/info`, image inspect/pull, network inspect/create/delete, volume inspect/create, and container inspect/create/lifecycle/delete. Denies `exec`, `logs`, `attach`, `build`, `push`, image deletion, and volume deletion. |
| `root` | Full access (`.*`) to all Docker Engine API endpoints and HTTP methods. |

---

## Client Usage

Set `DOCKER_HOST` and `DOCKER_CUSTOM_HEADERS` with the user's token:

```bash
export DOCKER_HOST="unix:///run/docker-api-proxy/docker-proxy.socket"
export DOCKER_CUSTOM_HEADERS="X-Auth-Token=YOUR-TOKEN-MIN-16-CHARS"

docker ps
docker compose up -d
```

### Helper Script for Interactive Linux Users

To configure an interactive shell alias (`~/.docker_bash_alias` sourced from `~/.bashrc`) for a local Linux user (requires [`yq`](https://github.com "yq YAML processor")):

```bash
sudo docker-api-proxy-prepare-user --linux-user deploy --proxy-user Deployer
```

---

## CLI Flags

```text
-c, --proxy-config-path string         YAML proxy config path (other server flags are skipped if set)
    --server-unix-socket-path string   Unix socket path to bind
    --server-bind-address string       TCP address to bind
    --docker-address string            Upstream Docker address or socket (default "/run/docker.sock")
    --server-users-config-path string  Path to users config YAML (must be root:root, 0600)
    --server-pid-file string           Path to write PID file
    --log-level string                 Log level: DEBUG, INFO, WARN, ERROR (default "DEBUG")
    --log-format string                Log format: json, text (default "json")
```

---

## Development

```bash
make go/test          # Run unit tests
make go/lint          # Run golangci-lint
make go/check/license # Verify license headers
make release/local    # Build Linux amd64/arm64 release tarballs in .release/
```

## License

MIT License — see [LICENSE](LICENSE) for details.
