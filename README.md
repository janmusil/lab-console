# Lab Console

A web console (lab steps + live terminal) that is **independent of the technology container** it
is attached to. The web app contains no product-specific code: any container that exposes a ttyd
terminal (and optionally a web UI) can be attached as the second container.

**One common console, one directory per technology.** `web-app/` is shared by all stacks; every
technology has its own directory with its own `podman-compose.yml`, `.env.example`, `.env`, the
wrapper that adds the web terminal, and its lab sets.

```
lab-console/
├── web-app/                      # COMMON console: nginx + static UI (no technology knowledge)
├── informix/                     # technology stack 1: IBM Informix
│   ├── podman-compose.yml        #   DB container spec + web app spec
│   ├── .env.example              #   sample configuration (copy to .env)
│   ├── .env                      #   your configuration (not in git)
│   ├── db/entrypoint-ext.sh      #   mounted into the DB container: starts ttyd, then the stock entrypoint
│   └── labs/                     #   mounted into the web app at /labs
│       ├── diagnostics-quickstart/   # 3 labs: diagnostics with onstat/onmode
│       ├── informix-for-newbies/     # 19 labs: modes ... backup ... InformixHQ
│       └── informix-15-new-features/ # 4 labs: Informix 15 topics
├── postgresql/                   # technology stack 2: PostgreSQL
│   ├── podman-compose.yml
│   ├── .env.example
│   ├── .env
│   ├── db/entrypoint-ext.sh      #   installs/starts ttyd as user postgres, then docker-entrypoint.sh
│   └── labs/
│       └── postgresql-for-newbies/   # 19 labs, 121 steps, 330 commands (all tested)
└── build-multiarch.sh            # multi-arch build of the common web-app image
```

Each lab set folder contains `lab-data.json` (labs, steps, commands) and an optional
`scripts.json` (script name -> source shown on hover).

The **console is identical for every technology**: same image `localhost/lab-console:latest`, same
container name `lab-console`, same port **8888** (second web UI proxy **8889**), same network
`lab-net`. Only three things differ per stack: the **database container**, the **configuration**
(`.env`) and the **labs** folder.

| Stack | Directory | Database container | Database ports | Direct terminal |
|---|---|---|---|---|
| Informix | `informix/` | `informix-db` | 9088 / 9090 | 7681 |
| PostgreSQL | `postgresql/` | `postgres-db` | 5432 | 7682 |

Because the console is the same everywhere, **run one stack at a time** and stop the other first
(`podman-compose down`, volumes are kept). The console is always at http://localhost:8888.
To add another technology, copy one stack directory, change the database service, the wrapper
script and the lab folder - `web-app/` stays untouched.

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

## Licence acceptance (required before the first start)

> **Note:** `DB_LICENSE` is intentionally empty by default. The database image only starts when
> the licence is accepted, so you must set it **manually** in `.env` before running
> `podman-compose up -d`:
>
> ```bash
> DB_LICENSE=accept
> ```
>
> If `DB_LICENSE` is empty (or `.env` does not exist), the database container does not start.
> By setting it to `accept` you confirm that you have read and agree to the licence terms of the
> database image. The value is passed to the container as `LICENSE`.


## Usage

Every command is run **inside the stack directory** (the compose file is named
`podman-compose.yml`, so with the podman built-in provider pass `-f podman-compose.yml`;
`podman-compose` itself finds it automatically).

```bash
cd informix                          # or: cd postgresql
cp .env.example .env                 # recommended: your own configuration
# Informix only: edit .env and set DB_LICENSE=accept  (REQUIRED, see "Licence acceptance")
podman-compose build web-app         # only the common web app is built; the DB image is pulled
podman-compose up -d                 # database + web console
podman-compose up -d web-app         # web console only
podman-compose up -d informix-db     # database only  (PostgreSQL: postgres-db)
podman-compose down                  # stop; the data volume is kept
```

Console: http://localhost:8888 (`WEB_PORT`) for every stack. Terminal: `/terminal/`. Health: `/health`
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
cp .env.example .env     # then edit .env
podman-compose up -d     # reads .env automatically
```

Where settings come from (highest priority first):

1. The shell, for a single run: `WEB_PORT=9000 podman-compose up -d`
2. The `.env` file next to the stack's `podman-compose.yml` (or a file given with `--env-file`)
3. If there is no `.env`: the defaults written in `podman-compose.yml` (`${NAME:-default}`).
   They are the same values as in `.env.example`, so the stack also starts without any `.env`.

`.env.example` itself is only a sample; compose never reads it. Compose cannot fall back to
`.env.example` on its own, which is why the same values are kept as defaults in the compose file:
**when you change a default in one, change it in the other.**

Why `.env` is recommended: it keeps your environment-specific values (ports, hostnames, image
tags, data volume) in one place that is not part of the project files. Keep it out of version
control.
Changes take effect when the container is recreated: `podman-compose up -d --force-recreate <service>`.

### Web console

| Variable | Default / sample value | Description |
|---|---|---|
| `WEB_PORT` | `8888` | Host port of the web console |
| `LABS_DIR` | `./labs` (inside the stack directory) | Host folder mounted read-only at `/labs`; one sub-folder per lab set |
| `WEB_IMAGE` | `localhost/lab-console:latest` | Image name used for build and run |
| `WEB_CONTAINER_NAME` | `lab-console` | Container name and hostname |

### Link to the database terminal

The web app does not depend on the database container; it only needs the address of a ttyd
terminal, resolved when a request arrives.

| Variable | Default / sample value | Description |
|---|---|---|
| `TERMINAL_HOST` | `informix-db` | Host running ttyd. Set it to use a database host outside this compose file |
| `TERMINAL_PORT` | `7681` | Port of that ttyd |

These are passed into the web-app container. `web-app/Dockerfile` carries generic placeholder
values (`lab-host`) as fallbacks for running the image on its own (`podman run`); compose always
passes the `.env` values. `HQ_HOST` / `HQ_PORT` (and `HQ_WEB_PORT` on the host) configure the
optional second web UI shown in a lab's second pane; point them at any web UI of the attached
container.

### Database container (Informix: `informix/.env.example`)

| Variable | Default / sample value | Description |
|---|---|---|
| `DB_IMAGE` | `icr.io/informix/informix-developer-database:latest` | Informix image; pin a tag such as `:14.10.FC9W1DE` or `:15.0.1.0.3` |
| `DB_CONTAINER_NAME` | `informix-db` | Container name |
| `DB_HOSTNAME` | `informix-db` | Hostname inside the network; also the default `TERMINAL_HOST` |
| `DB_SIZE` | `small` | Image sizing option: `small`, `medium` or `large` |
| `DB_LICENSE` | *(empty)* | Licence acceptance passed to the image as `LICENSE`. **Must be set to `accept` manually in `.env`**, otherwise the database container does not start |
| `DATA_VOLUME` | `ifmx-lab-data` | Volume holding the databases (`/opt/ibm/data`) |
| `DB_SQLI_PORT` | `9088` | Host port for Informix SQLI (onsoctcp) |
| `DB_DRDA_PORT` | `9090` | Host port for Informix DRDA |
| `TTYD_PORT` | `7681` | Host port of the ttyd terminal (the container side is always 7681) |

If you change `TTYD_PORT` for direct access, `TERMINAL_PORT` stays `7681`: the web app talks to
the container port over the compose network, not to the published host port.

### PostgreSQL stack (`postgresql/.env.example`)

Web console, network and terminal-link variables are the same as above; only `TERMINAL_HOST`
(`postgres-db`) and `HQ_HOST` differ. The database variables are:

| Variable | Default / sample value | Description |
|---|---|---|
| `DB_IMAGE` | `docker.io/library/postgres:17` | Stock image; any tag >= 15 works (`postgres:16`, `postgres:18`). Multi-arch: runs natively on Intel/AMD and Apple Silicon |
| `DB_CONTAINER_NAME` / `DB_HOSTNAME` | `postgres-db` | Container name / hostname (also the default `TERMINAL_HOST`) |
| `DB_PASSWORD` | `postgres` | Password of the `postgres` superuser for TCP logins from other hosts. **Lab use only** |
| `DB_NAME` | `postgres` | Database created on first start |
| `DATA_VOLUME` | `pg-lab-data` | Cluster (`/var/lib/postgresql/data`) |
| `BACKUP_VOLUME` | `pg-lab-backup` | WAL archive + backups (`/backup`) |
| `TBLSPC_VOLUME` | `pg-lab-tblspc` | Directory for the tablespace lab (`/tblspc`) |
| `PG_PORT` | `5432` | Host port of PostgreSQL |
| `TTYD_PORT` | `7682` | Host port of the ttyd terminal (container side is always 7681) |

No licence acceptance is needed. The stock image is not modified; the server is started with
`-c` options in the compose file: `pg_stat_statements` preloaded, a log file in `$PGDATA/log`,
slow-statement logging (>= 1 s), lock-wait and checkpoint logging, and **WAL archiving to
`/backup/wal`** (required by the backup and point-in-time-recovery labs). The wrapper
`postgresql/db/entrypoint-ext.sh` installs `curl`, downloads ttyd (needs internet on first start,
arm64 and amd64), puts the server tools (`pg_ctl`, `pg_waldump`, ...) on the PATH of the
`postgres` OS user and runs the terminal as that user.

### Network

| Variable | Default / sample value | Description |
|---|---|---|
| `NETWORK_NAME` | `lab-net` | Name of the shared network (the web app finds the database by hostname on it) |

### Fixed values (not configurable)

Set directly in `podman-compose.yml` for the database container: `KAIOOFF=1`,
`TTYD_PORT=7681` (container side), `privileged: true`, `platform: linux/amd64`.

## Platforms (Intel/AMD and Apple Silicon/ARM)

- **web-app**: runs natively on `linux/amd64` and `linux/arm64` (nginx-alpine + static files).
  `podman-compose build web-app` builds for the host platform. To get ONE image name that works
  on both, build a multi-arch manifest (tested: both variants serve the console and labs):
  ```bash
  ./build-multiarch.sh                                  # local manifest, amd64 + arm64
  ./build-multiarch.sh --push registry.example.com/lab-console:latest
  PLATFORMS="linux/amd64" ./build-multiarch.sh          # build one chosen platform only
  ```
  To run the multi-arch image, set `WEB_IMAGE` in `.env` to the name the script built.
- **postgres-db**: the official image is multi-arch and runs natively everywhere.
- **informix-db**: the IBM image is `linux/amd64` only. On Intel/AMD hosts it runs natively;
  on Apple Silicon it is emulated (`platform: linux/amd64` in the compose file).

## Adding a lab set

```bash
mkdir informix/labs/my-lab            # or postgresql/labs/my-lab
cp informix/labs/diagnostics-quickstart/*.json informix/labs/my-lab/   # edit lab-data.json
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
- Ports in `.env.example` are the defaults: console 8888/8889 for every stack; Informix
  9088/9090/7681; PostgreSQL 5432/7682 - they must be free on the host.
- The console container name and ports are the same in every stack, so only one stack can run at
  a time; run `podman-compose down` in the other stack directory first.
- Informix: the DB image is `linux/amd64` (emulated on Apple Silicon); first start takes about 30 s.
- Informix `informix-for-newbies`: the interactive `dbaccess` menu fails on the 15.0.1 image
  (`unexpected EOF on input (rgetkey)`), so lab 4 uses `INFO ...` statements instead.
  Not covered: crash/fast recovery, `ontape` restore, warm `onbar -r`. Labs 10-13 use `stores_demo`
  (created in Lab 5); Lab 13 drops and re-imports it.
- If `dbaccessdemo` hangs at "Dropping existing stores_demo database", another session still
  has the database open; close it and retry.
- The original L3 migration lab (needs L3 helper scripts inside the DB container) is not part of
  this project; `informix-15-new-features` covers its Informix 15 topics with stock utilities only.

### PostgreSQL for Newbies - what the 19 labs cover and how to run them
First look and psql - architecture - configuration (`ALTER SYSTEM`, reload/restart) - databases,
schemas, tables - sample data (200 000 orders) - psql survival - indexes and `EXPLAIN` - MVCC and
VACUUM - transactions, isolation, locks and deadlocks (two terminals) - storage, TOAST,
tablespaces - WAL and checkpoints - `pg_dump`/`pg_restore` - `pg_basebackup` and point-in-time
recovery - roles, privileges, row-level security, `pg_hba.conf` - monitoring (`pg_stat_*`,
`pg_stat_statements`, `pgbench`) - table maintenance (`REINDEX`, `CLUSTER`, `amcheck`) - `COPY`,
`file_fdw`, upsert - JSONB, GIN, trigram and full-text search - troubleshooting.

- Run the labs **in order**: lab 4 creates the database `shop` (schema `sales`), lab 5 fills it;
  labs 7-19 build on it. Every command was executed against the stock `postgres:17` image.
- Lab 9 uses the split terminal (T1/T2) for the lock demonstrations; steps that fail on purpose
  (constraint violations, `permission denied`, `deadlock detected`, lock timeout) say so.
- Labs 12-13 write to the `/backup` volume; lab 13 restores a base backup into `/tmp/restore` on
  port 5433, so the running server is never touched.
- Start from scratch: `cd postgresql && podman-compose down -v` (removes the three volumes).
- The terminal is a shell of the `postgres` OS user: `psql` needs no password (Unix socket is
  `trust`); `-h 127.0.0.1` is `trust` too, other addresses need `DB_PASSWORD`.
