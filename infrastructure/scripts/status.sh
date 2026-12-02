#!/usr/bin/env bash
# Shows anything in the account that bills by the hour.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_login

TASKS=$(aws ecs list-tasks --cluster "$CLUSTER" --desired-status RUNNING --query "length(taskArns)" --output text 2>/dev/null || echo 0)
ALBS=$(aws elbv2 describe-load-balancers --query "length(LoadBalancers)" --output text)
NATS=$(aws ec2 describe-nat-gateways --query "length(NatGateways[?State!='deleted'])" --output text)
EIPS=$(aws ec2 describe-addresses --query "length(Addresses)" --output text)

echo "=== Hourly-billed resources in $AWS_REGION ==="
printf "  Running ECS tasks : %s\n" "$TASKS"
printf "  Load balancers    : %s\n" "$ALBS"
printf "  NAT gateways      : %s\n" "$NATS"
printf "  Elastic IPs       : %s\n" "$EIPS"
if [ "$TASKS" = "0" ] && [ "$ALBS" = "0" ] && [ "$NATS" = "0" ] && [ "$EIPS" = "0" ]; then
  echo "✅ Fully stopped. Nothing is billing by the hour."
elif [ "$TASKS" = "0" ] && [ "$ALBS" = "1" ] && [ "$NATS" = "0" ] && [ "$EIPS" = "0" ]; then
  echo "⏸  Paused: only the idle load balancer is billing (~\$0.55/day)."
  echo "   Resume: start.sh (~3 min)   |   \$0/day: stop.sh"
else
  echo "💲 Backend is running and using credits."
  echo "   When done: pause.sh (fast resume) or stop.sh (\$0/day)"
fi
