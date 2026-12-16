# Secure Fargate Platform

> **In one sentence:** I built a multi-account AWS environment where a Jenkins pipeline deploys containers to ECS Fargate, but only after security checks pass, with guardrails that stop even admins from turning off logging, and automatic fixes when someone opens a risky port.

## What this project shows

| Skill | Where it lives |
|---|---|
| Multi-account AWS design | AWS Organizations: Security, Log Archive, Dev, Prod accounts |
| Least-privilege IAM | IAM Identity Center permission sets; Jenkins uses cross-account roles, no stored keys |
| Preventive guardrails | Service control policies (`policies/`) |
| Detection | Org-wide CloudTrail, GuardDuty and Security Hub, run from the Security account |
| Network security | Private subnets, VPC endpoints, WAF on the ALB |
| Security in CI/CD | Checkov (IaC), ECR image scanning, IAM Access Analyzer policy checks |
| Serverless automation | Python Lambda that auto-fixes open security groups |
| Documentation | Architecture diagram, threat model, security standard (`docs/`) |

## Roadmap: 30 steps across 7 phases

- [x] **Phase 1: Foundation** (5 steps): root lockdown and budget, Organization and accounts, Identity Center, SCPs, repo and decision log → [`docs/session-01-foundation.md`](docs/session-01-foundation.md)
- [x] **Phase 2: Logging and detection** (4 steps): org CloudTrail to Log Archive, GuardDuty delegated admin, Security Hub, alerting
- [x] **Phase 3: Network and app infrastructure in Terraform** (6 steps): remote state, VPC with private subnets, VPC endpoints, ECR, ECS Fargate and ALB, WAF and Secrets Manager
  - [x] Steps 10–14: remote state, VPC, endpoints, ECR, Fargate + ALB (app live at v0.1.0)
  - [x] Step 15: WAF and Secrets Manager (attacks return 403; secret kept out of state)
- [x] **Phase 4: Jenkins** (5 steps): Jenkins host, cross-account deploy roles, Jenkinsfile, build and push, deploy dev → approve → prod
- [ ] **Phase 5: Security gates** (4 steps): Checkov, ECR scan gate, Access Analyzer policy validation, failing-build demo
- [ ] **Phase 6: Auto-remediation** (3 steps): EventBridge rule, Python Lambda, test and alert
- [ ] **Phase 7: Write-ups** (3 steps): architecture diagram, threat model, security standard

## Docs
- [`docs/decisions.md`](docs/decisions.md): what I chose and why
- [`docs/interview-talking-points.md`](docs/interview-talking-points.md): how I explain this project
