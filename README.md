# QR Code Generator: CI/CD on AWS with GitHub Actions and Terraform

[![Terraform-CI](https://github.com/Lavale1012/devops-qr-code-proj/actions/workflows/terraform-ci.yml/badge.svg?branch=main)](https://github.com/Lavale1012/devops-qr-code-proj/actions/workflows/terraform-ci.yml)
[![Python application](https://github.com/Lavale1012/devops-qr-code-proj/actions/workflows/api-ci.yml/badge.svg?branch=main)](https://github.com/Lavale1012/devops-qr-code-proj/actions/workflows/api-ci.yml)

A small web app that turns URLs into QR codes, used as the workload for a DevOps pipeline. Every pull request is linted, validated and planned against AWS, **with no AWS keys stored in GitHub**.

## Highlights

- **Keyless AWS access:** GitHub Actions signs in through OIDC and gets short-lived credentials.
- **Limited CI permissions:** the pipeline's AWS role is read-only, apart from the Terraform state lock.
- **Infrastructure as code:** Terraform defines the network, Kubernetes cluster, image registry, storage and IAM roles.
- **Protected `main`:** changes need a pull request and a passing status check. Force pushes are blocked.

**Tech stack:** GitHub Actions · Terraform · TFLint · AWS (EKS, ECR, S3, IAM, VPC) · Kubernetes · Docker · Python/FastAPI · Next.js

## The pipeline

Two workflows run on every pull request to `main`, and again after each merge.

```mermaid
flowchart LR
    PR[Pull request] --> F[Format]
    PR --> L[Lint]
    PR --> V[Validate]
    F --> P[Plan]
    L --> P
    V --> P
    P <-->|OIDC, read-only role| AWS[(AWS)]
    PR --> PL[flake8] --> PT[pytest]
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

- **flake8** fails the build on syntax errors and undefined names, and reports style and complexity issues.
- **pytest** runs the API tests.

## Design decisions

| Decision | Why |
| --- | --- |
| OIDC instead of access keys | There is no long-lived secret to leak or rotate. Only workflows in this repository can use the role. |
| Read-only role for `plan` | A pull request can preview infrastructure changes but cannot make them. |
| Remote state in S3 | State is versioned, encrypted and locked, so runs cannot overwrite each other. |
| Separate [`bootstrap`](infra/bootstrap) stack | The state bucket and CI role survive when the main stack is destroyed. |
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
| [`.github/workflows`](.github/workflows) | CI pipelines |
| [`infra`](infra) | Terraform for AWS |
| [`infra/bootstrap`](infra/bootstrap) | One-time setup: state bucket and CI role |
| [`k8s`](k8s) | Kubernetes manifests for the API |
| [`api`](api), [`front-end-nextjs`](front-end-nextjs) | Application code and Dockerfiles |
| [`scripts/destroy.sh`](scripts/destroy.sh) | Ordered AWS teardown with a `--dry-run` mode |

## Status and next steps

Continuous integration is in place. Deployment is still manual, and automating it is the next milestone.

- [x] Format, lint, validate and plan jobs for Terraform
- [x] Keyless AWS authentication from GitHub Actions
- [ ] Get the API test suite passing in CI
- [ ] Build the API image and push it to ECR
- [ ] Apply Terraform after merge, with manual approval
- [ ] Deploy to EKS automatically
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
