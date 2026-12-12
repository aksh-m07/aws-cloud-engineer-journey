# Week 12 Depth Items

## 1. Secrets management

**Before:** the app read a CSV baked into the image, so there was no database password at all. The obvious way to add one would have been an environment variable in the task definition or a Terraform variable, which puts the password in plain text in the AWS console, the Terraform state, and possibly git.

**What I did:**

- `manage_master_user_password = true` on the RDS instance. RDS generates the password and stores it in Secrets Manager as a JSON secret (`username`, `password`). I never see or type it.
- The task definition has a `secrets` entry that points at that secret's ARN and the `password` key. ECS fetches the value when a task starts and sets it as the `DB_PASSWORD` environment variable inside the container only.
- The task execution role has an inline policy that allows `secretsmanager:GetSecretValue` on that one secret ARN and nothing else.

**Proof:**

```bash
aws ecs describe-task-definition --task-definition propertylite --region us-east-1 --no-cli-pager \
  --query "taskDefinition.containerDefinitions[0].{env:environment,secrets:secrets}"
```

Result: `environment` only has `DB_HOST`, `DB_NAME`, `DB_USER`. `secrets` has `DB_PASSWORD` with a `valueFrom` ARN, no value.

```bash
curl -s $ALB/properties/R100234
```

Result: the listing comes back from RDS, which proves the container got the password at runtime.

**What I'd add next:** turn on automatic rotation. Running tasks keep the old value until they restart, so rotation needs a forced redeploy (or the app reading the secret itself) to pick up the new password.

## 2. Disaster recovery runbook: AZ failure

**Setup:** 2 Fargate tasks, one in us-east-1a and one in us-east-1b, behind the ALB. The service wants `desired_count = 2`.

**Simulation:** stop every task running in us-east-1a with `aws ecs stop-task`, while a loop curls the ALB once a second.

**What happened (measured on 2026-12-11, raw output in `dr-results.txt` and `traffic.log`):**

| Event | Time |
|---|---|
| Traffic loop started (1 request per second to `/properties`) | 17:12:33 |
| Stopped both tasks running in us-east-1a | 17:12:42 and 17:12:43 |
| Healthy targets dropped to 1 | 17:12:56 |
| Healthy targets back to 2 | 17:13:18 |

- **Failed requests during the drill:** 0 out of 39. The task in us-east-1b kept serving the whole time.
- **RTO (user facing):** 0 seconds. No user saw an error.
- **RTO (full capacity back):** 39 seconds from stopping the tasks until 2 healthy targets, with about 22 seconds running on a single task.
- **RPO:** 0. The tasks are stateless, and every listing lives in RDS, which wasn't touched.

**Caveat on the numbers:** I ran the drill right after the pipeline deploy, while ECS was still finishing its rolling update. That's why there were 3 healthy targets at the start and two tasks in us-east-1a got stopped. Part of the quick recovery probably came from the deployment's newest task finishing, not only from ECS launching a replacement. A rerun on a fully settled service would give a more conservative full capacity time, likely 1 to 2 minutes since a new Fargate task has to pull the image and pass two health checks.

**Runbook (what to do if an AZ really fails):**

1. Check the dashboard's "Healthy tasks behind the ALB" widget. If it drops to 1, confirm which AZ in the ECS service events.
2. Do nothing to the service at first: ECS replaces tasks automatically and the ALB routes around the failed AZ.
3. If replacements keep landing in the bad AZ, update the service to use only the healthy AZ's private subnet.
4. If the failed AZ is the one with the NAT gateway, new tasks can't pull images or read the secret. Running tasks keep serving. Fix by adding a second NAT gateway (`single_nat_gateway = false`) and applying.
5. If the failed AZ holds the RDS instance (single AZ), the API returns errors until RDS is restored with point in time recovery from the automated backup (backup retention is 1 day). Expected RPO up to about 5 minutes. I did not measure this restore.

**Limits of this test:** the AZ didn't actually fail, so ECS may have placed the replacement back in us-east-1a. A real outage would also take out the NAT gateway or RDS if they live in that AZ, which is why steps 4 and 5 exist. The production fixes are Multi AZ RDS and one NAT gateway per AZ, both of which cost more.
