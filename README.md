# kurly-kurly

> "kurly-kurly" is a playful name inspired by a mix of the Linux tool `curl` and
> the Russian onomatopoeic phrase *"курлы-курлы"*, which mimics the soft cooing
> sound of birds (often cranes).
>
> Originally, the project started as a lightweight HTTP monitoring tool built
> around `curl`, which influenced the name. However, it has since been completely
> rewritten in Go and no longer depends on `curl` internally.
>
> Today, the name is mostly metaphorical: it represents a small, continuously
> "chirping" monitoring system that regularly checks services and reports their
> status — like a bird making periodic calls in the background.

## Components

A single binary with three modes selected by the `MODE` environment variable:

| Mode       | Description                                                        |
|------------|--------------------------------------------------------------------|
| `server`   | Web UI + API that stores check results in MySQL.                   |
| `agent`    | Runs on a target host, performs checks, reports back to the server.|
| `exporter` | Ships check results from MySQL to VictoriaMetrics.                 |

## Install

One-liner (Linux):

```sh
curl -fsSL https://raw.githubusercontent.com/dimonyga/kurly-kurly/main/install.sh | bash
```

Options:

```sh
curl -fsSL .../install.sh | bash -s -- --version v1.2.3 --prefix /usr/local/bin
```

Environment variables: `KURLY_REPO`, `KURLY_VERSION`, `KURLY_PREFIX`.

## Build from source

```sh
go build -trimpath -ldflags="-s -w" -o kurly-kurly .
```

## Supported architectures

CI produces release binaries for:

- `linux/x86` (i386)
- `linux/x86_64` (amd64)
- `linux/arm` (armv7)
- `linux/aarch64` (arm64)
- `linux/mips`

## Running

### Server

```sh
MODE=server \
DB_DSN="user:pass@tcp(host:3306)/kurly?parseTime=true" \
HTTP_ADDR=":8080" \
WEB_USER=admin WEB_PASSWORD=secret \
kurly-kurly
```

### Agent

```sh
MODE=agent \
SERVER_URL="https://kurly.example.com" \
AGENT_TOKEN="…" \
CHECK_INTERVAL_SEC=60 \
kurly-kurly
```

### Exporter

The exporter periodically reads fresh rows from the monthly `results_YYYY_MM`
tables and pushes them to VictoriaMetrics via `/api/v1/import`. Cursor state is
persisted in the `vm_export_state` table (created automatically). Fully
exported tables from past months are dropped automatically after the current
month is at least 48 hours old.

Emitted metrics (labels include `server_id`, `agent_id`, `server_url`,
`server_name`, `server_anon`, `agent_name`, `agent_anon`):

- `kurly_check_success` — 1 if the check succeeded, 0 otherwise
- `kurly_check_http_code` — HTTP status code
- `kurly_check_connect_ms` — TCP connect time, ms
- `kurly_check_ttfb_ms` — time to first byte, ms
- `kurly_check_total_ms` — total request time, ms

Required environment:

| Variable              | Default | Description                             |
|-----------------------|---------|-----------------------------------------|
| `MODE`                | —       | Must be `exporter`.                     |
| `DSN`                 | —       | MySQL DSN (same DB as the server).      |
| `VMURL`               | —       | VictoriaMetrics base URL.               |
| `EXPORT_INTERVAL_SEC` | `60`    | Seconds between export runs.            |
| `EXPORT_BATCH`        | `5000`  | Rows per SELECT/POST batch.             |

Run manually:

```sh
MODE=exporter \
DSN="user:pass@tcp(host:3306)/kurly?parseTime=true" \
VMURL="http://victoriametrics:8428" \
EXPORT_INTERVAL_SEC=60 EXPORT_BATCH=5000 \
kurly-kurly
```

Run as a systemd unit:

```sh
sudo install -m 0644 kurly-exporter.service /lib/systemd/system/
sudo install -m 0644 sysconfig-exporter /etc/sysconfig/kurly-exporter
# edit /etc/sysconfig/kurly-exporter
sudo systemctl daemon-reload
sudo systemctl enable --now kurly-exporter
journalctl -u kurly-exporter -f
```

## systemd

The following unit files are shipped; each reads its environment from the
matching file in `/etc/sysconfig/`:

| Unit                      | Env file                      |
|---------------------------|-------------------------------|
| `kurly-server.service`    | `/etc/sysconfig/kurly-server` |
| `kurly-agent.service`     | `/etc/sysconfig/kurly-agent`  |
| `kurly-exporter.service`  | `/etc/sysconfig/kurly-exporter` |

All three run as the `kurly` system user (created by the RPM pre-install
hook).

## Build an RPM

Requires [`fpm`](https://github.com/jordansissel/fpm) and `rpmbuild`:

```sh
GOOS=linux GOARCH=amd64 CGO_ENABLED=0 \
  go build -trimpath -ldflags="-s -w" -o kurly-kurly .

VERSION=1.0.0
fpm -s dir -t rpm -n kurly-kurly -v "$VERSION" --rpm-dist el9 \
    --before-install rpm-pre-install.sh \
    --config-files /etc/sysconfig/kurly-server \
    --config-files /etc/sysconfig/kurly-agent \
    --config-files /etc/sysconfig/kurly-exporter \
    kurly-kurly=/usr/bin/kurly-kurly \
    kurly-server.service=/lib/systemd/system/kurly-server.service \
    kurly-agent.service=/lib/systemd/system/kurly-agent.service \
    kurly-exporter.service=/lib/systemd/system/kurly-exporter.service \
    sysconfig-server=/etc/sysconfig/kurly-server \
    sysconfig-agent=/etc/sysconfig/kurly-agent \
    sysconfig-exporter=/etc/sysconfig/kurly-exporter
```

Install and enable:

```sh
sudo dnf install ./kurly-kurly-*.rpm
sudo systemctl enable --now kurly-server    # or kurly-agent / kurly-exporter
```

The same recipe is used by `.gitlab-ci.yml` to build tagged releases into the
internal `/opt/repo` yum repository.
