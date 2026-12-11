DOCKER ?= $(shell command -v podman >/dev/null 2>&1 && echo podman || echo docker)

# make build BASE_IMAGE=fedora:latest TAG=latest
build:
	/bin/bash -c "src/build.sh"

# make build REGISTRY=quay.io/account TAG=latest
push:
	/bin/bash -c "src/push.sh"

network:
	@if [ "$(DOCKER)" = "podman" ]; then \
		if ! podman network inspect sssd-ci >/dev/null 2>&1; then \
			podman network create sssd-ci \
				--driver bridge \
				--subnet 172.16.100.0/24 \
				--gateway 172.16.100.1 \
				--disable-dns; \
		fi; \
	fi

up: network
	$(DOCKER) compose up --no-recreate --detach ${LIMIT}
	-@src/tools/enable-coredump-receive.sh

up-passkey: network
	$(eval HIDRAW := $(shell fido2-token -L | cut -f1 -d:))

	@if [ -z "${HIDRAW}" ]; then \
		echo "🛑 Error: FIDO2 token not found."; \
		exit 1; \
	fi

	@HIDRAW=${HIDRAW} $(DOCKER) compose -f docker-compose.yml -f docker-compose.passkey.yml up \
	--no-recreate --detach ${LIMIT}

	@$(DOCKER) compose -f docker-compose.yml -f docker-compose.passkey.yml exec client \
	/usr/bin/setfacl -m u:sssd:rw ${HIDRAW}

	-@src/tools/enable-coredump-receive.sh -f docker-compose.yml -f docker-compose.passkey.yml

# deprecated
up-keycloak: network
	$(DOCKER) compose -f docker-compose.yml up \
	--no-recreate --detach ${LIMIT}
	-@src/tools/enable-coredump-receive.sh -f docker-compose.yml

stop:
	$(DOCKER) compose stop

down:
	$(DOCKER) compose -f docker-compose.yml \
	-f docker-compose.passkey.yml down
	@if [ "$(DOCKER)" = "podman" ]; then \
		podman network rm sssd-ci >/dev/null 2>&1 || true; \
	fi

update:
	$(DOCKER) compose pull

trust-ca:
	/bin/bash -c "src/tools/trust-ca.sh"

setup-dns:
	/bin/bash -c "src/tools/setup-dns.sh"

setup-dns-files:
	/bin/bash -c "src/tools/setup-dns-files.sh"
