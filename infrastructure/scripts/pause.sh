#!/usr/bin/env bash
# Pauses the backend: scales containers to 0 but KEEPS the ALB (CloudFront's VPC origin depends on it).
# 💲 Idle ALB ~ $0.55/day. Resume with ./infrastructure/scripts/start.sh (~3 minutes).
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_login

if [ "$(service_status)" = "ACTIVE" ]; then
  aws cloudwatch disable-alarm-actions --alarm-names $ALARMS 2>/dev/null || true
  echo "🔕 Alarms muted for the pause"
  aws cloudwatch disable-alarm-actions --alarm-names $ALARMS 2>/dev/null || true
  echo "🔕 Alarms muted for the pause"
  aws ecs update-service --cluster "$CLUSTER" --service "$SERVICE" --desired-count 0 >/dev/null
  echo "Scaling containers to 0..."
  aws ecs wait services-stable --cluster "$CLUSTER" --services "$SERVICE"
  echo "✅ Containers stopped (ALB kept for CloudFront)"
else
  echo "Service not running."
fi
echo
"$(dirname "${BASH_SOURCE[0]}")/status.sh"
