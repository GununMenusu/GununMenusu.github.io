#!/usr/bin/env bash
# Günün Menüsü: sets up the small function that stops a monthly subscription renewing after the
# user buys the one-time Premium product (nobody pays twice). Run once in Google Cloud Shell
# (https://shell.cloud.google.com) while signed in as the project owner:
#
#   curl -fsSL https://gununmenusu.github.io/server/close-sub/deploy.sh | bash
#
# Needs the Firebase project on the Blaze plan. Running it again updates the function.
set -euo pipefail

# Everything runs inside main, which is called on the last line: bash has read the whole script
# before the first command starts, so a command that reads standard input cannot swallow the rest
# of it when the script is piped in. No gcloud command stops to ask a question either.
main() {
  export CLOUDSDK_CORE_DISABLE_PROMPTS=1

  local PROJECT=gunun-menusu-2de73
  local REGION=europe-west1
  local NAME=closeSub
  local SA_NAME=play-billing
  local SA="$SA_NAME@$PROJECT.iam.gserviceaccount.com"
  local BASE=https://gununmenusu.github.io/server/close-sub

  local DIR f PN
  DIR="$(mktemp -d)"
  for f in package.json index.js play.js; do
    curl -fsSL "$BASE/$f" -o "$DIR/$f" </dev/null
  done

  gcloud config set project "$PROJECT" >/dev/null </dev/null

  echo "1/4 Google servisleri açılıyor..."
  gcloud services enable cloudfunctions.googleapis.com cloudbuild.googleapis.com \
    artifactregistry.googleapis.com run.googleapis.com androidpublisher.googleapis.com \
    firebaseappcheck.googleapis.com </dev/null

  echo "2/4 Fonksiyonun hesabı hazırlanıyor..."
  gcloud iam service-accounts describe "$SA" >/dev/null 2>&1 </dev/null ||
    gcloud iam service-accounts create "$SA_NAME" --display-name="Google Play abonelik kapatma" </dev/null
  PN="$(gcloud projects describe "$PROJECT" --format='value(projectNumber)' </dev/null)"
  # Newer projects build functions with the Compute Engine default account; it needs the builder role.
  gcloud projects add-iam-policy-binding "$PROJECT" \
    --member="serviceAccount:$PN-compute@developer.gserviceaccount.com" \
    --role=roles/cloudbuild.builds.builder --condition=None >/dev/null </dev/null

  echo "3/4 Fonksiyon yükleniyor (2-3 dakika sürer)..."
  gcloud functions deploy "$NAME" --gen2 --runtime=nodejs22 --region="$REGION" \
    --source="$DIR" --entry-point="$NAME" --trigger-http --allow-unauthenticated \
    --service-account="$SA" --memory=256Mi --max-instances=3 --timeout=30s \
    --set-env-vars="GCLOUD_PROJECT=$PROJECT" </dev/null

  echo
  echo "4/4 Tamam. Son adım Play Console'da:"
  echo "  Kullanıcılar ve izinler > Yeni kullanıcıları davet et > e-posta:"
  echo "  $SA"
  echo "  Uygulama izinleri > Günün Menüsü > 'Siparişleri ve abonelikleri yönet' > Davet et"
}

main "$@"
