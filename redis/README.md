# Redis (ক্লাস্টারের সবার জন্য)

একটি Redis pod, নিজস্ব `redis` namespace-এ। ক্লাস্টারের যেকোনো namespace-এর pod এটি ব্যবহার করতে পারে।

## ঠিকানা

```
redis.redis.svc.cluster.local:6379
```

Password থাকে `redis` namespace-এর `redis` Secret-এ (`REDIS_PASSWORD`)।

## ফাইল

| ফাইল | কাজ |
|---|---|
| `00-namespace.yaml` | `redis` namespace |
| `01-secret.yaml` | আসল password (gitignored) |
| `01-secret.example.yaml` | Secret-এর নমুনা |
| `02-configmap.yaml` | `redis.conf` (persistence, memory সীমা) |
| `03-statefulset.yaml` | Redis pod + 5Gi ডিস্ক |
| `04-service.yaml` | ClusterIP Service, port 6379 |
| `05-reference-grant.yaml` | `robodoc` নেমস্পেসের Envoy Gateway `TCPRoute`-কে অনুমতি দেয় |

## Deploy

```bash
kubectl apply -k .
kubectl -n redis rollout status statefulset/redis
```

`01-secret.yaml` না থাকলে আগে `01-secret.example.yaml` কপি করে password বসান।

## যাচাই

```bash
kubectl -n redis exec redis-0 -- redis-cli ping
```

`PONG` এলে ঠিক আছে।

## অ্যাপে ব্যবহার

অ্যাপের ConfigMap-এ:

```yaml
REDIS_HOST: redis.redis.svc.cluster.local
REDIS_PORT: "6379"
```

অ্যাপের Secret-এ `REDIS_PASSWORD` হিসেবে `01-secret.yaml`-এর একই মান দিন। Secret এক namespace থেকে আরেক namespace-এ পড়া যায় না, তাই মানটি অ্যাপের নিজের Secret-এ কপি করতে হয়।

একাধিক অ্যাপ একই Redis ব্যবহার করলে প্রতিটিতে আলাদা key prefix দিন (যেমন Laravel-এর `CACHE_PREFIX`), যাতে key মিশে না যায়।

## সেটিং

- **Memory:** `maxmemory 384mb`, container-এর সীমা 512Mi। বাড়াতে হলে দুটোই একসাথে বাড়ান।
- **Eviction:** `volatile-lru`। memory ভরে গেলে শুধু মেয়াদ (TTL) আছে এমন key মোছে, অর্থাৎ cache ও session। Queue-র job মোছে না।
- **Persistence:** AOF চালু, তাই pod restart হলেও ডেটা থাকে।
- **একটিই replica:** pod বা node বন্ধ হলে চালু হওয়া পর্যন্ত Redis পাওয়া যাবে না।
