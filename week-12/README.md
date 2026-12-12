# Week 12: PropertyLite Capstone

PropertyLite running in production style on AWS: Flask API on ECS Fargate in private subnets, behind an ALB, reading listings from RDS MySQL, with the database password in Secrets Manager. Everything is defined in `main.tf` and code only reaches production through GitHub Actions.

- Architecture and decisions: [architecture.md](architecture.md)
- Depth items (Secrets Manager, DR runbook): [depth-items.md](depth-items.md)
- Walkthrough video: https://youtu.be/pP84fMUXUjU

## Prerequisites

- Terraform and the AWS CLI configured as `Aksh-admin` (us-east-1)
- The GitHub OIDC identity provider from Week 10 already exists in the account

## Setup

```bash
cd week-12
terraform init
terraform apply -var="alert_email=YOUR_EMAIL"
```

Takes about 10 to 15 minutes (RDS is the slow part). Confirm the SNS email subscription.

Then push to `main` (any change under `propertylite/` or `.github/workflows/`). GitHub Actions builds the image, pushes it to ECR, forces a new ECS deployment, and waits until the service is stable.

## Verify

```bash
ALB=$(terraform output -raw alb_url)
curl $ALB/health
curl $ALB/properties
curl $ALB/properties/R100234
```

Expected: `{"status":"ok","version":"2.0"}`, then listings served from RDS.

## Teardown

```bash
cd week-12
terraform destroy -var="alert_email=YOUR_EMAIL"
```

Takes about 10 minutes. Afterwards, check the Billing dashboard and save `billing-screenshot.png` in this folder.

## Deliverable checklist

- [x] Architecture diagram of the final state (`architecture.md`)
- [x] Terraform that deploys the whole thing from scratch (`main.tf`)
- [x] README with setup and teardown (this file)
- [x] CloudWatch dashboard + alarm screenshot (`dashboard.png`, `alarm.png`)
- [x] Write up of the two depth items with measured numbers (`depth-items.md`)
- [x] Recorded walkthrough (link above)
- Practice exams: skipped
