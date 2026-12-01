#!/usr/bin/env bash
# Takes the backend offline: deletes the ECS service and the ALB (the hourly-billed parts).
# Keeps the free parts: VPC, security groups, cluster, task definition, target group, ECR image, secret.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_login

echo "▶ 1/2 ECS service"
STATUS=$(service_status)
if [ "$STATUS" = "ACTIVE" ]; then
  aws ecs delete-service --cluster "$CLUSTER" --service "$SERVICE" --force >/dev/null
  echo "  Deleting; waiting for containers to stop..."
  aws ecs wait services-inactive --cluster "$CLUSTER" --services "$SERVICE"
  echo "  ✅ Service deleted"
elif [ "$STATUS" = "DRAINING" ]; then
  echo "  Already shutting down; waiting..."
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
