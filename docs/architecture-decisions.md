# Architecture Decision Records

## ADR-001: Hub-and-Spoke Integration Pattern

**Status:** Accepted

**Context:** Enterprise integration requires connecting multiple client systems (SAP, Oracle, Dynamics) with internal services. Each client has different APIs, data formats, and connectivity requirements.

**Decision:** Implement a hub-and-spoke pattern with Azure Service Bus as the central message broker (hub). Each client system connects through a standardized adapter (spoke) that normalizes messages to a common format.

**Consequences:**
- Adding new clients only requires building a new adapter, not modifying the platform
- All messages flow through the hub, enabling centralized monitoring and audit
- Single point of visibility for all integration traffic
- Service Bus becomes a critical dependency (mitigated by Premium tier zone redundancy in prod)

---

## ADR-002: Terraform Modules over ARM Templates

**Status:** Accepted

**Context:** Azure infrastructure can be provisioned using ARM templates, Bicep, Terraform, or Pulumi.

**Decision:** Use Terraform with modular structure. Each Azure service is a self-contained module with clear inputs and outputs.

**Consequences:**
- Modules are reusable across environments (dev/staging/prod) with different variable values
- State management requires Azure Storage backend configuration
- Team members familiar with ARM/Bicep will need Terraform training
- HCL is more readable than ARM JSON for complex configurations
- Multi-cloud portability if needed in future (modules abstract provider specifics)

---

## ADR-003: Consumption Tier APIM for Dev, Standard for Prod

**Status:** Accepted

**Context:** API Management has 4 tiers with dramatically different costs. Consumption: pay-per-call. Developer: ~£40/month. Standard: ~£550/month. Premium: ~£2,200/month.

**Decision:** Use Consumption tier for dev (zero fixed cost), Standard for production (SLA, VNet integration, higher capacity).

**Consequences:**
- Dev environments cost near zero when idle
- Consumption tier lacks some features (VNet integration, built-in cache, developer portal customization)
- Terraform variable controls tier selection, single code path for all environments
- Feature parity testing requires occasional staging on Standard tier

---

## ADR-004: Managed Identity over Connection Strings

**Status:** Accepted

**Context:** Azure services need to authenticate to each other. Options: connection strings, service principal secrets, managed identities.

**Decision:** Use System-Assigned Managed Identities for all service-to-service authentication. Connection strings used only where managed identity is not yet supported.

**Consequences:**
- No secrets to rotate, store, or risk leaking
- RBAC-based access control for all service interactions
- Slightly more complex Terraform (role assignments required)
- Some legacy Azure services may still require connection strings (fallback to Key Vault references)

---

## ADR-005: CosmosDB SQL API over Table Storage

**Status:** Accepted

**Context:** Integration platform needs a transactional store for message tracking, client configuration, and event audit.

**Decision:** Use CosmosDB with SQL API for flexible querying, autoscale throughput, and TTL-based data lifecycle management.

**Consequences:**
- Flexible schema accommodates different client data structures
- Autoscale handles variable integration traffic without manual intervention
- Cost is higher than Table Storage but lower than provisioned fixed throughput
- Partition key strategy (clientId) ensures even distribution and fast per-client queries
- TTL automatically purges old transaction records (90 days) and events (180 days)
