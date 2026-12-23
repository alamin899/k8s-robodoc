# innovationkit-web

Innovation Kit customer site (`innovationkit.net`) on the DOKS cluster.
Source repo: `APN114-InnovationKit-web` (Next.js 13, standalone output).

Live since 2026-12-23: applied to the cluster, and DNS for
`innovationkit.net` and `www.innovationkit.net` points at the external nginx
server, which proxies to the Envoy Gateway.

## Files

| File | What it is |
|---|---|
| `deployment.yaml` | One container, `node server.js` on port 3000, non-root, probes |
| `hpa.yaml` | 1–3 pods on CPU (more than 500m per pod on average) |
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

The request is what the node reserves, so one idle pod costs the node 100m
CPU and 256Mi.

| Measured | CPU | Memory |
|---|---|---|
| Old server, `next start`, two months up | ~0 idle | 264Mi |
| This pod, just after its first requests | 612m | 195Mi |
| This pod, idle a few minutes later | 1m | 145Mi |

The pod had no real traffic when this was measured. Re-measure with
`kubectl top pod` after it has served real traffic for a few days, then
lower the memory request if it stays well under 256Mi.

The autoscaler adds a pod when the pods average more than 500m of CPU,
an absolute value rather than a percentage of the request: 75% of the
small 100m request was reached by ordinary traffic and ran three pods
that used 46m between them. It looks at CPU only. Memory is left out because Node.js memory
does not drop when pods are added; a memory target just pins the Deployment
at three pods.

## Image

`apn114-innovationkit-customer-prod:k8s-standalone`, built from branch
`k8s-standalone-image` of `APN114-InnovationKit-web` with the repo's
multi-stage `Dockerfile`.

- The build needs the `NEXT_PUBLIC_*` values from `configmap.yaml` and
  `NEXT_PUBLIC_JWT_SECRET_TOKEN` from `secret.yaml` in `.env`. Nothing else
  goes into the image; the pod reads the server-only values from the Secret
  and ConfigMap at runtime.
- The workflow `k8s-production-ci-cd.yml` on that branch builds the same tag,
  but GitHub-hosted runners are blocked by billing on the organization, so
  the current image was built locally for `linux/amd64` and pushed.
- That branch also makes the app lighter per request: the middleware skips
  static files and images, and sitemap data is cached for 10 minutes.

## Deploying

```bash
kubectl config current-context   # must be the DOKS cluster
./deploy.sh
```

After a new image is pushed to the same tag:

```bash
kubectl -n robodoc rollout restart deployment/innovationkit-web
```

## Runtime settings worth knowing

- `NEXTAUTH_URL_INTERNAL` is `http://127.0.0.1:3000`: the sign-in page checks
  the session against the pod itself instead of going out through the public
  URL and back. Same behaviour signed in and signed out, measured faster.
- A change to the ConfigMap or Secret needs
  `kubectl -n robodoc rollout restart deployment/innovationkit-web`.

## External nginx server

Server block `innovationkit-customer` (sites-available, enabled): both
hostnames, HTTP redirected to HTTPS, everything proxied to the Envoy Gateway
NodePort with the same headers as the RoboDoc customer site. The certificate
is its own Let's Encrypt certificate (`certbot --nginx`), renewed
automatically. The maintenance-mode page from the old server was not copied.

## Still to do

1. Test sign-in, cart and order on the live site.
2. Watch `kubectl -n robodoc top pod -l app=innovationkit-web` under real
   traffic for a few days and adjust the memory request.
3. Stop the container on the old server once no requests reach it any more
   (some resolvers may keep the old address for `www` until their cache
   expires).
