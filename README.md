# Lab Console

[![License: Apache 2.0](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](LICENSE)

An interactive **hands-on lab platform for databases**: the browser shows the lab text on the left and a **live terminal inside the database container** on the right, and every command in the lab text is a button that types and runs it in that terminal, so the learner reads, clicks and sees the real output of the real database. To try it, get the source with `git clone https://github.com/janmusil/lab-console.git` (update later with `git pull`), change into a stack directory (`cd lab-console/<stack>`), copy the sample configuration with `cp .env.example .env` (check the stack's `NOTES.md` for any required settings such as licence acceptance), build the console image (on Linux/macOS: `podman-compose build web-app`; on Windows: `.\build-multiarch.ps1`, see [section 10.1](#101-windows)), start it with `podman-compose up -d`, and open **http://localhost:8888**; the prerequisites are listed in [section 3.1](#31-prerequisites).

* **One common console** (`web-app/`) - plain static HTML/JS behind nginx, with no database-specific code.
* **One directory per database stack** (`<stack>/`) - the stock database image, a small wrapper that adds the web terminal, a compose file, and the lab sets.
* **Labs are data, not code** - a lab set is one JSON file. Add, edit or replace labs without
  rebuilding anything.

A **stack** is the directory of one database: its image, compose file, wrapper and lab sets. Every
stack directory has a `NOTES.md` with everything that is specific to that database: image,
licence, environment variables, wrapper script, port mappings, resource needs, lab dependencies and
known limits. This file describes only the platform and how to use it. The table below shows
**sample stack directories** (any directory next to `web-app/` with a `NOTES.md` is a stack):

| Sample stack directory | Notes & details |
|---|---|
| [`informix/`](informix/) | [informix/NOTES.md](informix/NOTES.md) |
| [`postgresql/`](postgresql/) | [postgresql/NOTES.md](postgresql/NOTES.md) |
| [`db2/`](db2/) | [db2/NOTES.md](db2/NOTES.md) |

> **Disclaimer:** The information presented in this repository is intended for technical education and
> demonstration purposes only and reflects the author's understanding and experience. Lab Console is an
> independent, illustrative training environment built around unmodified vendor container images of the
> database products it uses (such as IBM Informix and IBM Db2). It should not be interpreted as an
> officially supported product or feature of IBM or of any other database vendor, nor as a roadmap
> commitment or announcement of future functionality. Any examples, command outputs, performance
> observations, or lab results are specific to the environment and product versions in which they were
> evaluated and may vary. The labs include exercises that change, break or delete data, and the console
> provides unauthenticated shell access to the database container, so use it only on isolated,
> non-production systems. Readers should independently assess compatibility, security, performance, and
> suitability before considering use in production environments. Official vendor product documentation,
> licensing terms, and support policies take precedence.

---

## Contents

1. [How it works](#1-how-it-works)
2. [Repository layout](#2-repository-layout)
3. [Quick start](#3-quick-start)
4. [User guide](#4-user-guide)
5. [Configuration](#5-configuration)
6. [Lab set format](#6-lab-set-format)
7. [Authoring labs](#7-authoring-labs)
8. [Adding a new database stack](#8-adding-a-new-database-stack)
9. [Operations](#9-operations)
10. [Platforms (Intel/AMD, Apple Silicon, Windows)](#10-platforms-intelamd-apple-silicon-windows)
11. [Security](#11-security)
12. [Troubleshooting](#12-troubleshooting)
13. [License and contributing](#13-license-and-contributing)

---

## 1. How it works

```mermaid
flowchart LR
    B[Browser<br/>http://localhost:8888]
    subgraph lab-net [podman network lab-net]
      W["lab-console<br/>nginx + static UI<br/>:8080 / :8081"]
      D["database container (stock image)<br/>wrapper entrypoint + ttyd :7681"]
    end
    L[(host folder<br/>labs/)]
    B -- "/ , /labs/..." --> W
    B -- "/terminal/ (WebSocket)" --> W
    W -- "proxy to TERMINAL_HOST:TERMINAL_PORT" --> D
    L -. "mounted read-only at /labs" .-> W
```

1. **The console** (`lab-console` container, image `localhost/lab-console:latest`) serves the UI
   and the lab files, and reverse-proxies `/terminal/` to the ttyd web terminal of the database
   container.
2. **The database container** runs the **unmodified stock vendor image**. A wrapper script
   (`db/entrypoint-ext.sh`, mounted read-only) starts [ttyd](https://github.com/tsl0922/ttyd) and then hands over
   to the image's own entrypoint. The terminal is a login shell of the database's administration
   user, so the lab commands run exactly as a database administrator would type them.
3. **The UI** finds the terminal inside its iframe and **types the command into it**, as if you had
   typed it. That is why commands behave exactly like manual input (history, environment, prompts).
4. **Lab material** is read from the mounted `labs/` folder. Every sub-folder is one **lab set**.

### Design points

| # | Point | Consequence |
|---|---|---|
| 1 | **Selectable lab material in an external folder.** `LABS_DIR` is mounted at `/labs`; every sub-folder is a lab set. | Adding a folder is enough - no rebuild, no restart. The header's *Lab set* drop-down is built from the folder listing. |
| 2 | **The web app does not depend on the database container.** No `depends_on`, no database name in the image. The only link is `TERMINAL_HOST`/`TERMINAL_PORT`, resolved per request. | The console starts with the database container absent; `/terminal/` answers 503 until the service is up, then works without restarting the console. The terminal can also point to a host outside the compose file. |
| 3 | **The database service is defined in the stack's `podman-compose.yml` and uses the stock image.** | The service can run without the console and vice versa. No lab scripts are installed in the image; labs use only what ships with the database. |
| 4 | **One console for every database.** Same image, container name `lab-console`, ports **8888/8889**, network `lab-net`. | Run **one stack at a time**; `podman-compose down` the other first. |

---

## 2. Repository layout

![Repository layout and run-time picture](docs/layout.svg)

<details><summary>Text version of the tree</summary>

```
lab-console/
├── web-app/                       # COMMON console (no database knowledge)
│   ├── Dockerfile                 #   nginx:alpine + static files
│   ├── templates/default.conf.template   # nginx config: /labs listing, /terminal proxy, second web UI proxy
│   └── public/
│       ├── index.html             #   the console (lab text + terminal)
│       └── editor.html            #   the visual lab editor
├── build-multiarch.sh             # builds the web-app image for amd64 + arm64 (Linux/macOS)
├── build-multiarch.ps1            # the same for Windows PowerShell
├── .gitattributes                 # forces LF line endings for files that run in Linux containers
└── <stack>/                       # one database stack directory
    ├── podman-compose.yml         #   database service + web-app service
    ├── .env.example               #   sample configuration  (copy to .env; .env is not in git)
    ├── db/entrypoint-ext.sh       #   wrapper: starts ttyd, then the image's own entrypoint
    ├── labs/                      #   mounted at /labs - one sub-folder per lab set
    │   └── <lab-set>/
    │       ├── lab-data.json      #     title, labs, steps, commands
    │       └── scripts.json       #     optional: script name -> source shown on hover
    └── NOTES.md                   #   everything specific to this stack
```

</details>

---

## 3. Quick start

### 3.1 Prerequisites

Common to all stacks:

| Prerequisite | Requirement |
|---|---|
| **Host OS** | Linux, macOS (Intel or Apple Silicon) or Windows 10/11 with WSL 2 ([section 10](#10-platforms-intelamd-apple-silicon-windows)). The labs themselves run in Linux containers. |
| **Container engine** | **podman** 4.x or newer (tested with 5.x). On macOS and Windows a running `podman machine` (Linux VM) is required. Docker is not tested. |
| **Compose tool** | `podman-compose` **or** `podman compose` with Docker Compose v2 as provider. The compose files are named `podman-compose.yml`. |
| **Rootful containers** | Needed if the stack uses privileged containers (see stack's `NOTES.md`). Linux: run podman as root or use a rootful machine; macOS/Windows: `podman machine init --rootful`. |
| **Resources** | Varies by database (CPU, RAM, free disk). See the *Prerequisites* section in the stack's `NOTES.md`. On macOS/Windows allocate sufficient resources to the podman machine: `podman machine set --cpus 4 --memory 8192`. |
| **Internet access** | On the first start: pull the images (`docker.io/library/nginx` for the console, plus the database image from its registry) and let the wrapper download the `ttyd` binary from `github.com`. The binary lives in the container file system, so it is downloaded again whenever the container is **re-created** (not on a plain restart). Behind a proxy, configure it for podman and for the podman machine. |
| **Free host ports** | `8888` (console), `8889` (second web UI proxy), plus the stack's service port and direct terminal port - see [section 5.4](#54-default-host-ports) and the stack's `NOTES.md`. Ports below 1024 are not used. |
| **Browser** | Any current Chrome, Edge, Firefox or Safari. It must allow WebSockets (the terminal) and local storage (settings, editor). |
| **Git** (optional) | To clone the repository. On Windows use Git for Windows; [`.gitattributes`](.gitattributes) keeps the scripts at LF line endings. |
| **Licence** | If required by the vendor image, accept the licence in `.env` as documented in that stack's `NOTES.md`. |
| **Only one stack at a time** | The console container name and ports are the same in every stack. |

Stack-specific prerequisites (image, platform, licence, memory, disk, ports): see the *Prerequisites* section in
the respective stack's `NOTES.md`.

Check the tools before you start:

```bash
podman --version
podman-compose --version             # or: podman compose version
podman info                          # must work without errors (macOS/Windows: podman machine start)
```

### 3.2 Start

```bash
cd <stack>                           # navigate to the stack directory
cp .env.example .env                 # optional but recommended (see section 5)
# If required by the stack: edit .env (e.g. set licence acceptance; see stack's NOTES.md)
podman-compose build web-app         # builds the common console image (see section 10.1 for Windows)
podman-compose up -d                 # database service + console
```

> **Windows:** On Windows, create the local `web-app` image with `.\build-multiarch.ps1` before starting the stack;
> see [section 10.1](#101-windows) for PowerShell steps and one-time setup.

Open **http://localhost:8888**. The first start of the service can take from seconds
to several minutes depending on database initialization. Until the terminal is ready the right pane shows
*"Terminal host ... is not reachable"* - wait and press **Reconnect**.

Stop and start:

```bash
podman-compose down                  # stop; data volumes are kept
podman-compose down -v               # stop and DELETE all data (start from scratch)
podman-compose up -d web-app         # console only (database service elsewhere or later)
podman-compose up -d <service>       # database service only (see stack's NOTES.md)
```

> Run all commands **inside the stack directory**. The compose file is named `podman-compose.yml`;
> `podman-compose` finds it automatically (with the podman built-in compose provider pass `-f podman-compose.yml`).
> Only one stack can run at a time - the console container name and ports are the same in every stack.

---

## 4. User guide

### 4.1 The screen

![The Lab Console screen with numbered callouts](docs/screen.svg)

The numbers in the picture are explained in its legend. Sections 4.2-4.8 describe each part in detail.

### 4.2 Working through a lab

1. **Pick a lab set** in the *Lab set* drop-down (the header). The choice is remembered in the browser.
2. **Pick a lab** with the picker above the lab text, or step with **◀ / ▶**. Labs are numbered
   (`3: Configuration`). Opening a lab **clears the terminal** and, if the lab defines an
   `env` command, runs it first.
3. **Read a step**: title (and a small tag with the main command or feature), an explanation, and
   one or more **command chips** that start with a `$` sign.
4. **Click a command chip** to type it into the terminal and run it. Watch the output, then continue
   with the next chip or step. A step's chips are meant to be run in order.
5. Many steps **fail on purpose** (permission denied, constraint violation, deadlock). The step text
   says so; that is part of the lesson.
6. **Run labs in order.** Labs of one set share state: an early lab creates sample data or objects
   that later labs use. The `NOTES.md` of each stack lists these dependencies.

You can also type in the terminal yourself at any time. It is a normal shell.

### 4.3 Header controls

| Control | What it does |
|---|---|
| **Lab set** | Switches the lab material (one sub-folder of `labs/`). Reloads the page. |
| **Lab − / +** | Zoom of the lab text, 70-200 % in steps of 10. Click the value to reset to 100 %. |
| **Term − / +** | Font size of the terminal, 8-32 px in steps of 1. Click the value to reset to 14. |
| **Instant Exec** | **On** (default): a clicked command is typed *and* executed. **Off**: it is only typed; you press Enter yourself (useful to edit it first). |
| **✏ Edit Labs** | Opens the visual lab editor for the selected lab set ([section 7](#7-authoring-labs)). |
| **⏹ Ctrl+C** | Sends Ctrl+C (SIGINT) to the terminal - stops a long-running command. |
| **🚪 Ctrl+D** | Sends Ctrl+D (end of input) - leaves an interactive shell/client or ends a heredoc. |
| **🧹 Clear** | Clears the terminal screen. |
| **📝 Custom Config ✕** | Appears when the lab set was changed in the editor and the change is used from the browser's storage. The **✕** discards it and returns to the file on disk. |

Font sizes, the divider position and the selected lab set are stored in the browser (local storage)
and re-applied on reload and on *Reconnect*.

### 4.4 Hover help

* **Long commands**: a command that does not fit in its chip shows the **full command in a tooltip**
  after a short delay, formatted one pipeline stage or statement per line, with coloured command,
  options, strings and variables. Clicking still runs the whole command.
* **Lab title**: hover over the title block in the header to see the full subtitle; hover over a lab tab
  to see the full lab title.
* **Scripts**: if a lab set defines `scripts.json`, a script name in a command gets a hover badge that shows the
  script source in a draggable popup.

### 4.5 Resizing

Drag the **vertical divider** between lab text and terminal. The lab panel can be 240 px wide up to
the window width minus 300 px. **Double-click** the divider to reset it to 440 px. The terminal
refits its rows and columns. The width is stored in the browser.

### 4.6 Two terminals (split labs)

Labs that need two sessions - a lock holder and a waiting session, an "application" and an "administrator" -
are marked `splitTerminal` in the lab data. The right side then shows **Terminal 1 (top)** and
**Terminal 2 (bottom)**, each with its own Clear / Ctrl+C / Ctrl+D / Reconnect buttons. Command chips
carry a badge **T1** or **T2** and the button reads **Run in T1 ▶** / **Run in T2 ▶**; the click goes
to the terminal named by the step. Both terminals are logins of the same user. The header's
Ctrl+C / Ctrl+D / Clear buttons are disabled in split labs; use the buttons of each terminal.

### 4.7 A second web UI next to the terminal

A lab can define a `webPane` instead of a second terminal. The lower pane then shows a **web
application** (for example a web administration console) through the console's proxy on
port **8889**. The pane has *New tab*, *Fullscreen* and *Reconnect* buttons. It is used only where a
database ships its own web UI; see the `NOTES.md` of that stack.

### 4.8 Reconnect

The terminal is a WebSocket; it ends when the database container restarts or the browser sleeps.
Press **🔄 Reconnect** (visible in split labs and for the web pane) or reload the page. If the
database container is not running, `/terminal/` answers 503 with a message naming the host and port.

---

## 5. Configuration

Every stack reads its settings from the **`.env` file** next to its `podman-compose.yml`.

```bash
cp .env.example .env     # then edit .env
podman-compose up -d     # reads .env automatically
```

Priority, highest first:

1. The shell, for one run: `WEB_PORT=9000 podman-compose up -d`
2. The `.env` file (or a file given with `--env-file`)
3. The defaults written in `podman-compose.yml` (`${NAME:-default}`)

`.env.example` is only a sample; compose never reads it. The same values are kept as defaults in the
compose file, so a stack also starts without any `.env`. **When you change a default in one, change
it in the other.** Changes take effect when the container is recreated:
`podman-compose up -d --force-recreate <service>`. Keep `.env` out of version control (it is in `.gitignore`).

### 5.1 Variables of the console (the same in every stack)

| Variable | Default | Description |
|---|---|---|
| `WEB_PORT` | `8888` | Host port of the console |
| `WEBPANE_PROXY_PORT` | `8889` | Host port of the proxy to the optional second web UI |
| `LABS_DIR` | `./labs` | Host folder mounted read-only at `/labs`; one sub-folder per lab set |
| `WEB_IMAGE` | `localhost/lab-console:latest` | Image name used for build and run |
| `WEB_CONTAINER_NAME` | `lab-console` | Container name and hostname |
| `NETWORK_NAME` | `lab-net` | Shared network; the console finds the database service by hostname on it |

### 5.2 Link to the database terminal

| Variable | Default (per stack) | Description |
|---|---|---|
| `TERMINAL_HOST` | the database service name | Host where ttyd runs. Set it to use a service host **outside** this compose file |
| `TERMINAL_PORT` | `7681` | Port of that ttyd. This is the **container** port on the compose network, not the published host port |
| `WEBPANE_HOST` / `WEBPANE_PORT` | database service / `8080` | Host and port of the optional second web UI shown in a lab's `webPane` |

The values are passed into the console container. `web-app/Dockerfile` carries the generic
placeholder `lab-host` for running the image on its own (`podman run`); compose always passes the `.env` values.

```bash
# attach the console to a database host that is not part of the compose file
TERMINAL_HOST=service.example.com podman-compose up -d web-app
```

### 5.3 Variables of the database container

They differ per database stack (image, licence, passwords, volumes, ports). See the configuration
table in the `NOTES.md` of the stack. Typical variables include image name, container
name, hostname, data volumes, and `TTYD_PORT` (host port of the terminal, for direct access).

### 5.4 Default host ports

| Service | Port | Description |
|---|---|---|
| Console (`WEB_PORT`) | `8888` | Web interface and terminal proxy |
| Second web UI proxy (`WEBPANE_PROXY_PORT`) | `8889` | Reverse proxy for optional database web UI |
| Database port(s) | stack-specific | Defined in the stack's `.env` / `NOTES.md` |
| Direct terminal (`TTYD_PORT`) | stack-specific | Direct browser access to ttyd (e.g. `7681`, `7682`, `7683`) |

The ports must be free on the host. If you change `TTYD_PORT`, `TERMINAL_PORT` on the container network stays `7681`. Refer to each stack's `NOTES.md` for its specific database and direct terminal ports.

---

## 6. Lab set format

A lab set is a folder `labs/<name>/` with two files.

### 6.1 `lab-data.json`

```jsonc
{
  "title": "Database Administration for Newbies", // shown in the header
  "subtitle": "Architecture, configuration, ...", // header; full text as tooltip
  "defaultLabId": "lab1", // lab opened first (default: the first lab)
  "labs": [
    {
      "id": "lab1", // unique id
      "tabTitle": "1: First Look", // "<number>: <name>" - the number is shown as a badge
      "title": "Lab 1: First look ...", // heading of the lab panel
      "description": "HTML text under the title",
      "env": "source setenv.sh", // optional: command run in the terminal when the lab opens
      "splitTerminal": true, // optional: two terminals (T1 top, T2 bottom)
      "webPane": { "title": "Web UI", "port": 8889 }, // optional: web UI instead of terminal 2
      "steps": [
        {
          "title": "Step 1 • What is running?", // shown in the step header
          "tag": "ps", // optional small label
          "explanation": "HTML: <code>, <strong>, <em> ...",
          "targetTerminal": 2, // optional (split labs): 1 (default) or 2
          "commands": [
            "ps -ef | head", // each string is one clickable chip
            "echo done"
          ]
        }
      ]
    }
  ]
}
```

| Field | Notes |
|---|---|
| `explanation`, `description` | Inserted as **HTML**. Use `<code>`, `<strong>`, `<em>`, `<br>`. Escape `<` as `&lt;`. |
| `commands[]` | Sent to the terminal as typed text plus Enter. Everything the shell accepts works: pipes, `;`, `&&`, background `&`, `$(...)`. Quotes must be valid JSON (`\"`). |
| `env` | Sent as `clear && <env>` when the lab is opened. Use it to set up the shell for that lab. |
| `splitTerminal` | The lab shows two terminals; `targetTerminal` of each step chooses where its commands run. |
| `webPane` | `port` is the **host** port of the proxy (normally `8889`). Overrides `splitTerminal` for the second pane. |

### 6.2 `scripts.json`

```json
{ "myscript.sh": "#!/bin/bash\necho the source shown in the hover popup\n" }
```

A map *script name -> source text*. Every whitespace-separated word of a command that equals a
key gets a hover badge. An empty `{}` is fine (and is what all current lab sets use).

---

## 7. Authoring labs

### 7.1 Add a lab set

```bash
mkdir <stack>/labs/my-lab
cp <stack>/labs/<existing-lab-set>/lab-data.json <stack>/labs/my-lab/   # start from an example
echo '{}' > <stack>/labs/my-lab/scripts.json
```

Reload the page and pick `my-lab` in **Lab set**. Edit `lab-data.json` with any editor; reload to
see it (the files are served without caching).

### 7.2 The visual editor (✏ Edit Labs)

Opens `editor.html` for the selected lab set. A tree on the left (labs, steps, commands; move up/down,
duplicate, delete) and a form on the right (title, description, `env`, split, step text with
`B / code / I` helpers, commands). *Raw JSON* shows and edits the JSON directly, with *Format*
and *Compact*.

| Button | Effect |
|---|---|
| **Save & Apply** | Stores the lab data **in the browser** (per lab set). The console uses it at once and shows *Custom Config*. The folder on disk is **not** changed. |
| **Download** | Gives you a `lab-data.json` to copy into the lab folder - this is how a change becomes permanent and shareable. |
| **Copy JSON** | Copies the JSON to the clipboard. |
| **Reset** | Discards the browser copy and loads the file from disk. |

### 7.3 Writing good lab steps

* One idea per step; one to five commands. The explanation says **what to look for in the output**.
* Run **every command against the real container before publishing**. Output and error texts differ
  between database versions.
* Commands are typed into a shell, so avoid full-screen or menu-driven tools (they can fail with
  `unexpected EOF` in the web terminal) and prefer one-line, scriptable forms.
* A command is sent as keystrokes. A `$(...)` inside a command runs in a sub-shell of the shell;
  some CLI tools lose their connection there - write the value to a file first if needed.
* Mark steps that fail on purpose, and **clean up** at the end of a lab so the next lab starts from a known state.
* For two sessions use `splitTerminal` and put the long-running holder in T1 and the observer in T2 (or run the
  holder in the background with `&` as some labs do).

---

## 8. Adding a new database stack

`web-app/` stays untouched. Copy a stack directory and change three things:

1. **The database service** in `podman-compose.yml`: stock image, ports, environment, volumes.
   Keep the `web-app` service as it is and set `TERMINAL_HOST` to the new service name.
2. **The wrapper** `db/entrypoint-ext.sh`: it must (a) provide a `ttyd` binary, (b) start `ttyd -p 7681 -W` running
   a login shell of the database administration user - **in the background of the container**, after the database is ready if the shell needs it, (c) `exec` the image's original entrypoint.
   Mount it read-only and set it as `entrypoint:` in the compose file.
3. **The labs** folder with at least one lab set.

Also add `.env.example` with matching defaults, a `NOTES.md`, and a row in the table at the top of
this file. Choose a free host port for the direct terminal.

---

## 9. Operations

| Task | Command (inside the stack directory) |
|---|---|
| Start everything | `podman-compose up -d` |
| Stop, keep data | `podman-compose down` |
| Start from scratch | `podman-compose down -v` (removes the volumes of the stack) |
| Rebuild the console after changing `web-app/` | `podman-compose build web-app && podman-compose up -d --force-recreate web-app` (on Windows use `.\build-multiarch.ps1`) |
| Apply `.env` changes | `podman-compose up -d --force-recreate` |
| Logs | `podman logs -f lab-console` / `podman logs -f <service-container>` |
| Open a shell as root in the database container | `podman exec -it <service-container> bash` |
| Console health | `curl http://localhost:8888/health` (only the console; the database service is not probed) |
| Switch stack | `podman-compose down` in the running stack, then `up -d` in the other |

Lab text changes need **no restart**: edit `lab-data.json` and reload the page.

---

## 10. Platforms (Intel/AMD, Apple Silicon, Windows)

* **web-app** runs natively on `linux/amd64` and `linux/arm64`. `podman-compose build web-app` builds
  for the host platform. For ONE image name that works on both:
  ```bash
  ./build-multiarch.sh                                  # local manifest, amd64 + arm64
  ./build-multiarch.sh --push registry.example.com/lab-console:latest
  PLATFORMS="linux/amd64" ./build-multiarch.sh          # one chosen platform only
  ```
  Then set `WEB_IMAGE` in `.env` to the name the script built.
* **Database images** differ by vendor: multi-arch images run natively on both Intel/AMD and Apple Silicon / ARM; `linux/amd64`-only images are **emulated on Apple Silicon** (slower; see their `NOTES.md`). The wrapper downloads the ttyd binary for the container's architecture.

### 10.1 Windows

Lab Console runs on Windows 10/11 (and Windows Server) because **everything runs in Linux containers**;
Windows only hosts podman and the browser. The compose files, the wrapper scripts and the lab
data need no change.

> **Important — Building the web-app image on Windows:**
> For Windows deployment, the local console image (`localhost/lab-console:latest`) **must be created using the [`build-multiarch.ps1`](build-multiarch.ps1) script** from the repository root rather than `podman compose build`. Run `.\build-multiarch.ps1` before starting your compose stack.

**One-time setup**

1. Install **Podman** (Podman Desktop or `winget install RedHat.Podman`) and create/start the Linux VM.
   WSL 2 is the default backend and is recommended; Hyper-V also works:
   ```powershell
   podman machine init --rootful      # rootful is needed if your stack uses privileged containers
   podman machine start
   podman info                        # must print without errors
   ```
   If the machine already exists as rootless: `podman machine stop; podman machine set --rootful; podman machine start`.
2. Install a compose tool. **Recommended:** Docker Compose v2 (`winget install Docker.DockerCompose`,
   or the `docker-compose.exe` that Podman Desktop offers to install); the built-in `podman compose`
   then uses it as provider. Alternative: `pip install podman-compose`.
3. Clone the repository **with LF line endings**. The included [`.gitattributes`](.gitattributes) takes
   care of this. If you copied the folder by other means (zip, editor that saves CRLF), the wrapper
   fails with `\r: command not found` - convert `*/db/entrypoint-ext.sh` back to LF.

**Daily use** (PowerShell)

1. Build the local console image once from the repository root:
   ```powershell
   .\build-multiarch.ps1
   ```
2. Start the desired stack:
   ```powershell
   cd <stack>                             # navigate to the stack directory
   Copy-Item .env.example .env            # edit .env if required (see stack's NOTES.md)
   podman compose -f podman-compose.yml up -d
   ```

Open **http://localhost:8888**. All other commands in this README work the same way: replace
`podman-compose <args>` by `podman compose -f podman-compose.yml <args>`
(the `-f` is needed because the file is not named `compose.yml`). With `pip`'s `podman-compose` the
original spelling works too. The commands from section 9 (`podman logs`, `podman exec`, `curl`) are
unchanged; in PowerShell write `curl.exe http://localhost:8888/health` (plain `curl` is an alias of
`Invoke-WebRequest`).

Multi-arch image build: `.\build-multiarch.ps1` (supports `-Push <registry/name:tag>`, `$env:PLATFORMS`, `$env:IMAGE`).

**Windows specifics**

| Topic | Notes |
|---|---|
| Console image build | Always build the local `web-app` image using **[`build-multiarch.ps1`](build-multiarch.ps1)** from the repository root. |
| Containers | Unchanged - Linux containers inside the podman machine. Windows containers are **not** supported. |
| Host folders | `./db/entrypoint-ext.sh` and `LABS_DIR` are bind-mounted from the Windows disk into the VM. Keep the repository on a local drive (e.g. `C:\Users\<you>\lab-console`); network drives and `\\server\share` paths do not mount. In `.env` write `LABS_DIR` with forward slashes, e.g. `LABS_DIR=C:/labs/<stack>`. |
| Data | Services store data in **named volumes** inside the VM (not on the NTFS disk), so file-permission and performance problems of Windows bind mounts do not occur. `down -v` deletes them. |
| Ports | `8888`, `8889` and the service ports must be free on Windows. Check with `netstat -ano \| findstr :8888`. Hyper-V can reserve port ranges (`netsh int ipv4 show excludedportrange protocol=tcp`); change the port in `.env` if one is excluded. |
| `localhost` | With WSL 2 the published ports are reachable as `http://localhost:8888` from the Windows browser. If not, use the IP of `podman machine ssh -- hostname -I`. |
| Memory | Give the VM enough RAM: `podman machine set --memory 8192` (see stack's `NOTES.md` for specific requirements). WSL 2 can also be limited in `%UserProfile%\.wslconfig`. |
| Architecture | Windows on Intel/AMD runs amd64 images natively. Windows on ARM emulates them (slow, like Apple Silicon). |
| Line endings | Files that run in the container (`*.sh`, `.env`, `*.yml`, `*.json`, `Dockerfile`, nginx template) must be LF. `.gitattributes` enforces it. |
| Alternative | If anything on the Windows side is troublesome, open a **WSL 2 Linux distribution**, clone the repository there (in the Linux file system, e.g. `~/lab-console`) and follow the Linux instructions unchanged. |

---

## 11. Security

This is a **training environment**. Treat it that way:

* The terminal gives **full shell access** to the database container, **without a login**, to anyone who can open
  `http://<host>:8888/terminal/` or the direct ttyd port. Do not expose the console or the published ports to an untrusted network.
* Database containers run **privileged** where the database image needs it (see stack `NOTES.md`).
* Passwords in sample `.env` files are lab values. Do not reuse them.
* The lab folder is mounted **read-only**; the editor stores changes in the browser only.
* The stock vendor images are not modified, but the wrapper **downloads the ttyd binary from GitHub** at start.

---

## 12. Troubleshooting

| Symptom | Likely cause and fix |
|---|---|
| Right pane says *"Terminal host ... is not reachable"* (503) | The database container is not running or ttyd has not started yet (first start, or licence was not accepted). Check `podman ps`, `podman logs <service-container>`, then press **Reconnect**. |
| Container exits immediately at start | Required configuration or licence acceptance is missing. Set required variables in `.env` (see stack's `NOTES.md`). |
| Terminal never appears; log says *could not download ttyd* | No internet access from the container on the first start. Fix the network or place a ttyd binary at the path used by the wrapper. |
| *"No lab material found"* | `LABS_DIR` does not contain sub-folders with a `lab-data.json`, or the folder is not mounted (check the path and the `:z` SELinux option on Linux). |
| Lab text changed on disk but the page shows the old text | A browser copy from the editor is in use (*Custom Config* badge). Click **✕** next to it. |
| A click does nothing | The terminal iframe is not connected. Press **Reconnect** or reload. In split labs click into the right terminal once. |
| Port already in use | Another stack or program uses `8888`, `8889` or the service port. Stop it (`podman-compose down` in the other stack directory) or change the port in `.env`. |
| Stack A started while stack B is running | The console container name and ports are the same in every stack. Stop B first. |
| Slow container start on Apple Silicon / ARM | The amd64 image is emulated; see stack's `NOTES.md`. |
| Windows: `\r: command not found` / `bad interpreter` in the container log | The wrapper script was saved with CRLF line endings. Re-checkout with the repository's `.gitattributes`, or convert `db/entrypoint-ext.sh` to LF. |
| Windows: `podman-compose` fails with *invalid volume* / a `C:\...` path | Old `podman-compose` versions mis-parse drive letters. Use `podman compose -f podman-compose.yml ...` with Docker Compose as provider, or run from WSL 2. |
| Windows: `Error: ... requires a rootful machine` / privileged container fails | `podman machine set --rootful`, then restart the machine. |
| Windows: `http://localhost:8888` does not open | Port reserved or used on Windows (see section 10.1), or the podman machine is stopped (`podman machine start`). |
| Everything changed unexpectedly | Start from scratch with `podman-compose down -v` and run the labs again in order. |

Stack-specific details and troubleshooting are in the `NOTES.md` of each stack (see the table at the top of this file).

---

## 13. License and contributing

Lab Console is open source under the **[Apache License 2.0](LICENSE)** (see also [NOTICE](NOTICE)).
This covers everything in this repository: the console (`web-app/`), the compose files and wrapper
scripts, the lab sets (`*/labs/`), the documentation and the scripts. You may use, modify and
redistribute it, also commercially, under the terms of that license.

**Not covered:** third-party databases and container images. Stacks pull stock vendor images and download the `ttyd`
binary (MIT) at run time. They remain under their own licenses; proprietary images may require you to accept
vendor license terms (see stack's `NOTES.md`). Database product names are trademarks of their owners; this project is
independent of them.

Contributions are welcome - for example new lab sets, corrections of command output for another
database version, or a new database stack ([section 8](#8-adding-a-new-database-stack)). Open an issue
or a pull request on GitHub. By submitting a contribution you agree that it is licensed under the
Apache License 2.0. Before you submit a lab, run every command against the real container
([section 7.3](#73-writing-good-lab-steps)).
