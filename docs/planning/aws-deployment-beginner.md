# Deploying local-llm on AWS EKS — step by step (beginner's guide)

**Repository:** `local-llm` — localhost-only OpenAI-compatible GGUF API
**Branch:** `phase2-kubernetes-implementation`
**Cloud target:** AWS EKS (Kubernetes), using the committed Helm chart and the Terraform reference module in `terraform/aws/`
**Audience:** You have no AWS knowledge. This guide uses plain, ordered steps.

---

## If you have never used AWS before — a 30-second preamble

AWS (Amazon Web Services) rents computers, networks, and storage over the internet. You do not buy hardware; you create resources in an AWS **account** and pay for what you use.

- **IAM (Identity and Access Management)** is AWS's identity system. You log in as a root user at first, then create an **IAM user** for day-to-day work. That user gets an *access key ID* and *secret access key* (called "programmatic access") so tools on your computer can call AWS.
- **EKS (Elastic Kubernetes Service)** runs Kubernetes, a system that launches and manages containers (your application packaged in Docker images) across a cluster of virtual machines called **node groups**.
- **S3 (Simple Storage Service)** is object storage — think of it as buckets of files. This project optionally stores model weights in an S3 bucket.
- **ECR (Elastic Container Registry)** is AWS's private image registry — a place to push your Docker images so EKS can pull them.
- **Terraform** writes infrastructure as code: instead of clicking in the AWS console, you run commands that create the VPC, cluster, node groups, bucket, and IAM roles repeatably.
- **Helm** installs the application onto the cluster using a packaged "chart" (`helm/local-llm/`).

Everything in this guide happens in this order: install tools → build images → push images → provision AWS with Terraform → create Kubernetes secrets → install with Helm → verify.

---

## Scope: what this document does and does not cover

**Covers**

1. Prerequisites you install before touching AWS (AWS CLI, kubectl, helm, terraform, Docker, an AWS account, an IAM user with programmatic access).
2. Building and pushing the CPU/CUDA Docker images to a registry you control (digest-pinned base images; no model weights, no `private.txt`, no `.cache` in the image; `.dockerignore` enforced).
3. What the Terraform module provisions (EKS node groups, S3 weights bucket, ingress, network policies, IAM roles/secret references) and the ordered commands `terraform init`, `validate`, `plan`, `apply`.
4. How Helm deploys the app to EKS (digest-pinned images, gateway API-key auth, TLS 1.2+, HTTP→HTTPS redirect, public paths `/health` and per-alias chat only, NetworkPolicy direct-pod denial, non-root/read-only pods, Kubernetes Secrets for `HF_TOKEN`/API key/object-store credentials).
5. Verifying the deployment reached the cluster (`kubectl get pods/services/ingress`, health check).
6. What remains unverified and requires live AWS.

**Does not cover**

- Buying or configuring a domain name/DNS. You still need a hostname you control for the public gateway (examples use `local-llm.example.com`; replace it with yours).
- Least-privilege IAM policies for production. The steps use programmatic access with broad permissions because you are learning; narrow permissions before any public launch.
- Custom VPC designs, multi-AZ production sizing, or cost optimization.

---

## Platform gates — read before running anything against AWS

**🔒 Platform gate:** any step marked this way requires AWS credentials and a live target cluster. These steps are **not** verified in this repository and must **not** be claimed verified locally. They are executed in the approved containerized tool environment only when AWS access is available.

Client-side checks that do not need AWS (`terraform init -backend=false`, `terraform validate`, `terraform fmt -check`, `helm lint`, `helm template`) are safe to run locally and are noted where relevant.

Live items that remain platform gates: `terraform plan`, repeated-plan idempotency, `terraform apply`, live Gateway/TLS enforcement (gateway 401 on missing or invalid key, HTTP→HTTPS redirect, TLS 1.2+, public-path restrictions, direct-pod denial), and cosign/syft/grype supply-chain execution.

---

## Step 0 — Install the tools you need before touching AWS

Do these on your computer. Where a download link is given, get the installer for your operating system (Windows/macOS/Linux).

### 0.1 An AWS account

- **What it is:** your billing and resource container in AWS.
- **How to get one:** go to `aws.amazon.com`, choose "Create an AWS Account", and follow the sign-up flow (you will need an email address and a phone number; a credit card is required for identity verification, though many services have a free tier).
- **Verify:** sign in to the AWS Management Console at `https://console.aws.amazon.com`.

### 0.2 An IAM user with programmatic access

- **What it is:** an identity separate from your root account. Its access keys let the AWS CLI, Terraform, and Helm-driven tools act on your behalf.
- **How to create one:** sign in to the AWS Console → IAM → Users → Add user → check "Programmatic access" → attach `AdministratorAccess` (acceptable while you learn; restrict it before production) → finish → **download the `.csv` file containing the Access key ID and Secret access key**. You will not be shown the secret key again.
- **Store it:** save the credentials at `~/.aws/credentials` (AWS CLI will create this file for you in step 0.3). Never commit this file to Git.

### 0.3 AWS CLI

- **What it is:** the command-line tool that talks to AWS.
- **How to get it:** install AWS CLI version 2 from `https://aws.amazon.com/cli/`.
- **Configure it:** run `aws configure` and enter your Access key ID, Secret access key, default region (for example `us-east-1`), and default output format (`json`).

### 0.4 Docker

- **What it is:** builds and runs container images. This project is **Docker-only** — never run host Python, conda, or uvicorn.
- **How to get it:** install Docker Desktop (`docker.com`) or the Docker engine for Linux.
- **Verify:** `docker --version` prints a version.

### 0.5 kubectl

- **What it is:** the command-line tool that talks to a Kubernetes cluster (your EKS cluster once it exists).
- **How to get it:** follow the install instructions at `https://kubernetes.io/docs/tasks/tools/`.
- **Verify:** `kubectl version --client` prints a client version.

### 0.6 Helm

- **What it is:** the package manager for Kubernetes charts; it installs `helm/local-llm` onto EKS.
- **How to get it:** follow the install instructions at `https://helm.sh/docs/intro/install/`.
- **Verify:** `helm version` prints a version.

### 0.7 Terraform

- **What it is:** provisions AWS resources (EKS, VPC, node groups, S3 bucket, IAM roles) from code in `terraform/aws/`.
- **How to get it:** install Terraform from `https://developer.hashicorp.com/terraform/downloads`.
- **Verify:** `terraform --version` prints a version.

### 0.8 (Optional) supply-chain tools

- cosign, syft, and grype are required only for image signing, SBOM archiving, and vulnerability scanning before digest promotion. They are **platform gates** and are not executed in this repository. You may install them later when live AWS access is available.

**🔧 Verify this before continuing:** run all of these and confirm each prints a version (no "command not found"):

```bash
aws --version
docker --version
kubectl version --client
helm version
terraform --version
aws sts get-caller-identity
```

The last command confirms your IAM credentials work and prints your AWS account ID — you will need it in Step 1.

---

## Step 1 — Create image repositories in Amazon ECR

Your built Docker images must live in a registry that EKS can pull from. You control this registry; this guide uses Amazon ECR (AWS's private registry).

**What is a repository?** A named folder inside ECR that holds versions (tags) of one image. You need two: one for the CPU image and one for the CUDA image.

```bash
# Replace us-east-1 with your preferred region everywhere in this guide.
aws ecr create-repository --repository-name local-llm-api --region us-east-1
aws ecr create-repository --repository-name local-llm-api-cuda --region us-east-1
```

Get your account ID (printed by `aws sts get-caller-identity` above). Your registry URI looks like:

```
<ACCOUNT_ID>.dkr.ecr.us-east-1.amazonaws.com
```

Log Docker into ECR so you can push:

```bash
aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin <ACCOUNT_ID>.dkr.ecr.us-east-1.amazonaws.com
```

**🔧 Verify this before continuing:** `docker login` returns `Login Succeeded`, and both repositories appear in the AWS Console → ECR → Repositories (empty is expected).

---

## Step 2 — Build the CPU and CUDA images (Docker only)

Builds happen inside Docker. The images use digest-pinned base images (`continuumio/miniconda3:24.9.2-0@sha256:...`) and install dependencies only from committed lock files. No model weights, no `private.txt`, and no `.cache/` are copied into the image — `.dockerignore` excludes them.

From the repository root:

```bash
# Build the CPU flavor (used by Compose services api/tests/dev)
docker compose build api tests dev

# Build the CUDA flavor
docker build -f Dockerfile.cuda -t local-llm-api-cuda:build .
```

Compose builds images named `local-llm-api`, `local-llm-tests`, and `local-llm-dev`. Confirm what you have:

```bash
docker images
```

**🔧 Verify this before continuing:** `docker images` lists `local-llm-api` (and `local-llm-api-cuda`) with tag `build` or `<none>`; no errors. If the names differ in your environment, use the names shown by `docker images` in the next step.

---

## Step 3 — Push images to your registry and record their digests

Tag each image with your ECR URI, push it, then capture its immutable digest (`sha256:...`). A digest is a content fingerprint: the same digest always means the exact same image bytes. This project promotes images by digest only — never by a mutable tag such as `latest`.

```bash
REGISTRY=<ACCOUNT_ID>.dkr.ecr.us-east-1.amazonaws.com

docker tag local-llm-api:build          "$REGISTRY/local-llm-api:build"
docker tag local-llm-api-cuda:build     "$REGISTRY/local-llm-api-cuda:build"

docker push "$REGISTRY/local-llm-api:build"
docker push "$REGISTRY/local-llm-api-cuda:build"
```

Capture the promoted digests:

```bash
docker inspect --format='{{index .RepoDigests 0}}' "$REGISTRY/local-llm-api:build"
docker inspect --format='{{index .RepoDigests 0}}' "$REGISTRY/local-llm-api-cuda:build"
```

Each prints something like:

```
<ACCOUNT_ID>.dkr.ecr.us-east-1.amazonaws.com/local-llm-api@sha256:abcdef...
```

Record the part after `@sha256:` for both flavors — you will paste them into `deploy/image-digests.yaml`, Helm values, and Terraform variables in the next steps.

Now replace the placeholder digest-shaped values in `deploy/image-digests.yaml` with your real, signed digests. In this repository those placeholders are meant to be replaced by platform CI only after the cosign/syft/grype gates pass; for a self-deploy you are performing that replacement yourself, and you should treat the file as non-secret but do not commit it with placeholder values left unchanged for a real deployment.

Also supply the same digests to Terraform (Step 5) via `cpu_image_digest` / `cuda_image_digest`, or set `image_flavor: cuda` if you want the CUDA image.

**🔧 Verify this before continuing:**

```bash
aws ecr list-images --repository-name local-llm-api --region us-east-1
aws ecr list-images --repository-name local-llm-api-cuda --region us-east-1
```

Both repositories list at least one image with a `sha256:...` digest, and you have copied both digests somewhere safe.

---

## Step 4 — Review what the Terraform module will build

Before running Terraform, understand what `terraform/aws/` provisions (all declared in `terraform/aws/variables.tf` and the module files):

- A VPC (`10.20.0.0/16`) across two availability zones.
- An EKS cluster (`local-llm-phase2` by default) with a private endpoint.
- A CPU node group (`m7i.large`, desired 1 node by default).
- A GPU node group (`g5.xlarge`, desired 0 by default) — used only when you explicitly choose the CUDA image flavor. GPU node groups are tainted and there is **no silent CUDA-to-CPU fallback**: requesting CUDA without GPU nodes fails closed.
- An S3 bucket for optional object-storage model sync (default name `local-llm-phase2-weights-change-me` — you must change it because S3 bucket names are globally unique).
- IAM roles: IRSA (IAM Roles for Service Accounts) so the workload can read from S3, plus the gateway/service-account references used by Helm.
- The Helm Gateway release values and the NetworkPolicy that denies direct pod access (only the gateway namespace may reach port 8000).

Defaults you will likely override in a `terraform.tfvars` file: `region`, `cluster_name`, `weights_bucket_name`, `gateway_hostname`, `cpu_image_digest`, `cuda_image_digest`, `image_flavor`.

**🔧 Verify this before continuing:** read `terraform/aws/variables.tf` (it is short) and decide your `image_flavor` (`cpu` or `cuda`) and your unique `weights_bucket_name`. Do not create the file yet.

---

## Step 5 — Provision the AWS infrastructure with Terraform

Run these in order from the repository root. Steps marked 🔒 are platform gates.

### 5.1 Initialize Terraform

```bash
terraform -chdir=terraform/aws init
```

This downloads the pinned providers and modules. It does not create any AWS resources.

### 5.2 Validate the configuration

```bash
terraform -chdir=terraform/aws validate
```

This checks that the Terraform code is internally consistent. It does not need AWS credentials.

### 5.3 Create your variable values file

Create `terraform/aws/terraform.tfvars` (do not commit it — it contains your registry and hostname choices):

```hcl
region              = "us-east-1"
cluster_name        = "local-llm-phase2"
gateway_hostname    = "local-llm.example.com"   # replace with your hostname
weights_bucket_name = "local-llm-phase2-weights-<your-initials>"  # must be globally unique
image_flavor        = "cpu"   # or "cuda"

cpu_image_digest  = "<ACCOUNT_ID>.dkr.ecr.us-east-1.amazonaws.com/local-llm-api@sha256:<DIGEST>"
cuda_image_digest = "<ACCOUNT_ID>.dkr.ecr.us-east-1.amazonaws.com/local-llm-api-cuda@sha256:<DIGEST>"
```

Replace `<DIGEST>` with the values captured in Step 3.

### 5.4 Plan 🔒 platform gate

```bash
terraform -chdir=terraform/aws plan -out=tfplan
```

This requires AWS credentials (`aws configure` done in Step 0) and shows what Terraform will create. It does not change anything yet. **This is a platform gate: it is not claimed verified locally.**

### 5.5 Apply 🔒 platform gate

```bash
terraform -chdir=terraform/aws apply "tfplan"
```

This creates the EKS cluster, node groups, S3 bucket, IAM roles, and related resources. It takes several minutes (EKS cluster creation is the slow part).

### 5.6 Configure kubectl to talk to the new cluster

```bash
aws eks update-kubeconfig --region us-east-1 --name local-llm-phase2
```

**🔧 Verify this before continuing:**

```bash
kubectl get nodes
```

You should see at least one CPU node in `Ready` status (and no GPU nodes unless you set `image_flavor: cuda` and a non-zero GPU desired size). If `kubectl` cannot connect, the cluster is still being created — wait and retry.

---

## Step 6 — Create the Kubernetes secrets the application needs

The application itself stores no secrets. Kubernetes Secrets hold them, and Helm/deployment manifests reference them by name. Create the secrets **before** installing Helm.

Create the namespaces first:

```bash
kubectl create namespace local-llm
kubectl create namespace local-llm-gateway
```

### 6.1 TLS certificate secret (gateway namespace)

The gateway terminates HTTPS. You need a certificate/key pair for `gateway_hostname`.

- If you already have a domain, get a certificate from a certificate authority (for example, Let's Encrypt).
- For learning only, you can generate a self-signed certificate (browsers/clients will warn about it; use `curl -k`).

```bash
kubectl create secret generic local-llm-tls \
  --namespace local-llm-gateway \
  --from-file=tls.crt=./path/to/your/tls.crt \
  --from-file=tls.key=./path/to/your/tls.key
```

### 6.2 Gateway API-key secret (application namespace)

The gateway validates every public request with an API key. Generate one long random value:

```bash
API_KEY=$(openssl rand -hex 32)
kubectl create secret generic local-llm-api-key \
  --namespace local-llm \
  --from-literal=key="$API_KEY"
```

Save `$API_KEY` somewhere safe (a password manager). You will send it as the `X-API-Key` header on every public request.

### 6.3 HF_TOKEN secret (application namespace, optional)

Only needed if you want authenticated Hugging Face downloads (faster, rate-limit-favored). Public models download without it.

```bash
kubectl create secret generic local-llm-hf \
  --namespace local-llm \
  --from-literal=token="<YOUR_HF_TOKEN>"
```

Skip this if you do not have one — public GGUF models work without it.

### 6.4 Object-storage credentials (application namespace, optional)

Only needed if you enable the optional object-storage model sync (`modelSupply.syncEnabled: true`). Skip otherwise.

```bash
kubectl create secret generic model-supply-credentials \
  --namespace local-llm \
  --from-literal=access_key_id="<YOUR_ACCESS_KEY>" \
  --from-literal=secret_access_key="<YOUR_SECRET_KEY>" \
  --from-literal=session_token=""   # optional; omit if you do not use session tokens
```

**🔧 Verify this before continuing:**

```bash
kubectl get secrets --namespace local-llm
kubectl get secrets --namespace local-llm-gateway
```

You should see the secret **names**. Never run `kubectl get secret <name> -o yaml` and paste the output anywhere — secret values are base64-encoded, not encrypted, and must not be shared or committed.

---

## Step 7 — Deploy the application to EKS with Helm

First, render-check the chart locally without a cluster (safe, client-side):

```bash
helm lint helm/local-llm

helm template local-llm helm/local-llm \
  --set gateway.enabled=true \
  --set gateway.hostname=local-llm.example.com \
  --set image.flavor=cpu \
  --set image.cpuDigest="<ACCOUNT_ID>.dkr.ecr.us-east-1.amazonaws.com/local-llm-api@sha256:<CPU_DIGEST>" \
  --set image.cudaDigest="<ACCOUNT_ID>.dkr.ecr.us-east-1.amazonaws.com/local-llm-api-cuda@sha256:<CUDA_DIGEST>"
```

Review the output. It should show a `Gateway`, `APIKeyPolicy`, `HTTPRoute` resources, a `Deployment`, a `Service`, and a `NetworkPolicy`.

Now install (this needs the running EKS cluster — 🔒 platform gate):

```bash
helm install local-llm helm/local-llm \
  --namespace local-llm --create-namespace \
  --set gateway.enabled=true \
  --set gateway.hostname=local-llm.example.com \
  --set gateway.certificateSecretRef=local-llm-tls \
  --set gateway.apiKeySecretRef=local-llm-api-key \
  --set gateway.apiKeyHeader=X-API-Key \
  --set image.flavor=cpu \
  --set image.cpuDigest="<ACCOUNT_ID>.dkr.ecr.us-east-1.amazonaws.com/local-llm-api@sha256:<CPU_DIGEST>" \
  --set image.cudaDigest="<ACCOUNT_ID>.dkr.ecr.us-east-1.amazonaws.com/local-llm-api-cuda@sha256:<CUDA_DIGEST>"
```

### What this Helm release enforces (read before using the app)

- **Digest-pinned images only.** `values.yaml` declares `cpuDigest` and `cudaDigest` (digest references, no mutable tags). Helm, Terraform, and Compose metadata all reference the same digest for the selected flavor.
- **Gateway API-key auth.** Public traffic enters through a Gateway that terminates TLS and runs an `APIKeyPolicy`. Missing or invalid key → `401`. The API key is **never forwarded** to the application (`forwardKeyValue: false`); the application itself has no auth code.
- **TLS 1.2+ and HTTP→HTTPS.** The Gateway listener declares `min-tls-version: "1.2"` and an HTTP route redirects port 80 to HTTPS with a `301`.
- **Public paths are restricted.** Only `Exact /health` and `PathPrefix /v1/models/` are exposed publicly. `/v1/models` (the model registry listing) and `/admin/*` (runtime add/unload/remove) are **not** public.
- **Direct pod access is denied.** A `NetworkPolicy` allows ingress to port 8000 only from the gateway namespace (`local-llm-gateway`); everything else is denied.
- **Hardened pods.** `runAsNonRoot: true`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, all capabilities dropped, `RuntimeDefault` seccomp. Writable mounts are limited to `models`, `.cache/responses`, and `/tmp`.
- **Secrets by reference only.** `HF_TOKEN` comes from `local-llm-hf`, the API key from `local-llm-api-key`, object-store credentials from `model-supply-credentials`, and TLS material from `local-llm-tls`. No secret value lives in `local_llm.yaml`, an image layer, a CLI argument, a manifest, or application logs.

**🔧 Verify this before continuing:**

```bash
helm list --namespace local-llm
kubectl get pods --namespace local-llm
kubectl get svc --namespace local-llm
kubectl get gateway,httproute --namespace local-llm
kubectl get networkpolicy --namespace local-llm
```

The pod should become `Running`; the service is `ClusterIP` type (internal only).

---

## Step 8 — Verify the deployment reached the cluster

Use your gateway hostname and the API key from Step 6.2.

### 8.1 Health check (public path)

```bash
curl -k https://local-llm.example.com/health \
  -H "X-API-Key: $API_KEY"
```

Expect HTTP `200` and `{"status":"ok"}`. (`-k` allows a self-signed certificate; omit it with a real CA-issued certificate.)

### 8.2 Public path restrictions

```bash
# With key — expected 200 (public path)
curl -k https://local-llm.example.com/health -H "X-API-Key: $API_KEY"

# Without key — expected 401 (live gateway enforcement; platform gate)
curl -k https://local-llm.example.com/health

# /v1/models is not publicly exposed — expected 404/403 through the gateway
curl -k https://local-llm.example.com/v1/models -H "X-API-Key: $API_KEY"
```

The missing-key `401`, TLS, redirect, and path-restriction behaviors are declared in the committed chart (`helm/local-llm/templates/gateway.yaml`) and were statically reviewed, but **live enforcement requires a cluster with a Gateway API controller implementing the `APIKeyPolicy` extension — a platform gate, not claimed verified locally.**

### 8.3 Chat (per-alias public path)

Pick an alias configured in `local_llm.yaml` (for example `qwen25-coder-05b`):

```bash
curl -k https://local-llm.example.com/v1/models/qwen25-coder-05b/chat/completions \
  -H "X-API-Key: $API_KEY" \
  -H "Content-Type: application/json" \
  -d '{"messages":[{"role":"user","content":"what is your name, respond using minimal tokens?"}],"stream":false}'
```

Expect HTTP `200` with an OpenAI-compatible chat completion. First call on a cold pod may take longer while the GGUF loads.

**🔧 Verify this before continuing:** all of the following are true:
- `kubectl get pods --namespace local-llm` shows the application pod `Running`.
- `curl /health` with the API key returns `200` `{"status":"ok"}`.
- `curl /health` without the API key returns `401` (if your gateway controller enforces `APIKeyPolicy`; otherwise treat this as unverified).
- `/v1/models` is not reachable publicly.

If anything fails, check `kubectl logs --namespace local-llm deploy/local-llm` and `kubectl describe pods --namespace local-llm`.

---

## Step 9 — What remains unverified (platform gates — not done)

The following are explicitly **not** verified by this document or by the repository's Docker gates. They require live AWS credentials and a target cluster:

| Item | Why it is a platform gate |
|------|---------------------------|
| `terraform plan` and repeated-plan idempotency | Needs AWS credentials; an empty repeated plan confirms no drift |
| `terraform apply` creating EKS/node groups/S3/IAM | Creates real billable resources |
| Gateway `401` on missing/invalid API key (live) | Needs a cluster with a Gateway API controller implementing `APIKeyPolicy` |
| TLS 1.2+ and HTTP→HTTPS redirect (live) | Needs a real certificate and DNS pointing at the gateway |
| Public-path restrictions (`/health` + per-alias chat only, live) | Live gateway behavior |
| Direct-pod denial by NetworkPolicy (live) | Live cluster enforcement |
| cosign signature verification | Image signing tooling and signed images required |
| syft SBOM archiving | Requires syft and an SBOM storage location |
| grype vulnerability scan | Requires grype and a pass/fail policy |

Mark all of these as **platform gates: not done** in your own tracking until you run them against live AWS.

---

## Open assumptions — not closed by this document

The following assumptions remain **open** and are deliberately not closed by this guide:

- `ASSUMPTION-17` — loopback-only exposure, token hygiene, cache-retention guidance, and Docker-only execution as mitigations for a trusted single-user host.
- `ASSUMPTION-18` — per-instance residency/cache means a later request may land on a different pod and cold-load or miss cache.
- `ASSUMPTION-19` — object-storage-supplied weights are immutable after first sync; cache fingerprint stays `size:mtime_ns`.
- `ASSUMPTION-21` — rate limiting and abuse controls are deferred; a valid API key can still exhaust the lifecycle lock or trigger download abuse.
- `ASSUMPTION-23` — Apple Metal is documentation-only; no Docker/CI verification claim.
- `ASSUMPTION-24` — documentation-correctness assumption (open per `docs/requirements.md`).

No local authentication, rate limiting, non-root Compose, or cache encryption is added or implied by this document, consistent with the repository's non-negotiable invariants.

---

## Cost and cleanup reminder

EKS clusters, EC2 node groups, ECR storage, and S3 buckets cost money while they exist. When you are done learning:

```bash
helm uninstall local-llm --namespace local-llm
terraform -chdir=terraform/aws destroy   # 🔒 platform gate; removes AWS resources
```

Review the AWS Console billing dashboard before and after.
