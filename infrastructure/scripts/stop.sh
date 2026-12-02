#!/usr/bin/env bash
# FULL STOP ($0/hour): mutes alarms, deletes the ECS service and the ALB.
# Keeps all free resources (VPC, SGs, cluster, task definition, target group, ECR, secret, S3, CloudFront).
# The next start.sh recreates the ALB and reconnects CloudFront automatically (~20–25 min).
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_login

aws cloudwatch disable-alarm-actions --alarm-names $ALARMS 2>/dev/null || true
echo "🔕 Alarms muted"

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
ALB=$(alb_arn)
if [ "$ALB" != "None" ]; then
  aws elbv2 delete-load-balancer --load-balancer-arn "$ALB"
  aws elbv2 wait load-balancers-deleted --load-balancer-arns "$ALB"
  echo "  ✅ ALB deleted"
else
  echo "  Not running."
fi
echo
"$(dirname "${BASH_SOURCE[0]}")/status.sh"
