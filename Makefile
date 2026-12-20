include $(CURDIR)/makefile-go/include.mk.inc

HELP_LIBRARIES_FIRST := true
export HELP_LIBRARIES_FIRST

HELP_LIBRARIES_OUT := $(_INC_MK_GO_ROOT_DIR)
export HELP_LIBRARIES_OUT

export PROJECT_NAME=docker-api-proxy
export GO_TARGET=./cmd

VERSION_TAG = local

ifdef RELEASE_TAG_VERSION
	VERSION_TAG = $(RELEASE_TAG_VERSION)
endif

##@ Docker API proxy

TEST_TMP_DIR = $(CURDIR)/.tmp

define BUILD_VARIABLES_TEST_ENABLE_SKIP_PERM
github.com/name212/docker-api-proxy/pkg/utils/permissions.AllowSkipEnv=true//||\
github.com/name212/docker-api-proxy/internal/app.Version=$(VERSION_TAG)
endef

define BUILD_VARIABLES_VERSION
github.com/name212/docker-api-proxy/internal/app.Version=$(VERSION_TAG)
endef

.tmp:
	@mkdir -p "$(TEST_TMP_DIR)"

test/build: export GO_BUILD_VARIABLES = ${BUILD_VARIABLES_TEST_ENABLE_SKIP_PERM}
test/build: go/build/current ## Build test proxy binary

test/run/proxy: export SKIP_CHECK_PERMISSIONS = true
test/run/proxy: test/clean clean/build test/build .tmp ## Run test proxy locally
	@${INCLUDE_BUILD_OUT_NAME} \
	bin_name=""; \
	if ! bin_name="$$(build_out_name)"; then \
		exit 1; \
	fi; \
	"$(BUILD_PATH)/$${bin_name}" -c "$(CURDIR)/.test.conf.yaml"

test/run/docker: check/installed/docker ## Run docker cli cmd via proxy
	@##~ RUN_CMD=cmd - command to run can be passed without 'docker'
	@##~ PROXY_USER=NAME - name of user to run if passed will find in usersConfigPath
	@##~ PROXY_TOKEN=token - token to run
	@##~ PROXY_ADDRESS=ADDR - if passed use passed proxy address
	@##~                      Otherwise, get from $(CURDIR)/.test.conf.yaml:unixSocketPath or
	@##~                      $(CURDIR)/.test.conf.yaml:bindAddress
	@${INCLUDE_ECHO} \
	if ! $(MAKE) install/yq 2>/dev/null; then \
		exit_with_err "Cannot install yq"; \
	fi; \
	if [ -z "$$RUN_CMD" ]; then \
		exit_with_err "RUN_CMD with command to run not passed"; \
	fi; \
	if [ -z "$$PROXY_USER" ] && [ -z "$$PROXY_TOKEN" ]; then \
		exit_with_err "PROXY_USER or PROXY_TOKEN  to run not passed"; \
	fi; \
	addr="$$PROXY_ADDRESS"; \
	users_cfg="$(CURDIR)/.test.users.yaml"; \
	yq_r="$(YQ_BIN_FULL) -re";\
	if [ -z "$$addr" ]; then \
		app_cfg="$(CURDIR)/.test.conf.yaml"; \
		if [ ! -f "$$app_cfg" ]; then \
			exit_with_err "PROXY_ADDRESS not passed and proxy config not found"; \
		fi; \
		if ! addr="$$($$yq_r '.unixSocketPath' "$$app_cfg" 2>/dev/null)"; then \
			if ! addr="$$($$yq_r '.bindAddress' "$$app_cfg")"; then \
				exit_with_err "Cannot extract proxy address from $$app_cfg"; \
			else \
				addr="tcp://$$addr"; \
			fi; \
		else \
			addr="unix://$$addr"; \
		fi; \
		if ! users_cfg="$$($$yq_r '.usersConfigPath' "$$app_cfg")"; then \
			exit_with_err "Cannot extract users config path from $$app_cfg"; \
		fi; \
	fi; \
	if [ -z "$$addr" ]; then \
		exit_with_err "Proxy address is empty or not extracted"; \
	fi; \
	token="$$PROXY_TOKEN"; \
	if [ -z "$$token" ]; then \
		if [ -z "$$users_cfg" ]; then \
			exit_with_err "Users config path is empty or not extracted"; \
		fi; \
		if [ ! -f "$$users_cfg" ]; then \
			exit_with_err "Users config file $$users_cfg not found"; \
		fi; \
		token_query=".users[] | select(.name == \"$$PROXY_USER\") | .token"; \
		if ! token="$$($$yq_r "$$token_query" "$$users_cfg")"; then \
			exit_with_err "Token not extracted for user $$PROXY_USER from $$users_cfg"; \
		fi; \
	fi; \
	if [ -z "$$token" ]; then \
		exit_with_err "Token is empty for user $$PROXY_USER"; \
	fi; \
	if [[ "$$RUN_CMD" != docker* ]]; then \
		RUN_CMD="docker $$RUN_CMD"; \
	fi; \
	export DOCKER_HOST="$$addr"; \
	export DOCKER_CUSTOM_HEADERS="X-Auth-Token=$$token"; \
	$$RUN_CMD

TEST_E2E_COMPOSE_FILE = $(CURDIR)/e2e/compose/docker-compose.yaml

test/e2e/compose-deployer: export SKIP_CHECK_PERMISSIONS = true
test/e2e/compose-deployer: check/installed/docker/compose install/jq test/clean clean/build test/build .tmp ## Run e2e tests for composeDeployer role
	@${INCLUDE_BUILD_OUT_NAME} \
	${INCLUDE_DOCKER_COMPOSE_UTILS} \
	bin_name=""; \
	if ! bin_name="$$(build_out_name)"; then \
		exit 1; \
	fi; \
	proxy_sock="$(TEST_TMP_DIR)/proxy.sock"; \
	users_cfg="$(TEST_TMP_DIR)/users.yaml"; \
	proxy_cfg="$(TEST_TMP_DIR)/conf.yaml"; \
	proxy_log="$(TEST_TMP_DIR)/proxy.log"; \
	test_token="e2e-compose-secret-token"; \
	printf 'users:\n  - name: deployer\n    token: %s\n    roles:\n      - composeDeployer\n' "$$test_token" > "$$users_cfg"; \
	printf 'unixSocketPath: %s\nusersConfigPath: %s\nlogLevel: debug\n' "$$proxy_sock" "$$users_cfg" > "$$proxy_cfg"; \
	"$(BUILD_PATH)/$${bin_name}" -c "$$proxy_cfg" > "$$proxy_log" 2>&1 & \
	proxy_pid=$$!; \
	cleanup() { \
		kill "$$proxy_pid" 2>/dev/null || true; \
		wait "$$proxy_pid" 2>/dev/null || true; \
		unset DOCKER_HOST DOCKER_CUSTOM_HEADERS; \
		docker compose -f "$(TEST_E2E_COMPOSE_FILE)" down -v --remove-orphans >/dev/null 2>&1 || true; \
	}; \
	trap cleanup EXIT; \
	for i in $$(seq 1 30); do \
		if [ -S "$$proxy_sock" ]; then break; fi; \
		sleep 0.2; \
	done; \
	if [ ! -S "$$proxy_sock" ]; then \
		cat "$$proxy_log" >&2; \
		exit_with_err "Proxy socket $$proxy_sock was not created"; \
	fi; \
	export DOCKER_HOST="unix://$$proxy_sock"; \
	export DOCKER_CUSTOM_HEADERS="X-Auth-Token=$$test_token"; \
	export COMPOSE_FILE="$(TEST_E2E_COMPOSE_FILE)"; \
	echo_info "=== 1. Up compose ==="; \
	if ! $(MAKE) docker/compose/run; then \
		cat "$$proxy_log" >&2; \
		exit_with_err "Failed to up compose"; \
	fi; \
	echo_info "=== 2. Restart compose (re-run) ==="; \
	if ! $(MAKE) docker/compose/run; then \
		cat "$$proxy_log" >&2; \
		exit_with_err "Failed to restart compose"; \
	fi; \
	echo_info "=== 3. Verify logs are forbidden ==="; \
	if docker compose -f "$(TEST_E2E_COMPOSE_FILE)" logs >/dev/null 2>&1; then \
		exit_with_err "SECURITY FAIL: compose logs succeeded, but must be forbidden!"; \
	fi; \
	echo_info "OK: logs rejected"; \
	echo_info "=== 4. Verify exec is forbidden ==="; \
	if docker compose -f "$(TEST_E2E_COMPOSE_FILE)" exec -T backend true >/dev/null 2>&1; then \
		exit_with_err "SECURITY FAIL: compose exec succeeded, but must be forbidden!"; \
	fi; \
	echo_info "OK: exec rejected"; \
	echo_info "=== 5. Verify build is forbidden ==="; \
	if printf 'services:\n  backend:\n    build:\n      dockerfile_inline: "FROM ghcr.io/linuxserver/baseimage-alpine:3.20"\n' | docker compose -f "$(TEST_E2E_COMPOSE_FILE)" -f - build >/dev/null 2>&1; then \
		exit_with_err "SECURITY FAIL: compose build succeeded, but must be forbidden!"; \
	fi; \
	echo_info "OK: build rejected"; \
	echo_info "=== 6. Verify volume deletion is forbidden ==="; \
	if COMPOSE_REMOVE_VOLUMES=true $(MAKE) docker/compose/stop >/dev/null 2>&1; then \
		exit_with_err "SECURITY FAIL: compose stop with volume removal succeeded, but must be forbidden!"; \
	fi; \
	echo_info "OK: volume removal rejected"; \
	echo_info "=== 7. Stop compose (without removing volumes) ==="; \
	if ! $(MAKE) docker/compose/stop; then \
		cat "$$proxy_log" >&2; \
		exit_with_err "Failed to stop compose"; \
	fi; \
	echo_info "All composeDeployer e2e tests passed!"

test/clean: ## Clean temp test directory
	@rm -rfv "$(TEST_TMP_DIR)"

release/build: export GO_BUILD_VARIABLES = ${BUILD_VARIABLES_VERSION}
release/build: go/build/linux/all ## Build release binaries

_release/prepare/artifacts:
	@cp -r $(CURDIR)/install/* "$$RELEASE_GO_ARTIFACTS_DIR" && \
	cp $(CURDIR)/README.md "$$RELEASE_GO_ARTIFACTS_DIR/README.md"

release/local: export RELEASE_NAME = docker-api-proxy-local
release/local: export ADDITIONAL_ARTIFACTS_DIR = $(CURDIR)/install
release/local: clean/release go/test release/build common/release ## Prepare local release artifact

# rm -fv /home/ubuntu/docker-api-proxy-linux-amd64.tar.gz && rm -fv /root/docker-api-proxy-linux-amd64.tar.gz && rm -rvf /root/docker-api-proxy && cd /root
# cp /home/ubuntu/docker-api-proxy-linux-amd64.tar.gz /root/ && cd /root && mkdir -p ./docker-api-proxy && tar -xvf ./docker-api-proxy-linux-amd64.tar.gz -C ./docker-api-proxy && cd ./docker-api-proxy
release/local/deploy/amd64: ## Copy linux/amd64 tar release to remote host to /home/$REMOTE_USER/
	@##~ REMOTE_USER=NAME - remote user name
	@##~ REMOTE_IP=IP - remote IP to copy
	@##~ REMOTE_PORT=PORT - remote port to copy. Optional. By default, 22
	@${INCLUDE_ECHO} \
	if [ -z "$$REMOTE_USER" ]; then \
		exit_with_err "REMOTE_USER not passed"; \
	fi; \
	if [ -z "$$REMOTE_IP" ]; then \
		exit_with_err "REMOTE_IP not passed"; \
	fi; \
	port="22"; \
	if [ -n "$${REMOTE_PORT:-}" ]; then \
		port="$$REMOTE_PORT"; \
	fi; \
	release_file="$(CURDIR)/.release/docker-api-proxy-local/docker-api-proxy-linux-amd64.tar.gz"; \
	if [ ! -f "$$release_file" ]; then \
		exit_with_err "Release file '$$release_file' not found or not file"; \
	fi; \
	scp -P "$$port" "$$release_file" "$${REMOTE_USER}@$${REMOTE_IP}:/home/$${REMOTE_USER}/"

release/local/build-and-deploy/amd64: release/local release/local/deploy/amd64 ## Build and deploy linux/amd64 release to remote
	@##~ REMOTE_USER=NAME - remote user name
	@##~ REMOTE_IP=IP - remote IP to copy

.PHONY: test/build test/run/proxy test/run/docker test/clean release/build release/local release/local/deploy/amd64 release/local/build-and-deploy/amd64