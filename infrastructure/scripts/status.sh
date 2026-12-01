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
  echo "✅ Nothing is billing by the hour."
else
  echo "💲 Something is running and using credits. Run ./infrastructure/scripts/stop.sh if you're done."
fi
