# IBM Informix Lab Console

A web console (lab steps + live terminal) that is **independent of the Informix database container**.

```
ifmx-lab-console/
├── podman-compose.yml        # DB container spec + web app spec (single source of truth)
├── env.example               # optional overrides (copy to .env)
├── db/entrypoint-ext.sh      # mounted into the DB container: starts ttyd, then the stock entrypoint
├── labs/                     # mounted into the web app at /labs  (selectable lab material)
│   ├── diagnostics-quickstart/   # 3 labs: diagnostics with onstat/onmode
│   │   ├── lab-data.json     # labs, steps, commands (stock Informix utilities only)
│   │   └── scripts.json      # script name -> source shown on hover (optional)
│   ├── informix-for-newbies/     # 16 labs: modes, architecture, config, dbspaces, dbaccess, logs,
│   │   ├── lab-data.json     #   ontape/onbar backup, sessions & locks, users, table maintenance,
│   │   │                     #   data movement, performance, scheduler, troubleshooting
│   │   └── scripts.json
│   └── informix-15-new-features/ # 4 labs: small/large tables, external smart blobs, invisible
│       ├── lab-data.json     #   indexes, live query plan (split terminal); all commands tested
│       └── scripts.json      #   on the stock 15.0.1.0.3 developer image
├── labs-l3-optional/         # NOT mounted: L3 migration lab, needs the L3 helper scripts
└── web-app/                  # nginx + static UI (no lab content, no DB knowledge baked in)
```

## The three design points

1. **Selectable lab material in an external folder.** `LABS_DIR` (default `./labs`) is mounted
   read-only at `/labs`. Every sub-folder is one lab set. The header has a **Lab set** drop-down
   built from the folder listing, so adding a folder is enough; no rebuild, no restart.
2. **Web app is independent of the database container.** No `depends_on`, no database name in the
   image. The only link is the run-time setting `TERMINAL_HOST`/`TERMINAL_PORT` (a ttyd endpoint),
   resolved per request. The web app starts with the DB absent; `/terminal/` answers 503 until
   it is available, then works without restarting the web app.
3. **Database container is defined in `podman-compose.yml`** and uses the **unmodified stock image**
   `icr.io/informix/informix-developer-database:latest` (image, privileges, ports, environment,
   data volume). The DB can run without the web app and vice versa.

### Database server: stock IBM image, default utilities only
The image is the one described in IBM's "Creating an Informix container" documentation, pulled from
the IBM Container Registry (`icr.io/informix/informix-developer-database`). `latest` is currently
**Informix 15.0.1.0.3 Developer Edition**; other tags (`15.0.1.0.3`, `14.10.FC9W1DE`, `14.10.FC7W1DE`)
can be selected with `DB_IMAGE`. (The old Docker Hub `ibmcom/...` copy is a 2022 build of 14.10.)

Nothing from the L3 lab (`chenv_14`, `create_tables`, Informix 15, ...) is installed. The only
addition is `db/entrypoint-ext.sh`, mounted read-only, which starts a ttyd web terminal
(downloaded on first start, needs internet) and then runs the image's own entrypoint. Login shells
get the image's environment (`INFORMIXDIR`, `PATH`, `INFORMIXSERVER`). Lab sets may therefore use
only what ships with the image: `onstat`, `oncheck`, `dbaccess`, `dbschema`, `dbaccessdemo`, ...
Data lives in the volume `ifmx-lab-data`.

## Usage

```bash
cd ifmx-lab-console
cp env.example .env                  # recommended: your own configuration
podman-compose build web-app         # only the web app is built; the DB image is pulled
podman-compose up -d                 # database + web console
podman-compose up -d web-app         # web console only
podman-compose up -d informix-db     # database only
podman-compose down
```

Console: http://localhost:8080 (`WEB_PORT`). Terminal: `/terminal/`. Health: `/health`
(web app only, does not probe the DB).

Use a database host that is not part of this compose file:

```bash
# set TERMINAL_HOST=db.example.com in .env, or for one run:
TERMINAL_HOST=db.example.com podman-compose up -d web-app
```

## Environment variables

**Recommended: use a `.env` file.** Create it once from the sample and adjust it to your
environment:

```bash
cp env.example .env      # then edit .env
podman-compose up -d     # reads .env automatically
```

Where settings come from (highest priority first):

1. The shell, for a single run: `WEB_PORT=9000 podman-compose up -d`
2. The `.env` file next to `podman-compose.yml` (or a file given with `--env-file`)
3. If there is no `.env`: the defaults written in `podman-compose.yml` (`${NAME:-default}`).
   They are the same values as in `env.example`, so the stack also starts without any `.env`.

`env.example` itself is only a sample; compose never reads it. Compose cannot fall back to
`env.example` on its own, which is why the same values are kept as defaults in the compose file:
**when you change a default in one, change it in the other.**

Why `.env` is recommended: it keeps your environment-specific values (ports, hostnames, image
tags, data volume) in one place that is not part of the project files. Keep it out of version
control.
Changes take effect when the container is recreated: `podman-compose up -d --force-recreate <service>`.

### Web console

| Variable | Default / sample value | Description |
|---|---|---|
| `WEB_PORT` | `8080` | Host port of the web console |
| `LABS_DIR` | `./labs` | Host folder mounted read-only at `/labs`; one sub-folder per lab set |
| `WEB_IMAGE` | `localhost/ifmx-lab-console:latest` | Image name used for build and run |
| `WEB_CONTAINER_NAME` | `ifmx-lab-console` | Container name and hostname |

### Link to the database terminal

The web app does not depend on the database container; it only needs the address of a ttyd
terminal, resolved when a request arrives.

| Variable | Default / sample value | Description |
|---|---|---|
| `TERMINAL_HOST` | `informix-db` | Host running ttyd. Set it to use a database host outside this compose file |
| `TERMINAL_PORT` | `7681` | Port of that ttyd |

These are passed into the web-app container. `web-app/Dockerfile` carries the same two values as
fallbacks for running the image on its own (`podman run`); compose always passes the `.env` values.

### Database container

| Variable | Default / sample value | Description |
|---|---|---|
| `DB_IMAGE` | `icr.io/informix/informix-developer-database:latest` | Informix image; pin a tag such as `:14.10.FC9W1DE` or `:15.0.1.0.3` |
| `DB_CONTAINER_NAME` | `informix-db` | Container name |
| `DB_HOSTNAME` | `informix-db` | Hostname inside the network; also the default `TERMINAL_HOST` |
| `DB_SIZE` | `small` | Image sizing option: `small`, `medium` or `large` |
| `DATA_VOLUME` | `ifmx-lab-data` | Volume holding the databases (`/opt/ibm/data`) |
| `DB_SQLI_PORT` | `9088` | Host port for Informix SQLI (onsoctcp) |
| `DB_DRDA_PORT` | `9090` | Host port for Informix DRDA |
| `TTYD_PORT` | `7681` | Host port of the ttyd terminal (the container side is always 7681) |

If you change `TTYD_PORT` for direct access, `TERMINAL_PORT` stays `7681`: the web app talks to
the container port over the compose network, not to the published host port.

### Network

| Variable | Default / sample value | Description |
|---|---|---|
| `NETWORK_NAME` | `ifmx-net` | Name of the shared network (the web app finds the database by hostname on it) |

### Fixed values (not configurable)

Set directly in `podman-compose.yml` for the database container: `LICENSE=accept`, `KAIOOFF=1`,
`TTYD_PORT=7681` (container side), `privileged: true`, `platform: linux/amd64`.

## Platforms (Intel/AMD and Apple Silicon/ARM)

- **web-app**: runs natively on `linux/amd64` and `linux/arm64` (nginx-alpine + static files).
  `podman-compose build web-app` builds for the host platform. To get ONE image name that works
  on both, build a multi-arch manifest (tested: both variants serve the console and labs):
  ```bash
  ./build-multiarch.sh                                  # local manifest, amd64 + arm64
  ./build-multiarch.sh --push registry.example.com/ifmx-lab-console:latest
  PLATFORMS="linux/amd64" ./build-multiarch.sh          # build one chosen platform only
  ```
  To run the multi-arch image, set `WEB_IMAGE` in `.env` to the name the script built.
- **informix-db**: the IBM image is `linux/amd64` only. On Intel/AMD hosts it runs natively;
  on Apple Silicon it is emulated (`platform: linux/amd64` in the compose file).

## Adding a lab set

```bash
mkdir labs/my-lab
cp labs/diagnostics-quickstart/*.json labs/my-lab/   # edit lab-data.json
```
Reload the page and pick `my-lab` in the **Lab set** drop-down. `lab-data.json` format:
`title`, `subtitle`, `defaultLabId`, `labs[] { id, tabTitle, env, title, description,
splitTerminal?, steps[] { title, tag, explanation, commands[], targetTerminal? } }`.

The header has a compact **− / +** control (`Lab` / `Term`) for the lab text (left, 70-200 %, step 10) and for the
terminal (right, 8-32 px, step 1); clicking the value resets it. Both are stored in the browser
and re-applied on reload and on *Reconnect*.

The vertical divider between the lab text and the terminal can be **dragged** (lab panel 240 px up
to the window width minus 300 px); **double-click** it to reset to 440 px. The width is stored in
the browser and the terminal refits its rows and columns.

Commands that do not fit in their cell show the **full command in a tooltip** on hover (after a
short delay), formatted one pipeline stage per line with coloured command, options, strings and
variables. Each command cell starts with a `$` prompt sign; clicking still runs it.

`✏️ Edit Labs` opens the visual editor for the selected lab set. *Save & Apply* is stored in
the browser (per lab set); *Download* gives you a `lab-data.json` to copy into the folder.

## Notes
- Ports in `env.example` are the defaults; 8080/9088/9090/7681 must be free on the host.
- Only one stack can own `container_name: informix-db`; stop the old stack first
  (`../purge.sh`) or set `DB_CONTAINER_NAME`.
- The DB image is `linux/amd64` (emulated on Apple Silicon); first start takes about 30 s.
- `informix-for-newbies`: the interactive `dbaccess` menu fails on the 15.0.1 image
  (`unexpected EOF on input (rgetkey)`), so lab 4 uses `INFO ...` statements instead.
  Not covered: crash/fast recovery, `ontape` restore, warm `onbar -r`. Labs 10-13 use `stores_demo`
  (created in Lab 5); Lab 13 drops and re-imports it.
- If `dbaccessdemo` hangs at "Dropping existing stores_demo database", another session still
  has the database open; close it and retry.
- To use the L3 migration lab you would have to provide its helper scripts in the DB container;
  that is intentionally not part of this setup (`labs-l3-optional/` is kept for reference only).
