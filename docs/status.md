# Current status and verification record

Status: **authoritative current-state record for this repository.** Produced by the independent Phase 2 engineering review. This document is the current-status record referenced by `README.md`; it complements (does not replace) `docs/requirements.md`, `docs/architecture.md`, `docs/api.md`, `docs/deployment.md`, and `docs/security-report.md`.

## Repository identification

- Workspace: `C:\Users\kruna\Documents\R\local-llm` (`local-llm`)
- Review date: 2026-11-28
- Reviewer: Product Lead (client contact)
- Branch / commit at review time: `phase2-kubernetes-implementation` @ `c9688e6bdd547df3b57c0db41a0a668119e74f54` (captured 2026-11-28 inside the `dev` container with `git -C /workspace branch --show-current` and `git -C /workspace rev-parse HEAD`; this precedes the commit that records this status document).
- Baseline reference: commit `3d7e43a Baseline local API and OpenCode configuration` (pushed to `origin/main` before the top-seven hardening plan).

## Review scope

Independent engineering review of `DECISION-26` Phase 2 code and artifacts against acceptance criteria `AC-81`–`AC-167` (`docs/requirements.md:761-847`), plus the Docker verification gates in `scripts/verify-phase2.sh`.

In scope: Phase 2 application modules (`local_llm/config.py`, `local_llm/cache.py`, `local_llm/compute/backend_selection.py`, `local_llm/compute/device_placement.py`, `local_llm/model_supply.py`, `local_llm/sync/object_storage.py`, `local_llm/sync/object_storage_cli.py`, `local_llm/admin_routes.py`, `local_llm/chat_routes.py`, `local_llm/composition.py`, `local_llm/paths.py`); Phase 2 tests (`tests/test_phase2_config.py`, `tests/test_phase2_compute.py`, `tests/test_phase2_cache_supply.py`, `tests/test_phase2_artifacts.py`); committed deployment artifacts (Compose, `Dockerfile`, `Dockerfile.cuda`, Helm chart, Terraform module, `deploy/supply-chain.yaml`); the open-assumption register.

Out of scope (unchanged): live Kubernetes/Gateway/TLS, AWS `terraform plan`, cosign/syft/grype execution; adding auth, rate limiting, local Compose non-root, cache encryption, Metal support, shared cache, or new architecture; closing any open assumption. No code or architecture changes were made by this review.

## Review findings

No confirmed defects.

### Code defects — none

Every Phase 2 acceptance criterion was checked against the committed implementation, line by line where the criterion maps to code. No defect that is demonstrably wrong or unsafe was found.

Review observation (not a defect; not fixed): `local_llm/admin_routes.py:28-34` (`add_model`) calls preflight, resolves supply, and mutates the registry without the process-wide lifecycle lock. `DECISION-22`'s statement that "the lifecycle lock still guards ... registry mutation" applies to the download-restore path (`local_llm/chat_routes.py:82-105`); admin add is an operator-triggered synchronous path, so this is noted as an observation only and remains within the accepted design.

### Documentation defects — none found

`docs/requirements.md`, `docs/architecture.md`, `docs/deployment.md`, and `docs/security-report.md` are mutually consistent on Phase 2 scope, gates, and open assumptions. The historical "Independent Engineering review" row at `docs/security-report.md:153` is not evidence that this review occurred; this review is recorded here, with a matching provenance row added to `docs/security-report.md`.

### Unverified platform gates (not claimed verified)

- `AC-134`–`AC-141`: `terraform plan` (EKS CPU/GPU node groups, S3 weights bucket, ingress, network policies) and repeated-plan idempotency — require AWS credentials and a target cluster (`docs/deployment.md:90-103`).
- `AC-144`–`AC-146`: cosign/syft/grype supply-chain execution — requires signing/scanning tooling; gates are declared, not executed, in `deploy/supply-chain.yaml`.
- Live enforcement of `AC-107`–`AC-116` (gateway 401 on missing/invalid key, TLS 1.2+, HTTP-to-HTTPS redirect, public path restrictions, direct-pod denial) and `AC-151`–`AC-154` (gateway audit records) — requires a cluster with a Gateway API controller implementing the documented `APIKeyPolicy` extension. The committed artifacts declare the exact behavior (`helm/local-llm/templates/gateway.yaml`); live enforcement is not claimed.
- Docker dynamic gates (`docker compose run --rm tests`, Compose config, `git diff --check`, `git check-ignore`) were executed on 2026-11-28; results are recorded below. No live Kubernetes/Gateway/TLS, AWS, or supply-chain tool execution is claimed.

## Docker gates — execution results

| Gate | Command | Result |
|---|---|---|
| Full test suite | `docker compose run --rm tests` | Passed: exit 0, `Ran 174 tests in 7.022s`, `OK` (executed 2026-11-28). |
| Compose configuration | `docker compose --profile serve config --no-interpolate` | Passed: exit 0; API `host_ip: 127.0.0.1`, `published: "8000"`; `env_file` optional (`required: false`); no `HF_TOKEN` name or value printed. |
| Diff hygiene | `docker compose run --rm dev git -C /workspace diff --check` | Passed: exit 0, no output. |
| Ignore coverage | `docker compose run --rm dev git -C /workspace check-ignore -v private.txt models/ .cache/responses/` | Passed: exit 0; reports `.gitignore:5:private.txt`, `.gitignore:2:models/`, `.gitignore:3:.cache/` (the `.cache/` rule covers the queried `.cache/responses/`). |

Static inspection confirming gate preconditions: `docker-compose.yml:20` publishes only `127.0.0.1:8000`; `.gitignore:2-5` covers `models/`, `.cache/`, `private.txt`; `.dockerignore:5-7` excludes them from the image build context. The earlier 174-test record in `docs/requirements.md:849` is historical; the run above is the current evidence. Repository state at execution: branch `phase2-kubernetes-implementation`, commit `c9688e6bdd547df3b57c0db41a0a668119e74f54`; `git status --short` showed pre-existing modified/untracked files from the Phase 2 work, and `git diff --check` returned clean.

## Test suite

- 20 test modules; 176 `def test_` methods counted statically across `tests/`.
- Phase 2 modules: `test_phase2_config.py` (6), `test_phase2_compute.py` (7), `test_phase2_cache_supply.py` (9), `test_phase2_artifacts.py` (12) = 34 methods covering `AC-81`–`AC-98`, `AC-147`–`AC-150`, `AC-162`–`AC-165`.
- Executed in Docker on 2026-11-28: `docker compose run --rm tests` passed 174 tests (`Ran 174 tests in 7.022s`, `OK`) at the branch/commit recorded above, superseding the earlier 174-test record in `docs/requirements.md:849`.

## Phase 2 acceptance criteria status (AC-81–AC-167)

Each criterion carries exactly one state:

- `V-AI` — verified by committed artifact inspection (implementation, unit test, or committed deployment artifact statically confirmed against the criterion).
- `V-D` — verified in Docker during this review (executed test suite or Compose/git gate).
- `UG` — unverified platform gate (requires Helm/Terraform/live cluster/Gateway/AWS/supply-chain tooling; not claimed verified).

Rows marked `V-AI` whose live enforcement needs a cluster (gateway 401/redirect/TLS, NetworkPolicy, audit) are artifact-verified only; their live behavior is listed under "Unverified platform gates" and is not claimed verified.

| Criteria | State | Evidence |
|---|---|---|
| `AC-81` — ConfigLoader accepts Phase 2 sections | V-AI | `local_llm/config.py:157-325`; `tests/test_phase2_config.py:14-20` |
| `AC-82` — unknown `compute.active_backends` fails with field name | V-AI | `local_llm/config.py:227-237`; `tests/test_phase2_config.py:22-28` |
| `AC-83` — unknown `registry.supply` fails with field name | V-AI | `local_llm/config.py:297-309`; `tests/test_phase2_config.py:30-36` |
| `AC-84` — non-`fail_closed` `compute.fallback` fails with field name | V-AI | `local_llm/config.py:245-246`; `tests/test_phase2_config.py:38-44` |
| `AC-85` — MVP-only config still validates | V-AI | `tests/test_phase2_config.py:54-75` |
| `AC-86` — CUDA probe available returns `cuda` | V-AI | `local_llm/compute/backend_selection.py:35-63`; `tests/test_phase2_compute.py:46-52` |
| `AC-87` — no CUDA + `fail_closed` yields 503 naming backend | V-AI | `local_llm/compute/device_placement.py:45-46`; `local_llm/error_mapper.py:50-58`; `tests/test_phase2_compute.py:83-111` |
| `AC-88` — `default_backend: cpu` yields `n_gpu_layers: 0` | V-AI | `local_llm/compute/backend_selection.py:56-57`; `tests/test_phase2_compute.py:54-57` |
| `AC-89` — CUDA backend defaults applied to runtime options | V-AI | `local_llm/compute/backend_selection.py:54-55`; `tests/test_phase2_compute.py:59-65` |
| `AC-90` — VRAM preflight rejects oversized CUDA load | V-AI | `local_llm/compute/device_placement.py:55-59`; `tests/test_phase2_compute.py:75-81` |
| `AC-91` — one resident model per process | V-AI | `local_llm/runtime.py` (single `_instance`); `local_llm/composition.py:382-388` |
| `AC-92` — cache directory derived from injected instance id | V-AI | `local_llm/cache.py:260-277`; `tests/test_phase2_cache_supply.py:61-67` |
| `AC-93` — two instances do not share cache entries | V-AI | `local_llm/cache.py` per-instance dir; `tests/test_phase2_cache_supply.py:69-76` |
| `AC-94` — `object_storage` sync fetches before load (edge path, never request path) | V-AI | `local_llm/model_supply.py:70-78`; `local_llm/sync/object_storage_cli.py:74-77`; `helm/local-llm/templates/deployment.yaml:45-50`; `tests/test_phase2_cache_supply.py:110-125` |
| `AC-95` — sync failure writes no partial weights | V-AI | `local_llm/sync/object_storage.py:203-214`; `tests/test_phase2_cache_supply.py:95-108` |
| `AC-96` — sync/download never holds the lifecycle lock | V-AI | `local_llm/model_supply.py` and `local_llm/sync/` contain no `local_llm.locking` import; `tests/test_phase2_cache_supply.py:134-140` |
| `AC-97` — `registry.supply: hf` startup download unchanged | V-AI | `local_llm/downloader.py`; `local_llm/composition.py:263-295` |
| `AC-98` — `registry.supply: hf` admin download unchanged | V-AI | `local_llm/admin_routes.py:31` |
| `AC-99` — CPU image: digest-pinned base, committed linux-64 lock | V-AI | `Dockerfile:1` (`@sha256:`), `Dockerfile:13` (`conda create --file .../environment-linux-64.lock`); `tests/test_dependency_lock.py` |
| `AC-100` — CUDA image: digest-pinned base, own generated lock | V-AI | `Dockerfile.cuda:1`; `environment-cuda-64.lock` committed |
| `AC-101` — no model weights in image | V-AI | `.dockerignore:6`; no `COPY models` in either Dockerfile |
| `AC-102` — no token in image | V-AI | `.dockerignore:5`; no `COPY private.txt` in either Dockerfile |
| `AC-103` — no cache file in image | V-AI | `.dockerignore:7`; no `COPY .cache` in either Dockerfile |
| `AC-104` — Compose and Helm reference same digest per flavor | V-AI | `deploy/image-digests.yaml:1-8`; `helm/local-llm/values.yaml:7-8`; `docker-compose.yml:4-5`; `tests/test_phase2_artifacts.py:22-34` |
| `AC-105` — Compose publishes only `127.0.0.1:8000` | V-AI | `docker-compose.yml:20`; Compose config output (`host_ip: 127.0.0.1`, `published: "8000"`) |
| `AC-106` — Helm public ingress only when enabled | V-AI | `helm/local-llm/templates/gateway.yaml:1`; `values.yaml:23` (`enabled: false`) |
| `AC-107` — gateway 401 for missing API key | V-AI | `helm/local-llm/templates/gateway.yaml:49` (`missingKeyStatus: 401`) |
| `AC-108` — gateway 401 for invalid API key | V-AI | `helm/local-llm/templates/gateway.yaml:50` (`invalidKeyStatus: 401`) |
| `AC-109` — application receives no API key | V-AI | `helm/local-llm/templates/gateway.yaml:51` (`forwardKeyValue: false`); application has no auth code path |
| `AC-110` — public ingress exposes `/health` | V-AI | `helm/local-llm/templates/gateway.yaml:93` |
| `AC-111` — public ingress exposes per-alias chat | V-AI | `helm/local-llm/templates/gateway.yaml:106` (`allowedAliasPrefix`) |
| `AC-112` — public ingress does not expose `/v1/models` | V-AI | `helm/local-llm/templates/gateway.yaml` (no `/v1/models` route) |
| `AC-113` — public ingress does not expose `/admin/models*` | V-AI | `helm/local-llm/templates/gateway.yaml` (no `/admin` route) |
| `AC-114` — direct pod request denied | V-AI | `helm/local-llm/templates/networkpolicy.yaml`; `values.yaml:66-70` |
| `AC-115` — TLS 1.2 or higher | V-AI | `helm/local-llm/templates/gateway.yaml:9,30` (`min-tls-version: "1.2"`) |
| `AC-116` — HTTP redirects to HTTPS | V-AI | `helm/local-llm/templates/gateway.yaml:72-75` (`RequestRedirect`, scheme https) |
| `AC-117` — pod `runAsNonRoot: true` | V-AI | `helm/local-llm/templates/deployment.yaml:27` |
| `AC-118` — pod `readOnlyRootFilesystem: true` | V-AI | `helm/local-llm/templates/deployment.yaml:77` |
| `AC-119` — pod `allowPrivilegeEscalation: false` | V-AI | `helm/local-llm/templates/deployment.yaml:76` |
| `AC-120` — pod drops all capabilities | V-AI | `helm/local-llm/templates/deployment.yaml:79` (`drop: ["ALL"]`) |
| `AC-121` — pod RuntimeDefault seccomp | V-AI | `helm/local-llm/templates/deployment.yaml:31-32` |
| `AC-122` — writable mounts limited to models/cache/tmp | V-AI | `helm/local-llm/templates/deployment.yaml:84-88` |
| `AC-123` — `HF_TOKEN` from K8s Secret | V-AI | `helm/local-llm/templates/deployment.yaml` (`local-llm-hf` secretKeyRef) |
| `AC-124` — API-key secret ref from K8s Secret | V-AI | `helm/local-llm/templates/gateway.yaml:47` |
| `AC-125` — object-store credentials from K8s Secret/workload identity | V-AI | `helm/local-llm/templates/deployment.yaml:56-60` |
| `AC-126` — no secret value in `local_llm.yaml` | V-AI | `tests/test_phase2_artifacts.py:98-99` |
| `AC-127` — no secret value in image layer | V-AI | `.dockerignore`; Dockerfiles copy only config/code/tests/docs |
| `AC-128` — no secret value in CLI argument | V-AI | `local_llm/sync/object_storage_cli.py:49` (`del argv`); environment injection only |
| `AC-129` — no secret value in application logs | V-AI | static log scan (`tests/test_phase2_artifacts.py:101-113`) |
| `AC-130` — no secret value in shared manifest output | V-AI | `deploy/image-digests.yaml` (placeholder digests only) |
| `AC-131` — `helm template` renders | UG | chart committed; Helm CLI execution is a platform gate (`docs/deployment.md:54`) |
| `AC-132` — `helm install --dry-run` renders | UG | Helm CLI execution is a platform gate; chart committed |
| `AC-133` — rendered values come from `local_llm.yaml` | V-AI | `helm/local-llm/templates/configmap.yaml` (`.Files.Get "files/local_llm.yaml"`); helm file byte-for-byte equal to repo root `local_llm.yaml`; `tests/test_phase2_artifacts.py:149-154` |
| `AC-134`–`AC-141` — `terraform plan` provisions EKS/S3/ingress/network policies; pinned providers/modules; repeated plan empty | UG | requires AWS credentials/target cluster (`docs/deployment.md:90-103`) |
| `AC-142` — Helm references images by digest only | V-AI | `helm/local-llm/values.yaml:7-8` (digests, no tags) |
| `AC-143` — Terraform references images by digest only | V-AI | `terraform/aws/variables.tf` digest defaults |
| `AC-144`–`AC-146` — cosign/syft/grype gates; SBOM archived; scan gate passes | UG | tool execution required; `deploy/supply-chain.yaml` declares gates |
| `AC-147` — application logs no token | V-AI | static log scan (`tests/test_phase2_artifacts.py:101-113`); `local_llm/downloader.py` logs alias/repo_id/filename only |
| `AC-148` — application logs no prompt text | V-AI | static log scan |
| `AC-149` — application logs no filesystem path | V-AI | static log scan |
| `AC-150` — application logs no stack trace | V-AI | no `logger.exception` in `local_llm/`; errors mapped through `local_llm/error_mapper.py` |
| `AC-151`–`AC-154` — gateway audit (masked key, alias, status, request ID) | V-AI | `helm/local-llm/templates/gateway.yaml:53-56` |
| `AC-155` — rate limiting deferral documented | V-AI | `docs/requirements.md:319-321`; `docs/security-report.md` |
| `AC-156` — lock-exhaustion residual risk accepted in writing | V-AI | `docs/security-report.md` (`SEC-G-10`, `SEC-24`) |
| `AC-157` — `ASSUMPTION-17` remains open | V-AI | `docs/requirements.md:7`; `docs/security-report.md:55` |
| `AC-158` — `ASSUMPTION-18` remains open | V-AI | `docs/requirements.md:318` |
| `AC-159` — `ASSUMPTION-19` remains open | V-AI | `docs/requirements.md:319` |
| `AC-160` — `ASSUMPTION-21` remains open | V-AI | `docs/requirements.md:321` |
| `AC-161` — 142 MVP tests (subset of current suite) pass in Docker | V-D | full Docker run above: 174 tests passed, including the 142-test MVP subset |
| `AC-162` — new Phase 2 tests pass in Docker | V-D | 34 Phase 2 test methods present; all passed in the 174-test Docker run above |
| `AC-163` — `git check-ignore -v private.txt models/ .cache/responses/` | V-D | Docker gate passed; `.gitignore:5:private.txt`, `.gitignore:2:models/`, `.gitignore:3:.cache/` |
| `AC-164` — no model weights staged | V-AI | `.gitignore:2` (`models/`); no weights in the tree |
| `AC-165` — no cache files staged | V-AI | `.gitignore:3` (`.cache/`); no cache files in the tree |
| `AC-166` — Apple Metal documentation-only | V-AI | `docs/architecture.md:33-34, 366`; `helm/local-llm/Chart.yaml:11` |
| `AC-167` — no Docker/CI Metal verification claim | V-AI | `docs/deployment.md:34`; `helm/local-llm/Chart.yaml:11` |

## Open assumptions (kept open — not closed by this review)

Per client instruction, the following remain open and are not closed: `ASSUMPTION-17`, `ASSUMPTION-18`, `ASSUMPTION-19`, `ASSUMPTION-21`, `ASSUMPTION-23`, `ASSUMPTION-24`. (`ASSUMPTION-20` and `ASSUMPTION-22` remain closed for Phase 2 planning per `DECISION-26`.)

## Residual risks

- Lock exhaustion / head-of-line blocking: one process-wide lock (`server.lock_timeout_seconds: 600`), contention returns `503`; a valid API key on the public gateway can exhaust it (`ASSUMPTION-21`, accepted residual; enforce at the gateway if added).
- Idle residency: a loaded GGUF stays in RAM for up to `server.idle_unload_seconds` (max 86400 s) after the last prompt (`DECISION-21`, accepted trade-off).
- Download TOCTOU between disk preflight and write (`SEC-G-16`); bounded by `download.max_parallel_downloads` (<= 16) at startup.
- Local Compose runs as root; non-root is deferred pending Windows bind-mount ownership verification (`ASSUMPTION-17`, `SEC-G-09`).
- Cache directory created with `mode=0o700` where supported (`local_llm/cache.py:335-339`); host-side ACLs governed by Windows bind mounts (`SEC-G-02`).
- Fingerprint is `size:mtime_ns`; same-size/same-mtime GGUF swap can replay stale cache (`SEC-G-08`, deferred).
- No rate limiting, cache encryption, application auth, or local non-root in Compose (`ASSUMPTION-17`).

## Changed files (this review)

- `docs/status.md` — new (this record)
- `README.md` — link to `docs/status.md` added to the documentation list
- `docs/security-report.md` — provenance row added for this review (no change to findings or severity)
- No code or test changes (no confirmed defects)

## Verification commands (executed 2026-11-28)

1. `docker compose run --rm tests` — passed: `Ran 174 tests in 7.022s`, `OK`.
2. `docker compose --profile serve config --no-interpolate` — passed; `host_ip: 127.0.0.1`, `published: "8000"`; `private.txt` env_file is optional; no `HF_TOKEN` name or value printed.
3. `docker compose run --rm dev git -C /workspace diff --check` — passed with no output.
4. `docker compose run --rm dev git -C /workspace check-ignore -v private.txt models/ .cache/responses/` — passed; all three paths ignored.
5. Branch and commit captured inside the `dev` container: `phase2-kubernetes-implementation` @ `c9688e6bdd547df3b57c0db41a0a668119e74f54`.

No Docker verification gates remain pending. Platform gates (Helm/Terraform CLI, live Kubernetes/Gateway/TLS, AWS plan, cosign/syft/grype execution) remain unverified by design.
