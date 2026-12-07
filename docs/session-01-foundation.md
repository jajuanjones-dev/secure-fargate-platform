# Phase 1: Foundation

Goal: a multi-account AWS setup with safe sign-in and guardrails, before any app exists.

---

## Step 1: Lock down your account and set a budget
**Do:**
- Turn on MFA for the root user, then stop signing in as root.
- In Billing → Budgets, create a $25 monthly budget that emails you at 80%.

**Why:** the root user can do anything and can't be restricted, so it's the most valuable thing an attacker could take over. The budget protects you while you learn.

**Interview line:** "First thing in any account: protect the root user and set up billing alerts."

---

## Step 2: Create an AWS Organization and 4 accounts
**Do:**
- In AWS Organizations, create an organization. Your current account becomes the management account.
- Create two OUs (organizational units, which are folders for accounts):
  - `Security` OU: **security** and **log-archive** accounts
  - `Workloads` OU: **dev** and **prod** accounts
- Each account needs its own email. With Gmail you can add `+tag` to your address (`you+dev@gmail.com`).

**Why:** an account is AWS's strongest wall. If someone breaks into dev, they're stuck in dev. Logs live in a separate account so an attacker can't delete the evidence.

**Interview line:** "I separated workloads, security tooling and logs into separate accounts, so a problem in one account stays in that account."

---

## Step 3: Set up IAM Identity Center for signing in
**Do:**
- Turn on IAM Identity Center in `us-east-1` and create a user for yourself.
- Create two permission sets:
  - `AdministratorAccess`: assign it to you in **dev** only
  - `ReadOnlyAccess`: assign it to you in **prod** and **security**
- Sign in through the access portal from now on.

**Why:** you sign in once and get short-lived credentials for each account, with no long-lived access keys to leak. Being read-only in prod means only the pipeline can change it.

**Interview line:** "People get temporary credentials through Identity Center, and nobody has write access to prod. Changes only happen through the pipeline."

---

## Step 4: Add guardrails with service control policies
**Do:**
- In Organizations → Policies, turn on SCPs.
- Create a policy from [`../policies/scp-guardrails.json`](../policies/scp-guardrails.json) and attach it to both OUs.
- **Test it:** sign into dev as admin and try to launch EC2 in `us-west-2`. You should get AccessDenied. Screenshot it into `docs/evidence/`.

**Why:**
- An SCP sets the maximum permissions for every account it covers, so even an admin in dev can't turn off logging or leave the organization.
- The region rule shrinks the attack surface and stops crypto-miners from hiding in a region nobody checks.
- `NotAction` exempts global services like IAM, which don't run in a single region.
- SCPs don't apply to the management account, which is another reason to keep workloads out of it.

**Interview line:** "I used SCPs as preventive guardrails. Even an admin in a workload account can't turn off CloudTrail or use unapproved regions, and I tested it to prove it."

---

## Step 5: Create the repo and start a decision log
**Do:** push this repo to GitHub. Add 2–3 lines per decision to [`decisions.md`](decisions.md) in your own words.

**Why:** the job description asks for written design documents. This log becomes your write-up and your study sheet for interviews.

---

## Phase 1 checklist
- [ ] Root MFA on, budget alert set
- [ ] Organization with 2 OUs and 4 accounts
- [ ] Identity Center: admin in dev, read-only in prod/security
- [ ] SCP attached and AccessDenied screenshot saved
- [ ] Repo pushed, decisions logged
