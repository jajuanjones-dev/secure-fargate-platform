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
