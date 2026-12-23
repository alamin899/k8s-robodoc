# innovationkit-web

Innovation Kit customer site (`innovationkit.net`) on the DOKS cluster.
Source repo: `APN114-InnovationKit-web` (Next.js 13, standalone output).

Not applied yet. Today the site still runs as a Docker container on the old
server.

## Files

| File | What it is |
|---|---|
| `deployment.yaml` | One container, `node server.js` on port 3000, non-root, probes |
| `hpa.yaml` | 1–3 pods on CPU (75% of the 100m request) |
| `service.yaml` | ClusterIP :3000 |
| `route.yaml` | HTTPRoute on the existing `robodoc-prod` Gateway |
| `configmap.example.yaml`, `secret.example.yaml` | Key list with empty values |
| `configmap.yaml`, `secret.yaml` | Real values, gitignored |
| `deploy.sh` | Applies everything and waits for the rollout |

It lives in the `robodoc` namespace: the Gateway only accepts routes from its
own namespace, and `regcred` is already there, so nothing else in the cluster
has to change.

## Sizing

| | Request | Limit |
|---|---|---|
| CPU | 100m | 1000m |
| Memory | 256Mi | 512Mi |
| Disk | 100Mi | 2Gi |

Measured on the old server (same app, `next start`): about 0 CPU when idle and
264Mi of memory after two months. The request is what the node reserves, so
one idle pod costs the node 100m CPU and 256Mi. Re-measure with
`kubectl top pod` after a few days and lower the memory request if it stays
well under 256Mi.

The autoscaler looks at CPU only. Memory is left out because Node.js memory
does not drop when pods are added; a memory target just pins the Deployment
at three pods.

## Before the first deploy

1. Build and push the image as
   `apn114-innovationkit-customer-prod:k8s-standalone` from the repo's
   multi-stage `Dockerfile` (branch `k8s-standalone-image`). The build needs
   the `NEXT_PUBLIC_*` values from `configmap.yaml` and
   `NEXT_PUBLIC_JWT_SECRET_TOKEN` from `secret.yaml` in `.env`.
2. `./deploy.sh`
3. Point the edge nginx server at the Gateway for `innovationkit.net` and
   `www.innovationkit.net`, then switch DNS. Until then the route receives
   no traffic and the old server keeps serving the site.

To try the manifests before the new image exists, use the `:latest` image
(see the comment in `deployment.yaml`).
