# Shared frontend surge capacity

The networking chart owns the `frontend-capacity-placeholder` Deployment in
`kube-system`. This deployment has idential resource requests to the ActiveJob
worker deployment from the monorepo. If the resource requests for ActiveJob workers
ever change, the placeholder deployment should be updated to match. This will ensure
that the placeholders accurately reserve enough capacity to surge real worker pods.

Reference: [Kubernetes node overprovisioning](https://kubernetes.io/docs/tasks/administer-cluster/node-overprovisioning/).
