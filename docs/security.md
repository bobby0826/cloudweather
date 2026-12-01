# Security

All controls below are verified automatically against the live AWS environment by
[`infrastructure/scripts/security-check.sh`](../infrastructure/scripts/security-check.sh).

## Requirements → Implementation

| # | Requirement | How it's implemented | Verified by |
|---|---|---|---|
| 1 | Keep the API key out of frontend code | The browser only calls our backend (`/api/weather`). The backend holds the key and calls OpenWeather/Open-Meteo server-side. | DevTools Network tab (no `appid`); script checks website files and API responses for the key |
| 2 | Never commit keys or AWS credentials | `.gitignore` blocks `.env`, keys, `.aws/`; `.env.example` holds placeholders only; templates use placeholders for account-specific values; GitHub secret scanning + push protection enabled; AWS CLI uses short-lived `aws login` credentials (no access keys) | Script scans full Git history for the key |
| 3 | Use AWS Secrets Manager | Key stored as an encrypted secret; ECS injects it as `OPENWEATHER_API_KEY` at container start via the task definition `secrets` block | Script confirms the key comes from Secrets Manager, not a plain env var |
| 4 | Least-privilege IAM | Execution role: AWS-managed ECS execution policy + read access to **one** secret ARN (not `*`). **No task role**: the application has zero AWS permissions. Bucket policy allows only `s3:GetObject`, only for this distribution (`AWS:SourceArn`). | Script checks role policy resource and absence of a task role |
| 5 | Restrictive security groups | ALB: inbound 80 **only** from CloudFront's managed prefix list; outbound only 8080 to containers. Containers: inbound 8080 **only** from the ALB's security group; outbound only 443. AWS's default allow-all egress removed. | Script checks every rule; no rule anywhere allows `0.0.0.0/0` inbound |
| 6 | Private S3 + CloudFront OAC | Block Public Access (all 4 on); Origin Access Control signs every CloudFront→S3 request (SigV4) | Direct S3 URL returns 403; script checks policy and BPA |
| 7 | HTTPS where appropriate | CloudFront enforces HTTPS (HTTP → 301 redirect) with HSTS. CloudFront → ALB uses HTTP inside AWS's private network via a VPC origin. | Script checks redirect and HSTS header |
| 8 | Restrict direct access to backend containers | Internal ALB in private subnets (no public address); CloudFront reaches it only through a VPC origin; listener forwards only `/api/*`, everything else gets a fixed 404; containers accept traffic only from the ALB | Script checks ALB scheme, listener rules, SG rules; `/actuator/health` returns 403 from the internet |
| 9 | Validate input, handle invalid cities | Frontend + backend validation (letters, spaces, `' . , -`, max 85 chars); backend `@NotBlank @Size @Pattern`; output rendered with `textContent` (XSS-safe); `encodeURIComponent` + URL templates prevent parameter injection; newline/tab rejection prevents log injection | Script sends `<script>` and expects 400; unknown city returns 404 |
| 10 | Error handling and logging | Central `@RestControllerAdvice` returns clean JSON with correct status codes (400/404/429/503/500); stack traces never sent to clients; external-API errors logged **without** URLs (keys never reach logs); only the `health` actuator endpoint exposed; logs in CloudWatch (7-day retention); CloudWatch alarms email on unhealthy targets, outages, 5xx spikes | Manual tests (Phase 3.6); alarm test email (Phase 9.3) |
| 11 | API rate limits / excessive requests | Per-client token-bucket rate limiting (20 req/min) using trusted-proxy-aware `X-Forwarded-For` parsing (spoof-resistant); 10-minute TTL/LRU cache protects OpenWeather quota; 3s/5s timeouts prevent cascading failures; CloudFront allows only GET/HEAD; ALB drops invalid headers | 429 after ~20 requests (Phase 3.7); health checks exempt |

## Additional controls
- **MFA** on the account login; AWS CLI uses **temporary credentials** that auto-expire.
- **Container hardening:** multi-stage build (no build tools in the runtime image), minimal JRE base, **non-root user**, exec-form entrypoint for graceful shutdown.
- **Supply chain:** ECR **scan on push**, **immutable tags**, lifecycle policy; findings tracked in [`infrastructure/vulnerability-log.md`](../infrastructure/vulnerability-log.md).
- **Browser security headers** (CloudFront managed policy): HSTS, X-Frame-Options, X-Content-Type-Options, Referrer-Policy.
- **Reverse tabnabbing** prevented with `rel="noopener noreferrer"` on external links.

## Incident handled during development
A real API key was accidentally placed in `.env.example`. **GitHub push protection blocked the push.**
Response: the commit was amended to remove the key before it ever reached the repository,
Git history was verified clean, and the key was **rotated** as a precaution
(detect → contain → remediate).

## Known limitations and future improvements
| Item | Why not done now | Improvement |
|---|---|---|
| HTTP between CloudFront and ALB | HTTPS to the ALB requires a custom domain + ACM certificate | Register a domain, add an ACM cert and HTTPS listener, set origin protocol to HTTPS-only |
| Containers in public subnets (with public IPs, locked by SG) | A NAT gateway costs ~$32+/month | Move tasks to private subnets with a NAT gateway or VPC endpoints |
| No AWS WAF | Not available with CloudFront on this account type; adds cost | Add WAF managed rule groups + rate-based rules at CloudFront |
| 1 HIGH CVE in base image | Fix not yet available at scan time | Rebuild on newest base image (`build-and-push.sh 1.0.1`), rescan |
| No Content-Security-Policy header | Needs careful tuning (OpenWeather icon images) | Add a custom response-headers policy with a strict CSP |
| Writable root filesystem | Tomcat needs a writable `/tmp` | Set `readonlyRootFilesystem` with a dedicated tmp volume |
