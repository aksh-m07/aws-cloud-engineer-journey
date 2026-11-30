# Week 9: Containers and Orchestration

Lab 9.1: containerized PropertyLite and deployed it to ECS Fargate with Terraform.

## What was built
- Dockerfile packages app.py (Flask, port 8080) on python:3.12-slim
- Image built with --platform linux/amd64 (Apple silicon laptop, x86_64 Fargate) and pushed to ECR (property-api:latest)
- Terraform: VPC (no NAT gateway), ECS cluster, IAM task execution role, CloudWatch log group, security group (8080), task definition (0.25 vCPU, 512 MB), and a service with desired_count = 1

## Verified
- Service showed runningCount = 1
- curl http://<task public ip>:8080/health returned {"status":"ok"}

## Concepts
- Image vs container: the image is the packaged blueprint, the container is a running copy
- ECR stores the image; ECS pulls it when starting a task
- Task definition is the blueprint, a task is one running copy, a service keeps desired_count tasks alive
- Fargate means AWS manages the servers; EC2 launch type means I manage them

## Decisions
- NAT gateway disabled: the task has a public IP in a public subnet, so a NAT gateway (about $0.045/hr) was not needed
- Added a security group for port 8080 and a log group, which the handbook code omitted

## Cleanup
terraform destroy, then aws ecr delete-repository --repository-name property-api --force
