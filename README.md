# QR Code Generator: CI/CD on AWS with GitHub Actions and Terraform

[![Terraform-CI](https://github.com/Lavale1012/devops-qr-code-proj/actions/workflows/terraform-ci.yml/badge.svg?branch=main)](https://github.com/Lavale1012/devops-qr-code-proj/actions/workflows/terraform-ci.yml)
[![API-CI](https://github.com/Lavale1012/devops-qr-code-proj/actions/workflows/api-ci.yml/badge.svg?branch=main)](https://github.com/Lavale1012/devops-qr-code-proj/actions/workflows/api-ci.yml)
[![Frontend-CI](https://github.com/Lavale1012/devops-qr-code-proj/actions/workflows/frontend-ci.yml/badge.svg?branch=main)](https://github.com/Lavale1012/devops-qr-code-proj/actions/workflows/frontend-ci.yml)

A small web app that turns URLs into QR codes, used as the workload for a DevOps pipeline. Every pull request is linted, validated and planned against AWS, **with no AWS keys stored in GitHub**.

## Highlights

- **Keyless AWS access:** GitHub Actions signs in through OIDC and gets short-lived credentials.
- **Limited CI permissions:** pull requests get a read-only AWS role, apart from the Terraform state lock. A separate deploy role can only change the website's files.
- **Approved deployments:** the front end goes live after a merge to `main` and a manual approval.
- **Infrastructure as code:** Terraform defines the network, Kubernetes cluster, image registry, storage and IAM roles.
- **Protected `main`:** changes need a pull request and a passing status check. Force pushes are blocked.

**Tech stack:** GitHub Actions · Terraform · TFLint · AWS (EKS, ECR, S3, IAM, VPC) · Kubernetes · Docker · Python/FastAPI · Next.js

## The pipeline

Three workflows run on every pull request to `main`, and again after each merge. After a merge, the front-end workflow also deploys.

```mermaid
flowchart LR
    PR[Pull request] --> F[Format]
    PR --> L[Lint]
    PR --> V[Validate]
    F --> P[Plan]
    L --> P
    V --> P
    P <-->|OIDC, read-only role| AWS[(AWS)]
    PR --> AL[API: Ruff, pytest] --> AD[API: Docker build]
    PR --> FC[Front end: ESLint, build, Docker]
    FC -->|main only| PF[Preflight] --> AP{Approval} --> D[Deploy to S3]
```

### Infrastructure: [`terraform-ci.yml`](.github/workflows/terraform-ci.yml)

| Job | What it does | What it catches |
| --- | --- | --- |
| `format` | `terraform fmt -check` | Inconsistent formatting |
| `lint` | TFLint | Suspicious or unused code |
| `validate` | `terraform validate` | Broken configuration, without needing AWS access |
| `plan` | `terraform plan` against the remote state | Unexpected changes to real infrastructure |

The first three jobs run in parallel. `plan` starts only if all three pass, so code that fails a basic check never reaches AWS.

### API: [`api-ci.yml`](.github/workflows/api-ci.yml)

- **Ruff** catches syntax errors, undefined names and unused code.
- **pytest** runs the API tests with the S3 upload replaced, so they need no AWS access.
- **Docker** builds the image, starts it and checks `/health`.

### Front end: [`frontend-ci.yml`](.github/workflows/frontend-ci.yml)

| Job | Runs on | What it does |
| --- | --- | --- |
| `frontend-lint` | Every change | ESLint with the Next.js rules |
| `frontend-build` | Every change | Builds the static site |
| `frontend-docker` | Every change | Builds the image, starts it and checks the page loads |
| `preflight` | `main` only | Checks that the website bucket exists and the API is healthy |
| `deploy` | `main` only, after approval | Builds with the live API address, uploads to S3 and checks the site |

If the infrastructure is down, `preflight` leaves a notice and the deployment is skipped. To deploy once it is back, open **Actions → Frontend-CI → Run workflow**.

## Design decisions

| Decision | Why |
| --- | --- |
| OIDC instead of access keys | There is no long-lived secret to leak or rotate. Only workflows in this repository can use the role. |
| Read-only role for `plan` | A pull request can preview infrastructure changes but cannot make them. |
| Deploy role tied to the `production` environment | Only an approved job can change the live site, and it can touch nothing else. |
| Remote state in S3 | State is versioned, encrypted and locked, so runs cannot overwrite each other. |
| Separate [`bootstrap`](infra/bootstrap) stack | The state bucket and CI roles survive when the main stack is destroyed. |
| IAM role for the API pods | Pods upload QR codes without access keys, and can write only to the QR code folder. |

## Architecture

```mermaid
flowchart LR
    U[Browser] --> FE[Next.js site on S3]
    U --> ALB[Load balancer] --> API[FastAPI on EKS, 2 replicas]
    API --> QR[(S3: QR codes)]
    ECR[ECR image registry] --> API
```

| Path | Contents |
| --- | --- |
| [`.github/workflows`](.github/workflows) | CI and deployment pipelines |
| [`infra`](infra) | Terraform for AWS |
| [`infra/bootstrap`](infra/bootstrap) | One-time setup: state bucket and CI roles |
| [`k8s`](k8s) | Kubernetes manifests for the API |
| [`api`](api), [`front-end-nextjs`](front-end-nextjs) | Application code and Dockerfiles |
| [`scripts/destroy.sh`](scripts/destroy.sh) | Ordered AWS teardown with a `--dry-run` mode |

## Status and next steps

Continuous integration is in place, and the front end has a deployment pipeline. The API is still deployed by hand, and automating that is the next milestone.

- [x] Format, lint, validate and plan jobs for Terraform
- [x] Keyless AWS authentication from GitHub Actions
- [x] Lint, test and Docker checks for the API
- [x] Lint, build and Docker checks for the front end
- [x] Front-end deployment to S3, with manual approval
- [ ] Build the API image and push it to ECR
- [ ] Apply Terraform after merge, with manual approval
- [ ] Deploy the API to EKS automatically
- [ ] Add monitoring

## Run it yourself

**Run the infrastructure checks** (needs Terraform and TFLint, but no AWS account):

```bash
cd infra
terraform fmt -check -recursive
tflint --init && tflint
terraform init -backend=false && terraform validate
```

**Start the app** (needs Docker):

```bash
docker compose up --build --no-deps api frontend
```

The site runs at `http://localhost:3000` and the API health check at `http://localhost:8000/health`. Generating a QR code also needs S3-compatible storage, configured through the `api` environment variables in [`docker-compose.yml`](docker-compose.yml).

## Credits

The original application is by [Rishab Kumar](https://github.com/rishabkumar7/devops-qr-code), from the DevOps Capstone Project. The CI/CD pipeline, Terraform, Kubernetes manifests and container setup in this fork are by [Lavale1012](https://github.com/Lavale1012).

## License

[MIT](./LICENSE)
