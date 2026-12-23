# k8s-robodoc

Kubernetes manifests for RoboDoc (Laravel backend + Next.js customer site)
and the Innovation Kit customer site on DigitalOcean Kubernetes (DOKS).

## Which branch and image are current

As of 2026-12-23. The cluster runs exactly these images.

| Part | Repository | Up-to-date branch | Commit | Image tag |
|---|---|---|---|---|
| Backend (admin + API) | `APN089-RoboDoc-Admin-Panel` | `k8s-segregate-nginx-scheduler` | `8ec3b192` | `apn089-robodoc-backend-prod:k8s-fpm` |
| Customer (frontend) | `APN089-RoboDoc-Customer-Panel` | `k8s-standalone-image` | `750910f0` | `apn089-robodoc-customer-prod:k8s-standalone` |
| Innovation Kit (frontend) | `APN114-InnovationKit-web` | `k8s-standalone-image` | `da0530e` | `apn114-innovationkit-customer-prod:k8s-standalone` |
| Manifests (this repo) | `k8s-robodoc` | `k8s-segregate-nginx-scheduler` | branch tip | — |

Older branches are behind and must not be used to build images for these
manifests:

- Backend `k8s-opentelemetry` / `k8s`: all-in-one image (nginx + php-fpm +
  queue + scheduler in one container). The backend manifests here expect the
  php-fpm-only image.
- Customer `k8s`: single-stage image with the full `node_modules`, tag `:k8s`.
- Innovation Kit `main`: single-stage image, tag `:latest`. That is what the
  old server runs; it has server secrets baked into the image.
- This repo `doks-migration`: same manifests, but without the last two
  `master` commits. `k8s-segregate-nginx-scheduler` has both.

The old image tags (`:k8s-opentelemetry`, `:k8s`) are still in the registry
for rollback.

## What runs in the cluster (namespace `robodoc`)

| Workload | Containers | Replicas | Autoscaling |
|---|---|---|---|
| `robodoc-backend-production` | php-fpm (port 9000) + nginx (port 80) | 1–3 | CPU 70% of the php-fpm container |
| `robodoc-backend-queue-production` | `php artisan queue:work` | 1–3 | CPU 70% |
| `robodoc-backend-scheduler-production` | `php artisan schedule:work` | always 1 | none (more than one would run every scheduled task twice) |
| `robodoc-customer-production` | Next.js standalone (`node server.js`, port 3000) | 1–3 | CPU above 500m per pod |
| `innovationkit-web` | Next.js standalone (`node server.js`, port 3000) | 1–3 | CPU above 500m per pod |

The backend image is one image with three roles, chosen by `args`:
`fpm` (default), `queue`, `scheduler`.

Traffic: Cloudflare → external nginx server → Envoy Gateway (NodePort) →
backend Service :80 / customer Service :3000.

Innovation Kit (`innovationkit.net`, `www.innovationkit.net`) takes the same
path: external nginx server (its own server block and certificate) → Envoy
Gateway → Service `innovationkit-web` :3000. Live since 2026-12-23.

## Folders

| Folder | What it is |
|---|---|
| `robodoc-backend-k8s-production/` | Backend web, queue, scheduler, nginx config, autoscalers |
| `robodoc-frontend-k8s-production/` | Customer site deployment and autoscaler |
| `envoy-gateway/` | Gateway, HTTP routes, TCP route for Redis |
| `redis/` | Single-node Redis (`redis.redis.svc.cluster.local:6379`) |
| `innovationkit-web/` | Innovation Kit customer site (`innovationkit.net`): deployment, autoscaler, service, route |
| `argocd/`, `opentelemetry/`, `vector/`, `filebeat/` | From the old cluster; not installed on DOKS |

## Deploying

Image first, manifests second. A manifest applied before its image exists
leaves the new pods in `ImagePullBackOff` (the old pods keep running).

1. Build and push the image from the branch in the table above.
   GitHub-hosted runners are currently blocked by billing on the organization,
   and the self-hosted runner is offline, so the images above were built
   locally for `linux/amd64` and pushed with the registry login.
2. Check the tag is in the registry:
   ```bash
   doctl registry repository list-tags apn089-robodoc-backend-prod --registry appnapglobal
   ```
3. Apply from the matching folder: `./deploy.sh`.

Roll back a deployment:

```bash
kubectl -n robodoc rollout undo deployment/robodoc-backend-production
```

## Things to know

- **Secrets are not in this repo.** `secret.yaml`, `configmap.yaml`,
  `regcred.sh`, `redis/01-secret.yaml` and `vector/00-elasticsearch.yaml` are
  gitignored; copy the `*.example.*` files and fill them in.
- **`OTEL_ENABLED` is `"false"`** in the backend ConfigMap because this
  cluster has no OTel collector. It only works with backend commit `8ec3b192`
  or later; older images return HTTP 500 with telemetry disabled.
- **The frontend builds call the production API** (they pre-render pages).
  If the API is slow or down, the build fails; re-run it.
- **Customer `npm ci` does not work** (`package-lock.json` is out of sync),
  so its Dockerfile uses `npm install`. Innovation Kit's `npm ci` works.
- **Queue pods go to 3 for about five minutes after a restart.** Start-up CPU
  looks like load to the autoscaler; it scales back down on its own.
- **`deploy.sh` uses the current kubectl context.** Check it with
  `kubectl config current-context` before running one.
- **The two Next.js autoscalers use an absolute CPU value (500m per pod), not
  a percentage of the request.** The requests are kept small so the node
  reserves little; a percentage of a small request is reached by ordinary
  traffic and by every pod start, which ran three pods at a few percent CPU.
