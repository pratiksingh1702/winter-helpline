#!/usr/bin/env bash
set -euo pipefail

STACK_NAME="${1:-winter-helpline-dev}"
REGION="${2:-ap-south-1}"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
AUDIO_BUCKET="wh-audio-dev-${ACCOUNT_ID}"

echo "Emptying audio bucket s3://${AUDIO_BUCKET} (if it exists)..."
aws s3 rm "s3://${AUDIO_BUCKET}" --recursive --region "${REGION}" || true

echo "Deleting SAM stack ${STACK_NAME} in ${REGION}..."
sam delete --stack-name "${STACK_NAME}" --region "${REGION}" --no-prompts
echo "Teardown complete."
