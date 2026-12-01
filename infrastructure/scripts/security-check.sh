#!/usr/bin/env bash
# Automated security verification for CloudWeather.
# Checks the REAL AWS configuration and prints a pass/fail line per control.
# Run while the backend is online (some checks call the live API).
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_login
set +e +u   # keep going after a failed check; tolerate unset optional variables

IDS="$REPO_ROOT/infrastructure/.cloudfront-ids"
[ -f "$IDS" ] && source "$IDS"
KEY="${OPENWEATHER_API_KEY:-}"

PASS=0; FAIL=0
ok()     { echo "  ✅ $1"; PASS=$((PASS+1)); }
bad()    { echo "  ❌ $1"; FAIL=$((FAIL+1)); }
expect() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', expected '$3')"; fi; }
http()   { curl -s -o /dev/null -w '%{http_code}' "$1"; }

VPC_ID=$(vpc_id)
ALB_SG=$(sg_id cloudweather-alb-sg)
ECS_SG=$(sg_id cloudweather-ecs-sg)
ALB=$(alb_arn)

echo "== 1. Storage (S3) =="
expect "Block Public Access: all 4 settings on" \
  "$(aws s3api get-public-access-block --bucket "$BUCKET" --query 'PublicAccessBlockConfiguration.[BlockPublicAcls,IgnorePublicAcls,BlockPublicPolicy,RestrictPublicBuckets]' --output text | tr -d '[:space:]')" \
  "TrueTrueTrueTrue"
expect "Direct S3 URL is blocked (403)" \
  "$(http "https://$BUCKET.s3.us-east-2.amazonaws.com/index.html")" "403"
expect "Bucket policy only allows THIS CloudFront distribution" \
  "$(aws s3api get-bucket-policy --bucket "$BUCKET" --query Policy --output text | grep -c "distribution/$DIST_ID")" "1"

echo "== 2. Network (VPC, security groups, load balancer) =="
expect "Load balancer is internal (no public address)" \
  "$(aws elbv2 describe-load-balancers --names "$ALB_NAME" --query 'LoadBalancers[0].Scheme' --output text)" "internal"
VPC_SGS=$(aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC_ID" --query 'SecurityGroups[].GroupId' --output text | tr '\t' ',')
expect "No security group allows inbound from the whole internet (0.0.0.0/0)" \
  "$(aws ec2 describe-security-group-rules --filters "Name=group-id,Values=$VPC_SGS" --query "length(SecurityGroupRules[?IsEgress==\`false\` && CidrIpv4=='0.0.0.0/0'])" --output text)" "0"
R=$(aws ec2 describe-security-group-rules --filters "Name=group-id,Values=$ALB_SG" --query "SecurityGroupRules[?IsEgress==\`false\`].[FromPort, PrefixListId]" --output text)
if [[ "$R" =~ ^80[[:space:]]+pl- ]] && [ "$(echo "$R" | wc -l)" -eq 1 ]; then ok "ALB accepts only port 80 from CloudFront's prefix list"; else bad "ALB inbound rules unexpected: $R"; fi
expect "ALB can only send to containers on 8080" \
  "$(aws ec2 describe-security-group-rules --filters "Name=group-id,Values=$ALB_SG" --query "SecurityGroupRules[?IsEgress==\`true\`].[FromPort, ReferencedGroupInfo.GroupId]" --output text)" \
  "$(printf '8080\t%s' "$ECS_SG")"
expect "Containers accept traffic ONLY from the ALB on 8080" \
  "$(aws ec2 describe-security-group-rules --filters "Name=group-id,Values=$ECS_SG" --query "SecurityGroupRules[?IsEgress==\`false\`].[FromPort, ReferencedGroupInfo.GroupId]" --output text)" \
  "$(printf '8080\t%s' "$ALB_SG")"
expect "Containers can only make outbound HTTPS (443)" \
  "$(aws ec2 describe-security-group-rules --filters "Name=group-id,Values=$ECS_SG" --query "SecurityGroupRules[?IsEgress==\`true\`].FromPort" --output text)" "443"
LISTENER=$(aws elbv2 describe-listeners --load-balancer-arn "$ALB" --query 'Listeners[0].ListenerArn' --output text)
expect "Only /api/* is forwarded to containers" \
  "$(aws elbv2 describe-rules --listener-arn "$LISTENER" --query "Rules[?Actions[0].Type=='forward'].Conditions[0].Values[0]" --output text)" "/api/*"
expect "Everything else gets a fixed 404 from the ALB" \
  "$(aws elbv2 describe-rules --listener-arn "$LISTENER" --query "Rules[?IsDefault].Actions[0].Type" --output text)" "fixed-response"
expect "ALB drops invalid HTTP headers" \
  "$(aws elbv2 describe-load-balancer-attributes --load-balancer-arn "$ALB" --query "Attributes[?Key=='routing.http.drop_invalid_header_fields.enabled'].Value" --output text)" "true"

echo "== 3. Edge (CloudFront) =="
expect "Plain HTTP is redirected to HTTPS (301)" "$(http "http://$CF_DOMAIN/")" "301"
expect "Website served over HTTPS (200)" "$(http "https://$CF_DOMAIN/")" "200"
expect "Spring Boot actuator not reachable from the internet (403)" "$(http "https://$CF_DOMAIN/actuator/health")" "403"
expect "API reachable through CloudFront (200)" "$(http "https://$CF_DOMAIN/api/weather?city=London")" "200"
expect "Malicious input rejected by backend validation (400)" "$(http "https://$CF_DOMAIN/api/weather?city=%3Cscript%3E")" "400"
HEADERS=$(curl -sI "https://$CF_DOMAIN/" | tr '[:upper:]' '[:lower:]')
for h in strict-transport-security x-frame-options x-content-type-options referrer-policy; do
  echo "$HEADERS" | grep -q "^$h:" && ok "Security header present: $h" || bad "Security header missing: $h"
done
if [ -n "$KEY" ]; then
  expect "API key not present in any website file" \
    "$( { curl -s "https://$CF_DOMAIN/"; curl -s "https://$CF_DOMAIN/js/app.js"; curl -s "https://$CF_DOMAIN/api/weather?city=London"; } | grep -c "$KEY")" "0"
fi

echo "== 4. Secrets & IAM =="
expect "API key injected from Secrets Manager" \
  "$(aws ecs describe-task-definition --task-definition "$TASK_FAMILY" --query 'taskDefinition.containerDefinitions[0].secrets[0].name' --output text)" "OPENWEATHER_API_KEY"
expect "API key NOT stored as a plain environment variable" \
  "$(aws ecs describe-task-definition --task-definition "$TASK_FAMILY" --query "length(taskDefinition.containerDefinitions[0].environment[?name=='OPENWEATHER_API_KEY'])" --output text)" "0"
expect "App code has zero AWS permissions (no task role)" \
  "$(aws ecs describe-task-definition --task-definition "$TASK_FAMILY" --query 'taskDefinition.taskRoleArn' --output text)" "None"
RES=$(aws iam get-role-policy --role-name cloudweather-task-execution-role --policy-name read-openweather-secret --query 'PolicyDocument.Statement[0].Resource' --output text)
if [[ "$RES" == arn:aws:secretsmanager:*:secret:cloudweather/openweather-api-key* ]]; then ok "Execution role can read exactly ONE secret (not '*')"; else bad "Secret policy resource too broad: $RES"; fi

echo "== 5. Container images =="
expect "ECR scans every image on push + tags are immutable" \
  "$(aws ecr describe-repositories --repository-names "$REPO" --query 'repositories[0].[imageScanningConfiguration.scanOnPush,imageTagMutability]' --output text | tr '\t' ' ')" "True IMMUTABLE"
if docker image inspect cloudweather-backend:1.0.0 >/dev/null 2>&1; then
  expect "Container runs as a non-root user" "$(docker image inspect cloudweather-backend:1.0.0 --format '{{.Config.User}}')" "app"
  expect "API key not baked into the image" "$(docker image inspect cloudweather-backend:1.0.0 | grep -c OPENWEATHER_API_KEY)" "0"
else
  echo "  ⏭️  Local image not found; skipping non-root and baked-secret checks"
fi

echo "== 6. Code repository =="
if [ -n "$KEY" ]; then
  expect "API key never committed to Git history" "$(git -C "$REPO_ROOT" log -p --all | grep -c "$KEY")" "0"
fi
git -C "$REPO_ROOT" check-ignore -q .env && ok ".env files are git-ignored" || bad ".env is NOT ignored"
git -C "$REPO_ROOT" check-ignore -q infrastructure/.cloudfront-ids && ok "Account-specific IDs file is git-ignored" || bad "IDs file is NOT ignored"

echo
echo "===================================="
echo "  Passed: $PASS   Failed: $FAIL"
echo "===================================="
[ "$FAIL" -eq 0 ] && echo "✅ All security checks passed." || echo "❌ Review the failed checks above."
[ "$FAIL" -eq 0 ]
