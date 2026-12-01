#!/usr/bin/env bash
# Shared settings and helper functions for CloudWeather scripts.
set -euo pipefail

export AWS_PAGER=""
export AWS_REGION="${AWS_REGION:-us-east-2}"

CLUSTER="cloudweather"
SERVICE="cloudweather-service"
TASK_FAMILY="cloudweather-backend"
ALB_NAME="cloudweather-alb"
TG_NAME="cloudweather-tg"
REPO="cloudweather-backend"
DESIRED_COUNT="${DESIRED_COUNT:-2}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

require_login() {
  if ! aws sts get-caller-identity >/dev/null 2>&1; then
    echo "❌ Not logged in to AWS (or session expired). Run: aws login --remote" >&2
    exit 1
  fi
}

require_value() {  # usage: require_value "description" "$VALUE"
  if [ -z "$2" ] || [ "$2" = "None" ]; then
    echo "❌ Could not find $1. Has it been created?" >&2
    exit 1
  fi
}

vpc_id()    { aws ec2 describe-vpcs --filters "Name=tag:Name,Values=cloudweather-vpc" --query "Vpcs[0].VpcId" --output text; }
subnet_id() { aws ec2 describe-subnets --filters "Name=tag:Name,Values=$1" --query "Subnets[0].SubnetId" --output text; }
sg_id()     { aws ec2 describe-security-groups --filters "Name=group-name,Values=$1" --query "SecurityGroups[0].GroupId" --output text; }
alb_arn()   { aws elbv2 describe-load-balancers --names "$ALB_NAME" --query "LoadBalancers[0].LoadBalancerArn" --output text 2>/dev/null || echo "None"; }
tg_arn()    { aws elbv2 describe-target-groups --names "$TG_NAME" --query "TargetGroups[0].TargetGroupArn" --output text 2>/dev/null || echo "None"; }

service_status() {
  local s
  s=$(aws ecs describe-services --cluster "$CLUSTER" --services "$SERVICE" --query "services[0].status" --output text 2>/dev/null || true)
  [ -z "$s" ] && s="None"
  echo "$s"
}
ALARMS="cloudweather-unhealthy-targets cloudweather-no-healthy-targets cloudweather-5xx-errors"
ALARMS="cloudweather-unhealthy-targets cloudweather-no-healthy-targets cloudweather-5xx-errors"
