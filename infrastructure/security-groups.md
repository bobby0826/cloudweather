# Security Groups

| Group | Direction | Port | Source / Destination | Why |
|---|---|---|---|---|
| cloudweather-alb-sg | Inbound | 80 | CloudFront origin-facing managed prefix list | Only CloudFront can reach the load balancer |
| cloudweather-alb-sg | Outbound | 8080 | cloudweather-ecs-sg | Forward requests + health checks to containers only |
| cloudweather-ecs-sg | Inbound | 8080 | cloudweather-alb-sg | Containers accept traffic only from the load balancer |
| cloudweather-ecs-sg | Outbound | 443 | 0.0.0.0/0 | HTTPS to weather APIs, ECR, Secrets Manager, CloudWatch |

- AWS's default "allow all outbound" rule was removed from both groups (least privilege; limits data exfiltration).
- DNS works without a rule because the VPC's Amazon-provided DNS resolver is not filtered by security groups.
- The load balancer is internal (private subnets). CloudFront reaches it via a VPC origin.
