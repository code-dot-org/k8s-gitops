# Shared frontend surge capacity

The networking chart owns one `frontend-capacity-placeholder` Deployment in
`kube-system`, shared across the codeai environments. Its pause container requests
the same capacity as one ActiveJob worker: 1 CPU, 4 GiB memory, and 30 GiB ephemeral
storage. It uses the workers' frontend node selector and toleration.

The placeholder has priority -1; workers use the default priority 0. When a worker
needs the reserved slot, the scheduler can preempt the placeholder immediately.
The Deployment recreates the placeholder, giving EKS Auto Mode pending demand to
replenish the reservation. `preemptionPolicy: Never` prevents the placeholder from
preempting other pods; it does not prevent workers from preempting the placeholder.
`Recreate` prevents updates to the placeholder from reserving a second slot.

This pays for one worker-sized reservation continuously. It covers one surge pod
while the placeholder is Running; concurrent rollouts or worker scale-out can
consume the slot before it is replenished. Image pulling and application startup
still take time. No PodDisruptionBudget or do-not-disrupt annotation protects the
placeholder.

Keep its requests synchronized with `activeJobWorker.resources` in
`code-dot-org/k8s/helm/values.yaml` and any environment overrides. Keep its selector
and toleration synchronized with `apps/codeai/envTypes/*.values.yaml`. The shared
reservation must fit the largest worker intended to use it.

Validate the chart locally:

```sh
helm lint apps/infra/networking/chart -f apps/infra/codeai-cluster-config.values.yaml
helm template networking apps/infra/networking/chart --namespace kube-system \
  -f apps/infra/codeai-cluster-config.values.yaml
```

After ArgoCD deploys the chart, verify that the placeholder is Running on a
frontend node. During the next worker promotion, verify that the new worker can
preempt it and that the placeholder subsequently returns to Running:

```sh
kubectl -n kube-system get pods -l app.kubernetes.io/name=frontend-capacity-placeholder -o wide
kubectl -n kube-system get events --sort-by=.lastTimestamp
```

Reference: [Kubernetes node overprovisioning](https://kubernetes.io/docs/tasks/administer-cluster/node-overprovisioning/).
