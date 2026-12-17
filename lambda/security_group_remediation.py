
import json
import logging
import os
import boto3

logger = logging.getLogger()
logger.setLevel(logging.INFO)

DANGEROUS_PORTS = {22, 3389}
PUBLIC_CIDRS = {"0.0.0.0/0", "::/0"}

sns = boto3.client("sns")
SNS_TOPIC_ARN = os.environ.get("SNS_TOPIC_ARN")


def normalize_items(value):
    """Handle CloudTrail list and wrapped-items formats."""
    if isinstance(value, list):
        return value
    if isinstance(value, dict):
        return value.get("items", [])
    return []


def is_violation(permission):
    from_port = permission.get("fromPort")
    to_port = permission.get("toPort")

    if from_port is None or to_port is None:
        return False

    public_access = any(
        item.get("cidrIp") in PUBLIC_CIDRS
        for item in normalize_items(permission.get("ipRanges", []))
    ) or any(
        item.get("cidrIpv6") in PUBLIC_CIDRS
        for item in normalize_items(permission.get("ipv6Ranges", []))
    )

    dangerous_port = any(
        from_port <= port <= to_port for port in DANGEROUS_PORTS
    )

    return public_access and dangerous_port


def lambda_handler(event, context):
    detail = event.get("detail", {})
    event_name = detail.get("eventName", "")
    parameters = detail.get("requestParameters", {})
    violations = []

    if event_name == "AuthorizeSecurityGroupIngress":
        permissions = normalize_items(parameters.get("ipPermissions", []))

        for permission in permissions:
            if is_violation(permission):
                violations.append({
                    "fromPort": permission.get("fromPort"),
                    "toPort": permission.get("toPort"),
                    "protocol": permission.get("ipProtocol"),
                })

    if violations:
        message = {
            "alert": "PUBLIC SSH/RDP EXPOSURE DETECTED",
            "securityGroupId": parameters.get("groupId"),
            "eventName": event_name,
            "violations": violations,
        }

        logger.warning("%s", json.dumps(message))

        if not SNS_TOPIC_ARN:
            logger.error("SNS_TOPIC_ARN environment variable is missing.")
        else:
            try:
                sns.publish(
                    TopicArn=SNS_TOPIC_ARN,
                    Subject="AWS SECURITY ALERT: Public SSH/RDP Exposure",
                    Message=json.dumps(message, indent=2),
                )
                logger.info("Security alert published to SNS.")
            except Exception:
                logger.exception("Failed to publish security alert to SNS.")

    else:
        logger.info("No targeted public SSH/RDP exposure detected.")

    return {
        "statusCode": 200,
        "eventName": event_name,
        "securityGroupId": parameters.get("groupId"),
        "violationsDetected": len(violations),
        "violations": violations,
    }
