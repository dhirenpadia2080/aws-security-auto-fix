# AWS Threat Response

Finds two unsafe AWS settings, fixes them automatically and sends an email alert.
Built with Terraform and Python.

```mermaid
flowchart LR
  A[AWS Config] --> B[Security Hub]
  B --> C[EventBridge]
  G[GuardDuty] --> C
  C --> D[Lambda fixer]
  C --> E[SNS email]
  D --> E
```

## What it fixes

| Problem | Check | Fix |
|---|---|---|
| Port 22 open to the internet | EC2.19 | Removes the public rule |
| S3 public access not blocked | S3.8 | Turns on Block Public Access |

GuardDuty findings are sent by email for a person to review.

## Safety

- Dry-run mode is on by default
- Changes only resources tagged `AutoFix=true`
- The Lambda role has minimum permissions

## Run it

1. Create `terraform.tfvars` with `alert_email = "you@example.com"`
2. Run `terraform init`, `terraform plan` and `terraform apply`
3. Confirm the SNS email
4. To allow real fixes, add `dry_run = "false"` to `terraform.tfvars` and apply again
5. Run `terraform destroy` when finished

Use a personal test account only. `test.tf` creates unsafe test resources on purpose,
and some services cost money after their free trials.

## Limits

- Covers two problems in one AWS region
- Tested in a small lab, not in production
