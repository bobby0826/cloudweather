#!/usr/bin/env bash
# Points CloudFront at the CURRENT load balancer using create-before-destroy:
#   1. create a new VPC origin for the current ALB (an in-use VPC origin can't be modified)
#   2. switch the distribution's API origin to it
#   3. delete the old, now-unused VPC origin
# Safe to re-run: does nothing if CloudFront already points at the current ALB.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_login

IDS="$REPO_ROOT/infrastructure/.cloudfront-ids"
if [ ! -f "$IDS" ]; then echo "  ⏭️  No CloudFront IDs file; skipping."; exit 0; fi
source "$IDS"

ALB=$(alb_arn); require_value "load balancer" "$ALB"
ALB_DNS=$(aws elbv2 describe-load-balancers --load-balancer-arns "$ALB" --query "LoadBalancers[0].DNSName" --output text)
OLD_ID="$VPC_ORIGIN_ID"

# 1. Make sure a VPC origin exists for the CURRENT ALB
CURRENT=$(aws cloudfront get-vpc-origin --id "$OLD_ID" --query "VpcOrigin.VpcOriginEndpointConfig.Arn" --output text 2>/dev/null || echo "None")
if [ "$CURRENT" = "$ALB" ]; then
  TARGET_ID="$OLD_ID"
  echo "  VPC origin already points at the current ALB."
else
  echo "  Creating a new VPC origin for the new ALB (10-15 min)..."
  TARGET_ID=$(aws cloudfront create-vpc-origin \
    --vpc-origin-endpoint-config "{\"Name\":\"cloudweather-alb-$(date +%s)\",\"Arn\":\"$ALB\",\"HTTPPort\":80,\"HTTPSPort\":443,\"OriginProtocolPolicy\":\"http-only\",\"OriginSslProtocols\":{\"Quantity\":1,\"Items\":[\"TLSv1.2\"]}}" \
    --query "VpcOrigin.Id" --output text)
fi
until [ "$(aws cloudfront get-vpc-origin --id "$TARGET_ID" --query VpcOrigin.Status --output text)" = "Deployed" ]; do
  echo "  ...VPC origin still deploying"; sleep 30
done
echo "  ✅ VPC origin $TARGET_ID deployed"

# 2. Point the distribution's API origin at it
CFG_ID=$(aws cloudfront get-distribution-config --id "$DIST_ID" --query "DistributionConfig.Origins.Items[?Id=='alb-api'].VpcOriginConfig.VpcOriginId | [0]" --output text)
CFG_DNS=$(aws cloudfront get-distribution-config --id "$DIST_ID" --query "DistributionConfig.Origins.Items[?Id=='alb-api'].DomainName | [0]" --output text)
if [ "$CFG_ID" != "$TARGET_ID" ] || [ "$CFG_DNS" != "$ALB_DNS" ]; then
  ETAG=$(aws cloudfront get-distribution-config --id "$DIST_ID" --query ETag --output text)
  aws cloudfront get-distribution-config --id "$DIST_ID" --query DistributionConfig --output json \
    | sed -e "s|$CFG_DNS|$ALB_DNS|g" -e "s|$CFG_ID|$TARGET_ID|g" > /tmp/cf-updated.json
  aws cloudfront update-distribution --id "$DIST_ID" --if-match "$ETAG" \
    --distribution-config file:///tmp/cf-updated.json >/dev/null
  echo "  Distribution switched to the new origin; deploying (5-15 min)..."
  aws cloudfront wait distribution-deployed --id "$DIST_ID"
  echo "  ✅ Distribution deployed"
else
  echo "  ✅ Distribution already points at the current ALB."
fi

# Remember the current VPC origin ID for next time
sed -i "s|^VPC_ORIGIN_ID=.*|VPC_ORIGIN_ID=$TARGET_ID|" "$IDS"

# 3. Delete the old, now-unused VPC origin (free either way; this just keeps things tidy)
if [ "$OLD_ID" != "$TARGET_ID" ]; then
  OLD_ETAG=$(aws cloudfront get-vpc-origin --id "$OLD_ID" --query ETag --output text 2>/dev/null || true)
  if [ -n "$OLD_ETAG" ] && aws cloudfront delete-vpc-origin --id "$OLD_ID" --if-match "$OLD_ETAG" >/dev/null 2>&1; then
    echo "  🧹 Old VPC origin $OLD_ID is being deleted"
  else
    echo "  (Old VPC origin $OLD_ID not deleted; harmless and free, can be removed later)"
  fi
fi
