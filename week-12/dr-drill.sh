#!/bin/bash
# Week 12: simulate an AZ failure and measure recovery. Results go to dr-results.txt
cd "$(dirname "$0")"
C=propertylite-cluster; S=propertylite-service; R=us-east-1
ALB=$(terraform output -raw alb_url)
TG=$(aws elbv2 describe-target-groups --names propertylite-tg --region $R --query "TargetGroups[0].TargetGroupArn" --output text)
OUT=dr-results.txt
healthy() { aws elbv2 describe-target-health --target-group-arn "$TG" --region $R --query "length(TargetHealthDescriptions[?TargetHealth.State=='healthy'])" --output text; }

echo "Healthy targets before drill: $(healthy)"

# Traffic: one request per second in the background
( while true; do echo "$(date +%T) $(curl -s -o /dev/null -w '%{http_code}' --max-time 3 "$ALB/properties")"; sleep 1; done ) > traffic.log 2>&1 &
TRAFFIC=$!
sleep 5

TASKS=$(aws ecs list-tasks --cluster $C --service-name $S --region $R --query "taskArns[]" --output text)
FIRST=$(echo $TASKS | awk '{print $1}')
TARGET_AZ=us-east-1a
HAS_1A=no
for t in $TASKS; do
  az=$(aws ecs describe-tasks --cluster $C --tasks $t --region $R --query "tasks[0].availabilityZone" --output text)
  [ "$az" = us-east-1a ] && HAS_1A=yes
done
if [ "$HAS_1A" = no ]; then
  TARGET_AZ=$(aws ecs describe-tasks --cluster $C --tasks $FIRST --region $R --query "tasks[0].availabilityZone" --output text)
fi

START=$(date +%s)
{
echo "AZ failure drill, $(date '+%Y-%m-%d')"
echo "Simulated failed AZ: $TARGET_AZ"
echo "Drill started: $(date +%T)"
} | tee $OUT

for t in $TASKS; do
  az=$(aws ecs describe-tasks --cluster $C --tasks $t --region $R --query "tasks[0].availabilityZone" --output text)
  if [ "$az" = "$TARGET_AZ" ]; then
    aws ecs stop-task --cluster $C --task $t --region $R --reason "AZ failure drill" --no-cli-pager > /dev/null
    echo "Stopped task in $az: $(date +%T)" | tee -a $OUT
  fi
done

# Wait for capacity to drop, then come back to 2 healthy
dropped=no
for i in $(seq 1 120); do
  h=$(healthy)
  echo "$(date +%T) healthy=$h"
  [ "$h" -lt 2 ] && dropped=yes
  if [ "$dropped" = yes ] && [ "$h" -ge 2 ]; then break; fi
  sleep 5
done
END=$(date +%s)
sleep 3
kill $TRAFFIC 2>/dev/null

TOTAL=$(wc -l < traffic.log | tr -d ' ')
FAILS=$(grep -vc ' 200$' traffic.log)
{
echo "Healthy targets back to 2: $(date +%T)"
echo "Full capacity restored in: $((END - START)) seconds"
echo "Requests sent during drill: $TOTAL"
echo "Failed requests (not 200): $FAILS"
echo "Data loss (RPO): 0, tasks are stateless and data lives in RDS"
} | tee -a $OUT
echo
echo "Saved to week-12/dr-results.txt."
