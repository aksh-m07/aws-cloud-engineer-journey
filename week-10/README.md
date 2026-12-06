# Week 10: CI/CD with GitHub Actions and OIDC

## What this pipeline does

On every push to `main`, GitHub Actions rebuilds the PropertyLite Docker
image, pushes it to Amazon ECR, and forces the ECS service to pull the new
version. No AWS access keys are stored anywhere in GitHub.

## Why OIDC is safer than storing AWS access keys as GitHub secrets

**1. No long-lived credentials exist to steal.**
An IAM user access key is valid until someone manually rotates or deletes
it. If it leaks through a log, a fork, a compromised third-party action, or
a careless screenshot, an attacker can use it from anywhere, indefinitely.
With OIDC there is no stored key at all. Each workflow run receives a
short-lived token that expires in about an hour.

**2. Access is scoped to a specific repo.**
The role's trust policy checks the token's `sub` claim, so only workflows
from `repo:aksh-m07@212085525/aws-cloud-engineer-journey@1377265100:*` can assume the role. A
token from any other repository is rejected. A key stored in secrets works
for anyone who holds it, from any machine.

**3. Nothing to rotate.**
Access keys need a rotation schedule, and people forget. OIDC tokens are
minted fresh on every run, so rotation happens automatically.

**4. Better audit trail.**
CloudTrail records `AssumeRoleWithWebIdentity` calls tied to the repository
and workflow run, so I can see exactly which pipeline did what. Shared IAM
user keys only show the user name.

**5. Smaller blast radius.**
If something goes wrong, I can cut off access by editing one trust policy.
With stored keys I would have to find and revoke every copy.

## Setup summary

1. IAM OIDC identity provider: `token.actions.githubusercontent.com`,
   audience `sts.amazonaws.com`
2. IAM role `github-actions-deploy-role` with a trust policy limited to
   `repo:aksh-m07@212085525/aws-cloud-engineer-journey@1377265100:*`, with
   `AmazonECS_FullAccess` and

## Debugging note

The first runs failed with "Not authorized to perform
sts:AssumeRoleWithWebIdentity". I printed the token's claims in a
temporary workflow step and found that GitHub now includes immutable
numeric IDs in the `sub` claim
(`repo:aksh-m07@212085525/aws-cloud-engineer-journey@1377265100:ref:refs/heads/main`),
so a trust policy using the plain repo name never matched. Updating the
trust policy to the ID based pattern fixed it, and it is also stricter,
because a deleted and recreated repo with the same name would get a
different ID.
