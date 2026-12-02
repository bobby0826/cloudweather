#!/usr/bin/env bash
# Creates/updates the SNS topic, 3 CloudWatch alarms and the dashboard for the CURRENT load balancer.
# Safe to re-run (put-* commands overwrite by name).
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_login

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
ALB=$(alb_arn); require_value "load balancer" "$ALB"
TG=$(tg_arn);   require_value "target group" "$TG"
LB_DIM=$(echo "$ALB" | sed 's|.*:loadbalancer/||')
TG_DIM=$(echo "$TG" | sed 's|.*:||')
TOPIC_ARN=$(aws sns create-topic --name cloudweather-alerts --query TopicArn --output text)  # returns existing topic

aws cloudwatch put-metric-alarm --alarm-name cloudweather-unhealthy-targets \
  --alarm-description "A CloudWeather container has been failing health checks for 3 minutes" \
  --namespace AWS/ApplicationELB --metric-name UnHealthyHostCount \
  --dimensions Name=TargetGroup,Value="$TG_DIM" Name=LoadBalancer,Value="$LB_DIM" \
  --statistic Maximum --period 60 --evaluation-periods 3 --threshold 1 \
  --comparison-operator GreaterThanOrEqualToThreshold --treat-missing-data notBreaching \
  --alarm-actions "$TOPIC_ARN" --ok-actions "$TOPIC_ARN"

aws cloudwatch put-metric-alarm --alarm-name cloudweather-no-healthy-targets \
  --alarm-description "CRITICAL: CloudWeather has zero healthy containers - site is down" \
  --namespace AWS/ApplicationELB --metric-name HealthyHostCount \
  --dimensions Name=TargetGroup,Value="$TG_DIM" Name=LoadBalancer,Value="$LB_DIM" \
  --statistic Minimum --period 60 --evaluation-periods 2 --threshold 1 \
  --comparison-operator LessThanThreshold --treat-missing-data breaching \
  --alarm-actions "$TOPIC_ARN" --ok-actions "$TOPIC_ARN"

aws cloudwatch put-metric-alarm --alarm-name cloudweather-5xx-errors \
  --alarm-description "More than 5 server errors (5xx) from CloudWeather containers in 5 minutes" \
  --namespace AWS/ApplicationELB --metric-name HTTPCode_Target_5XX_Count \
  --dimensions Name=TargetGroup,Value="$TG_DIM" Name=LoadBalancer,Value="$LB_DIM" \
  --statistic Sum --period 300 --evaluation-periods 1 --threshold 5 \
  --comparison-operator GreaterThanThreshold --treat-missing-data notBreaching \
  --alarm-actions "$TOPIC_ARN"

cat > /tmp/dashboard.json <<JSON
{"widgets":[
 {"type":"metric","x":0,"y":0,"width":12,"height":6,"properties":{"title":"Requests per minute","region":"$AWS_REGION","view":"timeSeries","stat":"Sum","period":60,
  "metrics":[["AWS/ApplicationELB","RequestCount","LoadBalancer","$LB_DIM"]]}},
 {"type":"metric","x":12,"y":0,"width":12,"height":6,"properties":{"title":"Response time (seconds)","region":"$AWS_REGION","view":"timeSeries","period":60,
  "metrics":[["AWS/ApplicationELB","TargetResponseTime","LoadBalancer","$LB_DIM",{"stat":"p50","label":"p50 (typical)"}],
             ["AWS/ApplicationELB","TargetResponseTime","LoadBalancer","$LB_DIM",{"stat":"p95","label":"p95 (slowest 5%)"}]]}},
 {"type":"metric","x":0,"y":6,"width":12,"height":6,"properties":{"title":"Container health","region":"$AWS_REGION","view":"timeSeries","period":60,
  "metrics":[["AWS/ApplicationELB","HealthyHostCount","TargetGroup","$TG_DIM","LoadBalancer","$LB_DIM",{"stat":"Minimum","label":"Healthy"}],
             ["AWS/ApplicationELB","UnHealthyHostCount","TargetGroup","$TG_DIM","LoadBalancer","$LB_DIM",{"stat":"Maximum","label":"Unhealthy"}]]}},
 {"type":"metric","x":12,"y":6,"width":12,"height":6,"properties":{"title":"Errors","region":"$AWS_REGION","view":"timeSeries","stat":"Sum","period":60,
  "metrics":[["AWS/ApplicationELB","HTTPCode_Target_4XX_Count","LoadBalancer","$LB_DIM",{"label":"4xx (client errors)"}],
             ["AWS/ApplicationELB","HTTPCode_Target_5XX_Count","LoadBalancer","$LB_DIM",{"label":"5xx from app"}],
             ["AWS/ApplicationELB","HTTPCode_ELB_5XX_Count","LoadBalancer","$LB_DIM",{"label":"5xx from load balancer"}]]}},
 {"type":"metric","x":0,"y":12,"width":12,"height":6,"properties":{"title":"Container CPU and memory (%)","region":"$AWS_REGION","view":"timeSeries","stat":"Average","period":60,
  "metrics":[["AWS/ECS","CPUUtilization","ClusterName","$CLUSTER","ServiceName","$SERVICE",{"label":"CPU %"}],
             ["AWS/ECS","MemoryUtilization","ClusterName","$CLUSTER","ServiceName","$SERVICE",{"label":"Memory %"}]]}},
 {"type":"alarm","x":12,"y":12,"width":12,"height":6,"properties":{"title":"Alarms","alarms":[
  "arn:aws:cloudwatch:$AWS_REGION:$ACCOUNT_ID:alarm:cloudweather-no-healthy-targets",
  "arn:aws:cloudwatch:$AWS_REGION:$ACCOUNT_ID:alarm:cloudweather-unhealthy-targets",
  "arn:aws:cloudwatch:$AWS_REGION:$ACCOUNT_ID:alarm:cloudweather-5xx-errors"]}}
]}
JSON
aws cloudwatch put-dashboard --dashboard-name CloudWeather --dashboard-body file:///tmp/dashboard.json >/dev/null
echo "  ✅ Alarms and dashboard point at the current load balancer"
