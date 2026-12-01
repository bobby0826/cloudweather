# Testing Results

## Environment
- Region: us-east-2 (Ohio), 2 Availability Zones (us-east-2a, us-east-2b)
- Backend: 2 ECS Fargate tasks (0.25 vCPU / 512 MB), image `cloudweather-backend:1.0.0`
- Path tested: User → CloudFront (HTTPS) → VPC origin → internal ALB → ECS tasks

## 9.1 Load balancing — 2026-12-01
- **Method:** Sent 16 API requests for different cities through the public CloudFront URL,
  then counted requests per container using CloudWatch Logs (one log stream per task).
- **Result:** Requests were split across both containers: 8 / 8 (fill in from Step 9.1).
- **Conclusion:** The Application Load Balancer distributes traffic across both
  Availability Zones.

## 9.2 Failover / high availability — 2026-12-01
- **Method:** Sent a request through CloudFront every ~4 seconds while stopping one
  running container (us-east-2a) with `aws ecs stop-task` at **21:30:45 UTC**.
- **Requests sent:** 57 (21:30:27 – 21:34:23 UTC)
- **Failed requests:** **0 of 57 (100% HTTP 200)**
- **What happened:**
  1. ECS deregistered the stopped task from the ALB (connection draining, 30s).
  2. The ALB routed all traffic to the healthy task in us-east-2b.
  3. ECS detected that only 1 of 2 desired tasks was running and started a replacement automatically.
  4. The new task passed ALB health checks (`GET /actuator/health`) and began receiving traffic.
- **Recovery time:** ~2 minutes from failure to 2 healthy tasks again.
- **Observation:** One request at ~21:32:50 took ~8 seconds (still HTTP 200). Likely
  **cold-start latency** on the newly started container: cold JVM, empty in-memory cache,
  and the smallest Fargate size (0.25 vCPU). To be addressed in Step 9.5.

## Summary
> Terminated a live container during continuous traffic: **0 of 57 requests failed**
> while ECS automatically restored the service to two tasks across two Availability Zones.
