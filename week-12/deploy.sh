#!/bin/bash
# Week 12: build the whole environment, deploy through GitHub Actions, verify it.
set -e
cd "$(dirname "$0")"
R=us-east-1

echo "=== 1/4 Terraform apply ==="
terraform init -input=false
terraform apply -auto-approve
ALB=$(terraform output -raw alb_url)

echo "=== 2/4 Commit and push (this triggers GitHub Actions) ==="
cd ..
git add week-12 propertylite .github
git commit -m "Week 12: consolidated capstone in Terraform, app reads from RDS" || echo "(nothing new to commit)"
git push origin main
cd week-12

echo "=== 3/4 Waiting for the new version to go live (usually 4 to 8 min) ==="
live=no
for i in $(seq 1 60); do
  out=$(curl -s --max-time 5 "$ALB/health" || true)
  echo "$(date +%T) $out"
  if echo "$out" | grep -q '"version"'; then live=yes; break; fi
  sleep 15
done
if [ "$live" != yes ]; then
  echo "Not live after 15 min. Check the GitHub Actions tab for the error."
  exit 1
fi

echo "=== 4/4 Checks ==="
echo "--- /properties/R100234 (served from RDS):"
curl -s "$ALB/properties/R100234"; echo
echo "--- Task definition env vs secrets (no password value should appear):"
aws ecs describe-task-definition --task-definition propertylite --region $R --no-cli-pager \
  --query "taskDefinition.containerDefinitions[0].{env:environment,secrets:secrets}"
echo
echo "DONE. ALB URL: $ALB"
echo "Next: bash dr-drill.sh"
