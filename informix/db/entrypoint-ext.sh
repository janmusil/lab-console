#!/bin/bash
# =============================================================================
# Wrapper entrypoint for the STOCK image icr.io/informix/informix-developer-database.
# Mounted from the host (see podman-compose.yml) - the image itself is not modified.
#
#   1. makes the image's own Informix environment available in every shell
#   2. starts a ttyd web terminal on $TTYD_PORT (downloads the binary if needed)
#   3. hands over to the image's original entrypoint (dinit -> informix_entry.sh)
#
# No lab scripts are installed: only the utilities that ship with the image.
# =============================================================================
TTYD_PORT="${TTYD_PORT:-7681}"
TTYD_BIN="${TTYD_BIN:-/opt/ibm/ext/tools/ttyd}"

# Stock Informix environment (INFORMIXDIR, PATH, ...) in every new shell (ttyd, exec)
if ! grep -q "ifmx-lab-ext" /home/informix/.bashrc 2>/dev/null; then
    cat >> /home/informix/.bashrc <<'RC'
# ifmx-lab-ext
export KAIOOFF=1
[ -f /opt/ibm/scripts/informix_inf.env ] && source /opt/ibm/scripts/informix_inf.env
RC
fi

if [ ! -x "$TTYD_BIN" ]; then
    TTYD_BIN=/tmp/ttyd
    if [ ! -x "$TTYD_BIN" ]; then
        echo "[ext] downloading ttyd ..."
        VER=$(curl -fsSL https://api.github.com/repos/tsl0922/ttyd/releases/latest \
              | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p')
        VER="${VER:-1.7.7}"
        curl -fsSL -o "$TTYD_BIN" \
            "https://github.com/tsl0922/ttyd/releases/download/${VER}/ttyd.x86_64" \
            && chmod +x "$TTYD_BIN" \
            || echo "[ext] WARNING: could not download ttyd - web terminal unavailable"
    fi
fi

if [ -x "$TTYD_BIN" ]; then
    echo "[ext] starting ttyd on port $TTYD_PORT"
    "$TTYD_BIN" -p "$TTYD_PORT" -W \
        -t fontSize=14 -t theme='{"background": "#121314", "foreground": "#f4f4f4"}' \
        /bin/bash --login &
fi

exec /opt/ibm/scripts/dinit /opt/ibm/scripts/informix_entry.sh /opt/ibm/scripts/informix_stop.sh
