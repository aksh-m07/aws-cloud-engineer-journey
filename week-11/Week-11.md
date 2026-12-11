# Week 11: Readme

## What I'm reviewing

My capstone so far is the PropertyLite Flask API (`property-api`) running on AWS:

- Docker image stored in ECR (`property-api:latest`)
- ECS Fargate service `property-api-service` on `training-cluster` in us-east-1, 1 task, 0.25 vCPU / 512 MB
- Task runs in a public subnet with a public IP, no load balancer. The security group opens port 8080 to `0.0.0.0/0`
- Deploys through GitHub Actions on every push to `main`, using OIDC to assume `github-actions-deploy-role` (no AWS keys stored in GitHub)
- Container logs go to CloudWatch Logs (`/ecs/property-api`, 1 day retention)
- As of this week: a CloudWatch dashboard for service CPU and an alarm (`high-cpu-property-api`) that emails me through SNS when CPU stays above 70%
- Account basics from Week 1: root MFA, zero spend budget, separate admin IAM user for daily work

Scores are 1 (not addressed) to 5 (solid for production).

## Scorecard

| Pillar | Score | Main gap |
|---|---|---|
| Operational Excellence | 3 | Infrastructure was rebuilt by hand, so Terraform no longer matches what's running |
| Security | 3 | API is exposed straight to the internet over plain HTTP |
| Reliability | 2 | One task, one AZ, no load balancer |
| Performance Efficiency | 3 | Fixed size with no scaling, and the size was a guess |
| Cost Optimization | 4 | No tags, so I can't see what this project costs on its own |
| Sustainability | 3 | Runs on x86 when ARM (Graviton) would do the same work with less energy |
| **Overall** | **3.0** | |

## Operational Excellence: 3/5

**What's working:** The VPC and the first ECS setup were written in Terraform (Weeks 8 and 9), deploys are automated through GitHub Actions, logs are centralized, and I now have an alarm instead of finding problems by curling the endpoint.

**Gap:** In Week 10 I recreated the cluster, service, and security group with CLI commands in CloudShell after the Week 9 teardown. That means the Terraform code and the live setup have drifted apart. If I ran `terraform apply` now, it wouldn't describe what's actually running, and nobody could rebuild the environment from the repo alone.

**Fix:** Put everything back under Terraform in one place (ECR repo, cluster, service, security group, log group, and this week's dashboard, SNS topic, and alarm), then add a `terraform plan` step to the GitHub Actions workflow so any drift shows up on the next push.

## Security: 3/5

**What's working:** GitHub Actions uses OIDC with a trust policy locked to my repo's numeric IDs, so there are no long-lived AWS keys in GitHub. Root has MFA, and the listing data was stripped of PII back in Week 4.

**Gap:** The task has a public IP and port 8080 is open to the whole internet, with traffic going over plain HTTP. Anyone who finds the IP can hit the container directly, and nothing is encrypted in transit.

**Fix:** Put an Application Load Balancer in front with an HTTPS listener (free ACM certificate), change the task's security group so it only accepts traffic from the ALB's security group, and turn off `assign_public_ip` on the task. An ALB bills by the hour, so I'd add it for the final capstone, not for every lab.

## Reliability: 2/5

**What's working:** ECS restarts the task if it dies, and the deploy uses a rolling update (I saw 2 tasks running briefly during a deploy before it settled back to 1).

**Gap:** There's only 1 task in 1 Availability Zone. If that task crashes or the AZ has a problem, the API is down until ECS starts a replacement. The public IP also changes every time a task is replaced (it was 52.87.192.3 in Week 9 and 44.203.233.182 in Week 10), so clients can't rely on a stable address.

**Fix:** Run `desired_count = 2` across subnets in two AZs behind the ALB from the Security fix, with the target group health check pointed at `/health`. Also turn on the ECS deployment circuit breaker with rollback, so a bad image rolls back automatically instead of leaving the service broken.

## Performance Efficiency: 3/5

**What's working:** Fargate fits a small API well. I don't manage servers or patch an OS, and the container starts in about a minute.

**Gap:** The service is fixed at 1 task of 0.25 vCPU, and I picked that size because it was the smallest, not because of any data. With no auto scaling, a traffic spike just pushes CPU up until requests slow down.

**Fix:** Use the CPU numbers from this week's dashboard during the load test to pick the task size, then add ECS Service Auto Scaling with a target tracking policy on average CPU (for example 60%, min 1, max 3), the same idea as the ASG policy from Week 6.

## Cost Optimization: 4/5

**What's working:** Zero spend budget alerts are on, I skipped the NAT gateway to stay free tier, log retention is 1 day, the task is the smallest Fargate size, and I tear everything down after each lab.

**Gap:** Nothing is tagged, so in Cost Explorer this project gets mixed in with everything else in the account. I can see "ECS" or "EC2" costs, but not "property-api" costs.

**Fix:** Add `default_tags` to the Terraform AWS provider (for example `Project = "property-api"`), then activate `Project` as a cost allocation tag in Billing so Cost Explorer can group by it.

## Sustainability: 3/5

**What's working:** Fargate shares hardware so I'm not keeping an idle EC2 instance running, and resources get deleted when I'm done with them.

**Gap:** I build the image with `--platform linux/amd64`, so the task runs on x86. AWS's Graviton (ARM) processors do the same work using less energy, and Fargate on ARM is also cheaper per hour.

**Fix:** Build the image for `linux/arm64` (my Mac is already ARM, so it's actually simpler) and set `runtime_platform { cpu_architecture = "ARM64" }` in the task definition.
