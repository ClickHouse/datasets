#!/usr/bin/env bash
# Creates the IAM roles that let the writer machine launch and manage worker machines, and
# attaches the launcher role to the writer. Run once, by an administrator - in AWS CloudShell,
# or anywhere with credentials that may create IAM roles - not on the writer, which has none.
#
#   infra/aws/create-roles.sh [--region <fleet region>] [--instance-id <writer>] [--instance-region <its region>]
#
# Defaults: the fleet in us-east-1, beside the writer i-0b63677b41eec64c7 (us-east-1), so the
# data workers send back crosses no region boundary.
#
# What it creates - all idempotent, a rerun updates the policies and skips what exists:
#
#   datasets-worker    role + instance profile for the machines the writer launches: reads its
#                      config from SSM, is managed through SSM, and may launch and stop further
#                      machines of its own kind (infra/aws/worker-policy.json).
#   datasets-launcher  role + instance profile for the writer (infra/aws/launcher-policy.json):
#                      launch, tag, stop, start, resize, terminate and run commands on machines
#                      tagged datasets:role = worker|fleet - and nothing else in the account. It
#                      may pass datasets-worker to EC2 but not change it, so it cannot grant itself
#                      more through the machines it launches.
#   datasets-worker    security group in the fleet region's default VPC: no inbound rules.
#
# Then it attaches datasets-launcher to the writer (replacing any profile it already has, after
# saying which).
set -euo pipefail
REGION=us-east-1
INSTANCE_ID=i-0b63677b41eec64c7
INSTANCE_REGION=us-east-1
while [ $# -gt 0 ]; do
    case "$1" in
        --region) REGION="$2"; shift ;;
        --instance-id) INSTANCE_ID="$2"; shift ;;
        --instance-region) INSTANCE_REGION="$2"; shift ;;
        *) echo "unknown argument $1" >&2; exit 1 ;;
    esac
    shift
done
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
say() { printf '%s\n' "$*" >&2; }
render() { sed "s/__ACCOUNT_ID__/$ACCOUNT_ID/g; s/__REGION__/$REGION/g" "$1"; }
TRUST='{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ec2.amazonaws.com"},"Action":"sts:AssumeRole"}]}'

say "account $ACCOUNT_ID, fleet region $REGION, writer $INSTANCE_ID ($INSTANCE_REGION)"

# The writer must not carry the tag the launcher is scoped to, or it could terminate itself.
tag="$(aws ec2 describe-tags --region "$INSTANCE_REGION" \
        --filters "Name=resource-id,Values=$INSTANCE_ID" "Name=key,Values=datasets:role" \
        --query 'Tags[0].Value' --output text)"
if [ "$tag" != None ]; then
    say "refusing: $INSTANCE_ID is tagged datasets:role=$tag, which would let it terminate itself"; exit 1
fi

ensure_role() {   # ensure_role <name> <policy file> [managed policy arn]
    local name="$1" file="$2" managed="${3:-}"
    if ! aws iam get-role --role-name "$name" >/dev/null 2>&1; then
        say "creating role $name"
        aws iam create-role --role-name "$name" --assume-role-policy-document "$TRUST" \
            --description "ClickHouse public datasets: $name" >/dev/null
    fi
    [ -z "$managed" ] || aws iam attach-role-policy --role-name "$name" --policy-arn "$managed"
    aws iam put-role-policy --role-name "$name" --policy-name "$name" --policy-document "$(render "$file")"
    if ! aws iam get-instance-profile --instance-profile-name "$name" >/dev/null 2>&1; then
        say "creating instance profile $name"
        aws iam create-instance-profile --instance-profile-name "$name" >/dev/null
        aws iam add-role-to-instance-profile --instance-profile-name "$name" --role-name "$name"
    fi
}

ensure_role datasets-worker "$here/worker-policy.json" arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
ensure_role datasets-launcher "$here/launcher-policy.json"

vpc="$(aws ec2 describe-vpcs --region "$REGION" --filters Name=isDefault,Values=true --query 'Vpcs[0].VpcId' --output text)"
if [ "$vpc" = None ]; then
    say "no default VPC in $REGION: create a security group named datasets-worker (no inbound rules) yourself"
elif [ "$(aws ec2 describe-security-groups --region "$REGION" --filters Name=group-name,Values=datasets-worker Name=vpc-id,Values="$vpc" --query 'length(SecurityGroups)')" = 0 ]; then
    say "creating security group datasets-worker in $vpc"
    aws ec2 create-security-group --region "$REGION" --group-name datasets-worker --vpc-id "$vpc" \
        --description "datasets worker: no inbound, managed via SSM" >/dev/null
fi

say "waiting for the instance profile to propagate"; sleep 15
assoc="" arn=""
IFS=$'\t' read -r assoc arn < <(aws ec2 describe-iam-instance-profile-associations --region "$INSTANCE_REGION" \
            --filters "Name=instance-id,Values=$INSTANCE_ID" "Name=state,Values=associated" \
            --query 'IamInstanceProfileAssociations[0].[AssociationId, IamInstanceProfile.Arn]' --output text) || true
if [ -z "$assoc" ] || [ "$assoc" = None ]; then
    aws ec2 associate-iam-instance-profile --region "$INSTANCE_REGION" --instance-id "$INSTANCE_ID" \
        --iam-instance-profile Name=datasets-launcher >/dev/null
    say "attached datasets-launcher to $INSTANCE_ID"
else
    case "$arn" in
        */datasets-launcher) say "$INSTANCE_ID already has datasets-launcher" ;;
        *) say "$INSTANCE_ID has $arn; replacing it with datasets-launcher"
           aws ec2 replace-iam-instance-profile-association --region "$INSTANCE_REGION" \
               --association-id "$assoc" --iam-instance-profile Name=datasets-launcher >/dev/null ;;
    esac
fi
say "done. On the writer: aws sts get-caller-identity should now name the datasets-launcher role"
