# IBM Informix stack - notes

Platform description and user guide: [../README.md](../README.md). This file covers only what is
specific to Informix.

## Contents

| Item | Value |
|---|---|
| Database container | `informix-db` (service `informix-db`) |
| Image | `icr.io/informix/informix-developer-database:latest` (stock, not modified) |
| Edition | `latest` is **Informix 15.0.1.0.3 Developer Edition**. Other tags: `15.0.1.0.3`, `14.10.FC9W1DE`, `14.10.FC7W1DE` (select with `DB_IMAGE`). The old Docker Hub `ibmcom/...` copy is a 2022 build of 14.10. |
| Platform | `linux/amd64` only - native on Intel/AMD, **emulated on Apple Silicon** (`platform: linux/amd64`) |
| Terminal user | the `informix` OS user, login shell (`INFORMIXDIR`, `PATH`, `INFORMIXSERVER` come from the image's environment) |
| Data volume | `ifmx-lab-data` mounted at `/opt/ibm/data` |
| Host ports | 9088 (SQLI, onsoctcp), 9090 (DRDA), 7681 (direct ttyd) |
| Privileged | yes (shared memory, raw devices) |

## Prerequisites

The common prerequisites (podman, compose tool, internet access on the first start, free ports, browser) are listed in [README section 3.1](../README.md#31-prerequisites). In addition for Informix:

* **Licence:** accept it with `DB_LICENSE=accept` in `.env` (next section).
* **Privileged container:** podman must run rootful (`podman machine init --rootful` on macOS/Windows).
* **Architecture:** the image is `linux/amd64`. On Apple Silicon and Windows on ARM it is emulated, so allow extra time at start.
* **Resources:** about 2 CPU cores, 4 GB RAM and 10 GB free disk (`DB_SIZE=small` is the default; `medium` and `large` need more).
* **Registry:** `icr.io` must be reachable (no login is needed for the developer image).
* **Ports:** 9088 (SQLI), 9090 (DRDA) and 7681 (direct terminal) free on the host.

## Licence acceptance (required)

`DB_LICENSE` is **empty on purpose**. The image starts only when the licence is accepted. Set it
manually in `.env` before the first start:

```bash
cp .env.example .env
# edit .env:
DB_LICENSE=accept
```

If `DB_LICENSE` is empty, or `.env` does not exist, the database container does not start. By setting
it to `accept` you confirm that you have read and agree to the licence terms of the image. The value
is passed to the container as `LICENSE`.

## Start

```bash
cd informix
cp .env.example .env            # set DB_LICENSE=accept
podman-compose build web-app
podman-compose up -d            # first start takes about 30 s
```

Console: http://localhost:8888. Start from scratch: `podman-compose down -v`.

## Environment variables (`informix/.env.example`)

The variables of the console and of the terminal link are described in the main README.

| Variable | Default | Description |
|---|---|---|
| `DB_IMAGE` | `icr.io/informix/informix-developer-database:latest` | Image; pin a tag such as `:14.10.FC9W1DE` or `:15.0.1.0.3` |
| `DB_CONTAINER_NAME` | `informix-db` | Container name |
| `DB_HOSTNAME` | `informix-db` | Hostname on the network; also the default `TERMINAL_HOST` |
| `DB_SIZE` | `small` | Image sizing option: `small`, `medium` or `large` |
| `DB_LICENSE` | *(empty)* | **Must be `accept`**, see above |
| `DATA_VOLUME` | `ifmx-lab-data` | Volume with the databases (`/opt/ibm/data`) |
| `DB_SQLI_PORT` | `9088` | Host port for SQLI |
| `DB_DRDA_PORT` | `9090` | Host port for DRDA |
| `TTYD_PORT` | `7681` | Host port of the ttyd terminal (container side is always 7681) |
| `WEBPANE_HOST` / `WEBPANE_PORT` | `informix-db` / `8080` | Where InformixHQ runs (started by lab 19) |
| `WEBPANE_PROXY_PORT` | `8889` | Host port of the proxy that shows InformixHQ next to the terminal |

Fixed in `podman-compose.yml`: `KAIOOFF=1`, `TTYD_PORT=7681` (container side), `privileged: true`,
`platform: linux/amd64`.

## The wrapper `db/entrypoint-ext.sh`

The only addition to the stock image. Mounted read-only; it

1. appends a block to `/home/informix/.bashrc` that sets `KAIOOFF=1` and sources
   `/opt/ibm/scripts/informix_inf.env`, so every new shell has the Informix environment;
2. downloads the ttyd binary (x86_64, needs internet on the first start) to `/tmp/ttyd`;
3. starts ttyd on port 7681 running `/bin/bash --login`, in the background;
4. `exec`s the image's own entrypoint (`dinit ... informix_entry.sh`).

No lab scripts are installed. Labs use only what ships with the image: `onstat`, `oncheck`,
`onmode`, `ontape`, `onbar`, `onpsm`, `dbaccess`, `dbschema`, `dbaccessdemo`, `dbexport`, ...
Nothing from the original L3 migration lab (`chenv_14`, `create_tables`, ...) is installed.

## Lab sets

| Lab set | Labs | Content |
|---|---|---|
| `informix-for-newbies` | 19 | Modes, architecture, configuration, dbspaces and chunks, `dbaccess` and the demo database, `oncheck`, logs and checkpoints, managing logs, `ontape`, `onbar` and PSM, sessions and locks, users and privileges, table maintenance, data movement, performance, scheduler, page structure, troubleshooting, InformixHQ |
| `informix-15-new-features` | 4 | LARGE and SMALL tables, external smart blobs, invisible indexes, live query plan (two terminals) |
| `diagnostics-quickstart` | 3 | Short `onstat`/`oncheck`/`sysmaster` health checks |

### Dependencies between labs of `informix-for-newbies`

* **Lab 5 (`dbaccess` and the demo database) creates `stores_demo`.** Labs 11 (Sessions and Locks),
  13 (Table Maintenance), 14 (Data Movement) and 17 (Page Structure) need it.
* Lab 14 drops and re-imports `stores_demo` and needs **no other session connected to it**.
* Labs 9 and 10 write backups under `/opt/ibm/data` (`backup/ontape`, `psm`, `ltape`) and clean up at their end.
* Lab 19 (InformixHQ) uses the **second web pane**: the lower right pane shows InformixHQ through the
  console proxy on port **8889** (`WEBPANE_PROXY_PORT`). The default HQ login is `admin` / `admin`; the lab
  changes the password at the first login. HQ itself runs inside the database container on port 8080.
* Not covered by the labs: crash/fast recovery, `ontape` restore, warm `onbar -r`.

### Lab set `informix-15-new-features`

Lab 4 uses two terminals: the query runs in Terminal 1, the inspection in Terminal 2.

## Known issues

* The interactive `dbaccess` menu can fail on the 15.0.1 image with
  `unexpected EOF on input (rgetkey)` in the web terminal. The labs use command-line mode
  (`echo '...' | dbaccess db -`) and `INFO ...` statements instead.
* If `dbaccessdemo` hangs at *"Dropping existing stores_demo database"*, another session still has
  the database open. Close that session (find it with `onstat -g ses`) and run the command again.
* Apple Silicon: the image is emulated; allow extra time at start.

## License

The files of this stack (compose file, wrapper script, lab sets, notes) are licensed under the
[Apache License 2.0](../LICENSE). The database image itself is not part of this repository and stays
under its own license. You accept the IBM license with `DB_LICENSE=accept`.
