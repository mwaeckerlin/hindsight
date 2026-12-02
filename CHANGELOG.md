# Changelog

- 2026-12-01 **1.0.17**
    - `npm test` no longer builds the images with `npm run build` before the image contract, which checks the images of the build; the extra build resolved the parent images again and could build the whole image a second time in the pipeline

- 2026-12-01 **1.0.16**
    - The end-to-end run builds the images under test itself: the build of the test stack gives them the tags of the run and the product tags `mwaeckerlin/hindsight` and `mwaeckerlin/hindsight:control-plane` at once, and every service uses the tags of the run, so the images that run are the images of that build and the pipeline publishes them; the retagging of the shared tags at the start of the run of 1.0.13 is gone

- 2026-12-01 **1.0.15**
    - A failed `compose down` fails the cleanup of the end-to-end run and its exit status: the images stay and no later command masks the failure; `npm run test:owned` covers a failed down, an unowned stack and an unreadable listing, and runs in `npm test`

- 2026-12-01 **1.0.14**
    - The ownership check of the end-to-end run lists every container with its id and owner label and requires this run's owner on every line, so a container without a label counts as foreign and the stack stays; `npm run test:owned` checks it against a fake docker: a failed listing, no container, own containers, an unlabelled container, and own containers before or after an unlabelled one

- 2026-12-01 **1.0.13**
    - The end-to-end run tags the built images `mwaeckerlin/hindsight` and `mwaeckerlin/hindsight:control-plane` under tags of its own before it starts, and the stack uses those tags, so a build of another checkout that moves the shared tags does not change the images under test

- 2026-12-01 **1.0.12**
    - A push never cancels a run that a person started by hand

- 2026-12-01 **1.0.11**
    - A push cancels the running pipeline of an earlier commit of the same branch

- 2026-12-01 **1.0.10**
    - The image carries the models that the installed release loads by default: the build reads `DEFAULT_EMBEDDINGS_LOCAL_MODEL` and `DEFAULT_RERANKER_LOCAL_MODEL` from the release, so the reranker `hindsight-ai/hs-rerank-1` of release 1.3.0 is in the image and the service starts without internet access again; the two models were named in the Dockerfile before, and the reranker `ms-marco-MiniLM-L-6-v2` no longer matched

- 2026-12-01 **1.0.9**
    - The control plane of release 1.3.0 builds below a base path again: upstream's middleware now lists the matchers `/api/:path*` and the page pattern in an array, and the patch adds `/` to that array, so the bare base path still redirects to the login
    - The browser tests install `pytest-playwright[base-url]`, whose `base_url` fixture replaces the fallback that pytest 9.2 turns into an error under `-W error`

- 2026-12-01 **1.0.8**
    - The end-to-end run keeps its stack when it cannot read the owner labels of the containers: a failed listing no longer counts as «no foreign container»
    - The browser image of the end-to-end test installs `libatomic1`, which Playwright's driver needs and `python:slim` no longer carries, so the image builds again on both architectures

- 2026-12-01 **1.0.7**
    - Each end-to-end run owns its compose project, its images of the proxy, the browser and the check and an owner label, removes only containers that carry its owner, and labels its containers for the machine queue, so a second checkout or a concurrent run keeps its containers, volumes and images

- 2026-12-01 **1.0.6**
    - The README separates agent access, the control plane and administration, with separate Compose and Swarm instructions for secrets.
    - The documentation states which runtime tools are present and where the startup program reads secret values.

- 2026-10-27 **1.0.5**
    - The control plane serves below a base path such as `/hindsight`, with every page, asset and API call under it, behind a reverse proxy that leaves the path as it is; without a base path it serves at the root as before

- 2026-10-24 **1.0.4**
    - The build notices a new upstream commit through the commit feed of the branch on GitHub; the GitHub API it asked before answered the shared build machines with 403 and failed the build

- 2026-10-23 **1.0.3**
    - The build reads the current package lists before it installs, as `mwaeckerlin/ubuntu-very-base` asks; with the lists of the base image's last weekly build, apt asked for a `ca-certificates` the Ubuntu mirror no longer had and the arm64 build failed

- 2026-10-23 **1.0.2**
    - The weekly rebuild starts at 07:17 on Monday, after `mwaeckerlin/nodejs-build` of 06:17 that this image is built on; at 05:17 it took the build of the week before

- 2026-09-29 **1.0.1**
    - The control plane, the web interface for browsing the memory banks, as the second image `mwaeckerlin/hindsight:control-plane` on port 9999, without a shell; its keys come as Docker secrets, and its login is optional

- 2026-09-29 **1.0.0**
    - Hindsight, the agent memory server, as one container without bash, busybox, perl or package manager: the API with one MCP endpoint per memory bank, the local models and the embedded PostgreSQL
    - The key every request must carry is optional: with it the API and the MCP endpoints refuse every request without it, without it they run open
    - The models are part of the image, so the service starts and works without internet access
    - Keys come as Docker secrets and never stand in the environment of the container
    - Published for amd64 and arm64 under one tag, built, tested and published automatically on every change and every week
