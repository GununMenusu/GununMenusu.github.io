#!/usr/bin/env bash
# Günün Menüsü: sets up the small function that stops a monthly subscription renewing after the
# user buys the one-time Premium product (nobody pays twice). Run once in Google Cloud Shell
# (https://shell.cloud.google.com) while signed in as the project owner:
#
#   curl -fsSL https://gununmenusu.github.io/server/close-sub/deploy.sh | bash
#
# Needs the Firebase project on the Blaze plan. Running it again updates the function.
set -euo pipefail

PROJECT=gunun-menusu-2de73
REGION=europe-west1
NAME=closeSub
SA_NAME=play-billing
SA="$SA_NAME@$PROJECT.iam.gserviceaccount.com"
BASE=https://gununmenusu.github.io/server/close-sub

DIR="$(mktemp -d)"
for f in package.json index.js play.js; do
  curl -fsSL "$BASE/$f" -o "$DIR/$f"
done

gcloud config set project "$PROJECT" >/dev/null

echo "1/4 Google servisleri açılıyor..."
gcloud services enable cloudfunctions.googleapis.com cloudbuild.googleapis.com \
  artifactregistry.googleapis.com run.googleapis.com androidpublisher.googleapis.com \
  firebaseappcheck.googleapis.com

echo "2/4 Fonksiyonun hesabı hazırlanıyor..."
gcloud iam service-accounts describe "$SA" >/dev/null 2>&1 ||
  gcloud iam service-accounts create "$SA_NAME" --display-name="Google Play abonelik kapatma"
PN="$(gcloud projects describe "$PROJECT" --format='value(projectNumber)')"
# Newer projects build functions with the Compute Engine default account; it needs the builder role.
gcloud projects add-iam-policy-binding "$PROJECT" \
  --member="serviceAccount:$PN-compute@developer.gserviceaccount.com" \
  --role=roles/cloudbuild.builds.builder --condition=None >/dev/null

echo "3/4 Fonksiyon yükleniyor (2-3 dakika sürer)..."
gcloud functions deploy "$NAME" --gen2 --runtime=nodejs22 --region="$REGION" \
  --source="$DIR" --entry-point="$NAME" --trigger-http --allow-unauthenticated \
  --service-account="$SA" --memory=256Mi --max-instances=3 --timeout=30s \
  --set-env-vars="GCLOUD_PROJECT=$PROJECT"

echo
echo "4/4 Tamam. Son adım Play Console'da:"
echo "  Kullanıcılar ve izinler > Yeni kullanıcıları davet et > e-posta:"
echo "  $SA"
echo "  Uygulama izinleri > Günün Menüsü > 'Siparişleri ve abonelikleri yönet' > Davet et"
