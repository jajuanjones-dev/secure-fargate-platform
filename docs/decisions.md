# Decision Log

Each entry covers what I chose, why, and what I gave up. Rewrite these in your own words as you build; explaining them yourself is how they stick.

---

## 001: Separate accounts instead of one account
- **Decision:** Security, Log Archive, Dev and Prod are separate AWS accounts under one Organization.
- **Why:** an account is the strongest isolation AWS offers. A compromise in dev can't reach prod, and logs can't be deleted from the account that produced them.
- **Trade-off:** more setup and cross-account roles to manage.

## 002: IAM Identity Center instead of IAM users
- **Decision:** people sign in through Identity Center with permission sets; no IAM users with access keys.
- **Why:** temporary credentials, one place to grant and remove access, nothing long-lived to leak.
- **Trade-off:** one more service to configure up front.

## 003: Read-only access to prod for humans
- **Decision:** I have admin in dev and read-only in prod and security.
- **Why:** least privilege. Prod only changes through the reviewed pipeline, which leaves an audit trail.
- **Trade-off:** emergency fixes need a break-glass process (to be documented).

## 004: SCP guardrails on every OU
- **Decision:** deny turning off CloudTrail, GuardDuty and Config, deny leaving the org, and allow only us-east-1.
- **Why:** preventive controls that even account admins can't override.
- **Trade-off:** new regions or services need an SCP update first.

## 005: Root only for bootstrapping
- **Decision:** Root was used only to create the Organization and Identity Center, then retired. Root has MFA and no access keys.
- **Why:** root can't be restricted by any policy, so it should never be used day to day.

## 006: Known risk: OrganizationAccountAccessRole
- **Decision:** Left the default role in each member account for now.
- **Why it's a risk:** it gives management-account admins full admin in every member account.
- **At enterprise scale:** restrict who can assume it, or replace it with Identity Center access only.

## 007: Troubleshooting notes
- Missing Workloads OU: dev/prod were under Root, so the SCP couldn't target them. Created the OU, moved the accounts and attached the policy.
- DuplicatePolicyAttachmentException: the SCP was already attached; confirmed on the policy's Targets tab.

---

# Phase 2: Logging and detection

## 008: Organization CloudTrail delivered to Log Archive
- **Decision:** One organization trail (`org-trail`, us-east-1, multi-region) delivers every account's activity to `jjones-org-cloudtrail-logs` in the Log Archive account. The bucket is private, versioned and encrypted (SSE-S3), and log file validation is on.
- **Why:** an attacker who gets into a workload account can't delete the evidence, because it lives in a different account. The bucket policy only accepts writes from this trail (`aws:SourceArn`), and validation proves files weren't altered.
- **Access:** gave myself admin in Log Archive just long enough to build it (just-in-time access), then removed it.
- **Trade-off:** used SSE-S3 instead of a customer-managed KMS key to keep setup simple. At a company I'd use KMS.
- **Troubleshooting:** a trail named `org-trail` already existed but only covered the management account and wrote to a local bucket. I switched it to an organization trail pointing at Log Archive, with validation enabled.

## 009: GuardDuty run from the Security account
- **Decision:** Delegated GuardDuty administration to the Security account and enabled it for all existing and future accounts. Foundational detection and S3 Protection are on; other add-ons are off.
- **Why:** separation of duties. The security team owns detection, not the management (billing) account. S3 Protection guards the log vault.
- **Runtime Monitoring:** deferred until there are workloads to watch (Fargate in Phase 3, EKS in Project 2).
- **Troubleshooting:** member accounts showed "Not a member" after auto-enable, so I added them with Actions → Add member.
- **Known gap:** Malware Protection for EC2 needs an extra permission from the management account. Not enabled.

## 010: Security Hub (CSPM) with central configuration
- **Decision:** Delegated Security Hub to the Security account and applied one central configuration policy at Root: AWS Foundational Security Best Practices, all accounts, us-east-1. Macie is off.
- **Why:** one screen for threats (GuardDuty) and misconfigurations (Config-based checks) across the organization. New accounts inherit the policy automatically. Macie is off because there's no sensitive customer data in scope.
- **Troubleshooting:** Security Hub showed 0/0 organization accounts because it had been enabled in the Security account without being delegated. Fixed the delegation from management, then created the central policy.
- **Convention for next time:** give policies descriptive names (e.g. `org-baseline-fsbp`) instead of `configuration-policy-01`.

## 011: AWS Config through Systems Manager Quick Setup
- **Decision:** Config recording (all resource types, global resources recorded once in us-east-1) deployed org-wide to member accounts, plus a local recorder in the management account.
- **Why:** Security Hub's best-practice checks need Config's record of how resources are configured.
- **Troubleshooting:**
  - `ConcurrentModificationException`: Organizations allows one change at a time, and the Security Hub changes were still finishing. Waited and retried.
  - Quick Setup tried to deploy to all 16 regions. 60 of 64 deployments failed with "explicit deny in a service control policy." That was my region SCP blocking even AWS's own automation outside us-east-1. The 4 that matter (us-east-1 in each member account) succeeded. **I accepted the blocked deployments instead of weakening the guardrail.**
  - Deleting the org-wide Quick Setup configuration also removed Config from every member account. Lesson: deleting the thing that deployed resources usually deletes the resources too, so check dependencies before deleting.
  - Quick Setup target regions can't be edited after creation, so decide the scope up front.
- **Trade-off:** recording is continuous (the daily option wasn't offered). Cost is low in quiet accounts; the $25 budget alert is the backstop.

## 012: Security Hub scoped to us-east-1
- **Problem:** the central configuration policy showed **Failed** on Root, both OUs and every account. The account-level error said standards "could not be enabled in Regions sa-east-1, us-east-2 and 14 other(s)."
- **Cause:** Security Hub tried to enable itself in all 16 regions. My region-restriction SCP blocked 15 of them, and Config only records in us-east-1, so the checks couldn't run elsewhere anyway. One failing region marks the whole policy Failed.
- **Fix:** limited Security Hub to us-east-1 (Settings → Regions, no linked regions), then re-applied the policy at Root. Every row now shows **Success**.
- **Lesson (third time):** with a region-restriction SCP in place, every org-wide service (Config, Security Hub) has to be scoped to the allowed region explicitly. AWS defaults to all regions, and the guardrail blocks the rest.

## 013: Alerting on high-severity threats
- **Decision:** an EventBridge rule (`guardduty-high-severity`) in the Security account sends GuardDuty findings with **severity ≥ 7** (High and Critical) to an SNS topic (`security-alerts`) that emails me. Pattern: [`../policies/guardduty-high-severity-pattern.json`](../policies/guardduty-high-severity-pattern.json).
- **Why one rule:** GuardDuty sends every member account's findings to the delegated admin, so one rule in the Security account covers the whole organization.
- **Why only High/Critical:** alert fatigue. Posture findings (misconfigurations) stay on the Security Hub dashboard for regular review, so an email always means a real threat.
- **Tested:** generated GuardDuty sample findings, and alert emails arrived within minutes (evidence `07-alert-email.png`).
- **Next improvement:** the emails are raw JSON. An EventBridge input transformer or a small Lambda could format them into a readable summary.
- **Access:** removed my temporary admin from the Security account after setup (just-in-time access).

---

# Phase 3: Network and app infrastructure in Terraform

## 014: Terraform with remote state, SSO login and saved plans
- **Decision:** all Phase 3+ infrastructure is Terraform (`terraform/envs/dev`). State lives in a versioned, private, encrypted S3 bucket (`jjones-tfstate-dev-905360293380`) with S3-native locking (`use_lockfile`, Terraform 1.10+). The laptop authenticates through IAM Identity Center (`aws configure sso`, profile `dev-admin`).
- **Why:** state is Terraform's memory of what it built. Remote state means the laptop and Jenkins share one source of truth, locking stops conflicting runs, and versioning allows rollback. SSO means no long-lived access keys on the laptop.
- **Bootstrapping:** the state bucket was created with the AWS CLI, because Terraform needs somewhere to store state before it can build anything.
- **Habit:** `terraform plan -out=tfplan`, review, then `terraform apply tfplan`, so what's applied is exactly what was reviewed. Jenkins will do the same.
- **Everything is auto-tagged** (`Project`, `Environment`, `ManagedBy`, `Owner`) via provider `default_tags`.
- **Troubleshooting:** Homebrew wasn't on PATH until I ran its "next steps"; a temporary network issue caused "Could not connect to the endpoint URL." The lesson was to read the error, which said *connect*, not *access denied*.

## 015: VPC with public and private tiers
- **Decision:** `10.0.0.0/16` VPC across two AZs. Public subnets hold only the load balancer; private subnets hold the app and have **no internet route**.
- **Why:** network segmentation, plus high availability (an AZ outage doesn't take the app down; the ALB requires 2+ AZs).
- **Hardening:** default security group locked down to deny everything (Security Hub EC2.2); VPC Flow Logs to CloudWatch with 14-day retention (EC2.6). The flow-logs role can only write to its own log group, and its trust policy is limited to this account (confused-deputy protection).

## 016: VPC endpoints instead of a NAT gateway
- **Decision:** interface endpoints for `ecr.api`, `ecr.dkr`, `logs`, `secretsmanager` plus a free S3 gateway endpoint. No NAT gateway.
- **Why:** the app reaches only the AWS services it needs, privately, and can't reach the internet at all, a smaller attack surface than NAT.
- **Cost trade-offs:** interface endpoints cost ~$0.01/hour each, so they sit in one AZ for the lab (production: every AZ), and a variable (`enable_interface_endpoints`) turns them off between sessions.

## 017: ECR with immutable tags and scan on push
- **Decision:** private repository `sfp-app`, `IMMUTABLE` tags, scan on push, encryption at rest, lifecycle policy (untagged images expire after 7 days; keep the newest 10).
- **Why:** immutable tags mean what was tested is exactly what runs, and nobody can swap an image under the same tag. Scan results feed the Phase 5 security gate. Lifecycle rules remove old images and the old vulnerabilities in them.
- **Lab trade-off:** `force_delete = true` so `terraform destroy` works; production would leave it off.
- **First image (`v0.1.0`)** was built on the Mac for `linux/arm64`, tested locally (including `/health`), and pushed by hand, because Jenkins doesn't exist until Phase 4. Re-pushing the same tag was rejected, which demonstrated immutability.

## 018: ECS Fargate behind an Application Load Balancer
- **Decision:** 2 Fargate tasks (one per AZ, ARM64/Graviton) in private subnets with no public IPs, behind an internet-facing ALB in the public subnets.
- **Security groups are chained:** the ALB accepts port 80 from the internet and can only send to the app; the app accepts traffic **only from the ALB's security group** and can only send HTTPS to the VPC endpoints and the S3 prefix list. **The app has no path to the internet**, so even a compromised container couldn't send data out.
- **Container hardening:** runs as a non-root user, read-only root filesystem, no third-party npm dependencies, and an empty task role (no AWS permissions). The execution role only lets ECS pull the image and write logs.
- **Reliability:** `/health` check on the target group; the deployment circuit breaker rolls back a bad release automatically.
- **ALB:** `drop_invalid_header_fields = true` (Security Hub ELB.4).
- **Known gap:** HTTP on port 80 only. HTTPS needs a domain name and an ACM certificate (planned).
- **Cost:** ALB ~$0.55/day, tasks ~$0.50/day. `app_desired_count=0` and `enable_interface_endpoints=false` turn off the variable costs between sessions.
- **Verified:** the ALB URL returned "Secure Fargate Platform, Version: v0.1.0" (evidence `08-app-live.png`).

## 019: AWS WAF in front of the load balancer
- **Decision:** a regional web ACL on the ALB with AWS-managed rule groups (IP reputation, Common Rule Set, Known Bad Inputs, SQL injection) plus a rate limit of 300 requests per 5 minutes per IP. All evaluated requests are logged to CloudWatch (`aws-waf-logs-sfp-dev`, 14 days).
- **Why:** blocks common attacks at the edge, before they reach the app. Managed rules are kept up to date by AWS.
- **Tested:** normal request → 200; SQL injection (`' OR '1'='1`) → 403; cross-site scripting (`<script>`) → 403 (evidence `09-waf-blocks.png`).
- **Defense in depth:** WAF is a layer, not the fix. The real fixes for injection and XSS are in the app (parameterized queries, output encoding), backed by a Content Security Policy.
- **Troubleshooting:** the first apply failed because the web ACL description contained an apostrophe, which AWS's validation pattern doesn't allow. Terraform had already created the resources that didn't depend on it (a partial apply), so rerunning finished the rest. `terraform validate` can't catch AWS-side rules like this.
- **Cost:** roughly $10/month (web ACL + rules + requests).

## 020: Secrets Manager with secrets kept out of Terraform state
- **Decision:** the app secret is generated by an **ephemeral** `random_password` and written with the **write-only** `secret_string_wo` attribute (Terraform 1.11+), so the value is never stored in the state file. ECS injects it into the container as `APP_SECRET` at startup.
- **Why:** older setups store secrets in plain text in Terraform state, which is a known leak path. Here the secret never appears in code, the image, the task definition (which only holds the ARN), or state.
- **Least privilege:** the execution role can call `secretsmanager:GetSecretValue` on this one secret only.
- **Rotation:** bump `secret_string_wo_version` to write a new value; automatic rotation with a Lambda is the production upgrade.
- **Lab trade-off:** `recovery_window_in_days = 0` so destroy is immediate; production would keep 7–30 days.

---

# Phase 4: Jenkins pipeline

## 021: Jenkins with no inbound ports
- **Decision:** Jenkins runs on a Graviton `t4g.medium` EC2 instance in a public subnet with **zero inbound rules**. I reach the UI through **Session Manager port forwarding** (no SSH keys, no open ports, every session logged). It **polls** GitHub every ~5 minutes instead of exposing a webhook. IMDSv2 required, encrypted disk, outbound-only public IP (no NAT cost).
- **Why:** exposed Jenkins servers are a common real-world breach path. Nothing on the internet can reach this one.
- **Production upgrade:** run builds on ephemeral agents (Fargate/Kubernetes) so untrusted build code never runs on the controller that holds credentials.
- **Troubleshooting:** the unlock password was rejected because copying from the remote shell picked up invisible characters. Fixed by piping the command output through `grep` into `pbcopy`.

## 022: Short-lived, single-purpose roles in a separate bootstrap stack
- **Decision:** the Jenkins instance role can only use Session Manager and assume two roles: `sfp-dev-ci-image-push` (push to one ECR repo) and `sfp-dev-deployer` (Terraform for the dev stack). Credentials expire after one hour. The profiles live in `/var/lib/jenkins/.aws/config` using `credential_source = Ec2InstanceMetadata`, so no keys are stored.
- **Why a separate stack:** a pipeline must never change its own permissions. The roles live in `terraform/bootstrap/dev`, applied by a human only, and the deployer is explicitly **denied** from modifying itself, the push role or the Jenkins role.
- **Deployer guardrails:** PowerUserAccess (excludes IAM/Organizations) + IAM only on `sfp-dev-*` roles, managed-policy attachment limited to two approved policies (blocks attaching AdministratorAccess), `iam:PassRole` only to ECS, EC2 and Flow Logs.
- **Residual risk:** the deployer can still write inline policies on project roles. Mitigated by deploying only reviewed `main` code and the prod approval gate; permissions boundaries are the planned upgrade.

## 023: Pipeline as code
- **Decision:** a declarative `Jenkinsfile` in the repo, used via "Pipeline script from SCM." Images are tagged with the **git commit SHA**, so every image traces to exact code. The push stage skips existing tags (ECR tags are immutable). Each stage prints `aws sts get-caller-identity`, so the log proves which role did what.
- **Terraform credentials** come from `AWS_PROFILE` (laptop: `dev-admin`, Jenkins: `sfp-deployer`), so the same code runs in both places.

## 024: Automatic deploy to dev with a live smoke test
- **Decision:** the pipeline runs `terraform plan -out` then `apply` with the new image tag, then polls the live site until it serves `Version: <commit>`. If it never does, the pipeline fails (and the ECS circuit breaker rolls back a bad release).
- **Result:** pushing commit `7ffe717` deployed itself. The site moved from `v0.1.0` to `7ffe71771b06` after a ~80-second zero-downtime rolling update.

## 025: Manual approval gate and build-once promotion
- **Decision:** after dev passes, the pipeline pauses for approval that only `jjones` can give (60-minute timeout). On approval it adds a `prod-<commit>` tag to the **same image**. Nothing is rebuilt.
- **Why:** change control before production, and what was tested is byte-for-byte what gets promoted.
- **Scope:** deploying into the prod account (cross-account role + Terraform in prod) is the documented next phase. Chosen to control cost and scope.
