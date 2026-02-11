# Cost Estimates

## Monthly Cost Breakdown by Environment

### Dev (~£85/month)

| Service | SKU/Tier | Estimated Cost |
|---------|----------|---------------|
| API Management | Consumption | ~£0 (pay per call) |
| Service Bus | Standard | ~£8 |
| Azure Functions | Consumption | ~£0 (1M free executions) |
| CosmosDB | Serverless/Autoscale 1000 RU | ~£20 |
| Storage Account | LRS | ~£2 |
| Key Vault | Standard | ~£1 |
| Application Insights | Pay-as-you-go | ~£5 |
| Log Analytics | 30-day retention | ~£10 |
| VNet + NSGs | - | £0 |
| **Total** | | **~£46** |

Note: Dev costs can spike if CosmosDB autoscale triggers. Set max throughput to 1000 RU/s to cap spend.

### Staging (~£320/month)

| Service | SKU/Tier | Estimated Cost |
|---------|----------|---------------|
| API Management | Developer | ~£40 |
| Service Bus | Standard | ~£8 |
| Azure Functions | Consumption | ~£5 |
| CosmosDB | Autoscale 4000 RU | ~£80 |
| Storage Account | LRS | ~£5 |
| Key Vault | Standard | ~£2 |
| Application Insights | Pay-as-you-go | ~£20 |
| Log Analytics | 60-day retention | ~£30 |
| Redis Cache | Basic C0 | ~£12 |
| **Total** | | **~£202** |

### Production (~£1,200+/month)

| Service | SKU/Tier | Estimated Cost |
|---------|----------|---------------|
| API Management | Standard | ~£550 |
| Service Bus | Premium (1 MU) | ~£500 |
| Azure Functions | Premium EP1 | ~£120 |
| CosmosDB | Autoscale 10000 RU | ~£200 |
| Storage Account | GRS | ~£15 |
| Key Vault | Standard | ~£5 |
| Application Insights | Pay-as-you-go | ~£50 |
| Log Analytics | 90-day retention | ~£80 |
| Redis Cache | Standard C1 | ~£80 |
| Private Endpoints (x5) | - | ~£50 |
| Azure Monitor Alerts | - | ~£5 |
| **Total** | | **~£1,655** |

## Cost Optimization Tips

- Use Consumption tier APIM for dev/test (saves £550/month vs Standard)
- Set CosmosDB autoscale max low in non-prod environments
- Use 30-day Log Analytics retention in dev (vs 90 days in prod)
- Functions Consumption plan is essentially free for low-volume dev/test
- Review Application Insights sampling rate, 100% sampling in prod can be costly at scale

All estimates based on UK South region pricing as of February 2026.
