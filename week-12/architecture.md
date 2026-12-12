# Week 12 Capstone: PropertyLite Final Architecture

## Goal

No new features. Take what I built in Weeks 1 to 11 and turn it into one production style deployment of PropertyLite, defined entirely in Terraform (`week-12/main.tf`), deployed only by pushing to `main`.

## Final state diagram

```mermaid
flowchart LR
    user([User]) -->|HTTP :80| alb

    subgraph vpc["propertylite-vpc 10.2.0.0/16 (us-east-1)"]
        subgraph pub["Public subnets (1a, 1b)"]
            alb[Application Load Balancer]
            nat[NAT Gateway]
        end
        subgraph priv["Private subnets (1a, 1b)"]
            t1[Fargate task AZ 1a]
            t2[Fargate task AZ 1b]
            rds[(RDS MySQL 8.0<br/>properties table)]
        end
    end

    alb -->|:8080 /health checks| t1
    alb --> t2
    t1 -->|:3306| rds
    t2 -->|:3306| rds
    t1 -.->|outbound| nat
    t2 -.->|outbound| nat

    ecr[(ECR propertylite)] -.->|image pull via NAT| t1
    sm[Secrets Manager<br/>RDS master password] -.->|injected at task start| t1
    sm -.-> t2

    gh[GitHub Actions<br/>push to main] -->|OIDC role| ecr
    gh -->|force new deployment| svc[ECS service propertylite-service]
    svc --- t1
    svc --- t2

    t1 -->|logs + CPU metric| cw[CloudWatch dashboard + alarm]
    cw -->|ALARM| sns[SNS email]
```

## What each week contributes

| Week | What I built then | In the final setup |
|---|---|---|
| 1 | Root MFA, zero spend budget, `Aksh-admin` IAM user, CLI | **Kept** as account baseline |
| 2 | IAM policies | **Kept**, applied as least privilege roles (task execution, GitHub deploy) |
| 3 | PropertyLite on a single EC2 instance | **Replaced** by ECS Fargate |
| 4 | RDS MySQL and DynamoDB properties table | **Consolidated**: fresh RDS MySQL in private subnets, seeded from the sample CSV on first start. DynamoDB dropped |
| 5 | Custom VPC with public/private subnets and NAT (console, us-east-2) | **Consolidated** into Terraform, same design in us-east-1 |
| 6 | ALB + Auto Scaling Group of EC2 | **Kept the ALB pattern**, retargeted at ECS tasks (`target_type = ip`). ASG **replaced** by the ECS service |
| 7 | Lambda + API Gateway | **Not used**: the API runs on ECS instead |
| 8 | Terraform VPC module | **Kept**, NAT turned back on |
| 9 | Docker, ECR, ECS Fargate | **Kept**, moved to private subnets behind the ALB, 2 tasks across 2 AZs |
| 10 | GitHub Actions with OIDC | **Kept**, pointed at the new names, role now in Terraform |
| 11 | CloudWatch dashboard, alarm, SNS | **Kept**, rebuilt in Terraform against the final service names |

## Key decisions

- **One Terraform config, nothing by hand.** The only thing created outside this config is the GitHub OIDC identity provider from Week 10, which is account wide and read with a `data` block.
- **New `propertylite-*` names** so the capstone doesn't collide with leftovers from Weeks 9 to 11 (`training-cluster`, `property-api`).
- **Private tasks.** Only the ALB is public. Tasks accept traffic only from the ALB security group, and RDS only from the task security group.
- **No password anywhere in code.** RDS generates the master password and keeps it in Secrets Manager (`manage_master_user_password`). ECS injects it into the container as `DB_PASSWORD` when a task starts.
- **One NAT gateway** to keep cost down. This is a known single point of failure for outbound traffic (see the DR runbook).
- **HTTP only on the ALB.** HTTPS needs a domain for an ACM certificate, which I don't have for this project.

## Depth items chosen

1. Secrets management (RDS password in Secrets Manager, pulled at runtime)
2. Disaster recovery runbook (simulated AZ failure, measured RTO and RPO)

Write ups are in `depth-items.md`.
