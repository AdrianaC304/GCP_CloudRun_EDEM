#!/usr/bin/env bash
# Shared variables. Load them in every new terminal with:
#   source setup/00_env.sh

# tr -d '\r': on Windows (Git Bash) gcloud ends its output with an invisible \r
export PROJECT_ID="$(gcloud config get-value project 2>/dev/null | tr -d '\r')"
export PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)' | tr -d '\r')"
export REGION="europe-west1"

# Your name, taken from your Google account (ana.lopez@gmail.com -> analopez).
# To choose another one: export STUDENT=ana   before   source setup/00_env.sh
ACCOUNT_NAME="$(gcloud config get-value account 2>/dev/null | cut -d@ -f1)"
export STUDENT="${STUDENT:-$(echo "$ACCOUNT_NAME" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9-')}"

# Everyone in your group works in the same project, so every resource you
# create carries your name: that way nobody overwrites anybody else's.
export LANDING_BUCKET="landing-${STUDENT}"
export DATASET="lab_${STUDENT//-/_}"          # BigQuery doesn't allow "-" in dataset names
export FUNCTION_NAME="on-upload-${STUDENT}"
export JOB_NAME="daily-kpis-${STUDENT}"
export SERVICE_NAME="sales-dashboard-${STUDENT}"
export SCHEDULER_NAME="daily-kpis-nightly-${STUDENT}"

# Shared by the whole project (created by the teacher).
export AR_REPO="cloud-run-source-deploy"

# One service account per component: least privilege.
export FN_SA="fn-on-upload@${PROJECT_ID}.iam.gserviceaccount.com"
export JOB_SA="job-daily-kpis@${PROJECT_ID}.iam.gserviceaccount.com"
export DASH_SA="run-dashboard@${PROJECT_ID}.iam.gserviceaccount.com"
export SCHED_SA="scheduler-kpis@${PROJECT_ID}.iam.gserviceaccount.com"

gcloud config set run/region "$REGION" --quiet >/dev/null 2>&1
echo "Project: $PROJECT_ID ($PROJECT_NUMBER) · region: $REGION"
echo "Student: $STUDENT  (dataset: $DATASET · bucket: $LANDING_BUCKET)"
# Cloud Run service names are limited to 49 characters ("sales-dashboard-" + your name).
if [ "${#STUDENT}" -gt 30 ]; then
  echo "WARNING: your name '$STUDENT' is too long. Choose a shorter one and load the variables again:"
  echo "   export STUDENT=ana && source setup/00_env.sh"
fi
