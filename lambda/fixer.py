import os
import boto3
from botocore.exceptions import ClientError

s3 = boto3.client("s3")
ec2 = boto3.client("ec2")
sns = boto3.client("sns")

DRY_RUN = os.environ.get("DRY_RUN", "true") != "false"
TOPIC_ARN = os.environ["TOPIC_ARN"]


def is_allowed(tags):
    """Only touch resources tagged AutoFix=true."""
    return {"Key": "AutoFix", "Value": "true"} in tags


def fix_bucket(arn):
    bucket = arn.split(":::")[-1]
    try:
        tags = s3.get_bucket_tagging(Bucket=bucket)["TagSet"]
    except ClientError:
        tags = []
    if not is_allowed(tags):
        return None

    if not DRY_RUN:
        s3.put_public_access_block(
            Bucket=bucket,
            PublicAccessBlockConfiguration={
                "BlockPublicAcls": True,
                "IgnorePublicAcls": True,
                "BlockPublicPolicy": True,
                "RestrictPublicBuckets": True,
            },
        )
    return f"Block public access on bucket {bucket}"


def open_ssh_rules(permissions):
    """Find rules that open port 22 to the whole internet."""
    found = []
    for rule in permissions:
        all_traffic = rule["IpProtocol"] == "-1"
        ssh = rule["IpProtocol"] == "tcp" and rule["FromPort"] <= 22 <= rule["ToPort"]
        if not (all_traffic or ssh):
            continue
        v4 = [r for r in rule["IpRanges"] if r["CidrIp"] == "0.0.0.0/0"]
        v6 = [r for r in rule["Ipv6Ranges"] if r["CidrIpv6"] == "::/0"]
        if v4 or v6:
            bad = {"IpProtocol": rule["IpProtocol"]}
            if ssh:
                bad["FromPort"], bad["ToPort"] = rule["FromPort"], rule["ToPort"]
            if v4:
                bad["IpRanges"] = [{"CidrIp": "0.0.0.0/0"}]
            if v6:
                bad["Ipv6Ranges"] = [{"CidrIpv6": "::/0"}]
            found.append(bad)
    return found


def fix_ssh(arn):
    group_id = arn.split("/")[-1]
    group = ec2.describe_security_groups(GroupIds=[group_id])["SecurityGroups"][0]
    if not is_allowed(group.get("Tags", [])):
        return None

    bad_rules = open_ssh_rules(group["IpPermissions"])
    if not bad_rules:
        return None
    if not DRY_RUN:
        ec2.revoke_security_group_ingress(GroupId=group_id, IpPermissions=bad_rules)
    return f"Remove public SSH access from {group_id}"


FIXES = {"S3.8": fix_bucket, "EC2.19": fix_ssh}


def handler(event, context):
    results = []
    for finding in event["detail"]["findings"]:
        control = finding["Compliance"]["SecurityControlId"]
        arn = finding["Resources"][0]["Id"]
        if control not in FIXES:
            continue
        action = FIXES[control](arn)
        if action is None:
            print(f"Skipped {arn}")
            continue
        status = "DRY RUN, nothing changed" if DRY_RUN else "FIXED"
        message = f"{status}: {action}"
        print(message)
        sns.publish(TopicArn=TOPIC_ARN, Subject="AWS auto-fix", Message=message)
        results.append(message)
    return results
