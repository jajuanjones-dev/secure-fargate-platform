# Secure Fargate Platform — AWS Architecture

## 1. Overview

This project implements a secure, containerized application deployment platform on AWS using Terraform, Jenkins, Amazon ECR, Amazon ECS with AWS Fargate, and security monitoring.

The AWS Organization contains five accounts: Management, Development, Log Archive, Production, and Security.

## 2. AWS Organization

```mermaid
flowchart TB
    ORG["AWS Organization"]
    ORG --> MGMT["Management Account<br/>991105135694"]
    ORG --> DEV["Development Account<br/>905360293380"]
    ORG --> LOG["Log Archive Account<br/>298076453987"]
    ORG --> PROD["Production Account<br/>776502241930"]
    ORG --> SEC["Security Account<br/>128809564354"]
    MGMT --> CT["Organization CloudTrail<br/>Multi-region • Logging enabled"]
    CT --> S3["S3 Bucket<br/>jjones-org-cloudtrail-logs"]
    DEV --> APP["Development Workloads"]
    PROD --> PRODNOTE["Production Account Exists<br/>Separate deployment not verified"]
    LOG --> LOGNOTE["Account Exists<br/>Trail bucket integration not verified"]
    SEC --> SECNOTE["Account Exists<br/>Central security integrations not verified"]
```

## 3. Development Application Infrastructure

```mermaid
flowchart TB
    USER["Application Users"] --> ALB["Internet-facing Application Load Balancer<br/>HTTP :80"]
    WAF["AWS WAF Web ACL<br/>Associated with ALB"] -.-> ALB
    ALB --> ECS["Amazon ECS Service"]
    ECS --> TASK["AWS Fargate Tasks"]
    ECR["Amazon ECR<br/>sfp-app"] -.->|"Image retrieval"| TASK
    TASK --> SECRET["AWS Secrets Manager<br/>sfp-dev/app-secret"]

    subgraph VPC["Development VPC"]
        ALB
        WAF
        ECS
        TASK
        PUBLIC["Public Subnets<br/>2 Availability Zones"]
        PRIVATE["Private Subnets<br/>2 Availability Zones"]
        VPCE["VPC Endpoints<br/>ECR • CloudWatch Logs<br/>Secrets Manager • S3"]
    end

    PUBLIC --> ALB
    PRIVATE --> TASK
    TASK --> VPCE
```

## 4. CI/CD Pipeline

```mermaid
flowchart TD
    GIT["GitHub Repository"] --> JENKINS["Jenkins EC2 Instance<br/>Checks for commits periodically"]
    JENKINS --> CHECKOV["Checkov<br/>Infrastructure Security Scan"]
    CHECKOV --> BUILD["Build Container Image"]
    BUILD --> PUSH["Assume CI Image-Push Role"]
    PUSH --> ECR["Push Image to Amazon ECR"]
    ECR --> SCAN["ECR Vulnerability Scan Gate"]
    SCAN --> DEPLOY["Assume Restricted Deployer Role"]
    DEPLOY --> TF["Terraform Plan and Apply"]
    TF --> ECS["Deploy to Development ECS"]
    ECS --> SMOKE["Application Smoke Test"]
    SMOKE --> APPROVAL["Manual Production Approval"]
    APPROVAL --> PROMOTE["Promote Image Tag<br/>prod- prefix"]
```

## 5. Security Monitoring and Alerting

```mermaid
flowchart TD
    SG["EC2 Security Group Ingress Change"] --> CT["CloudTrail Event"]
    CT --> EB["Amazon EventBridge Rule<br/>sfp-security-group-changes"]
    EB --> LAMBDA["AWS Lambda<br/>sfp-security-group-remediation"]
    LAMBDA --> SNS["Amazon SNS<br/>sfp-security-alerts"]
    SNS --> EMAIL["Email Security Alert"]
    GD["Amazon GuardDuty"]
    SH["AWS Security Hub"]
    CONFIG["AWS Config"]
```

The Lambda function detects public SSH/RDP exposure and sends an SNS email alert. It does not currently revoke the security group rule automatically.

## 6. Security Controls

- AWS Organizations with five accounts.
- Organization-level, multi-region CloudTrail with log-file validation enabled.
- Amazon GuardDuty detector.
- AWS Security Hub.
- AWS Config continuous recording.
- AWS WAF associated with the application load balancer.
- Amazon ECR image scanning on push and immutable image tags.
- Secrets Manager for application secrets.
- IAM roles for Jenkins, image publishing, deployment, ECS tasks, and Lambda.
- EventBridge and Lambda security-group change detection.
- SNS email notifications.
- Terraform-managed infrastructure.
- Checkov infrastructure-as-code security scanning.

## 7. Verified Architecture Boundaries

- Development application infrastructure is deployed in account `905360293380`.
- The Production account exists, but a separate production ECS service or application deployment was not verified.
- The Log Archive and Security accounts exist, but their service integrations and resource ownership were not established by this audit.
- The organization CloudTrail trail is owned by the Management account and is actively logging.
- The application load balancer currently uses HTTP on port 80; HTTPS was not verified.
- The Lambda security function detects and reports targeted exposure; it does not automatically remediate it.
- ECR stores container images; ECS/Fargate retrieves images for running tasks.

## 8. Architecture Verification

This document reflects the AWS resources and configuration inspected during the December 16, 2026 infrastructure audit. Account existence, deployed resources, and unverified integrations are distinguished to avoid presenting planned architecture as deployed infrastructure.
