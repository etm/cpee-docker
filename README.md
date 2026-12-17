# cpee-docker

A container image with a minimal [CPEE](https://cpee.org) process engine
installation: engine, cockpit UI, instantiation, logging and the Ruby script
evaluator, all behind one nginx. Everything starts on its own when the
container starts.

## Quick start

```sh
make build      # build the image (named "test")
make test       # run it in the foreground; Ctrl-C stops and removes it
```

Then open <http://localhost:8080/>, and log in with
`ssh -p 2299 root@localhost`.

To use it from other machines, start it with the **IP address** of the machine
it runs on, and open that address in the browser:

```sh
make test CPEE_HOST=192.0.2.10      # then open http://192.0.2.10:8080/
```

Do not use the host name, it often fails because of HSTS, see
[Host and port](#host-and-port).

## Components

| Component | Gem | Inside the container | Reachable at |
|---|---|---|---|
| Process engine | `cpee` | `/srv/cpee/flow`, port 9298 | `/flow/engine/` |
| Cockpit (web UI) | `cpee` | `/srv/cpee/cpee-ui` | `/flow/` |
| Instantiation (start processes from a model) | `cpee-instantiation` | `/srv/cpee/instantiation`, port 9296 | `/flow/start/` |
| Logging (XES/YAML logs of every instance) | `cpee-logging-xes-yaml` | `/srv/cpee/log`, port 9299 | logs browsable at `/logs/` |
| Script evaluation (runs the Ruby code in script tasks) | `cpee-eval-ruby` | `/srv/cpee/eval-ruby`, port 9302 | internal only |
| Redis (engine state) | system package | started by the engine | internal only |
| nginx (web server, reverse proxy) | system package | port `CPEE_PORT` | everything above |
| OpenSSH server | system package | port 22 | for logging in |

The internal ports are only used inside the container. From outside,
everything goes through nginx on `CPEE_PORT`, and SSH on port 22.

The model templates in the UI come from the image (`/flow/templates/`).

Not included: the resource list comes from cpee.org (see `config.json`), so
the UI needs internet access for it.

**Only the model type CPEE works.** The cockpit also offers other model types
(e.g. BPMN or Mermaid), but the components they need are not part of this
image. Leave "Model Type" set to CPEE.

### Files in this repository

* `Dockerfile`: installs the packages and gems and creates the service
  directories in `/srv/cpee`.
* `entrypoint.sh`: runs at every container start: fills in host and port,
  starts sshd and all services, then runs nginx in the foreground.
* `config.json`: UI configuration (template, see below).
* `nginx/localhost.conf`: nginx configuration (template, see below).
* `index.html`: landing page with links to the UI and the logs.
* `Makefile`: shortcuts for building and running.

## What the Makefile does

The Makefile uses `podman` if it is installed, otherwise `docker`; to choose,
run e.g. `make test CONTAINER_ENGINE=docker`.

| Command | What it does |
|---|---|
| `make build` | Builds the image and tags it `test`. Cached layers are reused, so the gems are **not** updated. |
| `make force-build` | Builds from scratch (`--no-cache`): installs the latest versions of all packages and gems. Also what a bare `make` does. |
| `make test` | Runs the image in the foreground and removes the container when it stops. Publishes `CPEE_PORT` (default 8080) and SSH on `SSH_PORT` (default 2299), and passes your first `~/.ssh/id_*.pub` as SSH key. |

Host and ports can be given on the command line:

```sh
make test CPEE_HOST=192.0.2.10 CPEE_PORT=9000 SSH_PORT=2300
```

`SSH_PORT` is only the port on your machine; inside the container SSH always
listens on 22.

## What has to be done by hand

### SSH key

`make test` takes the first `~/.ssh/id_*.pub` it finds. If you have no key
there, or want a different one, run the container yourself (next section) and
pass the key in `SSH_PUBLIC_KEY`, or mount it as
`/root/.ssh/authorized_keys`. Login is only possible as `root` with a key,
there is no password.

### Running without the Makefile

For example in the background, or with Docker:

```sh
podman run -d --name cpee -p 8080:8080 -p 2299:22 \
  -e SSH_PUBLIC_KEY="$(cat ~/.ssh/id_ed25519.pub)" test
podman logs cpee      # output of the entrypoint
podman stop cpee      # stop; "podman start cpee" starts it again
```

### Host and port

The engine puts its own URL into everything it hands out (instance URLs,
events, the UI configuration). This URL is built from `CPEE_HOST` and
`CPEE_PORT` (default `localhost` and `8080`), so they must be the address the
**browser** uses:

* `CPEE_HOST` is the IP address of the machine running the container, as seen
  by the users. With the default `localhost`, the UI only works from the same
  machine.
* The published port must be the **same** on both sides: `-p 9000:9000` with
  `CPEE_PORT=9000`. Services inside the container call the engine through the
  same URL, so `-p 9000:8080` does not work.
* Use the IP address, not the host name, because of HSTS: many domains send a
  `Strict-Transport-Security` header with `includeSubDomains`, which makes
  browsers use HTTPS for every host in the domain, on every port. The
  container only speaks plain HTTP, so the browser then fails with "Secure
  Connection Failed". HSTS does not apply to IP addresses.

The values are filled in at every container start, so a stopped container can
be started again with the same values; for other values create a new
container.

### Subprocesses

New instances and the templates start subprocesses with the instantiation
service in the container: `http-post://{127.0.0.1:8080}/flow/start/url/` (with
your `CPEE_PORT`). The models the templates start this way are also loaded from
the container. Other endpoints, e.g. `timeout` or `worklist`, still point
to cpee.org.

To use your own model as a subprocess:

1. Click "save testset" in the cockpit. The browser downloads the model as an
   XML file.
2. Put the file in any location that the engine in the container can reach by
   URL, e.g. a web server, or the container itself:

   ```sh
   podman cp my.xml cpee:/srv/cpee/cpee-ui/templates/
   ```
3. Use its URL as the `url` argument of the subprocess task, here
   `http://127.0.0.1:8080/flow/templates/my.xml`.

The URL is loaded from inside the container, so `localhost` and `127.0.0.1`
mean the container, not your machine. Files copied into the container are lost
when it is removed.

### Keeping data

Instances, logs and Redis data live inside the container. `make test` (and
`--rm`) delete them when the container stops. To keep them, run the
container without `--rm`, or mount named volumes on `/srv/cpee/flow`
(instances, Redis) and `/srv/cpee/log/logs` (logs):

```sh
podman run -d --name cpee -p 8080:8080 -p 2299:22 \
  -v cpee-flow:/srv/cpee/flow -v cpee-logs:/srv/cpee/log/logs test
```

Use named volumes, not an empty host directory: a new named volume gets the
files from the image, an empty host directory would hide the engine's start
script.

### Updating CPEE

The gems are installed when the image is built. To get newer versions, run
`make force-build` and start a new container.

### Inside the container

After `ssh -p 2299 root@localhost` (or `podman exec -it cpee bash`), each
service can be controlled in its directory, e.g.:

```sh
cd /srv/cpee/flow && ./cpee info       # also: start, stop, restart
cd /srv/cpee/log && ./log restart
```

Changes made there are lost when the container is removed.
