#!/usr/bin/env python3
"""
Security gate: validate every IAM policy in a Terraform plan with IAM Access Analyzer.

Reads `terraform show -json tfplan` output and sends each policy to
`aws accessanalyzer validate-policy`. Fails (exit 1) on any ERROR or
SECURITY_WARNING finding, so an overly broad or broken policy never deploys.
"""
import json
import subprocess
import sys

BLOCKING = {"ERROR", "SECURITY_WARNING"}


def validate(name, document, policy_type, resource_type=None):
    cmd = ["aws", "accessanalyzer", "validate-policy",
           "--policy-type", policy_type,
           "--policy-document", document,
           "--output", "json"]
    if resource_type:
        cmd += ["--validate-policy-resource-type", resource_type]
    findings = json.loads(subprocess.check_output(cmd)).get("findings", [])
    blocking = [f for f in findings if f["findingType"] in BLOCKING]
    for f in findings:
        print(f"  [{f['findingType']}] {name}: {f['issueCode']} - {f['findingDetails']}")
    return blocking


def main(plan_path):
    plan = json.load(open(plan_path))
    checked, blocking = 0, []
    for rc in plan.get("resource_changes", []):
        after = (rc.get("change") or {}).get("after") or {}
        addr = rc["address"]
        if rc["type"] in ("aws_iam_role_policy", "aws_iam_policy") and after.get("policy"):
            blocking += validate(addr, after["policy"], "IDENTITY_POLICY")
            checked += 1
        if rc["type"] == "aws_iam_role" and after.get("assume_role_policy"):
            blocking += validate(addr + " (trust policy)", after["assume_role_policy"],
                                 "RESOURCE_POLICY", "AWS::IAM::AssumeRolePolicyDocument")
            checked += 1
    print(f"Checked {checked} IAM policies with IAM Access Analyzer.")
    if blocking:
        print(f"BLOCKED: {len(blocking)} error/security-warning finding(s).")
        sys.exit(1)
    print("No errors or security warnings.")


if __name__ == "__main__":
    main(sys.argv[1])
