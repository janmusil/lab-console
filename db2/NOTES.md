# IBM Db2 stack - notes

Platform description and user guide: [../README.md](../README.md). This file covers only what is
specific to Db2.

## Contents

| Item | Value |
|---|---|
| Database container | `db2-db` (service `db2-db`) |
| Image | `icr.io/db2_community/db2:latest` - **Db2 12.1 Community Edition** (stock, not modified) |
| Platform | `linux/amd64` only - **emulated on Apple Silicon** (`platform: linux/amd64`) |
| Community Edition limits | 8 GB memory, 4 cores |
| Terminal user | `db2inst1` (instance owner), login shell via `su - db2inst1`; `db2` needs no password locally |
| Data volume | `db2-lab-data` mounted at `/database` with `suid,exec,dev` (instance, databases, `/database/backup`, `/database/archive`) |
| Host ports | 50000 (Db2), 7683 (direct ttyd) |
| Privileged | yes (required by the image) |

## Prerequisites

The common prerequisites (podman, compose tool, internet access on the first start, free ports, browser) are listed in [README section 3.1](../README.md#31-prerequisites). In addition for Db2:

* **Licence:** accept it with `DB_LICENSE=accept` in `.env` (next section).
* **Privileged container:** podman must run rootful (`podman machine init --rootful` on macOS/Windows).
* **Architecture:** the image is `linux/amd64`. On Apple Silicon and Windows on ARM it is emulated; `CREATE DATABASE` and `db2sampl` then take 1-2 minutes each.
* **Resources:** 4 CPU cores and 8 GB RAM (the Community Edition limit; give the podman machine at least this), about 15 GB free disk (see *Disk space* under *Known issues*).
* **Registry:** `icr.io` must be reachable.
* **Ports:** 50000 (Db2) and 7683 (direct terminal) free on the host.
* **First start:** Db2 creates its instance, which takes several minutes.

## Licence acceptance (required)

`DB_LICENSE` is **empty on purpose**. The Db2 container refuses to start until the licence is
accepted. Set it manually in `.env`:

```bash
cp .env.example .env
# edit .env:
DB_LICENSE=accept
```

Or for one run: `DB_LICENSE=accept podman-compose up -d db2-db`. The value is passed to the image as
`LICENSE`. By setting it to `accept` you confirm that you have read and agree to the licence terms.

## Start

```bash
cd db2
cp .env.example .env            # set DB_LICENSE=accept
podman-compose build web-app
podman-compose up -d
```

The **first start takes several minutes**: the image creates the instance and the database
`TESTDB` (about 90 s under emulation). The terminal appears when the image's setup has finished.
Start from scratch: `podman-compose down -v`.

## Environment variables (`db2/.env.example`)

The variables of the console and of the terminal link are described in the main README;
`TERMINAL_HOST` is `db2-db`.

| Variable | Default | Description |
|---|---|---|
| `DB_IMAGE` | `icr.io/db2_community/db2:latest` | Image (Db2 12.1, amd64) |
| `DB_CONTAINER_NAME` / `DB_HOSTNAME` | `db2-db` | Container name / hostname |
| `DB_LICENSE` | *(empty)* | **Must be `accept`**, see above |
| `DB_PASSWORD` | `db2lab123` | Password of the instance owner `db2inst1` **and** of the OS users `alice` and `bob`. **Lab use only** |
| `DB_NAME` | `testdb` | Database the image creates on first start |
| `DB_AUTOCONFIG` | `false` | `true` lets the image auto-tune memory (needs more RAM); `false` keeps the lab small |
| `DATA_VOLUME` | `db2-lab-data` | `/database` |
| `DB_PORT` | `50000` | Host port of Db2 |
| `TTYD_PORT` | `7683` | Host port of the ttyd terminal (container side is fixed 7681) |

Fixed in `podman-compose.yml`: `DB2INSTANCE=db2inst1`, `ARCHIVE_LOGS=false`, `TTYD_PORT=7681`
(container side), `privileged: true`, `platform: linux/amd64`. The volume must be mounted with
`suid,exec,dev`, otherwise `db2start` fails with `SQL1042C`.

## The wrapper `db/entrypoint-ext.sh`

Mounted read-only; it

1. downloads the **ttyd** binary for the container's architecture (needs internet on the first start);
2. starts a **background waiter** and then hands over to the image's original entrypoint
   (`setup_db2_instance.sh`). The waiter, after the image has created `/tmp/.db2_setup_ready`:
   * writes a small lab profile for `db2inst1` (prompt, pager, `ll` alias) - rewritten at every start;
   * creates the **OS users `alice` and `bob`** (`useradd -m`) with the password `DB_PASSWORD`;
   * creates `/database/backup` and `/database/archive`, owned by `db2inst1`;
   * starts ttyd on port 7681 running `su - db2inst1`.

No lab scripts are installed. Labs use only what ships with Db2: `db2`, `db2pd`, `db2look`,
`db2move`, `db2batch`, `db2diag`, `db2audit`, `db2support`, `db2cklog`, `db2trc`, `db2fodc`, `db2top`, ...

### The users `alice` and `bob`

* They are **operating system users**, not Db2 objects. The instance has `AUTHENTICATION = SERVER`,
  so Db2 passes the user and password to the OS. Db2 stores no password for them.
* They exist in the **container's filesystem**, not in the `/database` volume. After the container is
  re-created (for example `podman-compose down` and `up`) they are gone; the wrapper recreates them at
  the next start. A plain restart keeps them.
* They have **no rights** in any database until a lab grants them some. Those grants are stored in the
  database, which is on the volume, so they survive a re-created container.
* The password is `DB_PASSWORD`, but the **lab commands have `db2lab123` hard-coded**. If you change
  `DB_PASSWORD`, edit the commands in labs 10, 14 and 17 as well.
* Used by: lab 10 (Connections), lab 14 (Security), lab 17 (Audit).

## Lab set `db2-for-newbies`

18 labs (0-17), 143 steps, 525 commands. Administration-focused, SQL kept to a minimum. Every command
of labs 14-17 was executed against the stock Community Edition image.

| Lab | Topic |
|---|---|
| 0 | Installation anatomy (the install is skipped: what `db2setup` / `db2icrt` left behind) |
| 1-4 | First look, architecture (EDUs, memory), CLP survival, configuration (registry, DBM CFG, DB CFG) |
| 5 | The `SAMPLE` database (`db2sampl`), schema `LAB`, table space, buffer pool, storage groups |
| 6-8 | Table spaces and storage; catalog and DDL (`db2look`, `db2move`); maintenance (`RUNSTATS`, `REORG`, `REBIND`) |
| 9 | Indexes and `EXPLAIN` (`db2exfmt`, `db2expln`, `db2advis`) |
| 10 | Connections (**two terminals**): list and force applications, quiesce, remote catalog entries |
| 11-13 | Transaction logging and archive logging; backup and restore; point-in-time recovery and dropped-table recovery |
| 14 | Security: authentication, authorities, privileges, roles, views, row permissions and column masks (RCAC) |
| 15 | Monitoring: `MON_GET_*`, `db2pd`, `MONREPORT` |
| 16 | Diagnostics: `db2diag`, error codes, `db2cklog`, `db2support`, `db2trc`, `db2fodc` |
| 17 | Audit facility: `db2audit`, audit policies |

### Dependencies and side effects - run the labs in order

* **Lab 5 creates `SAMPLE`** (`db2sampl -force -name sample`, about 2 minutes under emulation) and the
  schema `LAB`. Nothing is pre-seeded by the container; labs 1-4 use `TESTDB`, created by the image.
* **Lab 8 creates `LAB.BIG`** (200 000 rows). Labs 9, 11, 12 and 15 use it.
* **Lab 11 switches `SAMPLE` to archive logging** (`LOGARCHMETH1 = DISK:/database/archive`) and takes the
  mandatory first backup. Labs 12, 13 and 16 need this. Lab 11 step 4 fills the log on purpose
  (`SQL0964C`); lab 16 finds the `ADM1823E` message of that in `db2diag.log`.
* **Labs 12-13** write backups to `/database/backup`; lab 13 restores and rolls forward. Lab 12
  step 7 creates `LAB.IMPORTANT` for the "disaster" and lab 13 drops it again.
* **Lab 10** needs the OS users `alice` and the catalog entry `rsample` (node `loop`, port 50000) that it
  creates and removes.
* **Lab 14 must be completed to its last step** (the clean-up in step 9): it removes every grant and role of
  alice and bob and gives `PUBLIC` its rights back. Lab 17 relies on alice having no right on the table.
* **Lab 17 changes the audit settings of the instance** (`db2audit configure`: data and archive path under
  `/database/backup/audit`) and stops auditing in step 7. Audit files stay in `/database/backup/audit`.
* Lab 16 step 7 (`db2support`) takes **3-4 minutes** under emulation and writes into
  `/database/backup/support`. It reports a few warnings and errors for components that are not
  configured here (for example Text Search); that is expected.
* Lab 15 steps 5-7 start two background sessions and force one of them; do the lock-wait steps without
  long pauses (the holder rolls back by itself after 40 seconds).

### Disk space

Backups, archived logs, audit files and `db2support` output grow in the volume. The Community image
needs several GB; a full file system makes `db2support` and backups fail. If `/database` is nearly full,
remove old files from `/database/backup`, or start from scratch with `podman-compose down -v`.

## Known issues and tips

* **`db2diag` needs the field `msg`**, not `msgid`: `db2diag -g 'msg:=ADM1823E'`, `-fmt '%{msg}'`.
  `db2diag` run without a file name reads the instance's `DIAGPATH` (`.../db2dump/DIAG0000`, because
  `DIAGPATH` ends with `$m`).
* **`$(db2 ...)` has no database connection.** The CLP back-end process belongs to the shell that ran
  `db2 connect`; a command substitution runs in a sub-shell and fails with `SQL1024N`. The labs write
  the value to a file first (`db2 -x "..." > file; H=$(cat file)`) or connect inside the substitution.
* `ss` does not work in the container (netlink socket not supported); use `netstat -tn`. `db2mtrk`,
  `iostat` and `sar` are not part of the image; the labs use `db2pd -dbptnmem` and `top`/`vmstat`.
* A statement such as `db2 "update ..."` that fails shows the error wrapped in `DB21034E`, because the CLP first
  tries to read the line as a CLP command. The real error follows in the text.
* `varchar(x, n)` on a longer value returns a warning `SQL0445W` (truncated); the labs use `substr`
  or wider columns where the output matters.
* Several background sessions left over from an interrupted lab (lock waits) can be removed with
  `db2 force application all`.
* Apple Silicon: the image is emulated. `CREATE DATABASE` and `db2sampl` take 1-2 minutes each.

## License

The files of this stack (compose file, wrapper script, lab sets, notes) are licensed under the
[Apache License 2.0](../LICENSE). The database image itself is not part of this repository and stays
under its own license. You accept the IBM license with `DB_LICENSE=accept`.
