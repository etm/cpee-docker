IMAGE_NAME = test
CONTAINER_ENGINE ?= $(shell command -v podman >/dev/null 2>&1 && echo podman || echo docker)
CPEE_HOST = localhost
CPEE_PORT = 8080
SSH_PORT = 2299

force-build:
	@${CONTAINER_ENGINE} build -t $(IMAGE_NAME) --no-cache .

build:
	@${CONTAINER_ENGINE} build -t $(IMAGE_NAME) .

.PHONY: test
test:
	@${CONTAINER_ENGINE} run --rm -it -p $(CPEE_PORT):$(CPEE_PORT) -p $(SSH_PORT):22 -e CPEE_HOST=$(CPEE_HOST) -e CPEE_PORT=$(CPEE_PORT) -e SSH_PUBLIC_KEY="$$(cat ~/.ssh/id_*.pub 2>/dev/null | head -1)" $(IMAGE_NAME)
