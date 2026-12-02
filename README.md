# Hindsight

[mwaeckerlin/hindsight] runs [Hindsight], the agent memory server from vectorize.io. Hermes, OpenClaw and OpenCode can store and recall memories through its API or a bank-specific MCP endpoint. Agents connected to the same bank share those memories.

The API image includes embedding and reranking models, plus PostgreSQL with pgvector. It downloads no model at startup and computes embeddings locally. Docker secrets supply the keys without putting their values in the stack configuration.

All features are listed in [FEATURES.md](FEATURES.md), all tests in [TESTS.md](TESTS.md).

The image builds on [mwaeckerlin/ubuntu-very-base] and runs on [mwaeckerlin/ubuntu-scratch]. Its local models use PyTorch and require glibc.

## Agent access

With a tenant key, every request to the API and to the MCP endpoints carries `Authorization: Bearer <tenant key>`; `/health` answers without a key.

- **API:** `http://<service>:8888/v1/default/banks/<bank>/memories` (retain) and `…/memories/recall` (recall)
- **MCP:** `http://<service>:8888/mcp/<bank>/`, one endpoint per memory bank
- **Health:** `http://<service>:8888/health`

## Control plane

The second image `mwaeckerlin/hindsight:control-plane` is the web interface of Hindsight: on port 9999 an operator browses the memory banks, their memories, documents and entities, and runs recall and reflect by hand. It runs the control plane as upstream publishes it, on the headless [mwaeckerlin/nodejs], and carries no shell. [docker-compose.yml](docker-compose.yml) starts it beside the API.

## Administration

### Installation

The [Compose stack](docker-compose.yml) starts the API and control plane with `npm start`. It reads its Docker secret values from `HINDSIGHT_TENANT_KEY`, `HINDSIGHT_LLM_KEY` and `HINDSIGHT_CP_ACCESS_KEY` in the operator's environment. Configure the LLM address and model for the endpoint the deployment uses.

For a Swarm deployment, create the secrets from your own keys:

```bash
printf '%s' "$TENANT_KEY" | docker secret create hindsight_tenant_key -
printf '%s' "$LITELLM_KEY" | docker secret create hindsight_llm_key -
printf '%s' "$CP_ACCESS_KEY" | docker secret create hindsight_cp_access_key -
```

### Control plane settings

| Variable | Default | Description |
| --- | --- | --- |
| `HINDSIGHT_CP_DATAPLANE_API_URL` | `http://hindsight:8888` | Address of the API |
| `HINDSIGHT_CP_DATAPLANE_API_KEY_FILE` | *(empty)* | File with the tenant key of the API, a Docker secret; needed when the API has one |
| `HINDSIGHT_CP_ACCESS_KEY_FILE` | *(empty)* | File with the access key of the login page, a Docker secret; without it the pages are open |
| `HINDSIGHT_BASE_PATH` | *(empty)* | Base path such as `/hindsight`: page, assets and API are served below it; empty serves at the root |

As with the API, the start reads every `HINDSIGHT_CP_*_FILE` into `HINDSIGHT_CP_*`, and a variable set both ways, a missing or an empty file stops the start with an error that names it.

#### Base path

With `HINDSIGHT_BASE_PATH=/hindsight`, the control plane serves its pages, assets and API below `/hindsight`, and every URL the page requests stays below it. A reverse proxy routes the prefix to port 9999 and leaves the path as it is, such as Traefik with ``PathPrefix(`/hindsight`)`` and no `StripPrefix`.

Next.js builds the base path into the pages and bundles, so the image carries two builds of the same release: the one at the root, and one for the base path of the build argument `HINDSIGHT_BASE_PATH`, by default `/hindsight`. A base path the image is not built for stops the start with an error that names both; another base path needs its own build:

```bash
docker build --target control-plane --build-arg HINDSIGHT_BASE_PATH=/memory -t hindsight-control-plane .
```

The build takes the source of the release tag of the published control plane, builds it with upstream's `NEXT_PUBLIC_BASE_PATH`, and puts upstream's own `withBasePath` around the icon and manifest URLs of the page metadata, which Next.js leaves without the base path. It also adds `/` to the matcher of upstream's middleware: Next.js puts the base path in front of the matcher, and without it the middleware skips the bare base path `/hindsight`, which then answers 404 instead of redirecting to the login.

### Configuration

Every setting of Hindsight is an environment variable `HINDSIGHT_API_*`; the upstream [configuration reference] lists them. The ones a deployment sets:

| Variable | Default | Description |
| --- | --- | --- |
| `HINDSIGHT_API_LLM_PROVIDER` | *(upstream default)* | `openai` for any OpenAI-compatible server such as LiteLLM |
| `HINDSIGHT_API_LLM_BASE_URL` | *(upstream default)* | Address of that server, such as `http://litellm:4000/v1` |
| `HINDSIGHT_API_LLM_MODEL` | *(upstream default)* | Model name the server knows |
| `HINDSIGHT_API_LLM_API_KEY_FILE` | *(empty)* | File with the LLM key, a Docker secret |
| `HINDSIGHT_API_TENANT_API_KEY_FILE` | *(empty)* | File with the key every request must carry, a Docker secret; when it is set, the start switches the key check (`ApiKeyTenantExtension`) on, without it the API runs open |
| `HINDSIGHT_API_TENANT_EXTENSION` | *(set by the key)* | Another tenant extension of Hindsight, which then replaces the key check |
| `HINDSIGHT_API_WORKER_ID` | *(container host name)* | Stable name of this worker |
| `HINDSIGHT_API_PORT` | `8888` | Port of the API |

### Keys from files

For every variable `HINDSIGHT_*_FILE`, the start reads the file and sets `HINDSIGHT_*` for Hindsight alone; the file variable itself is removed. A variable set both ways stops the start with an error that names it, and so does a file that is missing or empty.

### Volume

`/data` contains the embedded PostgreSQL database and every memory bank. Persist this volume to keep the service's state. On first startup, PostgreSQL unpacks itself into the volume and creates the database, which takes about a minute.

The container runs as `somebody` of [mwaeckerlin/ubuntu-scratch], uid 100, gid 1000, member of the group `shared-access` (gid 500); the volume must be writable for it. PostgreSQL needs about 30 seconds to write its checkpoint when the container stops, so give the service `stop_grace_period: 30s`.

### Security

- With the Docker secrets configuration above, `docker inspect` and the stack file show secret paths. The startup program reads their values for the application process. The end-to-end test checks that the configured container environment contains no key.
- **Authentication on every request, optional:** with a tenant key, the API and every MCP endpoint refuse a request without the key or with a wrong one. Without a key the API runs open, and every client that reaches port 8888 reads and writes every memory bank. Run it without a key only where the network itself decides who reaches the service, such as a Swarm overlay network of its own, encrypted, that only the agents and their gateways join; everywhere else set the key.
- **Control plane login, optional:** with an access key, every page and every route of the control plane asks for it first. Whoever passes it reads and changes every memory bank with the tenant key of the control plane. Run it without an access key only behind a reverse proxy that asks for a login of its own, such as Traefik with Authentik, and never publish port 9999 directly.
- **One shell, for PostgreSQL:** the image carries no bash, busybox, perl or package manager. Its only shell is dash as `/bin/sh`, because the embedded PostgreSQL starts its own programs through it (`initdb`, `pg_ctl`); without it the service does not start. A PostgreSQL in a container of its own would need the same shell there, and would keep the API container free of it; the embedded one keeps the service in one container. For the same database the image carries `kill` and `ps`, with which pg0 checks and stops its server.
- **No download at runtime:** the models are baked in and `HF_HUB_OFFLINE` is set; the end-to-end test starts the service on a network without internet access.

## Development

```bash
npm test
```

The image contract does not build the images; it checks the images of the last `npm run build`. `npm test` runs the docs contract, the unit tests of the start, the image contract, and the end-to-end test in [tests/e2e](tests/e2e): the image on a network without internet access with a mock LLM, retain and recall with the key, refusal without and with a wrong key, the MCP endpoint, the memory after a restart, the key missing from the container environment, the control plane with and without its login, and in Chromium the control plane below `/hindsight` behind Traefik without `StripPrefix` and at the root. The image is published for `linux/amd64` and `linux/arm64` by the reusable workflow of [mwaeckerlin/scratch](https://github.com/mwaeckerlin/scratch#publishing-on-docker-hub).

## Licence

The MIT licence in [LICENSE](LICENSE) covers the files of this repository. Hindsight itself is MIT licensed as well; the models it ships keep their own licences (bge-small-en-v1.5 MIT, hs-rerank-1 MIT).

[mwaeckerlin/hindsight]: https://hub.docker.com/r/mwaeckerlin/hindsight "get the image from docker hub"
[Hindsight]: https://github.com/vectorize-io/hindsight
[configuration reference]: https://github.com/vectorize-io/hindsight/blob/main/hindsight-api-slim/hindsight_api/config.py
[mwaeckerlin/ubuntu-very-base]: https://github.com/mwaeckerlin/ubuntu-very-base
[mwaeckerlin/ubuntu-scratch]: https://github.com/mwaeckerlin/ubuntu-scratch
[mwaeckerlin/nodejs]: https://github.com/mwaeckerlin/nodejs
