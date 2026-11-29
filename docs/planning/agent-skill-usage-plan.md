# Agent skill usage plan (Terraform, cloud, Kubernetes)

## Purpose

Map the newly added skills (`terraform`, `aws-infrastructure`, `azure-infrastructure`, `gcp-infrastructure`, `kubernetes`) to the agents in `.opencode/agents/`, with a recommendation for which agents should be allowed to load them and why. This is a plan only; no agent permission files are changed by this document.

## Skills added

- `terraform` — HCL authoring, modules, state, security, testing, delivery.
- `aws-infrastructure` — AWS accounts/IAM, networking, compute/data, security, ops.
- `azure-infrastructure` — Azure MGs/Entra, networking, compute/data, security, ops.
- `gcp-infrastructure` — GCP orgs/projects, IAM, networking, compute/data, security, ops.
- `kubernetes` — cluster topology (managed vs self-managed), workloads, networking, storage, security, ops.

## Agent review summary

| Agent | Current relevant skills | Fit for new infra skills |
| --- | --- | --- |
| acceptance-reviewer | acceptance-reviewer, testing-quality, documentation-evidence, local-llm-api | Medium: needs infra criteria knowledge when reviewing infra deliverables |
| data-engineer | data-engineer, data-ingestion, postgresql-engineering, python-engineering, service-architecture, api-contract-engineering, distributed-systems, python-packaging, conda-packaging, container-packaging | Low: pipelines rarely provision cloud infra directly |
| database-architect | database-architect, postgresql-engineering | Low: DB-focused; cloud DB specifics already in cloud skills |
| delivery-manager | delivery-manager, documentation-evidence | Low: planning only; no implementation |
| developer | many app/domain skills + container-packaging | High: implements IaC and infra code |
| documentation | documentation, documentation-evidence, local-llm-api | Medium: documents infra interfaces/runbooks |
| engineering-reviewer | engineering-reviewer + many domain skills | High: reviews IaC and infra changes |
| explore | explore only | None |
| product-lead | product-lead, documentation-evidence | None |
| quality-engineer | quality-engineer, testing-quality + many domain skills | High: tests infra modules and clusters |
| security-engineer | security-engineer, security + many domain skills | High: threat review of infra |
| tech-lead | tech-lead, architecture-engineering, service-architecture, api-contract-engineering, local-llm-api, distributed-systems, independent-frontend | High: infra architecture decisions |
| ui-ux-designer | ui-ux-designer, ux-accessibility, ui-mockup-design + frontend skills | None |

## Recommended skill grants

### High priority (implement/review/test/secure/design infra)

- `developer`
  - Add: `terraform`, `aws-infrastructure`, `azure-infrastructure`, `gcp-infrastructure`, `kubernetes`
  - Rationale: implements Terraform modules, cloud resources, and Kubernetes manifests; needs provider-specific and cluster guidance.
- `engineering-reviewer`
  - Add: `terraform`, `aws-infrastructure`, `azure-infrastructure`, `gcp-infrastructure`, `kubernetes`
  - Rationale: reviews IaC and infra changes for correctness, security, and boundary violations.
- `quality-engineer`
  - Add: `terraform`, `kubernetes`, and the relevant cloud skill(s) for the target environment
  - Rationale: authors/runs Terratest, `terraform test`, Helm/Kubernetes tests, and smoke checks.
- `security-engineer`
  - Add: `terraform`, `aws-infrastructure`, `azure-infrastructure`, `gcp-infrastructure`, `kubernetes`
  - Rationale: assesses reachable threats in IaC, cloud baselines, and cluster security.
- `tech-lead`
  - Add: `terraform`, `aws-infrastructure`, `azure-infrastructure`, `gcp-infrastructure`, `kubernetes`
  - Rationale: owns infra architecture, module boundaries, and environment strategy.

### Medium priority (criteria/docs/acceptance)

- `acceptance-reviewer`
  - Add: `terraform`, `kubernetes`, and the relevant cloud skill(s) when reviewing infra deliverables
  - Rationale: needs to interpret infra acceptance criteria and evidence (plan output, cluster state).
- `documentation`
  - Add: `terraform`, and the relevant cloud/Kubernetes skill(s) for documented interfaces/runbooks
  - Rationale: documents verified infra contracts, operations, and runbooks.

### Low/no priority

- `data-engineer`, `database-architect`, `delivery-manager`, `explore`, `product-lead`, `ui-ux-designer`
  - No new infra skill grants recommended by default. Grant only if a specific task boundary requires IaC or cluster work; prefer delegating infra changes to `developer`/`tech-lead`.

## Permission edit notes

- Agents with `skill, resource: "*", effect: deny` followed by explicit allows (developer, engineering-reviewer, quality-engineer, security-engineer, acceptance-reviewer, documentation) require explicit allow entries for each new skill.
- Agents with broader allow patterns (tech-lead allows specific skills only) also require explicit entries.
- Keep grants minimal and task-scoped where possible; prefer adding only the cloud provider(s) actually in use rather than all three.
- When an agent reviews or implements a single provider, grant only that provider skill plus `terraform`/`kubernetes` as needed.

## Suggested rollout

1. Add infra skill grants to `tech-lead` and `developer` first (design + implementation).
2. Add to `engineering-reviewer` and `security-engineer` for review coverage.
3. Add `quality-engineer` grants for test authoring.
4. Add `acceptance-reviewer` and `documentation` grants on demand for infra deliverables.
5. Re-evaluate after first infra-focused task; remove unused grants.