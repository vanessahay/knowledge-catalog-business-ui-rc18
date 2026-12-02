#!/usr/bin/env bash
# Copyright 2026 Google LLC
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     https://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#
# deploy-gcp.sh — instalador interativo para o Cloud Run.
# Knowledge Catalog Business Interface (base upstream v1.4.4) + painel RC 18.
#
# O que este script cria/atualiza no projeto informado:
#   - habilita APIs (Cloud Run, Cloud Build, Artifact Registry, Cloud Storage, Resource Manager,
#     BigQuery, Dataplex, Data Lineage);
#   - cria uma conta de serviço dedicada para o runtime e uma conta de serviço dedicada para o
#     Cloud Build (com privilégio mínimo, compatível com projetos onde
#     iam.automaticIamGrantsForDefaultServiceAccounts está ativa);
#   - cria o repositório no Artifact Registry e um bucket regional de staging para o código-fonte;
#   - constrói a imagem no Cloud Build regional e publica o serviço no Cloud Run (modo privado por
#     padrão, compatível com iam.allowedPolicyMemberDomains / IAP, ou público na borda).
#
# Modos de identidade (iguais aos do projeto upstream):
#   1) OAuth do usuário (padrão): cada chamada às APIs usa o token do usuário conectado.
#      A conta de serviço do runtime fica SEM papéis de dados.
#   2) Conta de serviço: todas as chamadas usam a conta de serviço do runtime. Atenção: neste
#      modo todo usuário autorizado a entrar no aplicativo enxerga o que a conta de serviço
#      enxerga. Por isso o script exige a lista de domínios de e-mail permitidos.
#
# Variáveis opcionais para sobrescrever nomes/região de build:
#   PROJECT_ID, REGION, BUILD_REGION, SERVICE_NAME, REPO_NAME, SA_NAME, BUILD_SA_NAME, BUILD_BUCKET

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

echo "=============================================================================="
echo " Knowledge Catalog Business Interface + painel RC 18 — instalador (Cloud Run)"
echo "=============================================================================="

# 1. Projeto ---------------------------------------------------------------------------------
PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project 2>/dev/null || true)}"
if [ -z "$PROJECT_ID" ] || [ "$PROJECT_ID" = "(unset)" ]; then
  read -r -p "ID do projeto GCP de destino: " PROJECT_ID
else
  read -r -p "Projeto detectado [$PROJECT_ID]. Usar este projeto? (S/n): " CONFIRM_PROJ
  if [[ "$CONFIRM_PROJ" =~ ^[Nn]$ ]]; then
    read -r -p "ID do projeto GCP de destino: " PROJECT_ID
  fi
fi
if [ -z "$PROJECT_ID" ]; then
  echo "Erro: o ID do projeto é obrigatório." >&2
  exit 1
fi
if ! [[ "$PROJECT_ID" =~ ^[a-z][a-z0-9-]{4,28}[a-z0-9]$ ]]; then
  echo "Erro: ID de projeto inválido ('$PROJECT_ID')." >&2
  exit 1
fi

# 2. Região ----------------------------------------------------------------------------------
DEFAULT_REGION="${REGION:-us-central1}"
read -r -p "Região do Cloud Run [${DEFAULT_REGION}]: " REGION_INPUT
REGION="${REGION_INPUT:-$DEFAULT_REGION}"
if ! [[ "$REGION" =~ ^[a-z]+-[a-z]+[0-9]+$ ]]; then
  echo "Erro: região inválida ('$REGION'). Exemplo: southamerica-east1 ou us-central1." >&2
  exit 1
fi
BUILD_REGION="${BUILD_REGION:-$REGION}"
if ! [[ "$BUILD_REGION" =~ ^[a-z]+-[a-z]+[0-9]+$ ]]; then
  echo "Erro: região do Cloud Build inválida ('$BUILD_REGION')." >&2
  exit 1
fi

# 3. OAuth Client ID -------------------------------------------------------------------------
read -r -p "OAuth Client ID (tipo Web application, termina em .apps.googleusercontent.com): " CLIENT_ID
if [ -z "$CLIENT_ID" ]; then
  echo "Erro: o OAuth Client ID é obrigatório. Crie um em https://console.cloud.google.com/auth/clients" >&2
  exit 1
fi

# 4. E-mail do administrador -----------------------------------------------------------------
read -r -p "E-mail do administrador do aplicativo: " ADMIN_EMAIL
if [ -z "$ADMIN_EMAIL" ]; then
  echo "Erro: o e-mail do administrador é obrigatório (é o destinatário de feedback e suporte)." >&2
  exit 1
fi

# 5. Modo de identidade ----------------------------------------------------------------------
echo ""
echo "Modo de identidade para as chamadas às APIs do Google Cloud:"
echo "  [1] OAuth do usuário (recomendado): cada pessoa vê apenas o que o próprio IAM permite."
echo "  [2] Conta de serviço: todos os usuários do aplicativo veem o que a conta de serviço vê."
read -r -p "Modo [1]: " AUTH_MODE
AUTH_MODE="${AUTH_MODE:-1}"

IS_SA="false"
ALLOWED_EMAIL_DOMAINS="${ALLOWED_EMAIL_DOMAINS:-}"
if [ "$AUTH_MODE" = "2" ]; then
  IS_SA="true"
  echo ""
  echo "No modo conta de serviço é obrigatório restringir quem pode usar o aplicativo."
  read -r -p "Domínios de e-mail permitidos, separados por vírgula (ex.: suaempresa.com.br): " ALLOWED_EMAIL_DOMAINS
  if [ -z "$ALLOWED_EMAIL_DOMAINS" ]; then
    echo "Erro: informe ao menos um domínio para o modo conta de serviço." >&2
    exit 1
  fi
elif [ "$AUTH_MODE" != "1" ]; then
  echo "Erro: modo inválido (use 1 ou 2)." >&2
  exit 1
fi

# 6. Acesso ao serviço no Cloud Run ----------------------------------------------------------
echo ""
echo "Acesso ao serviço no Cloud Run (camada IAM antes do login da aplicação):"
echo "  [1] Privado (--no-allow-unauthenticated, recomendado): compatível com políticas"
echo "      corporativas (iam.allowedPolicyMemberDomains) e Identity-Aware Proxy (IAP)."
echo "  [2] Público na borda (--allow-unauthenticated): abre direto no navegador sem IAP"
echo "      (as rotas /api continuam exigindo token Google válido)."
read -r -p "Acesso [1]: " ACCESS_MODE
ACCESS_MODE="${ACCESS_MODE:-1}"

INVOKER_MEMBER=""
if [ "$ACCESS_MODE" = "1" ]; then
  CLOUD_RUN_AUTH_FLAG="--no-allow-unauthenticated"
  CLOUD_RUN_ACCESS_LABEL="privado (--no-allow-unauthenticated)"
  echo ""
  echo "No modo privado, apenas identidades com roles/run.invoker (ou IAP) alcançam o serviço."
  read -r -p "Opcional — conceder roles/run.invoker agora (ex.: user:voce@empresa.com, group:time@empresa.com ou Enter para pular): " INVOKER_MEMBER
  if [ -n "$INVOKER_MEMBER" ]; then
    if ! [[ "$INVOKER_MEMBER" =~ ^(user|group|serviceAccount|domain|principal|principalSet):.+ ]]; then
      echo "Erro: no modo privado informe um membro IAM com prefixo user:, group:, serviceAccount:, domain:, principal: ou principalSet: (para exposição pública use a opção [2])." >&2
      exit 1
    fi
  fi
elif [ "$ACCESS_MODE" = "2" ]; then
  CLOUD_RUN_AUTH_FLAG="--allow-unauthenticated"
  CLOUD_RUN_ACCESS_LABEL="público na borda (--allow-unauthenticated)"
else
  echo "Erro: modo de acesso inválido (use 1 ou 2)." >&2
  exit 1
fi

SERVICE_NAME="${SERVICE_NAME:-knowledge-catalog-ui}"
REPO_NAME="${REPO_NAME:-knowledge-catalog-ui-repo}"
SA_NAME="${SA_NAME:-kc-business-ui-run}"
BUILD_SA_NAME="${BUILD_SA_NAME:-kc-business-ui-build}"
SA_EMAIL="${SA_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"
BUILD_SA_EMAIL="${BUILD_SA_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"
# Sufixo curto (-cb-) mantém o nome <= 63 caracteres para qualquer projeto (<=30) e região (<=23).
BUILD_BUCKET="${BUILD_BUCKET:-${PROJECT_ID}-cb-${BUILD_REGION}}"

if [ "${#BUILD_BUCKET}" -gt 63 ] || ! [[ "$BUILD_BUCKET" =~ ^[a-z0-9][a-z0-9._-]{1,61}[a-z0-9]$ ]]; then
  echo "Erro: nome de bucket de staging inválido ('$BUILD_BUCKET'). Defina BUILD_BUCKET com até 63 caracteres." >&2
  exit 1
fi

echo ""
echo "------------------------------------------------------------------------------"
echo " Projeto            : $PROJECT_ID"
echo " Região             : $REGION (Cloud Build: $BUILD_REGION)"
echo " Serviço Cloud Run  : $SERVICE_NAME"
echo " Acesso Cloud Run   : $CLOUD_RUN_ACCESS_LABEL"
[ -n "$INVOKER_MEMBER" ] && echo " Invoker inicial    : $INVOKER_MEMBER"
echo " Conta de runtime   : $SA_EMAIL"
echo " Conta de build     : $BUILD_SA_EMAIL"
echo " Bucket de staging  : gs://${BUILD_BUCKET}"
echo " OAuth Client ID    : $CLIENT_ID"
echo " Administrador      : $ADMIN_EMAIL"
echo " Modo conta serviço : $IS_SA"
[ -n "$ALLOWED_EMAIL_DOMAINS" ] && echo " Domínios permitidos: $ALLOWED_EMAIL_DOMAINS"
echo "------------------------------------------------------------------------------"
read -r -p "Prosseguir com a criação dos recursos e o deploy? (S/n): " START_CONFIRM
if [[ "$START_CONFIRM" =~ ^[Nn]$ ]]; then
  echo "Cancelado."
  exit 0
fi

echo ""
echo "[1/6] Habilitando APIs..."
gcloud services enable \
  run.googleapis.com \
  cloudbuild.googleapis.com \
  artifactregistry.googleapis.com \
  storage.googleapis.com \
  cloudresourcemanager.googleapis.com \
  bigquery.googleapis.com \
  dataplex.googleapis.com \
  datalineage.googleapis.com \
  --project="$PROJECT_ID"

echo ""
echo "[2/6] Conta de serviço dedicada do runtime ($SA_EMAIL)..."
if ! gcloud iam service-accounts describe "$SA_EMAIL" --project="$PROJECT_ID" >/dev/null 2>&1; then
  gcloud iam service-accounts create "$SA_NAME" \
    --display-name="Knowledge Catalog Business UI (runtime)" \
    --project="$PROJECT_ID"
fi

if [ "$IS_SA" = "true" ]; then
  # Papéis somente de metadados. Leitura de DADOS das tabelas (amostras) não é concedida aqui:
  # se a instituição quiser esse recurso no modo conta de serviço, deve conceder
  # roles/bigquery.dataViewer e roles/bigquery.jobUser de forma consciente.
  for ROLE in \
    roles/browser \
    roles/dataplex.catalogViewer \
    roles/dataplex.viewer \
    roles/dataplex.dataScanDataViewer \
    roles/bigquery.metadataViewer \
    roles/datalineage.viewer; do
    echo "  concedendo $ROLE"
    gcloud projects add-iam-policy-binding "$PROJECT_ID" \
      --member="serviceAccount:${SA_EMAIL}" \
      --role="$ROLE" \
      --condition=None \
      --quiet >/dev/null
  done
else
  echo "  modo OAuth do usuário: a conta de serviço do runtime fica sem papéis de dados."
fi

echo ""
echo "[3/6] Repositório no Artifact Registry ($REPO_NAME) e bucket regional de staging (gs://${BUILD_BUCKET})..."
if ! gcloud artifacts repositories describe "$REPO_NAME" --location="$REGION" --project="$PROJECT_ID" >/dev/null 2>&1; then
  gcloud artifacts repositories create "$REPO_NAME" \
    --repository-format=docker \
    --location="$REGION" \
    --description="Imagens do Knowledge Catalog Business UI" \
    --project="$PROJECT_ID"
fi

if ! gcloud storage buckets describe "gs://${BUILD_BUCKET}" --project="$PROJECT_ID" >/dev/null 2>&1; then
  gcloud storage buckets create "gs://${BUILD_BUCKET}" \
    --project="$PROJECT_ID" \
    --location="$BUILD_REGION" \
    --uniform-bucket-level-access \
    --public-access-prevention \
    --quiet
fi

echo ""
echo "[4/6] Conta de serviço dedicada do Cloud Build ($BUILD_SA_EMAIL)..."
BUILD_SA_CREATED="false"
if ! gcloud iam service-accounts describe "$BUILD_SA_EMAIL" --project="$PROJECT_ID" >/dev/null 2>&1; then
  gcloud iam service-accounts create "$BUILD_SA_NAME" \
    --display-name="Knowledge Catalog Business UI (Cloud Build)" \
    --project="$PROJECT_ID"
  BUILD_SA_CREATED="true"
fi

# Permissões mínimas para o Cloud Build com SA gerenciada pelo usuário (funciona mesmo quando
# iam.automaticIamGrantsForDefaultServiceAccounts está ativa na organização).
gcloud projects add-iam-policy-binding "$PROJECT_ID" \
  --member="serviceAccount:${BUILD_SA_EMAIL}" \
  --role="roles/logging.logWriter" \
  --condition=None \
  --quiet >/dev/null
gcloud storage buckets add-iam-policy-binding "gs://${BUILD_BUCKET}" \
  --member="serviceAccount:${BUILD_SA_EMAIL}" \
  --role="roles/storage.objectViewer" \
  --quiet >/dev/null
gcloud artifacts repositories add-iam-policy-binding "$REPO_NAME" \
  --location="$REGION" \
  --project="$PROJECT_ID" \
  --member="serviceAccount:${BUILD_SA_EMAIL}" \
  --role="roles/artifactregistry.writer" \
  --quiet >/dev/null

if [ "$BUILD_SA_CREATED" = "true" ]; then
  echo "  aguardando propagação do IAM da nova conta de serviço de build (20s)..."
  sleep 20
fi

echo ""
echo "[5/6] Construindo a imagem (Cloud Build em $BUILD_REGION)..."
IMAGE_TAG="${REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO_NAME}/${SERVICE_NAME}:latest"
CLOUDBUILD_CFG="$(mktemp)"
trap 'rm -f "$CLOUDBUILD_CFG"' EXIT
cat > "$CLOUDBUILD_CFG" <<EOF
steps:
  - name: 'gcr.io/cloud-builders/docker'
    args:
      - 'build'
      - '-t'
      - '${IMAGE_TAG}'
      - '.'
images:
  - '${IMAGE_TAG}'
options:
  logging: CLOUD_LOGGING_ONLY
EOF

gcloud builds submit . \
  --region="$BUILD_REGION" \
  --service-account="projects/${PROJECT_ID}/serviceAccounts/${BUILD_SA_EMAIL}" \
  --config="$CLOUDBUILD_CFG" \
  --gcs-source-staging-dir="gs://${BUILD_BUCKET}/source" \
  --project="$PROJECT_ID" \
  --quiet

echo ""
echo "[6/6] Publicando no Cloud Run ($CLOUD_RUN_ACCESS_LABEL)..."
# GOOGLE_OAUTH_CLIENT_ID faz o backend aceitar apenas tokens emitidos para este OAuth Client.
# O delimitador ## permite valores com vírgula (lista de domínios).
ENV_VARS="^##^VITE_API_URL=/api"
ENV_VARS+="##VITE_API_VERSION=v1"
ENV_VARS+="##VITE_ADMIN_EMAIL=${ADMIN_EMAIL}"
ENV_VARS+="##VITE_GOOGLE_PROJECT_ID=${PROJECT_ID}"
ENV_VARS+="##VITE_GOOGLE_CLIENT_ID=${CLIENT_ID}"
ENV_VARS+="##VITE_GOOGLE_REDIRECT_URI=/auth/google/callback"
ENV_VARS+="##VITE_IS_SERVICE_ACCOUNT=${IS_SA}"
ENV_VARS+="##VITE_FEATURE_REQUEST_ACCESS=false"
ENV_VARS+="##GOOGLE_CLOUD_PROJECT_ID=${PROJECT_ID}"
ENV_VARS+="##GCP_LOCATION=global"
ENV_VARS+="##GCP_REGION=global"
ENV_VARS+="##IS_SERVICE_ACCOUNT=${IS_SA}"
ENV_VARS+="##GOOGLE_OAUTH_CLIENT_ID=${CLIENT_ID}"
if [ -n "$ALLOWED_EMAIL_DOMAINS" ]; then
  ENV_VARS+="##ALLOWED_EMAIL_DOMAINS=${ALLOWED_EMAIL_DOMAINS}"
fi

gcloud run deploy "$SERVICE_NAME" \
  --image "$IMAGE_TAG" \
  --service-account="$SA_EMAIL" \
  --platform managed \
  --region "$REGION" \
  "$CLOUD_RUN_AUTH_FLAG" \
  --port 8080 \
  --max-instances=5 \
  --concurrency=80 \
  --timeout=120s \
  --set-env-vars="$ENV_VARS" \
  --project="$PROJECT_ID" \
  --quiet

if [ "$ACCESS_MODE" = "1" ] && [ -n "$INVOKER_MEMBER" ]; then
  echo "Concedendo roles/run.invoker a ${INVOKER_MEMBER}..."
  gcloud run services add-iam-policy-binding "$SERVICE_NAME" \
    --region="$REGION" \
    --project="$PROJECT_ID" \
    --member="$INVOKER_MEMBER" \
    --role="roles/run.invoker" \
    --quiet >/dev/null
fi

SERVICE_URL=$(gcloud run services describe "$SERVICE_NAME" --platform managed --region "$REGION" --format 'value(status.url)' --project="$PROJECT_ID")

echo ""
echo "=============================================================================="
echo " Deploy concluído: $SERVICE_URL"
echo "=============================================================================="
if [ "$ACCESS_MODE" = "1" ]; then
  echo "Serviço publicado em modo PRIVADO (--no-allow-unauthenticated)."
  echo ""
  echo "Como acessar:"
  echo "  - Teste rápido pela sua estação (requer roles/run.invoker na sua conta):"
  echo "      gcloud run services proxy $SERVICE_NAME --region=$REGION --project=$PROJECT_ID"
  echo "    (abre em http://localhost:8080 — cadastre http://localhost:8080 no OAuth Client)"
  echo "  - Produção para navegadores: publique atrás de um Load Balancer com Identity-Aware"
  echo "    Proxy (IAP) e cadastre o domínio HTTPS do Load Balancer no OAuth Client."
  echo ""
  echo "Para conceder acesso a outros usuários ou grupos no Cloud Run:"
  echo "  gcloud run services add-iam-policy-binding $SERVICE_NAME --region=$REGION \\"
  echo "    --project=$PROJECT_ID --member='group:time@suaempresa.com' --role='roles/run.invoker'"
else
  echo "Último passo — no OAuth Client ($CLIENT_ID), em https://console.cloud.google.com/auth/clients:"
  echo "  - Authorized JavaScript origins: $SERVICE_URL"
  echo "  - Authorized redirect URIs     : $SERVICE_URL  e  $SERVICE_URL/auth/google/callback"
fi
echo ""
echo "Se o login funcionar mas as chamadas /api retornarem 401 'not issued for this application',"
echo "confira se GOOGLE_OAUTH_CLIENT_ID no serviço é o mesmo Client ID usado na página."
echo ""
echo "Para ver o painel RC 18 com as 12 dimensões medidas em dados sintéticos, crie a demonstração:"
echo "  PROJECT_ID=$PROJECT_ID ./rc18-kit/criar-demo.sh"
