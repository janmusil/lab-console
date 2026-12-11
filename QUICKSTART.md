# Lab Console - summary and GitHub quick start

**Lab Console** is a hands-on lab platform for databases. The browser shows the lab text on the left
and a live terminal inside the database container on the right. Every command in the lab text is a
button: one click types and runs it in the terminal. Each database is a ready-made **stack**
directory that uses the stock vendor image (nothing is modified). Open source, Apache License 2.0.

## You need

* **podman** (4.x or newer) and a compose tool (`podman-compose`, or `podman compose` with Docker Compose v2)
* macOS / Windows: a running podman machine (`podman machine init --rootful` if the database needs privileged containers)
* CPU, RAM and disk as required by the chosen database - see its stack `NOTES.md`
* internet access on the first start (images and the `ttyd` terminal binary are downloaded)
* free ports 8888 and 8889, plus the database's own ports - see its stack `NOTES.md`
* Git, and any current browser

## Get it from GitHub

```bash
git clone https://github.com/janmusil/lab-console.git
cd lab-console
```

Update later with `git pull`.

## Start a stack (one at a time)

```bash
cd <stack>                         # the directory of the database you want to use
cp .env.example .env               # Windows PowerShell: Copy-Item .env.example .env
```

If the database image requires it, edit `.env` first (for example to accept a vendor licence) - the
required settings are listed in the stack's `NOTES.md`.

```bash
podman-compose build web-app       # builds the console image
podman-compose up -d               # starts the database and the console
```

Open **http://localhost:8888** and pick a lab set. The first start can take from seconds to several
minutes, depending on the database (see the stack's `NOTES.md`). If the right pane says the terminal
is not reachable, wait and press **Reconnect**.

Windows: the same, in PowerShell, using `podman compose -f podman-compose.yml ...` instead of
`podman-compose ...`, and `.\build-multiarch.ps1` to build the console image.

## Stop

```bash
podman-compose down                # stop, keep the data
podman-compose down -v             # stop and delete all data (start from scratch)
```

## Good to know

* Everything specific to one database (image, licence, resources, ports, variables, known limits) is in `<stack>/NOTES.md`; the full platform description is in [README.md](README.md).
* Work through the labs **in order** - later labs use what earlier ones created.
* Add your own labs: put a folder with a `lab-data.json` into the stack's `labs/` directory and reload the page.
* This is a **training environment**: the terminal has no login. Do not expose port 8888 to an untrusted network.
