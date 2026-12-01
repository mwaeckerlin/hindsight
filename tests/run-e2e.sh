#!/usr/bin/env bash
# End to end: starts the built image in tests/e2e/docker-compose.yml without
# internet access, stores a memory, restarts the service, recalls the memory,
# checks that the tenant key reaches the container as a file only, and runs
# the control plane in front of it, with and without its login, at the root
# and below the base path /hindsight behind Traefik, in Chromium.
#
# Usage: tests/run-e2e.sh   (after `npm run build`)

set -uo pipefail
cd "$(dirname "$0")/e2e"

export HINDSIGHT_E2E_TENANT_KEY="e2e-tenant-key-of-the-test-stack"
export HINDSIGHT_E2E_ACCESS_KEY="e2e-access-key-of-the-test-stack"
COMPOSE=(docker compose -f docker-compose.yml)
FAIL=0

# every run owns its compose project, its images and its owner label, so another
# checkout or run is neither stopped nor deprived of its volumes and images
export E2E_OWNER="hindsight-e2e-$$-$(date +%s)"
export COMPOSE_PROJECT_NAME="${E2E_OWNER}" E2E_PROXY_IMAGE="${E2E_OWNER}-proxy" E2E_BROWSER_IMAGE="${E2E_OWNER}-browser" E2E_CHECK_IMAGE="${E2E_OWNER}-check" E2E_APP_IMAGE="${E2E_OWNER}-app" E2E_CONTROL_PLANE_IMAGE="${E2E_OWNER}-control-plane"

# no container of the project carries another owner label; a failed listing
# proves nothing, so it counts as not owned and the resources stay
owned() {
    local listing
    listing=$(docker ps -a --filter "label=com.docker.compose.project=${COMPOSE_PROJECT_NAME}" --format '{{.Label "hindsight.e2e-owner"}}') || return 1
    [[ -z "${listing}" ]] && return 0
    grep -q -v -x "${E2E_OWNER}" <<< "${listing}"
    [[ $? -eq 1 ]]
}
cleanup() {
    owned || { echo "the project ${COMPOSE_PROJECT_NAME} holds a container of another owner and stays"; return 1; }
    "${COMPOSE[@]}" down -v --remove-orphans > /dev/null 2>&1
    docker image rm "${E2E_PROXY_IMAGE}" "${E2E_BROWSER_IMAGE}" "${E2E_CHECK_IMAGE}" "${E2E_APP_IMAGE}" "${E2E_CONTROL_PLANE_IMAGE}" > /dev/null 2>&1 || true
}
trap cleanup EXIT
owned || exit 1

# the images under test: the run holds them under tags of its own from here on, so
# a build of another checkout that moves the shared tags does not change what runs
docker tag mwaeckerlin/hindsight "${E2E_APP_IMAGE}" && docker tag mwaeckerlin/hindsight:control-plane "${E2E_CONTROL_PLANE_IMAGE}" \
    || { echo "FAIL  the images mwaeckerlin/hindsight and :control-plane are not built, run npm run build"; exit 1; }

wait_healthy() {
    local service="${1:-hindsight}" id
    id=$("${COMPOSE[@]}" ps -q "${service}")
    for _ in $(seq 1 120); do
        case "$(docker inspect --format '{{.State.Health.Status}}' "${id}" 2>/dev/null)" in
            healthy) return 0 ;;
            unhealthy) break ;;
        esac
        sleep 5
    done
    echo "  FAIL  ${service}_becomes_healthy: $(docker inspect --format '{{.State.Health.Status}}' "${id}")"
    "${COMPOSE[@]}" logs --tail 80 "${service}"
    return 1
}

echo "==> Hindsight end to end"
"${COMPOSE[@]}" build check proxy browser || exit 1
"${COMPOSE[@]}" up -d hindsight || exit 1
wait_healthy || exit 1
echo "  PASS  hindsight_becomes_healthy_without_internet"

"${COMPOSE[@]}" run --rm check store || FAIL=1

# the key is a file under /run/secrets, never a value in the environment
ENV=$(docker inspect --format '{{join .Config.Env "\n"}}' "$("${COMPOSE[@]}" ps -q hindsight)")
if grep -q "${HINDSIGHT_E2E_TENANT_KEY}" <<< "${ENV}"; then
    echo "  FAIL  tenant_key_not_in_environment: the key stands in the container environment"
    FAIL=1
else
    echo "  PASS  tenant_key_not_in_environment"
fi

"${COMPOSE[@]}" restart hindsight || exit 1
wait_healthy || exit 1
"${COMPOSE[@]}" run --rm check restored || FAIL=1

# the web interface reaches the service with the tenant key, behind its login
"${COMPOSE[@]}" up -d control-plane || exit 1
wait_healthy control-plane || exit 1
"${COMPOSE[@]}" run --rm -e CONTROL_PLANE_URL=http://control-plane:9999 check control-plane || FAIL=1

# the web interface below /hindsight behind Traefik without StripPrefix, and
# the one at the root, in Chromium
"${COMPOSE[@]}" up -d control-plane-base-path proxy || exit 1
wait_healthy control-plane-base-path || exit 1
echo "  PASS  control-plane-base-path_becomes_healthy"
"${COMPOSE[@]}" run --rm browser || FAIL=1

# a base path the image is not built for stops the start and names the build argument
OUTPUT=$("${COMPOSE[@]}" run --rm --no-deps -e HINDSIGHT_BASE_PATH=/elsewhere control-plane-base-path 2>&1)
STATUS=$?
if [[ ${STATUS} -ne 0 && "${OUTPUT}" == *"built for /hindsight"*"--build-arg HINDSIGHT_BASE_PATH=/elsewhere"* ]]; then
    echo "  PASS  control_plane_refuses_a_base_path_it_is_not_built_for"
else
    echo "  FAIL  control_plane_refuses_a_base_path_it_is_not_built_for: status ${STATUS}: ${OUTPUT}"
    FAIL=1
fi

# the key is optional: without it the service runs open
"${COMPOSE[@]}" up -d hindsight-open || exit 1
wait_healthy hindsight-open || exit 1
"${COMPOSE[@]}" run --rm -e HINDSIGHT_URL=http://hindsight-open:8888 check open || FAIL=1

# and the web interface without a login in front of it
"${COMPOSE[@]}" up -d control-plane-open || exit 1
wait_healthy control-plane-open || exit 1
"${COMPOSE[@]}" run --rm -e CONTROL_PLANE_URL=http://control-plane-open:9999 check control-plane-open || FAIL=1

if [[ ${FAIL} -ne 0 ]]; then
    "${COMPOSE[@]}" logs --tail 80 hindsight
    exit 1
fi
echo "==> Hindsight end to end: green"
