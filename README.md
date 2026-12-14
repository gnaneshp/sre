# SRE Project: End-to-End AWS EKS DevOps Pipeline

A hands-on site reliability engineering (SRE) project demonstrating infrastructure as code, containerized application delivery, GitHub Actions CI/CD, Kubernetes operations, monitoring, and alerting.

**Repository:** [gnaneshp/sre](https://github.com/gnaneshp/sre.git)  
**Cloud region used:** `us-east-1`  
**Application:** Python Flask REST API

## Overview

This project takes a Flask application from source code to a running workload on Amazon EKS. Terraform provisions AWS networking and Kubernetes infrastructure. GitHub Actions runs tests, builds and pushes a Docker image to Amazon ECR, and updates the EKS Deployment. Prometheus scrapes infrastructure and application metrics, Grafana displays dashboards, and Alertmanager routes alerts to email.

### Architecture

```text
Developer -> GitHub (main)
                 |
                 v
        GitHub Actions (CI/CD)
         | pytest -> Docker build
         | GitHub OIDC -> AWS IAM role
         v
       Amazon ECR (private)
                 |
                 v
        Amazon EKS cluster
         | Kubernetes Deployment: flask-app
         | Kubernetes Service: flask-service (LoadBalancer)
         v
       AWS Load Balancer -> Flask pods (:5000)
                                  |
                                  v
                            /metrics endpoint
                                  |
                           ServiceMonitor
                                  |
                             Prometheus
                              /       \
                         Grafana    Alertmanager -> Email

Terraform -> VPC, public/private subnets, routing/NAT, EKS, managed node groups
```

The EKS control plane is managed by AWS; EC2 managed node groups run the application and monitoring workloads. Worker nodes are placed in private subnets. The Kubernetes `LoadBalancer` Service exposes the Flask application through an AWS load balancer.

## Technology Stack

| Area | Technology |
|---|---|
| Application | Python, Flask, pytest |
| Containerization | Docker |
| Cloud | AWS VPC, EKS, EC2 managed node groups, ECR, Elastic Load Balancing, IAM |
| Infrastructure as code | Terraform, community VPC and EKS modules |
| Orchestration | Kubernetes Deployments, Services, probes, ServiceMonitor |
| CI/CD | GitHub Actions, GitHub OIDC federation with AWS STS |
| Monitoring | Prometheus, kube-prometheus-stack, Grafana, Helm |
| Alerting | PrometheusRule, Alertmanager, SMTP email |

## Application Endpoints

| Endpoint | Purpose |
|---|---|
| `/` | Application message, environment and pod hostname |
| `/health` | Health check for Kubernetes probes |
| `/version` | Verify deployed application version (verified with `2.0.0`) |
| `/metrics` | Prometheus-format HTTP metrics |

> **Security:** `/metrics` is currently served by the application. In production, restrict public access to operational metrics or expose them on a separate internal endpoint.

## Repository Layout

Representative layout; adjust paths if your local repository differs:

```text
sre/
├── app.py
├── requirements.txt
├── test_app.py
├── Dockerfile
├── .dockerignore
├── .gitignore
├── README.md
├── terraform/
│   ├── provider.tf
│   ├── variables.tf
│   ├── vpc.tf
│   ├── eks.tf
│   ├── outputs.tf
│   └── .terraform.lock.hcl
├── k8s/
│   ├── deployment.yaml
│   ├── service.yaml
│   └── servicemonitor.yaml
├── monitoring/
│   ├── values.yaml
│   └── flask-alerts.yaml
└── .github/
    └── workflows/
        └── deploy.yml
```

## Prerequisites

- Python 3.11, Docker, Git, Terraform, AWS CLI, kubectl and Helm
- AWS account with appropriately scoped IAM permissions
- Existing private ECR repository (the CI/CD workflow uses the repository configured in `ECR_REPOSITORY`)
- GitHub OIDC identity provider and a dedicated IAM role for Actions
- EKS API endpoint connectivity from the deployment runner
- An EKS access entry for the GitHub Actions IAM role with appropriate Kubernetes permissions

**Never use AWS root credentials for routine operations.** Prefer IAM roles or IAM Identity Center with temporary credentials.

## 1. Run and Test Locally

From the repository root:

```powershell
python -m venv venv
.\venv\Scripts\Activate.ps1
pip install -r requirements.txt
pytest -v
python app.py
```

In another terminal:

```powershell
curl.exe http://localhost:5000/
curl.exe http://localhost:5000/health
curl.exe http://localhost:5000/version
curl.exe http://localhost:5000/metrics
```

## 2. Build a Docker Image

```powershell
docker build -t flask-app-sre:local .
docker run --rm -p 5000:5000 flask-app-sre:local
```

The Dockerfile installs dependencies and starts the Flask app. `.dockerignore` excludes local environments, caches, and Git metadata from the build context.

## 3. Provision AWS Infrastructure with Terraform

```powershell
cd terraform
terraform init
terraform fmt -check
terraform validate
terraform plan
terraform apply
```

The configuration provisions a VPC with public and private subnets, associated routing and NAT resources, and an EKS cluster with managed worker nodes. **Review the Terraform plan carefully**, particularly when modifying node groups or endpoint access settings.

Connect kubectl (use an authorized AWS profile):

```powershell
aws eks update-kubeconfig --region us-east-1 --name sre-eks-cluster --profile YOUR_PROFILE
kubectl get nodes
```

The cluster used for this project was named `sre-eks-cluster`. Actual node counts and instance types may change as the environment is scaled.

## 4. Deploy Flask to Kubernetes

Ensure the Deployment image points to an existing private ECR image and that your worker-node role can pull it.

```powershell
kubectl apply -f k8s/deployment.yaml
kubectl apply -f k8s/service.yaml
kubectl rollout status deployment/flask-app
kubectl get pods -o wide
kubectl get svc flask-service
```

The Flask Service is `LoadBalancer` type, with Service port `80` forwarding to application port `5000`. The assigned load balancer DNS name can be retrieved with:

```powershell
kubectl get svc flask-service -o jsonpath="{.status.loadBalancer.ingress[0].hostname}"
```

Use the returned hostname to test `/`, `/health`, and `/version`. Load balancer hostnames may change after recreation, so avoid hard-coding them.

## 5. CI/CD with GitHub Actions

The workflow in `.github/workflows/deploy.yml` runs on pushes to `main`:

1. Check out source code.
2. Set up Python and run `pytest`.
3. Assume an AWS IAM role using GitHub OIDC and temporary STS credentials.
4. Authenticate Docker to private ECR.
5. Build and push an image tagged with `${{ github.sha }}`.
6. Update the existing Kubernetes Deployment image.
7. Wait for the rolling update to finish.

**AWS authentication model:**

- **OIDC provider:** `token.actions.githubusercontent.com`
- **Role trust policy:** restricts role assumption to this repository's authorized GitHub subject and audience `sts.amazonaws.com`.
- **IAM permissions policy:** grants scoped ECR push and EKS describe operations.
- **EKS access entry:** grants the CI/CD role Kubernetes edit access in the `default` namespace.

The repository was observed using an **immutable OIDC subject** with owner and repository IDs. The IAM trust policy must match the actual GitHub token subject, not necessarily the name-based subject. Do not commit tokens, passwords, or AWS credentials.

> The current workflow updates an **existing** `flask-app` Deployment. It does not provision EKS or automatically apply every Kubernetes manifest.
<img width="932" height="441" alt="image" src="https://github.com/user-attachments/assets/4f3c184d-e2f5-45bf-9e6c-5bca5f3aff98" />

## 6. Monitoring with Prometheus and Grafana

Monitoring was installed using the `kube-prometheus-stack` Helm chart in the `monitoring` namespace. A dedicated monitoring node group was planned/used for additional capacity because `t3.micro` workers have limited pod and memory capacity.

Example install/upgrade command:

```powershell
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack --namespace monitoring --create-namespace --values monitoring/values.yaml --wait
```

Verify:

```powershell
kubectl get pods -n monitoring
kubectl get servicemonitor -n monitoring
kubectl get prometheus -n monitoring
```

The Flask `ServiceMonitor` is in the `monitoring` namespace, selects a Service labeled `app: flask-app` in `default`, and scrapes the named `http` Service port at `/metrics` every 15 seconds. The Prometheus instance selects ServiceMonitors labeled `release: monitoring`.

<img width="926" height="323" alt="image" src="https://github.com/user-attachments/assets/74709ee5-d977-4e35-a654-291d7dcecc9c" />

### Grafana access

```powershell
kubectl port-forward -n monitoring svc/monitoring-grafana 3000:80
```

Open `http://localhost:3000`. Retrieve the Grafana admin password from its Kubernetes Secret using a secure local method. Do not store the password in the repository.

### Prometheus access

```powershell
kubectl port-forward -n monitoring svc/monitoring-kube-prometheus-prometheus 9090:9090
```

Open `http://localhost:9090/targets` and confirm the Flask scrape target is **UP**.
![Uploading image.png…]()

### Example PromQL

**Flask request rate**

```promql
sum(rate(flask_http_request_total[5m]))
```

**Flask 5xx response rate**

```promql
sum(rate(flask_http_request_total{status=~"5.."}[5m]))
```

**Average Flask request duration (seconds)**

```promql
sum(rate(flask_http_request_duration_seconds_sum[5m]))
/
sum(rate(flask_http_request_duration_seconds_count[5m]))
```

**Available Flask replicas**

```promql
kube_deployment_status_replicas_available{namespace="default",deployment="flask-app"}
```

Grafana dashboards were created for Kubernetes infrastructure and Flask application metrics.

## 7. Alerting with Alertmanager

Prometheus evaluates the `PrometheusRule` resources in `monitoring/flask-alerts.yaml`. Alertmanager is enabled and configured to route notifications through SMTP email. A test alert was used to validate the notification flow.

```text
Flask scrape / Kubernetes state
             -> PrometheusRule
             -> Alertmanager
             -> SMTP receiver
             -> Email
```

A scrape failure rule can use:

```promql
up{namespace="default",service="flask-service"} == 0
```

This catches failures of **existing** scrape targets. It may not fire if the target disappears entirely. For deployment-level availability, also consider:

```promql
kube_deployment_status_replicas_available{namespace="default",deployment="flask-app"} == 0
```

**Keep SMTP app passwords in Kubernetes Secrets or an external secret manager, never in tracked Helm values.**

## 8. Troubleshooting Lessons

| Symptom | Observed cause or check | Resolution / investigation |
|---|---|---|
| `kubectl` API timeout | Private-only EKS endpoint | Confirm endpoint access and network reachability; restrict public CIDRs if enabling public access |
| `kubectl` Unauthorized | IAM identity lacks usable EKS access | Check caller identity, kubeconfig, token generation, EKS access entries and authorization |
| `FailedScheduling: Too many pods` | `t3.micro` worker reached pod limit | Inspect node capacity and scale managed node group |
| `ImagePullBackOff` | Referenced ECR image tag absent | Verify repository/tag and push or correct image |
| OIDC `AssumeRoleWithWebIdentity` denied | IAM trust `sub` did not match immutable GitHub OIDC subject | Match the observed subject while retaining repository/branch restrictions |
| ECR push `403 Forbidden` | Workflow repository differed from IAM policy resource | Align ECR repository name and IAM resource ARN |
| Rolling update timed out | New replicas did not become ready within timeout | Inspect pods, events, node capacity, image pull, and readiness probes |
| `/metrics` returned 404 | Running image lacked registered metrics route | Verify Flask route inside pod and deploy corrected image |
| Flask target missing in Prometheus | Service lacked expected label and named port | Add `metadata.labels.app: flask-app` and Service port name `http` |

Useful commands:

```powershell
kubectl get pods -A -o wide
kubectl describe deployment flask-app
kubectl describe pods -l app=flask-app
kubectl get events --sort-by=.metadata.creationTimestamp
kubectl logs deployment/flask-app
kubectl rollout history deployment/flask-app
kubectl rollout undo deployment/flask-app
```

## Security and Operational Notes

- Use GitHub OIDC rather than long-lived AWS keys in GitHub secrets.
- Scope IAM permissions to the intended ECR repository and EKS cluster.
- Grant CI/CD Kubernetes edit permissions only in the deployment namespace.
- Prefer private worker nodes and restrict access to the EKS API endpoint.
- Keep Grafana, Prometheus, and Alertmanager internal unless external access is intentionally secured.
- Do not commit `.terraform/`, `*.tfstate`, `*.tfvars` containing secrets, credentials, private keys, or plaintext SMTP passwords. Commit `.terraform.lock.hcl`.
- Configure Terraform remote state and locking for team use; local state is not suitable for shared production workflows.
- Review AWS charges for EKS, EC2, NAT Gateway, load balancers, and storage.

## Cleanup

When the lab is no longer needed:

1. Remove application and monitoring resources that create cloud load balancers.
2. Uninstall Helm monitoring components if installed.
3. Verify AWS load balancers and dependent resources have been removed.
4. Run Terraform destroy from the same initialized state and review the plan.

```powershell
kubectl delete -f k8s/service.yaml
helm uninstall monitoring -n monitoring
cd terraform
terraform plan -destroy
terraform destroy
```

**Caution:** Deleting resources is destructive. Do not run cleanup against a shared or production cluster. Confirm any AWS resources created outside Terraform are also removed.

## Results and Next Improvements

**Validated during the project:** GitHub Actions successfully completed an EKS rolling deployment; the public Flask endpoint returned application version `2.0.0`; Prometheus discovered the Flask ServiceMonitor target and showed it as `UP`; Grafana dashboards and Alertmanager email notification testing were completed.

Potential follow-ups:

- Remote Terraform state and state locking
- HPA and load testing
- Kubernetes PodDisruptionBudgets and scheduling improvements
- HTTPS/TLS and restricted public access
- GitOps with Argo CD
- SLOs, error budgets, and incident runbooks

## Author

**Gnanesh Peram**  
GitHub: [gnaneshp](https://github.com/gnaneshp)
