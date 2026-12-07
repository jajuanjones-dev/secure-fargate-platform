# Interview Talking Points

## The 15-second pitch
"I built a multi-account AWS environment where a Jenkins pipeline deploys containers to ECS Fargate, but only after security checks pass, with guardrails that stop even admins from turning off logging, and automatic fixes when someone opens a risky port."

## The 2-minute walkthrough (use STAR: Situation, Task, Action, Result)
1. **Structure:** "I split it into separate accounts for security, logs, dev and prod, so a problem in one account stays in that account."
2. **Access:** "People sign in through Identity Center with temporary credentials. I'm read-only in prod, so only the pipeline can change it."
3. **Guardrails:** "SCPs block disabling CloudTrail or GuardDuty and limit everything to one region. I tested it and got AccessDenied as an admin."
4. **Pipeline:** "Jenkins holds no keys. It assumes a narrowly scoped role in each account. Checkov scans the Terraform, ECR scans the image, and high-severity findings stop the build."
5. **Network:** "Fargate tasks run in private subnets with no public IPs. VPC endpoints keep AWS traffic private, and WAF sits in front of the load balancer."
6. **Response:** "If someone opens a security group to the internet, an EventBridge rule triggers a Python Lambda that closes it and alerts me."

## Lines by phase
| Phase | Line |
|---|---|
| 1. Foundation | "First thing in any account: protect the root user and set billing alerts. Then accounts as isolation boundaries, Identity Center for access, and SCPs as guardrails." |
| 2. Detection | "CloudTrail logs from every account go to a locked Log Archive account, and GuardDuty and Security Hub are run from a dedicated Security account." |
| 3. Network | "Private by default: no public IPs on tasks, VPC endpoints instead of a NAT gateway for AWS services, WAF at the edge." |
| 4. Jenkins | "No stored credentials. Jenkins assumes a cross-account role scoped to exactly what deployment needs." |
| 5. Gates | "Security runs inside the pipeline, not after it. Misconfigured Terraform or a vulnerable image never deploys." |
| 6. Remediation | "Detect and fix automatically: a risky change is reverted in seconds, not discovered in an audit." |
| 7. Docs | "I wrote the architecture, threat model and a security standard so another engineer could build it the same way." |

## Questions to expect, and short answers
- **Why SCPs instead of IAM policies?** IAM grants permissions; SCPs set the maximum an account can ever have, even for admins.
- **Why separate log storage?** Attackers delete logs to cover their tracks. A separate account with restricted access keeps the evidence safe.
- **What would you do differently at enterprise scale?** Use Control Tower or Account Factory for Terraform to create accounts, and add a CSPM/CNAPP tool for posture across AWS, Azure and GCP.
- **Something that broke and how you fixed it?** *(Fill this in with a real error from your build. Interviewers remember these stories most.)*
