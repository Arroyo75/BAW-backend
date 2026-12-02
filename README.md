# BAW-backend (archived)

> **This repository is archived. Development continues in the monorepo [Arroyo75/BAW](https://github.com/Arroyo75/BAW)** (`backend/` and `frontend/` in one repository, one CI pipeline).
> The history of this repository is kept here unchanged. The last release published from here is `v1.4.0`.

University project: a platform for dog shows and competitions. Backend in a microservice architecture, built with a focus on security (OWASP Top 10 2025) and later deployed to Kubernetes.

## Architecture

| Component | Role |
|---|---|
| `user-service` | registration, login, users and roles (USER, JUDGE, ADMIN), issues RS256 JWTs, JWKS endpoint |
| `dog-service` | dogs CRUD, pagination and filtering, images from the Dog CEO API |
| `rating-service` | ratings from judges and average score per dog |
| `api-gateway` | Spring Cloud Gateway: single entry point, JWT validation, Redis rate limiting, CORS |
| PostgreSQL | separate database and least-privilege user per service, audit log triggers |
| Redis | access token blacklist and rate limiter state |

Stack: Java 21, Spring Boot 4, Spring Security (OAuth2 Resource Server), Maven, Docker.

## Application security (summary)

- Asymmetric RS256 signing, public key published via JWKS, every service validates tokens on its own (defense in depth).
- 15-minute access tokens, refresh tokens in HttpOnly cookies with family rotation and theft detection, hashed in the database.
- Access token blacklist in Redis after logout, checked by the gateway and by the services.
- RBAC with `@PreAuthorize`, user id always taken from the token, never from the request body.
- Input validation, parameterised queries, centralised exception handling, structured security logs.
- Hardened containers: non-root user, read-only filesystem, dropped capabilities.

## Cloud deployment (state in this repository)

- Helm chart `charts/baw`, deployed by Argo CD (GitOps) with automatic sync.
- Local cluster on kind (`cluster/`, reproducible with `bootstrap.sh`) with Cilium as CNI and kube-proxy replacement; Gateway API in place of the retired ingress-nginx.
- Network policies actually enforced: default deny, DNS through the Cilium proxy, internet egress of dog-service limited to `dog.ceo`, verified with Hubble.
- Secrets in HashiCorp Vault, synchronised to the cluster by External Secrets Operator.
- TLS from cert-manager, startup/liveness/readiness probes, resource limits, HPA.
- CI (GitHub Actions): build and tests, Gitleaks over full history, OWASP Dependency Check, Trivy, CycloneDX SBOM, semantic-release, image push to ghcr.io, automatic tag update in the Helm values; actions pinned to commit SHA, read-only token by default, Dependabot.
- Monitoring: Prometheus and Grafana (kube-prometheus-stack), ServiceMonitor for all services.

## What changed after the move to the monorepo

- Backend and frontend in one repository: one pipeline that builds, scans and publishes all 5 images (frontend included) with one shared version.
- Frontend image pulled from ghcr.io by the cluster instead of a locally loaded image.
- OWASP scan moved to a separate workflow, daily and on dependency changes; Maven and Docker layer caching in CI; weekly cleanup of old images in ghcr.io.

Further work (Vault in production mode, RBAC, image signing, admission policies, runtime monitoring) continues in [Arroyo75/BAW](https://github.com/Arroyo75/BAW).
