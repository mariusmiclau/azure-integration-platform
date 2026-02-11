# Azure Integration Platform

Production-grade Azure Integration Services infrastructure deployed with Terraform. Implements a hub-and-spoke enterprise integration architecture with API Management, Service Bus messaging, serverless compute, event-driven processing, and full observability.

Built from real-world experience architecting integration platforms handling 50M+ monthly transactions across 200+ microservices.

## Architecture

```mermaid
graph TB
    subgraph "External"
        PARTNERS[Partner APIs]
        CLIENTS[Client ERPs<br/>SAP / Oracle / Dynamics]
        MOBILE[Mobile / Web Apps]
    end

    subgraph "Edge Layer"
        APIM[Azure API Management<br/>Gateway + Developer Portal]
        AFD[Azure Front Door<br/>WAF + CDN]
    end

    subgraph "Integration Hub"
        SB_Q[Service Bus Queues<br/>Point-to-Point]
        SB_T[Service Bus Topics<br/>Pub/Sub Fanout]
        EG[Event Grid<br/>Event Routing]
    end

    subgraph "Compute Layer"
        FA_HTTP[Azure Functions<br/>HTTP Triggers]
        FA_SB[Azure Functions<br/>Service Bus Triggers]
        FA_EG[Azure Functions<br/>Event Grid Triggers]
        FA_TIMER[Azure Functions<br/>Timer Triggers]
    end

    subgraph "Data Layer"
        COSMOS[CosmosDB<br/>Transaction Store]
        BLOB[Blob Storage<br/>File Processing]
        REDIS[Azure Cache for Redis<br/>Session + Rate Limiting]
    end

    subgraph "Observability"
        AI[Application Insights<br/>APM + Distributed Tracing]
        LA[Log Analytics Workspace<br/>Centralized Logging]
        ALERTS[Azure Monitor Alerts<br/>SLA Monitoring]
        DASH[Grafana Dashboards<br/>Operational Views]
    end

    subgraph "Security"
        KV[Key Vault<br/>Secrets + Certificates]
        MI[Managed Identities<br/>Zero-Secret Auth]
        NSG[Network Security Groups<br/>Traffic Control]
    end

    PARTNERS --> AFD
    CLIENTS --> APIM
    MOBILE --> AFD
    AFD --> APIM

    APIM --> FA_HTTP
    APIM --> SB_Q
    FA_HTTP --> SB_T
    FA_HTTP --> COSMOS
    SB_Q --> FA_SB
    SB_T --> FA_SB
    EG --> FA_EG
    FA_TIMER --> BLOB

    FA_SB --> COSMOS
    FA_SB --> EG
    FA_EG --> SB_Q
    FA_HTTP --> REDIS

    FA_HTTP --> AI
    FA_SB --> AI
    AI --> LA
    LA --> ALERTS
    LA --> DASH

    FA_HTTP --> KV
    FA_SB --> KV
    APIM --> MI
    FA_HTTP --> MI
```

## What This Deploys

| Component | Azure Service | Purpose |
|-----------|--------------|---------|
| API Gateway | API Management (Consumption/Standard) | External and partner API gateway with OAuth 2.0, rate limiting, request transformation |
| Message Broker | Service Bus (Standard/Premium) | Reliable async messaging with queues (point-to-point) and topics (pub/sub) |
| Event Router | Event Grid | Event-driven integration between services, dead-letter handling |
| Serverless Compute | Azure Functions (Python) | HTTP APIs, message processors, event handlers, scheduled jobs |
| Document Database | CosmosDB (SQL API) | Transaction store with multi-region capability |
| File Processing | Blob Storage | Inbound/outbound file drops, archive, large payload handling |
| Caching | Azure Cache for Redis | API response caching, session state, rate limit counters |
| Secrets | Key Vault | API keys, connection strings, certificates, managed rotation |
| Networking | VNet + Private Endpoints | Hub-and-spoke topology with private connectivity |
| Monitoring | Application Insights + Log Analytics | Distributed tracing, centralized logging, SLA dashboards |
| Alerts | Azure Monitor | SLA breach detection, dead-letter queue alerts, error rate thresholds |
| CI/CD | GitHub Actions | Terraform plan on PR, apply on merge, drift detection |

## Project Structure

```
azure-integration-platform/
├── terraform/
│   ├── main.tf                    # Root module composition
│   ├── variables.tf               # Input variables
│   ├── outputs.tf                 # Output values
│   ├── providers.tf               # Azure provider config
│   ├── backend.tf                 # Remote state configuration
│   ├── modules/
│   │   ├── networking/            # VNet, subnets, NSGs, private endpoints
│   │   ├── service-bus/           # Queues, topics, subscriptions, DLQ config
│   │   ├── api-management/        # APIM instance, APIs, policies, products
│   │   ├── functions/             # Function App, app settings, bindings
│   │   ├── event-grid/            # Topics, subscriptions, dead-letter
│   │   ├── cosmos-db/             # Account, database, containers, indexing
│   │   └── monitoring/            # App Insights, Log Analytics, alerts, dashboards
│   └── environments/
│       ├── dev/                   # Dev environment overrides
│       ├── staging/               # Staging environment overrides
│       └── prod/                  # Production environment overrides
├── docs/
│   ├── architecture-decisions.md  # ADRs for key design choices
│   ├── cost-estimates.md          # Monthly cost breakdown by tier
│   └── runbook.md                 # Operational procedures
├── scripts/
│   ├── deploy.sh                  # Deployment helper script
│   └── validate.sh                # Pre-deployment validation
├── tests/
│   └── terraform_test.go          # Terratest integration tests
├── .github/workflows/
│   ├── terraform-plan.yml         # PR validation pipeline
│   └── terraform-apply.yml        # Deployment pipeline
├── .gitignore
├── .pre-commit-config.yaml
└── README.md
```

## Quick Start

### Prerequisites
- Azure subscription with Contributor access
- Terraform >= 1.5.0
- Azure CLI >= 2.55.0
- Go >= 1.21 (for tests)

### Deploy to Dev

```bash
# Authenticate
az login
az account set --subscription "your-subscription-id"

# Initialize and plan
cd terraform
cp environments/dev/terraform.tfvars.example environments/dev/terraform.tfvars
# Edit terraform.tfvars with your values

terraform init -backend-config=environments/dev/backend.hcl
terraform plan -var-file=environments/dev/terraform.tfvars -out=plan.tfplan

# Review the plan, then apply
terraform apply plan.tfplan
```

### Estimated Costs

| Environment | Monthly Cost | Notes |
|------------|-------------|-------|
| Dev | ~£85 | Consumption tier APIM, Basic Service Bus, Serverless CosmosDB |
| Staging | ~£320 | Standard tier, reserved capacity |
| Production | ~£1,200+ | Premium Service Bus, Standard APIM, multi-region CosmosDB |

See [docs/cost-estimates.md](docs/cost-estimates.md) for detailed breakdown.

## Design Decisions

### Why Hub-and-Spoke Integration?
Enterprise integration requires a central messaging backbone. Service Bus acts as the hub. Each client system (SAP, Oracle, Dynamics) connects through a standardized adapter pattern. Adding a new client means deploying a new adapter, not rewiring the platform. At BT Final Mile, this pattern reduced client onboarding from 6 weeks to 2 weeks.

### Why Service Bus over Event Hubs?
Service Bus provides message-level operations: dead-letter queues, deferred messages, sessions for ordered processing, scheduled delivery. Event Hubs is optimized for high-throughput streaming. For enterprise integration where individual message reliability matters more than raw throughput, Service Bus is the right choice.

### Why Consumption Tier for Dev?
APIM Consumption tier has no fixed monthly cost, only per-call charges. For development and testing, this saves hundreds per month compared to Developer tier. The Terraform modules accept a tier variable, so switching to Standard or Premium for production is a single variable change.

### Why Private Endpoints?
In production, no integration service should be publicly accessible. Private endpoints keep all traffic on the Azure backbone network. The networking module creates a hub VNet with dedicated subnets for each service, with NSGs restricting traffic to only required flows.

### Why Managed Identities over Connection Strings?
Connection strings are secrets that can leak. Managed identities provide zero-secret authentication between Azure services. Functions authenticate to Service Bus, CosmosDB, Key Vault, and Blob Storage without any stored credentials. This eliminates an entire class of security vulnerabilities.

## Module Documentation

### networking
Creates hub VNet with subnets for APIM, Functions, private endpoints, and management. NSGs with least-privilege rules. Private DNS zones for each service.

### service-bus
Configures namespace with queues and topics. Each queue has dead-letter forwarding, max delivery count, lock duration, and duplicate detection. Topics have subscription filters for message routing.

### api-management
Deploys APIM with named values from Key Vault, API definitions, rate-limit and JWT validation policies, diagnostic logging to Application Insights.

### functions
Function App with VNet integration, managed identity, application settings sourced from Key Vault references, deployment slots for zero-downtime updates.

### event-grid
System and custom topics with subscriptions. Dead-letter destination in blob storage. Retry policies with exponential backoff.

### cosmos-db
SQL API account with configurable consistency level, autoscale throughput, TTL policies, composite indexes for common query patterns.

### monitoring
Application Insights with sampling configuration, Log Analytics workspace with retention policies, metric alerts for SLA thresholds, action groups for notifications.

## CI/CD Pipeline

### Pull Request (terraform-plan.yml)
1. Terraform fmt check
2. Terraform validate
3. tflint static analysis
4. Terraform plan (posted as PR comment)
5. Checkov security scan

### Merge to Main (terraform-apply.yml)
1. Terraform plan (verify no drift)
2. Manual approval gate
3. Terraform apply to staging
4. Integration tests
5. Manual approval gate
6. Terraform apply to production

## Monitoring and Alerts

Pre-configured alerts:

| Alert | Condition | Severity |
|-------|-----------|----------|
| Dead Letter Queue Depth | > 10 messages for 5 min | Warning |
| API Error Rate | > 5% of requests return 5xx | Critical |
| Function Execution Failures | > 3 failures in 5 min | Warning |
| Service Bus Queue Depth | > 1000 messages for 10 min | Warning |
| CosmosDB RU Consumption | > 80% of provisioned RUs | Warning |
| API Latency P95 | > 2000ms for 5 min | Warning |
| Certificate Expiry | < 30 days to expiry | Critical |

## License

MIT

## Author

**Marius Miclau** - Integration Architect | Azure Cloud & API Platform Specialist
- 17+ years enterprise integration across telecom, energy, and logistics
- [LinkedIn](https://linkedin.com/in/mariusmiclau)
- [GitHub](https://github.com/mariusmiclau)
