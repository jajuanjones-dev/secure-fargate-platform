# Evidence

Screenshots proving each control works. Account IDs and emails may be covered.

| File | Proves |
|---|---|
| `01-org-accounts.png` | Organizations with Security and Workloads OUs and 4 accounts |
| `03-scp-region-denied.png` | S3 in us-west-2 denied by the SCP, even as admin |
| `05-cloudtrail-all-accounts.png` | Every account's CloudTrail logs arriving in the Log Archive bucket |
| `06-security-hub-org.png` | Security Hub findings from several accounts in the Security account |
| `07-alert-email.png` | A high-severity GuardDuty finding emailed through EventBridge and SNS |
| `08-app-live.png` | The app served through the ALB from private Fargate tasks |
| `09-waf-blocks.png` | WAF allows normal traffic (200) and blocks SQL injection and XSS (403) |
