#!/bin/bash
set -euo pipefail

# ===== Configuration =====
RESOURCE_GROUP="apps"
LOCATION="koreacentral"
ACR_NAME="eundunhealthacr"
APP_ENV="eundunhealth-env"
APP_NAME="eundunhealth-api"
IMAGE_TAG="${1:-latest}"
BACKEND_DIR="C:/programming/apps/eundunHealth/backend"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo ""
echo "========================================="
echo "  eundunHealth API - Azure Deployment"
echo "========================================="
echo "  Image tag: ${IMAGE_TAG}"
echo ""

# ===== Step 1: Build Fat JAR locally =====
echo "[1/5] Building Fat JAR..."
cd "${BACKEND_DIR}" && ./gradlew shadowJar --no-daemon

# ===== Step 2: Docker build locally =====
echo "[2/5] Building Docker image..."
cp "${SCRIPT_DIR}/Dockerfile" "${BACKEND_DIR}/Dockerfile"
cp "${SCRIPT_DIR}/.dockerignore" "${BACKEND_DIR}/.dockerignore"
docker build -t ${ACR_NAME}.azurecr.io/${APP_NAME}:${IMAGE_TAG} "${BACKEND_DIR}"
rm -f "${BACKEND_DIR}/Dockerfile" "${BACKEND_DIR}/.dockerignore"

# ===== Step 3: Push to ACR =====
echo "[3/5] Pushing to Azure Container Registry..."
az acr login --name ${ACR_NAME}
docker push ${ACR_NAME}.azurecr.io/${APP_NAME}:${IMAGE_TAG}

# ===== Step 4: Deploy / Update =====
echo "[4/5] Deploying container app..."
if az containerapp show --name $APP_NAME --resource-group $RESOURCE_GROUP --output none 2>/dev/null; then
    az containerapp update \
        --name $APP_NAME \
        --resource-group $RESOURCE_GROUP \
        --image ${ACR_NAME}.azurecr.io/${APP_NAME}:${IMAGE_TAG} \
        --output none
else
    az containerapp create \
        --name $APP_NAME \
        --resource-group $RESOURCE_GROUP \
        --environment $APP_ENV \
        --image ${ACR_NAME}.azurecr.io/${APP_NAME}:${IMAGE_TAG} \
        --registry-server ${ACR_NAME}.azurecr.io \
        --target-port 8080 \
        --ingress external \
        --min-replicas 0 \
        --max-replicas 1 \
        --cpu 0.25 \
        --memory 0.5Gi \
        --env-vars \
            AZURE_DB_URL="jdbc:postgresql://healthapp.postgres.database.azure.com:5432/postgres?ssl=true&sslmode=require" \
            AZURE_DB_USER="gunny" \
            AZURE_DB_PASSWORD=secretref:db-password \
            SUPABASE_JWT_SECRET=secretref:jwt-secret \
            SUPABASE_URL="https://hcowzkqapzlvrvmawfcd.supabase.co" \
            ENV="production" \
        --secrets \
            db-password="REPLACE_WITH_DB_PASSWORD" \
            jwt-secret="REPLACE_WITH_JWT_SECRET" \
        --output none
fi

# ===== Step 5: Verify =====
echo "[5/5] Verifying deployment..."
FQDN=$(az containerapp show --name $APP_NAME --resource-group $RESOURCE_GROUP --query "properties.configuration.ingress.fqdn" -o tsv)

echo ""
echo "========================================="
echo "  Deployment Complete!"
echo "========================================="
echo ""
echo "  API URL:      https://${FQDN}"
echo "  Health check: https://${FQDN}/health"
echo ""
echo "  local.properties:"
echo "  BACKEND_BASE_URL=https://${FQDN}/"
echo ""
