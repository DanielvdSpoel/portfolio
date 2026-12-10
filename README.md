# danielvdspoel.com

Personal portfolio site. Vue 3 + TypeScript + Vite, served by nginx in a container, deployed to Kubernetes by Argo CD.

## Tech stack

- Vue 3 (Composition API, `<script setup>`)
- TypeScript (`vue-tsc`)
- Vite
- Tailwind CSS v4
- Vue Router, Vue I18n
- Heroicons

## Local development

```sh
npm install
npm run dev          # http://localhost:5173
```

Other scripts:

```sh
npm run type-check
npm run lint
npm run format
npm run build
npm run preview
```

Requires Node `^20.19.0 || >=22.12.0`.

## Container image

The `Dockerfile` builds a multi-stage image: `npm run build` in a Node stage, output served by nginx (config in `nginx.conf`) on port 8080.

To build locally:

```sh
docker build -t portfolio:local .
docker run --rm -p 8080:8080 portfolio:local
```

`docker-compose.yml` is also available for local use.

## Deployment

Argo CD deploys the site from `k8s/` on `main` (Application `portfolio` in
[upcloud-cluster](https://github.com/DanielvdSpoel/upcloud-cluster) `apps/portfolio/`,
DAN-126). Merging to `main` is the deploy:

1. GitHub Actions (`.github/workflows/deploy.yml`) lints, type-checks and builds, then
   pushes `ghcr.io/danielvdspoel/portfolio:sha-<commit>` (plus `latest` and `main-<short>`).
2. On `main` it commits that tag to `k8s/deployment.yaml`
   (`.github/scripts/bump-image-tag.sh`, message `deploy: portfolio sha-… [skip ci]`).
3. Argo CD sees the commit and rolls out the new image within a few minutes.

GitHub holds no cluster credentials. To roll back, revert the deploy commit (or set an
older `sha-…` tag in `k8s/deployment.yaml`) and merge. Changes to the manifests go through
git as well: Argo CD reverts manual `kubectl edit`s (selfHeal).

Kubernetes manifests live in `k8s/` (namespace `portfolio`):

| File | Purpose |
| --- | --- |
| `deployment.yaml` | App Deployment (rolling, zero-downtime); the image tag CI bumps |
| `hpa.yaml` | HorizontalPodAutoscaler, 3 to 10 replicas (it owns the replica count) |
| `service.yaml` | ClusterIP Service |
| `ingress.yaml` | Ingress (Traefik, four hostnames), TLS from cert-manager's `letsencrypt-dns01` issuer (the hosts are proxied by Cloudflare) |

The nginx config is baked into the container image (see `Dockerfile` + `nginx.conf`), so there's no ConfigMap to manage.

What is not in this repo (decision #99: the app repo only deploys into its own namespace):
the `portfolio` Namespace and its Pod Security labels, the Argo CD AppProject and
Application (all in upcloud-cluster `apps/portfolio/application.yml`), and the image pull
secret `ghcr-secret`, which a ClusterExternalSecret in upcloud-cluster puts in every
namespace. The AppProject allows only the kinds above; a new kind (e.g. a ConfigMap) has to
be added there first, or the sync fails.

## Project layout

```
src/
  main.ts             # entry point
  App.vue             # root component
  router/             # Vue Router config
  assets/main.css     # Tailwind + global styles
k8s/                  # Kubernetes manifests
.github/workflows/    # CI/CD
Dockerfile            # multi-stage build → nginx
nginx.conf            # nginx server config
```

`@/` resolves to `/src/` in both Vite and TypeScript.
