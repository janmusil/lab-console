# PostgreSQL stack - notes

Platform description and user guide: [../README.md](../README.md). This file covers only what is
specific to PostgreSQL.

## Contents

| Item | Value |
|---|---|
| Database container | `postgres-db` (service `postgres-db`) |
| Image | `docker.io/library/postgres:17` (stock, not modified). Any tag >= 15 works (`postgres:16`, `postgres:18`) |
| Platform | multi-arch - runs natively on Intel/AMD and on Apple Silicon |
| Terminal user | the `postgres` OS user, login shell |
| Volumes | `pg-lab-data` (cluster, `/var/lib/postgresql/data`), `pg-lab-backup` (`/backup`: WAL archive and backups), `pg-lab-tblspc` (`/tblspc`: tablespace lab) |
| Host ports | 5432 (PostgreSQL), 7682 (direct ttyd) |
| Licence | none to accept |

## Prerequisites

The common prerequisites (podman, compose tool, internet access on the first start, free ports, browser) are listed in [README section 3.1](../README.md#31-prerequisites). In addition for PostgreSQL:

* **Licence:** none.
* **Architecture:** the image is multi-arch; it runs natively on Intel/AMD and ARM (Apple Silicon, Windows on ARM).
* **Resources:** about 2 CPU cores, 2 GB RAM and 5 GB free disk (the labs also write WAL archive and backups to `pg-lab-backup`).
* **Privileges:** the container is not privileged; rootless podman is sufficient.
* **Registry:** `docker.io` must be reachable.
* **Ports:** 5432 (PostgreSQL) and 7682 (direct terminal) free on the host.

## Start

```bash
cd postgresql
cp .env.example .env            # optional
podman-compose build web-app
podman-compose up -d
```

Console: http://localhost:8888. Start from scratch: `podman-compose down -v` (removes all three volumes).

## Environment variables (`postgresql/.env.example`)

The variables of the console and of the terminal link are described in the main README; only
`TERMINAL_HOST` (`postgres-db`) and `WEBPANE_HOST` differ.

| Variable | Default | Description |
|---|---|---|
| `DB_IMAGE` | `docker.io/library/postgres:17` | Stock image |
| `DB_CONTAINER_NAME` / `DB_HOSTNAME` | `postgres-db` | Container name / hostname (also the default `TERMINAL_HOST`) |
| `DB_PASSWORD` | `postgres` | Password of the `postgres` superuser for TCP logins from other hosts. **Lab use only** |
| `DB_NAME` | `postgres` | Database created on first start |
| `DATA_VOLUME` | `pg-lab-data` | Cluster |
| `BACKUP_VOLUME` | `pg-lab-backup` | WAL archive and backups (`/backup`) |
| `TBLSPC_VOLUME` | `pg-lab-tblspc` | Directory of the tablespace lab (`/tblspc`) |
| `PG_PORT` | `5432` | Host port of PostgreSQL |
| `TTYD_PORT` | `7682` | Host port of the ttyd terminal (container side is always 7681) |

## Server settings used by the labs

The image is not modified; the server is started with `-c` options in `podman-compose.yml`
(all visible with `SHOW` or `pg_settings`):

| Setting | Why |
|---|---|
| `shared_preload_libraries=pg_stat_statements` | query statistics (monitoring lab) |
| `logging_collector=on`, `log_directory=log`, `log_filename=postgresql.log` | readable log file in `$PGDATA/log` |
| `log_min_duration_statement=1000` | slow statements (>= 1 s) are logged |
| `log_line_prefix=%m [%p] %u@%d ` | timestamp, process id, user, database |
| `log_checkpoints=on`, `log_lock_waits=on`, `track_io_timing=on` | checkpoint and lock-wait logging, I/O timing |
| `archive_mode=on`, `wal_level=replica`, `archive_command=test ! -f /backup/wal/%f && cp %p /backup/wal/%f` | **WAL archiving to `/backup/wal`** - required by the backup and point-in-time-recovery labs |

`shm_size` of the container is 256 MB.

## The wrapper `db/entrypoint-ext.sh`

Mounted read-only; it

1. installs `curl` (only to download ttyd) and downloads the **ttyd** binary for the container's
   architecture (arm64 or amd64; needs internet on the first start);
2. writes the lab environment of the `postgres` OS user, at every start: `~/.bashrc` (puts the server
   tools `pg_ctl`, `pg_waldump`, `pg_controldata`, ... on the PATH, prompt, pager),
   `~/.psqlrc` (`\pset null '(null)'`, `\x auto`, ...) and `~/.profile` (so a login shell reads `.bashrc`);
3. creates `/backup/wal` and `/tblspc`, owned by `postgres`;
4. starts ttyd on port 7681 as the `postgres` user, in the background;
5. `exec`s the image's `docker-entrypoint.sh`.

No lab scripts are installed. Labs use only what ships with PostgreSQL: `psql`, `pg_dump`,
`pg_restore`, `pg_basebackup`, `pgbench`, `pg_waldump`, the contrib extensions, ...

## Authentication in the terminal

The terminal is a shell of the `postgres` OS user: `psql` needs **no password** (the Unix socket is
`trust`; `-h 127.0.0.1` is `trust` as well). Connections from other addresses need `DB_PASSWORD`.

## Lab set `postgresql-for-newbies`

19 labs, 121 steps, 330 commands. Every command was executed against the stock `postgres:17` image.

| Labs | Topic |
|---|---|
| 1-3 | First look, architecture, configuration (`ALTER SYSTEM`, reload and restart) |
| 4-5 | Databases, schemas, tables; sample data (200 000 orders) |
| 6-7 | `psql` survival; indexes and `EXPLAIN` |
| 8-9 | MVCC and VACUUM; transactions, isolation, locks and deadlocks (**two terminals**) |
| 10-11 | Storage, TOAST, tablespaces; WAL and checkpoints |
| 12-13 | `pg_dump` / `pg_restore`; `pg_basebackup` and point-in-time recovery |
| 14-15 | Roles, privileges, row-level security, `pg_hba.conf`; monitoring (`pg_stat_*`, `pg_stat_statements`, `pgbench`) |
| 16-17 | Table maintenance (`REINDEX`, `CLUSTER`, `amcheck`); `COPY`, `file_fdw`, upsert |
| 18-19 | JSONB, GIN, trigram and full-text search; troubleshooting |

### Dependencies and side effects

* **Run the labs in order.** Lab 4 creates the database `shop` (schema `sales`), lab 5 fills it; labs
  7-19 build on it.
* Lab 9 uses the split terminal (T1/T2) for the lock demonstrations. Steps that fail on purpose
  (constraint violations, `permission denied`, `deadlock detected`, lock timeout) say so.
* Labs 12-13 write to the `/backup` volume. Lab 13 restores a base backup into `/tmp/restore` and
  starts it on **port 5433**, so the running server is never touched.
* Lab 10 uses `/tblspc` for the tablespace demonstration; it is a separate volume and survives re-creation
  of the container.
* No lab of this set uses the second web pane (`WEBPANE_HOST`/`WEBPANE_PORT`); set them to a web UI such as
  pgAdmin only if you add one.

## License

The files of this stack (compose file, wrapper script, lab sets, notes) are licensed under the
[Apache License 2.0](../LICENSE). The database image itself is not part of this repository and stays
under its own license.
