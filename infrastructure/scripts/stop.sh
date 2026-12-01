#!/usr/bin/env bash
# FULL TEARDOWN of hourly-billed parts: deletes the ECS service and the ALB.
# Refuses to delete the ALB while a CloudFront VPC origin still points at it (use pause.sh instead).
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_login

ALB=$(alb_arn)
if [ "$ALB" != "None" ]; then
  LINKED=$(aws cloudfront list-vpc-origins --query "VpcOriginList.Items[?Arn=='$ALB'].Id" --output text 2>/dev/null || true)
  if [ -n "$LINKED" ] && [ "$LINKED" != "None" ]; then
    echo "⛔ CloudFront VPC origin ($LINKED) still uses this ALB."
    echo "   Use ./infrastructure/scripts/pause.sh for day-to-day stopping."
    echo "   Full teardown of CloudFront happens in Phase 10 cleanup."
    exit 1
  fi
fi

echo "▶ 1/2 ECS service"
STATUS=$(service_status)
if [ "$STATUS" = "ACTIVE" ] || [ "$STATUS" = "DRAINING" ]; then
  [ "$STATUS" = "ACTIVE" ] && aws ecs delete-service --cluster "$CLUSTER" --service "$SERVICE" --force >/dev/null
  echo "  Waiting for containers to stop..."
  aws ecs wait services-inactive --cluster "$CLUSTER" --services "$SERVICE"
  echo "  ✅ Service deleted"
else
  echo "  Not running."
fi

echo "▶ 2/2 Load balancer"
if [ "$ALB" != "None" ]; then
  aws elbv2 delete-load-balancer --load-balancer-arn "$ALB"
  aws elbv2 wait load-balancers-deleted --load-balancer-arns "$ALB"
  echo "  ✅ ALB deleted"
else
  echo "  Not running."
fi
echo
"$(dirname "${BASH_SOURCE[0]}")/status.sh"
