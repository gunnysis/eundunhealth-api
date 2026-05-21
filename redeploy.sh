#!/bin/bash
set -euo pipefail

# Quick redeploy: rebuild and update container app
ACR_NAME="eundunhealthacr"
APP_NAME="eundunhealth-api"
RESOURCE_GROUP="apps"
IMAGE_TAG="${1:-latest}"
BACKEND_DIR="C:/programming/apps/eundunHealth/backend"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "Rebuilding and redeploying ${APP_NAME}:${IMAGE_TAG}..."

# Build Fat JAR
cd "${BACKEND_DIR}" && ./gradlew shadowJar --no-daemon

# Docker build
cp "${SCRIPT_DIR}/Dockerfile" "${BACKEND_DIR}/Dockerfile"
cp "${SCRIPT_DIR}/.dockerignore" "${BACKEND_DIR}/.dockerignore"
docker build -t ${ACR_NAME}.azurecr.io/${APP_NAME}:${IMAGE_TAG} "${BACKEND_DIR}"
rm -f "${BACKEND_DIR}/Dockerfile" "${BACKEND_DIR}/.dockerignore"

# Push & Update
az acr login --name ${ACR_NAME}
docker push ${ACR_NAME}.azurecr.io/${APP_NAME}:${IMAGE_TAG}
az containerapp update \
    --name $APP_NAME \
    --resource-group $RESOURCE_GROUP \
    --image ${ACR_NAME}.azurecr.io/${APP_NAME}:${IMAGE_TAG} \
    --output none

FQDN=$(az containerapp show --name $APP_NAME --resource-group $RESOURCE_GROUP --query "properties.configuration.ingress.fqdn" -o tsv)
echo ""
echo "Redeployed! https://${FQDN}/health"
