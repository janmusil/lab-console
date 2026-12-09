#!/bin/bash
# =============================================================================
# Wrapper entrypoint for the STOCK image docker.io/library/postgres.
# Mounted from the host (see podman-compose.yml) - the image itself is not modified.
#
#   1. installs curl (only to download ttyd) and downloads the ttyd binary
#   2. prepares the lab environment of the postgres OS user (prompt, ~/.psqlrc)
#   3. creates /backup (WAL archive + backups) and /tblspc (tablespace lab), owned by postgres
#   4. starts a ttyd web terminal on $TTYD_PORT, running as the postgres user
#   5. hands over to the image's original entrypoint (docker-entrypoint.sh postgres ...)
#
# No lab scripts are installed: the labs use only what ships with PostgreSQL
# (psql, pg_dump, pg_basebackup, pgbench, pg_waldump, contrib extensions, ...).
# =============================================================================
TTYD_PORT="${TTYD_PORT:-7681}"
TTYD_BIN="${TTYD_BIN:-/usr/local/bin/ttyd}"
PG_HOME="$(getent passwd postgres | cut -d: -f6)"

# --- 1. ttyd -----------------------------------------------------------------
if [ ! -x "$TTYD_BIN" ]; then
    if ! command -v curl >/dev/null 2>&1; then
        echo "[ext] installing curl ..."
        (apt-get update -qq && apt-get install -y -qq --no-install-recommends curl ca-certificates) >/dev/null 2>&1 \
            || echo "[ext] WARNING: could not install curl"
    fi
    case "$(uname -m)" in
        aarch64|arm64) TTYD_ARCH=aarch64 ;;
        *)             TTYD_ARCH=x86_64 ;;
    esac
    echo "[ext] downloading ttyd ($TTYD_ARCH) ..."
    VER=$(curl -fsSL https://api.github.com/repos/tsl0922/ttyd/releases/latest 2>/dev/null \
          | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p')
    VER="${VER:-1.7.7}"
    curl -fsSL -o "$TTYD_BIN" \
        "https://github.com/tsl0922/ttyd/releases/download/${VER}/ttyd.${TTYD_ARCH}" \
        && chmod +x "$TTYD_BIN" \
        || echo "[ext] WARNING: could not download ttyd - web terminal unavailable"
fi

# --- 2. shell + psql defaults of the postgres OS user ------------------------
# (re)written at every start; the server tools (pg_ctl, pg_waldump, pg_controldata, ...)
# are not in the default PATH of the image
cat > "$PG_HOME/.bashrc" <<'RC'
# pg-lab-ext
export PATH="$(ls -d /usr/lib/postgresql/*/bin | tail -1):$PATH"
export PS1='\[\e[1;32m\]postgres@\h\[\e[0m\]:\[\e[1;34m\]\w\[\e[0m\]\$ '
export PAGER='less -S -F -X'
alias ll='ls -l'
RC
cat > "$PG_HOME/.psqlrc" <<'RC'
\set QUIET 1
\pset null '(null)'
\x auto
\set HISTCONTROL ignoredups
\unset QUIET
RC
# a login shell reads .profile / .bash_profile, not .bashrc
grep -q "pg-lab-ext" "$PG_HOME/.profile" 2>/dev/null || \
    echo '[ -f ~/.bashrc ] && . ~/.bashrc  # pg-lab-ext' >> "$PG_HOME/.profile"
chown postgres:postgres "$PG_HOME/.bashrc" "$PG_HOME/.psqlrc" "$PG_HOME/.profile"

# --- 3. backup / WAL archive area and tablespace area ------------------------
mkdir -p /backup/wal /tblspc
chown -R postgres:postgres /backup /tblspc

# --- 4. web terminal ---------------------------------------------------------
if [ -x "$TTYD_BIN" ]; then
    echo "[ext] starting ttyd on port $TTYD_PORT"
    cd "$PG_HOME"
    gosu postgres "$TTYD_BIN" -p "$TTYD_PORT" -W \
        -t fontSize=14 -t theme='{"background": "#121314", "foreground": "#f4f4f4"}' \
        /bin/bash --login &
fi

# --- 5. original image entrypoint -------------------------------------------
exec docker-entrypoint.sh "$@"
