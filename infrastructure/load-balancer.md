# Load Balancer

- **Type:** Application Load Balancer, **internal** scheme, private subnets in us-east-2a and us-east-2b
- **Security group:** cloudweather-alb-sg (inbound 80 from CloudFront prefix list only)
- **Listener:** HTTP :80
  - Rule (priority 10): path `/api/*` -> forward to `cloudweather-tg`
  - Default: fixed 404 JSON response (nothing else reaches the containers)
- **Target group:** `cloudweather-tg`, target type `ip` (Fargate awsvpc), port 8080
  - Health check: `GET /actuator/health`, every 15s, timeout 5s, healthy after 2, unhealthy after 2 (~30s detection)
  - Deregistration delay: 30s (connection draining)
- **Hardening:** `routing.http.drop_invalid_header_fields.enabled = true`
