#!/usr/bin/env bash
# Brings the backend online: internal ALB + listener rule + ECS service (2 tasks across 2 AZs),
# then points monitoring and CloudFront at the current ALB.
# 💲 Starts hourly billing (~$0.06/hour). When done: pause.sh (fast resume) or stop.sh ($0/day).
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_login
SCRIPTS="$(dirname "${BASH_SOURCE[0]}")"

VPC_ID=$(vpc_id);                                     require_value "VPC" "$VPC_ID"
PRIV_A=$(subnet_id "cloudweather-subnet-private1-*"); require_value "private subnet A" "$PRIV_A"
PRIV_B=$(subnet_id "cloudweather-subnet-private2-*"); require_value "private subnet B" "$PRIV_B"
PUB_A=$(subnet_id "cloudweather-subnet-public1-*");   require_value "public subnet A" "$PUB_A"
PUB_B=$(subnet_id "cloudweather-subnet-public2-*");   require_value "public subnet B" "$PUB_B"
ALB_SG=$(sg_id cloudweather-alb-sg);                  require_value "ALB security group" "$ALB_SG"
ECS_SG=$(sg_id cloudweather-ecs-sg);                  require_value "ECS security group" "$ECS_SG"
TG=$(tg_arn);                                         require_value "target group" "$TG"

echo "▶ 1/5 Load balancer"
ALB=$(alb_arn)
if [ "$ALB" = "None" ]; then
  echo "  Creating internal ALB (💲 billing starts)..."
  ALB=$(aws elbv2 create-load-balancer --name "$ALB_NAME" --type application --scheme internal \
        --subnets "$PRIV_A" "$PRIV_B" --security-groups "$ALB_SG" --ip-address-type ipv4 \
        --query "LoadBalancers[0].LoadBalancerArn" --output text)
  aws elbv2 modify-load-balancer-attributes --load-balancer-arn "$ALB" \
    --attributes Key=routing.http.drop_invalid_header_fields.enabled,Value=true >/dev/null
else
  echo "  Already exists."
fi
aws elbv2 wait load-balancer-available --load-balancer-arns "$ALB"
echo "  ✅ ALB active"

echo "▶ 2/5 Listener and /api/* rule"
LISTENER=$(aws elbv2 describe-listeners --load-balancer-arn "$ALB" --query "Listeners[0].ListenerArn" --output text)
if [ "$LISTENER" = "None" ]; then
  LISTENER=$(aws elbv2 create-listener --load-balancer-arn "$ALB" --protocol HTTP --port 80 \
    --default-actions '[{"Type":"fixed-response","FixedResponseConfig":{"StatusCode":"404","ContentType":"application/json","MessageBody":"{\"status\":404,\"error\":\"Not Found\",\"message\":\"Not found.\"}"}}]' \
    --query "Listeners[0].ListenerArn" --output text)
  aws elbv2 create-rule --listener-arn "$LISTENER" --priority 10 \
    --conditions Field=path-pattern,Values='/api/*' \
    --actions Type=forward,TargetGroupArn="$TG" >/dev/null
  echo "  ✅ Listener and rule created"
else
  echo "  Already exists."
fi

echo "▶ 3/5 ECS service ($DESIRED_COUNT tasks)"
STATUS=$(service_status)
if [ "$STATUS" = "DRAINING" ]; then
  echo "  Previous service still shutting down; waiting..."
  aws ecs wait services-inactive --cluster "$CLUSTER" --services "$SERVICE"
  STATUS="INACTIVE"
fi
if [ "$STATUS" = "ACTIVE" ]; then
  aws ecs update-service --cluster "$CLUSTER" --service "$SERVICE" --desired-count "$DESIRED_COUNT" >/dev/null
  echo "  Service exists; desired count set to $DESIRED_COUNT."
else
  echo "  Creating service (💲 billing starts)..."
  aws ecs create-service --cluster "$CLUSTER" --service-name "$SERVICE" \
    --task-definition "$TASK_FAMILY" --desired-count "$DESIRED_COUNT" --launch-type FARGATE \
    --network-configuration "awsvpcConfiguration={subnets=[$PUB_A,$PUB_B],securityGroups=[$ECS_SG],assignPublicIp=ENABLED}" \
    --load-balancers "targetGroupArn=$TG,containerName=cloudweather-backend,containerPort=8080" \
    --health-check-grace-period-seconds 120 \
    --deployment-configuration "maximumPercent=200,minimumHealthyPercent=100,deploymentCircuitBreaker={enable=true,rollback=true}" \
    --enable-ecs-managed-tags --propagate-tags SERVICE >/dev/null
fi
echo "  Waiting for the service to become stable (2–5 minutes)..."
aws ecs wait services-stable --cluster "$CLUSTER" --services "$SERVICE"
echo "  Waiting for the load balancer to report all targets healthy..."
aws elbv2 wait target-in-service --target-group-arn "$TG"
echo "  ✅ All targets healthy"

echo "▶ 4/5 Monitoring"
"$SCRIPTS/setup-monitoring.sh"
aws cloudwatch enable-alarm-actions --alarm-names $ALARMS 2>/dev/null || true
echo "  🔔 Alarms enabled"

echo "▶ 5/5 CloudFront"
"$SCRIPTS/reconnect.sh"

echo
aws elbv2 describe-target-health --target-group-arn "$TG" \
  --query "TargetHealthDescriptions[].{IP:Target.Id, AZ:Target.AvailabilityZone, State:TargetHealth.State}" --output table
IDS="$REPO_ROOT/infrastructure/.cloudfront-ids"
[ -f "$IDS" ] && source "$IDS" && echo "🌐 Live at: https://$CF_DOMAIN"
echo "💲 Backend is ONLINE (~\$0.06/hour). When done: pause.sh (fast resume) or stop.sh (\$0/day)."
