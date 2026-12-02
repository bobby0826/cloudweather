#!/usr/bin/env bash
# Points CloudFront (VPC origin + distribution) at the CURRENT load balancer.
# Needed after stop.sh deleted the ALB and start.sh created a new one (new ARN and DNS name).
# Safe to re-run: does nothing if CloudFront already points at the current ALB.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_login

IDS="$REPO_ROOT/infrastructure/.cloudfront-ids"
if [ ! -f "$IDS" ]; then echo "  ⏭️  No CloudFront IDs file; skipping."; exit 0; fi
source "$IDS"

ALB=$(alb_arn); require_value "load balancer" "$ALB"
ALB_DNS=$(aws elbv2 describe-load-balancers --load-balancer-arns "$ALB" --query "LoadBalancers[0].DNSName" --output text)

# 1. VPC origin -> current ALB
CURRENT=$(aws cloudfront get-vpc-origin --id "$VPC_ORIGIN_ID" --query "VpcOrigin.VpcOriginEndpointConfig.Arn" --output text)
if [ "$CURRENT" != "$ALB" ]; then
  ETAG=$(aws cloudfront get-vpc-origin --id "$VPC_ORIGIN_ID" --query ETag --output text)
  aws cloudfront update-vpc-origin --id "$VPC_ORIGIN_ID" --if-match "$ETAG" \
    --vpc-origin-endpoint-config "{\"Name\":\"cloudweather-alb-origin\",\"Arn\":\"$ALB\",\"HTTPPort\":80,\"HTTPSPort\":443,\"OriginProtocolPolicy\":\"http-only\",\"OriginSslProtocols\":{\"Quantity\":1,\"Items\":[\"TLSv1.2\"]}}" >/dev/null
  echo "  VPC origin re-pointed to the new ALB; deploying (10–15 min)..."
else
  echo "  VPC origin already points at the current ALB."
fi
until [ "$(aws cloudfront get-vpc-origin --id "$VPC_ORIGIN_ID" --query VpcOrigin.Status --output text)" = "Deployed" ]; do
  echo "  ...VPC origin still deploying"; sleep 30
done
echo "  ✅ VPC origin deployed"

# 2. Distribution's API origin domain -> current ALB DNS name
OLD_DNS=$(aws cloudfront get-distribution-config --id "$DIST_ID" --query "DistributionConfig.Origins.Items[?Id=='alb-api'].DomainName | [0]" --output text)
if [ "$OLD_DNS" != "$ALB_DNS" ]; then
  ETAG=$(aws cloudfront get-distribution-config --id "$DIST_ID" --query ETag --output text)
  aws cloudfront get-distribution-config --id "$DIST_ID" --query DistributionConfig --output json \
    | sed "s|$OLD_DNS|$ALB_DNS|g" > /tmp/cf-updated.json
  aws cloudfront update-distribution --id "$DIST_ID" --if-match "$ETAG" \
    --distribution-config file:///tmp/cf-updated.json >/dev/null
  echo "  Distribution updated; deploying to edge locations (5–15 min)..."
  aws cloudfront wait distribution-deployed --id "$DIST_ID"
  echo "  ✅ Distribution deployed"
else
  echo "  ✅ Distribution already points at the current ALB."
fi
