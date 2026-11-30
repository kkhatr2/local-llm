# AGENTS.md

Localhost-only OpenAI-compatible GGUF service (`llama-cpp-python` on CPU, HF downloads via `hf`, local response caching).

## Authoritative docs

- `docs/requirements.md` — scope, active `DECISION-*`, `AC-*`, and open `ASSUMPTION-*` gates.
- `docs/architecture.md` — UML/design views and `ASSUMPTION-1`–`16`.
- `docs/status.md` — current implementation state, branch/commit status, and verification log.
- `docs/security-report.md` — living security gap draft (do not implement local auth/rate-limiting/non-root/cache-encryption or close open assumptions without a product decision).
- `local_llm.yaml` — runtime config and defaults source of truth.
- `README.md` — operating commands.

If docs and code comments disagree, update docs first, then code.

## Execution rules (Docker-only)

- Never run host `git`, `python`, `conda`, or `uvicorn`.
- Git (container-only): `docker compose run --rm dev git <subcommand>` (or run `git` inside `docker compose run --rm dev`). SSH credentials from host `~/.ssh` are available only in `dev` (read-only / agent-forwarded); never mount `~/.ssh` into `api` or `tests`, disable SSH host-key checking, or fall back to host `git` on auth errors.
- Tests: `docker compose run --rm tests`
- Dev shell: `docker compose run --rm dev`
- Deploy: `docker compose --profile serve up -d api` (binds `0.0.0.0:8000` in container, `127.0.0.1:8000` on host).
- Verify Compose (and share output safely): `docker compose --profile serve config --no-interpolate` (plain `docker compose config` leaks `HF_TOKEN`).
- OpenCode end-to-end smoke (`AC-61`): use the packaged CLI at `C:\Users\kruna\AppData\Local\Programs\ai.opencode.desktop\resources\opencode-cli.exe` (OpenCode Desktop 2.4.3; equivalent versioned copy at `C:\Users\kruna\AppData\Roaming\ai.opencode.desktop\cli\2.4.3-x64\opencode-cli.exe`). It is not on `PATH`; invoke it by full path. This is a host-side tool for the end-to-end check only; project tests and other verification commands remain Docker-only.

## Engineering principles

- **Do less & delete safely:** Touch only what the task requires. Before adding code, check whether deleting, simplifying, or folding logic into existing code achieves the goal while preserving contracts and cleanly extending behavior. Never remove guards or edge-case handling unless proven dead.
- **Reuse before creating:** Search the codebase for existing modules, helpers, and patterns first. Apply design patterns or abstractions only to consolidate concrete duplication (2+ call sites) or decouple an active boundary—never speculatively.
- **Modular & decoupled:** Keep modules single-purpose behind narrow interfaces. Pass dependencies explicitly at boundaries; avoid hidden globals and cross-module internal coupling.
- **Defensive at boundaries:** Validate external inputs, paths, and config at entrypoints; fail closed on invalid state; handle errors explicitly without swallowing them; bound loops, concurrency, retries, and timeouts.
- **Lean runtime & context:** Avoid redundant I/O, N+1 calls, unbounded buffers, and bloated payloads or prompts.

## Non-negotiable invariants

- **Secrets & artifacts:** Never commit `private.txt`, `models/<alias>/`, or `.cache/responses/`. Restrict `.cache/responses/` permissions. `HF_TOKEN` comes optionally from `private.txt` via Compose `env_file`; never bake it into images, pass via CLI args, or log it.
- **Networking & scope:** Keep local Compose loopback-only (`127.0.0.1`). GGUF only (no conversion pipelines; no 7B cap). Apple Metal stays docs-only unless a native verification exception is approved.
- **CLI & dependencies:** Use `hf`, never `huggingface-cli` (`huggingface_hub` 2.x removed `deprecated_cli`). Edit `environment.yaml` and regenerate `environment-linux-64.lock`; Dockerfile must digest-pin base images, use `conda create --file environment-linux-64.lock`, and never run `conda env create -f environment.yaml` or unpinned `pip install --upgrade pip`.
- **Preflight, locking & streaming:** Resource preflight fails closed (skipped only while the same alias remains resident). Hold the process lock for model load/unload/lifecycle; never hold it during GGUF download I/O (use per-alias download locks; startup downloads bounded by `local_llm.yaml`). Merge llama options: `llama_defaults` -> model `options` -> request `options`.
- **Caching & streaming errors:** Cache completed responses only, never loaded instances or partial streams. On `stream: true` miss, emit native llama.cpp SSE chunks under the lifecycle lock; pre-response errors return HTTP JSON, mid-stream errors emit sanitized SSE error events without `[DONE]`, close native chunks, unload, and release the lock in `finally`.
- **Architecture:** Keep HTTP handlers thin; separate config, download, registry, preflight, runtime, cache, and error mapping. Inject paths, clocks, HTTP clients, and runtimes at composition boundaries.
- **Secrets & artifacts:** Never commit `private.txt`, SSH keys. Restrict `.cache/responses/` permissions. `HF_TOKEN` comes optionally from `private.txt` via Compose `env_file`; never bake secrets or `~/.ssh` credentials into images, copy them into the repo/build context, pass via CLI args, or log them.

## Definition of done

1. Target `AC-*` in `docs/requirements.md` is observable; open `ASSUMPTION-*` items are not silently closed.
2. `docker compose run --rm tests` passes (and required Docker/live-smoke or Phase 2 gates per `docs/requirements.md` / `docs/deployment.md` are verified or marked as platform gates).
3. No weights, cache files, or `private.txt` are staged/committed.
4. Authoritative docs (`docs/status.md`, `README.md`, etc.) are updated.
5. `opencode.jsonc` validates under OpenCode V2 (`opencode debug config`; uses `limit` singular and `body.options`).