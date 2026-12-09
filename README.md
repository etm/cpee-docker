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
`ssh -p 2222 root@localhost`.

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

Not included: the model templates and the resource list come from cpee.org
(see `config.json`), so the UI needs internet access for them. The model
store behind `save-url` (`/design/server/`) is not part of the image.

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
| `make test` | Runs the image in the foreground and removes the container when it stops. Publishes `CPEE_PORT` (default 8080) and SSH on 2222, and passes your first `~/.ssh/id_*.pub` as SSH key. |

Host and port can be given on the command line:

```sh
make test CPEE_HOST=myhost.example.org CPEE_PORT=9000
```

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
podman run -d --name cpee -p 8080:8080 -p 2222:22 \
  -e SSH_PUBLIC_KEY="$(cat ~/.ssh/id_ed25519.pub)" test
podman logs cpee      # output of the entrypoint
podman stop cpee      # stop; "podman start cpee" starts it again
```

### Host and port

The engine puts its own URL into everything it hands out (instance URLs,
events, the UI configuration). This URL is built from `CPEE_HOST` and
`CPEE_PORT` (default `localhost` and `8080`), so they must be the address the
**browser** uses:

* `CPEE_HOST` is the host name of the machine running the container, as seen
  by the users. With the default `localhost`, the UI only works from the same
  machine.
* The published port must be the **same** on both sides: `-p 9000:9000` with
  `CPEE_PORT=9000`. Services inside the container call the engine through the
  same URL, so `-p 9000:8080` does not work.
* Use a host name, not an IP address, if possible: inside the container the
  host name is mapped to the container itself.

The values are filled in at every container start, so a stopped container can
be started again with the same values; for other values create a new
container.

### Keeping data

Instances, logs and Redis data live inside the container. `make test` (and
`--rm`) delete them when the container stops. To keep them, run the
container without `--rm`, or mount named volumes on `/srv/cpee/flow`
(instances, Redis) and `/srv/cpee/log/logs` (logs):

```sh
podman run -d --name cpee -p 8080:8080 -p 2222:22 \
  -v cpee-flow:/srv/cpee/flow -v cpee-logs:/srv/cpee/log/logs test
```

Use named volumes, not an empty host directory: a new named volume gets the
files from the image, an empty host directory would hide the engine's start
script.

### Updating CPEE

The gems are installed when the image is built. To get newer versions, run
`make force-build` and start a new container.

### Inside the container

After `ssh -p 2222 root@localhost` (or `podman exec -it cpee bash`), each
service can be controlled in its directory, e.g.:

```sh
cd /srv/cpee/flow && ./cpee info       # also: start, stop, restart
cd /srv/cpee/log && ./log restart
```

Changes made there are lost when the container is removed.
