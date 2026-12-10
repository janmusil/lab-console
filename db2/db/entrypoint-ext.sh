#!/bin/bash
# =============================================================================
# Wrapper entrypoint for the STOCK image icr.io/db2_community/db2.
# Mounted from the host (see podman-compose.yml) - the image itself is not modified.
#
#   1. downloads the ttyd binary (curl ships with the image)
#   2. starts a background waiter: as soon as the image's own setup has finished
#      (READY_MARKER exists, instance user db2inst1 exists, Db2 is started) it
#      writes a small lab profile for db2inst1, creates /database/backup and
#      /database/archive (backup and log archive labs), creates the OS users alice and bob
#      (same password as db2inst1; used by the security lab, Db2 authenticates
#      against the operating system) and starts ttyd running "su - db2inst1"
#   3. hands over to the image's original entrypoint (setup_db2_instance.sh)
#
# No lab scripts are installed: the labs use only what ships with Db2
# (db2, db2pd, db2look, db2move, db2batch, db2diag, db2ilist, ...).
# =============================================================================
TTYD_PORT="${TTYD_PORT:-7681}"
TTYD_BIN="${TTYD_BIN:-/usr/local/bin/ttyd}"
DB2INSTANCE="${DB2INSTANCE:-db2inst1}"
READY_MARKER=/tmp/.db2_setup_ready

# --- 1. ttyd -----------------------------------------------------------------
if [ ! -x "$TTYD_BIN" ]; then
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

# --- 2. wait for the Db2 setup, then start the web terminal ------------------
start_terminal() {
    # wait until the stock setup reports "ready" (instance created, Db2 started)
    while [ ! -f "$READY_MARKER" ]; do sleep 3; done
    INST_HOME="$(getent passwd "$DB2INSTANCE" | cut -d: -f6)"

    # lab prompt and db2 CLP defaults of the instance user (rewritten at every start)
    cat > "$INST_HOME/.lab_profile" <<'RC'
# db2-lab-ext
export PS1='\[\e[1;32m\]db2inst1@\h\[\e[0m\]:\[\e[1;34m\]\w\[\e[0m\]\$ '
export PAGER='less -S -F -X'
alias ll='ls -l'
RC
    grep -q "db2-lab-ext" "$INST_HOME/.bash_profile" 2>/dev/null || \
        echo '[ -f ~/.lab_profile ] && . ~/.lab_profile  # db2-lab-ext' >> "$INST_HOME/.bash_profile"
    chown "$DB2INSTANCE": "$INST_HOME/.lab_profile" "$INST_HOME/.bash_profile" 2>/dev/null

    # lab users for the security lab (OS users are lost when the container is re-created)
    for u in alice bob; do
        id "$u" >/dev/null 2>&1 || useradd -m "$u"
        echo "$u:${DB2INST1_PASSWORD}" | chpasswd
    done

    # directories for the backup and log archive labs (/database itself is owned by root)
    mkdir -p /database/backup /database/archive
    chown "$DB2INSTANCE": /database/backup /database/archive

    if [ -x "$TTYD_BIN" ]; then
        echo "[ext] Db2 is ready - starting ttyd on port $TTYD_PORT"
        cd "$INST_HOME"
        exec "$TTYD_BIN" -p "$TTYD_PORT" -W \
            -t fontSize=14 -t theme='{"background": "#121314", "foreground": "#f4f4f4"}' \
            su - "$DB2INSTANCE"
    fi
}
start_terminal &

# --- 3. original image entrypoint --------------------------------------------
exec /var/db2_setup/lib/setup_db2_instance.sh "$@"
