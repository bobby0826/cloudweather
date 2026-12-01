#!/usr/bin/env bash
# Builds the backend image, pushes it to ECR, registers a new task definition revision,
# and (if the service is running) rolls it out with zero downtime.
# Usage: ./infrastructure/scripts/build-and-push.sh 1.0.1
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_login

VERSION="${1:-}"
if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "Usage: $0 <version>   e.g. $0 1.0.1" >&2
  exit 1
fi

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REGISTRY="$ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com"
SECRET_ARN=$(aws secretsmanager describe-secret --secret-id cloudweather/openweather-api-key --query ARN --output text)

echo "▶ Building $REPO:$VERSION (pulling the latest base image for security patches)"
docker build --pull --provenance=false --platform linux/amd64 -t "$REPO:$VERSION" "$REPO_ROOT/backend"

echo "▶ Pushing to ECR"
aws ecr get-login-password | docker login --username AWS --password-stdin "$REGISTRY" >/dev/null
docker tag "$REPO:$VERSION" "$REGISTRY/$REPO:$VERSION"
docker push "$REGISTRY/$REPO:$VERSION"

echo "▶ Registering a task definition for $VERSION"
sed -e "s|ACCOUNT_ID_PLACEHOLDER|$ACCOUNT_ID|g" \
    -e "s|SECRET_ARN_PLACEHOLDER|$SECRET_ARN|g" \
    -e "s|IMAGE_TAG_PLACEHOLDER|$VERSION|g" \
    "$REPO_ROOT/infrastructure/ecs/task-definition.template.json" > /tmp/task-definition.json
REVISION=$(aws ecs register-task-definition --cli-input-json file:///tmp/task-definition.json \
  --query "taskDefinition.revision" --output text)
echo "  ✅ $TASK_FAMILY revision $REVISION uses image $VERSION"

if [ "$(service_status)" = "ACTIVE" ]; then
  echo "▶ Service is running: rolling out $VERSION with zero downtime..."
  aws ecs update-service --cluster "$CLUSTER" --service "$SERVICE" --task-definition "$TASK_FAMILY:$REVISION" >/dev/null
  aws ecs wait services-stable --cluster "$CLUSTER" --services "$SERVICE"
  echo "  ✅ Rollout complete"
else
  echo "Service is offline; start.sh will use revision $REVISION next time."
fi
