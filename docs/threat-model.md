# Secure Fargate Platform — Threat Model

## 1. Purpose

This document identifies the primary security threats, attack surfaces, implemented controls, and residual risks associated with the Secure Fargate Platform (SFP).

The threat model reflects the development environment deployed in AWS and the security controls verified during project testing.

## 2. System Overview

The platform uses AWS infrastructure managed through Terraform.

Core components include:

- AWS VPC with public and private subnets.
- Application Load Balancer (ALB).
- Amazon ECS with AWS Fargate.
- Amazon ECR container registry.
- Jenkins CI/CD infrastructure.
- AWS CloudTrail organizational logging.
- AWS Lambda security group remediation.
- Amazon EventBridge security event processing.
- AWS security groups and IAM policies.
- VPC endpoints for private service connectivity.

## 3. Assets Requiring Protection

| Asset | Security Concern |
|---|---|
| AWS IAM credentials | Unauthorized access and privilege escalation |
| ECS workloads | Container compromise and unauthorized execution |
| ECR images | Malicious or vulnerable container images |
| Jenkins | CI/CD compromise and pipeline abuse |
| VPC networking | Unauthorized network access |
| CloudTrail logs | Loss of audit visibility or log tampering |
| Terraform configuration | Infrastructure misconfiguration |
| Lambda remediation | Unauthorized or incorrect automated changes |

## 4. Threat Actors

Potential threat actors include:

- External attackers targeting publicly accessible services.
- Malicious or compromised insiders.
- Attackers obtaining leaked AWS credentials.
- Attackers exploiting vulnerable container images.
- Unauthorized users attempting to compromise CI/CD pipelines.

## 5. Attack Surfaces and Threats

### 5.1 Network Exposure

**Threat:** Unauthorized access through exposed network ports or overly permissive security groups.

**Potential impact:** Service compromise, lateral movement, or unauthorized administrative access.

**Implemented controls:**
- VPC network segmentation.
- Public and private subnet separation.
- Security group restrictions.
- Automated remediation of detected SSH exposure.

**Residual risk:** The development application uses HTTP on port 80. HTTPS with an ACM certificate and domain name remains a production hardening requirement.

### 5.2 Container Security

**Threat:** Deployment of vulnerable or malicious container images.

**Potential impact:** Application compromise, data exposure, or unauthorized execution.

**Implemented controls:**
- Amazon ECR for container image storage.
- ECS Fargate for managed container execution.
- Infrastructure configuration managed through Terraform.

**Residual risk:** Image vulnerability scanning, image signing, and runtime threat detection require additional verification before production use.

### 5.3 IAM and Privilege Escalation

**Threat:** Compromised credentials or excessive permissions allow unauthorized AWS actions.

**Potential impact:** Resource compromise, data exposure, or infrastructure destruction.

**Implemented controls:**
- IAM policies and role-based access.
- Terraform-managed IAM configuration.
- IAM policy validation during security checks.

**Residual risk:** Least-privilege permissions and credential rotation require ongoing review.

### 5.4 CI/CD Pipeline Security

**Threat:** Unauthorized access to Jenkins or malicious changes to deployment pipelines.

**Potential impact:** Deployment of compromised application code or unauthorized infrastructure modifications.

**Implemented controls:**
- Jenkins infrastructure deployed in AWS.
- Private networking components.
- ECR integration for container image storage.

**Residual risk:** Pipeline hardening, credential management, access restrictions, and build artifact integrity require further production validation.

### 5.5 Audit Logging and Detection

**Threat:** Security events go undetected or audit records become unavailable.

**Potential impact:** Delayed incident response and reduced forensic visibility.

**Implemented controls:**
- AWS CloudTrail organizational trail.
- EventBridge security event processing.
- Lambda-based security group remediation.
- CloudWatch logging for remediation execution.

**Residual risk:** Centralized log retention, alerting, and independent log protection should be validated.

## 6. Automated Security Group Remediation

The platform implements an automated remediation workflow designed to detect and respond to risky security group changes.

Workflow:

1. A security group modification generates an AWS API event.
2. CloudTrail records the event.
3. EventBridge evaluates the event against configured rules.
4. The matching event invokes the remediation Lambda function.
5. Lambda evaluates the affected security group permissions.
6. The remediation function removes the identified unauthorized SSH exposure.
7. CloudWatch Logs capture execution details.

**Verification performed:**
- Lambda execution was tested.
- CloudWatch logs were inspected.
- Security group remediation logic was tested.
- A temporary SSH exposure test rule was removed after testing.

**Residual risk:** Automated remediation should be tested against additional event types, failure scenarios, and unexpected permission configurations.

## 7. Security Validation

The following validation activities were performed during implementation:

| Validation | Result |
|---|---|
| Terraform configuration validation | Performed |
| Terraform security scanning with Checkov | Performed |
| IAM policy validation | Performed |
| Lambda remediation testing | Performed |
| CloudWatch remediation log inspection | Performed |
| CloudTrail trail status inspection | Performed |
| Temporary SSH test rule removal | Confirmed |

These results document completed testing activities, not a guarantee that all security risks have been eliminated.

## 8. Identified Security Gaps

The following items remain candidates for additional hardening:

1. Implement HTTPS using ACM and a registered domain.
2. Establish automated container image vulnerability scanning.
3. Enforce image signing and deployment integrity.
4. Review IAM permissions for least privilege.
5. Strengthen Jenkins authentication and access restrictions.
6. Validate centralized CloudTrail log retention and protection.
7. Expand automated remediation testing.
8. Establish production alerting and incident response procedures.
9. Review backup, recovery, and disaster recovery requirements.

## 9. Risk Assessment

| Threat | Likelihood | Impact | Priority |
|---|---|---|---|
| Unauthorized network exposure | Medium | High | High |
| Compromised AWS credentials | Medium | Critical | Critical |
| Vulnerable container image | Medium | High | High |
| Jenkins compromise | Medium | Critical | Critical |
| Insufficient audit retention | Low-Medium | High | Medium |
| Remediation failure | Medium | Medium | Medium |

Risk ratings are qualitative assessments for the development environment and should be reassessed before production deployment.

## 10. Conclusion

The Secure Fargate Platform demonstrates infrastructure security practices through Terraform-managed AWS infrastructure, network segmentation, centralized audit logging, container deployment, and automated security group remediation.

Testing confirmed that key security workflows operate as intended in the development environment.

The remaining gaps identify additional work necessary to strengthen the platform before production deployment.

This threat model should be updated whenever significant infrastructure, application, or security control changes are introduced.
