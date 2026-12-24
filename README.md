# Brains and hands on Azure

A GitHub Copilot SDK agent runs as a pod on AKS, uses a model deployed on Microsoft Foundry, and executes every tool call inside an isolated Azure Container Apps (ACA) sandbox that belongs to the session. It authenticates with Microsoft Entra workload identity and uses no API keys.

![Architecture diagram](images/architecture-diagram.png)

## How it works

| Part | What it is |
| --- | --- |
| Brain | A short-lived Kubernetes Job running the GitHub Copilot SDK with custom tools only (`sandbox_exec`, `sandbox_read_file`, `sandbox_write_file`). The model is reached through the Foundry `/openai/v1/` endpoint (bring your own key mode, Responses wire API) with an Entra bearer token instead of an API key. |
| Hands | ACA sandboxes created per session. Each starts with a deny-all egress policy; a narrow install-phase policy is applied only while dependencies are fetched, then the sandbox is locked down again before the agent runs any code. The sandbox never sees the model token or the cluster identity. |
| Controller | A Deployment on AKS that owns the warm pool of pre-booted sandboxes and the session registry. The brain claims a sandbox from it. |
| Infrastructure | Terraform for AKS (Cilium), the sandbox group, a user-assigned managed identity with federated credentials, and optionally the Foundry account and the `gpt-6-luna` deployment. |

On AKS, Cilium network policies restrict the brain to DNS, the controller, and an FQDN allow-list: the model endpoint, the sandbox data plane, Microsoft Entra ID (workload identity token exchange) and GitHub.

## Prerequisites

- An Azure subscription with quota for the model in `infra/terraform.tfvars` and access to the ACA sandbox preview.
- Azure CLI (`az`), Terraform, `kubectl`, `kubelogin`, Docker, and Node.js 24.
- An Entra group or user object id to be AKS cluster admin.

## Quick start

```bash
npm install

# 1. Provision infrastructure
cp infra/terraform.tfvars.example infra/terraform.tfvars   # fill in subscription_id, prefix, admin_group_object_ids
az login
terraform -chdir=infra init
terraform -chdir=infra apply

# 2. Configure and deploy
npm run lab -- sync          # merge Terraform outputs into config.local.json
npm run lab -- access        # grant yourself the sandbox group data role
npm run lab -- connect       # kubectl credentials for the cluster
npm run lab -- build         # build and push the brain/controller image
npm run lab -- build-hands   # build and push the sandbox image
npm run lab -- deploy        # namespace, policies, config, controller
npm run lab -- logs          # controller logs: wait for the warm pool to fill

# 3. Run the agent
npm run lab -- run
```

Terraform creates the Foundry account (Entra auth only, API keys disabled), deploys `gpt-6-luna`, and grants the brain's identity the *Cognitive Services OpenAI User* role. To use an existing account, set `create_foundry = false` and supply `openai_resource_id`, `openai_endpoint` and `openai_deployment` in `terraform.tfvars`.

## Lab commands

`npm run lab -- COMMAND`

| Command | Purpose |
| --- | --- |
| `sync` | Merge Terraform outputs into `config.local.json` and create the claim token |
| `access` | Grant the signed-in user the sandbox group data role |
| `connect` | Get AKS credentials and configure `kubelogin` |
| `build` / `build-hands` | Build and push the brain/controller image, or the sandbox image |
| `deploy` | Apply namespace, service account, config, network policies and the controller |
| `run [--task T]` | Run one brain Job (clone, claim a sandbox, Copilot refactor) and stream its logs |
| `logs [app]` | Controller logs (default) or the latest brain pod |
| `session --id ID "CMD"` | Run a command in a session's sandbox. The same id reuses the same sandbox |
| `end --id ID` | End a session and delete its sandbox |
| `sessions` | Show the warm pool and the sessions known to the controller |
| `sandboxes`, `disks` | List sandboxes or sandbox disk images (`--delete-all` removes them) |
| `down` | Remove the controller, jobs, policies and sandboxes (infrastructure is kept) |

## Development

```bash
npm test         # unit tests
npm run check    # type check
npm run build    # compile to dist/
```

Changes under `src/` reach the cluster only after `npm run lab -- build`; controller or config changes also need `npm run lab -- deploy`.

## Repository layout

| Path | Contents |
| --- | --- |
| `src/brain` | Copilot SDK agent loop and sandbox tools |
| `src/controller` | Warm pool, session registry and HTTP API |
| `src/common` | Shared config, sandbox client and logging |
| `scripts/` | The `lab` CLI and the Kubernetes manifest renderer |
| `infra/` | Terraform: AKS, sandbox group, identity, Foundry |
| `k8s/` | Namespace manifest |
| `policies/` | Sandbox egress policies |
| `sandbox/` | Sandbox image and analyzer scripts |
| `tests/` | Unit tests |

## Cleanup

```bash
npm run lab -- down
terraform -chdir=infra destroy
```

## Notes

- The sandbox SDK (`@azure/containerapps-sandbox`) is a preview package and may change.
- `config.local.json` holds a claim token and is git-ignored. Never commit it.
