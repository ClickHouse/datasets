#!/usr/bin/env bash
# The shared EC2 machine ("machine" runner) and EC2 fleets.
#
#   lib/ec2.sh ensure [--cpu N] [--memory NG] [--disk NG]   create/resize/start the machine; prints its instance id
#   lib/ec2.sh exec <shell command>                          run a command on the machine (via SSM), stream its output
#   lib/ec2.sh status | start | stop | terminate | ip
#   lib/ec2.sh push-config                                   store config.env in SSM Parameter Store (/datasets/config.env)
#   lib/ec2.sh bootstrap-iam                                 create the IAM role, instance profile and security group
#   lib/ec2.sh launch-fleet --count N [--type T] [--spot] [--disk G] --user-data FILE [--name NAME]
#   lib/ec2.sh fleet-count [--name NAME] | fleet-terminate [--name NAME]
#
# Everything is created from scratch if it does not exist: IAM role `datasets-worker`
# (SSM access + the permissions in infra/aws/worker-policy.json), an egress-only security
# group in the default VPC, and an Ubuntu 24.04 instance bootstrapped by infra/aws/user-data.sh.
# The machine has no SSH port open; commands go through AWS Systems Manager.

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
load_config
ensure_prereqs aws jq >/dev/null

AWS=(aws --region "$AWS_REGION" --output json)
[ -z "${AWS_PROFILE:-}" ] || AWS+=(--profile "$AWS_PROFILE")
ROLE_NAME="datasets-worker"
SG_NAME="datasets-worker"
NAME="$DATASETS_MACHINE_NAME"
AMI_PARAM="/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"

# Instance types ordered by price; the first one satisfying cpu and memory wins.
TYPES=(
    "m7i.large 2 8"      "r7i.large 2 16"
    "m7i.xlarge 4 16"    "r7i.xlarge 4 32"
    "m7i.2xlarge 8 32"   "r7i.2xlarge 8 64"
    "m7i.4xlarge 16 64"  "r7i.4xlarge 16 128"
    "m7i.8xlarge 32 128" "r7i.8xlarge 32 256"
    "m7i.12xlarge 48 192" "r7i.12xlarge 48 384"
    "m7i.16xlarge 64 256" "r7i.16xlarge 64 512"
    "m7i.24xlarge 96 384" "r7i.24xlarge 96 768"
    "m7i.48xlarge 192 768" "r7i.48xlarge 192 1536"
)

to_gb() { echo "$1" | sed -E 's/[Gg][Bb]?$//; s/[Tt][Bb]?$/*1024/' | bc 2>/dev/null || echo "$1" | tr -dc 0-9; }

choose_type() {
    local cpu="$1" mem="$2" t c m
    for entry in "${TYPES[@]}"; do
        read -r t c m <<<"$entry"
        if [ "$c" -ge "$cpu" ] && [ "$m" -ge "$mem" ]; then echo "$t"; return; fi
    done
    die "no instance type satisfies cpu>=$cpu memory>=${mem}G"
}

type_specs() { # prints "cpu mem" for an instance type
    local t="$1"
    for entry in "${TYPES[@]}"; do
        read -r tt c m <<<"$entry"; [ "$tt" = "$t" ] && { echo "$c $m"; return; }
    done
    "${AWS[@]}" ec2 describe-instance-types --instance-types "$t" \
        --query 'InstanceTypes[0].[VCpuInfo.DefaultVCpus, MemoryInfo.SizeInMiB]' --output text | awk '{print $1, int($2/1024)}'
}

account_id() { "${AWS[@]}" sts get-caller-identity --query Account --output text; }

# check_iam - what a launch needs, read-only: the worker role and instance profile, and the
# security group. Creating them is bootstrap_iam, run once with administrator credentials (or
# infra/aws/create-roles.sh); the writer's own role (datasets-launcher) may only read them, because
# a launcher that could rewrite the worker role's policy could grant itself anything through the
# machines it starts.
check_iam() {
    "${AWS[@]}" iam get-instance-profile --instance-profile-name "$ROLE_NAME" >/dev/null 2>&1 \
        || die "no instance profile $ROLE_NAME: run infra/aws/create-roles.sh (or lib/ec2.sh bootstrap-iam) with administrator credentials"
    [ -n "$(sg_id)" ] && [ "$(sg_id)" != None ] \
        || die "no security group $SG_NAME in $AWS_REGION: run infra/aws/create-roles.sh"
}

bootstrap_iam() {
    if ! "${AWS[@]}" iam get-role --role-name "$ROLE_NAME" >/dev/null 2>&1; then
        log "creating IAM role $ROLE_NAME"
        "${AWS[@]}" iam create-role --role-name "$ROLE_NAME" --assume-role-policy-document '{
            "Version": "2012-10-17",
            "Statement": [{"Effect": "Allow", "Principal": {"Service": "ec2.amazonaws.com"}, "Action": "sts:AssumeRole"}]}' >/dev/null
        "${AWS[@]}" iam attach-role-policy --role-name "$ROLE_NAME" --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
    fi
    local policy; policy="$(sed "s/__ACCOUNT_ID__/$(account_id)/g; s/__REGION__/$AWS_REGION/g" "$REPO_ROOT/infra/aws/worker-policy.json")"
    "${AWS[@]}" iam put-role-policy --role-name "$ROLE_NAME" --policy-name datasets-worker --policy-document "$policy"
    if ! "${AWS[@]}" iam get-instance-profile --instance-profile-name "$ROLE_NAME" >/dev/null 2>&1; then
        "${AWS[@]}" iam create-instance-profile --instance-profile-name "$ROLE_NAME" >/dev/null
        "${AWS[@]}" iam add-role-to-instance-profile --instance-profile-name "$ROLE_NAME" --role-name "$ROLE_NAME"
        log "waiting for the instance profile to propagate"; sleep 15
    fi
    local vpc; vpc="$("${AWS[@]}" ec2 describe-vpcs --filters Name=isDefault,Values=true --query 'Vpcs[0].VpcId' --output text)"
    [ "$vpc" != None ] || die "no default VPC in $AWS_REGION; set DATASETS_MACHINE_SUBNET_ID and create the security group manually"
    if [ "$("${AWS[@]}" ec2 describe-security-groups --filters Name=group-name,Values="$SG_NAME" Name=vpc-id,Values="$vpc" --query 'length(SecurityGroups)')" = 0 ]; then
        log "creating security group $SG_NAME (egress only)"
        "${AWS[@]}" ec2 create-security-group --group-name "$SG_NAME" --vpc-id "$vpc" --description "datasets worker: no inbound, managed via SSM" >/dev/null
    fi
}

sg_id() {
    local vpc; vpc="$("${AWS[@]}" ec2 describe-vpcs --filters Name=isDefault,Values=true --query 'Vpcs[0].VpcId' --output text)"
    "${AWS[@]}" ec2 describe-security-groups --filters Name=group-name,Values="$SG_NAME" Name=vpc-id,Values="$vpc" --query 'SecurityGroups[0].GroupId' --output text
}

find_instance() { # prints "id state type" or nothing
    "${AWS[@]}" ec2 describe-instances \
        --filters "Name=tag:Name,Values=$NAME" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
        --query 'Reservations[].Instances[].[InstanceId, State.Name, InstanceType]' --output text | head -n1
}

render_user_data() {
    sed -e "s|__REPO_URL__|${DATASETS_REPO_URL:-https://github.com/ClickHouse/datasets.git}|g" \
        -e "s|__BRANCH__|${DATASETS_REPO_BRANCH:-main}|g" \
        -e "s|__USER__|${DATASETS_MACHINE_USER}|g" \
        -e "s|__REGION__|${AWS_REGION}|g" \
        -e "s|__RUNS_WRITER__|${DATASETS_MACHINE_RUNS_WRITER:-1}|g" \
        "$REPO_ROOT/infra/aws/user-data.sh"
}

wait_ssm() {
    local id="$1" i
    log "waiting for SSM agent on $id"
    for i in $(seq 1 90); do
        if [ "$("${AWS[@]}" ssm describe-instance-information --filters "Key=InstanceIds,Values=$id" --query 'InstanceInformationList[0].PingStatus' --output text 2>/dev/null)" = Online ]; then return 0; fi
        sleep 10
    done
    die "SSM agent on $id did not come online"
}

wait_bootstrap() {
    local id="$1" i
    log "waiting for bootstrap (cloud-init) to finish on $id"
    for i in $(seq 1 120); do
        if run_remote "$id" "test -f /etc/datasets/bootstrapped && echo yes" 2>/dev/null | grep -q yes; then return 0; fi
        sleep 15
    done
    die "bootstrap did not finish on $id"
}

ensure() {
    local cpu=4 mem=16 disk=100
    while [ $# -gt 0 ]; do
        case "$1" in
            --cpu) cpu="$2"; shift ;;
            --memory) mem="$(to_gb "$2")"; shift ;;
            --disk) disk="$(to_gb "$2")"; shift ;;
        esac; shift
    done
    check_iam
    local inst id state type wanted
    inst="$(find_instance)"
    wanted="$(choose_type "$cpu" "$mem")"
    if [ -z "$inst" ]; then
        local ami subnet_args=()
        ami="$("${AWS[@]}" ssm get-parameters --names "$AMI_PARAM" --query 'Parameters[0].Value' --output text)"
        [ -z "${DATASETS_MACHINE_SUBNET_ID:-}" ] || subnet_args+=(--subnet-id "$DATASETS_MACHINE_SUBNET_ID")
        [ -z "${DATASETS_MACHINE_KEY_NAME:-}" ] || subnet_args+=(--key-name "$DATASETS_MACHINE_KEY_NAME")
        log "launching $wanted ($ami, ${disk}G gp3) as $NAME"
        id="$("${AWS[@]}" ec2 run-instances --image-id "$ami" --instance-type "$wanted" --count 1 \
            --iam-instance-profile "Name=$ROLE_NAME" --security-group-ids "$(sg_id)" "${subnet_args[@]}" \
            --block-device-mappings "[{\"DeviceName\":\"/dev/sda1\",\"Ebs\":{\"VolumeSize\":$disk,\"VolumeType\":\"gp3\",\"DeleteOnTermination\":true}}]" \
            --metadata-options "HttpTokens=required,HttpPutResponseHopLimit=2" \
            --user-data "$(render_user_data)" \
            --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$NAME},{Key=datasets:role,Value=worker}]" "ResourceType=volume,Tags=[{Key=Name,Value=$NAME},{Key=datasets:role,Value=worker}]" \
            --query 'Instances[0].InstanceId' --output text)"
        "${AWS[@]}" ec2 wait instance-running --instance-ids "$id"
        wait_ssm "$id"; wait_bootstrap "$id"
    else
        read -r id state type <<<"$inst"
        local have_cpu have_mem; read -r have_cpu have_mem <<<"$(type_specs "$type")"
        if [ "$have_cpu" -lt "$cpu" ] || [ "$have_mem" -lt "$mem" ]; then
            log "resizing $id from $type to $wanted"
            [ "$state" = stopped ] || { "${AWS[@]}" ec2 stop-instances --instance-ids "$id" >/dev/null; "${AWS[@]}" ec2 wait instance-stopped --instance-ids "$id"; }
            "${AWS[@]}" ec2 modify-instance-attribute --instance-id "$id" --instance-type "{\"Value\":\"$wanted\"}"
            state=stopped
        fi
        local vol vol_size
        read -r vol vol_size <<<"$("${AWS[@]}" ec2 describe-volumes --filters "Name=attachment.instance-id,Values=$id" --query 'Volumes[0].[VolumeId, Size]' --output text)"
        if [ "$vol_size" -lt "$disk" ]; then
            log "growing root volume $vol from ${vol_size}G to ${disk}G"
            "${AWS[@]}" ec2 modify-volume --volume-id "$vol" --size "$disk" >/dev/null
            NEED_GROWPART=1
        fi
        if [ "$state" != running ]; then
            log "starting $id"; "${AWS[@]}" ec2 start-instances --instance-ids "$id" >/dev/null
            "${AWS[@]}" ec2 wait instance-running --instance-ids "$id"
        fi
        wait_ssm "$id"
        [ "${NEED_GROWPART:-0}" = 0 ] || run_remote "$id" "sudo growpart /dev/nvme0n1 1 2>/dev/null || sudo growpart /dev/xvda 1 2>/dev/null; sudo resize2fs \$(findmnt -n -o SOURCE /) >/dev/null 2>&1 || true" >/dev/null || true
    fi
    echo "$id"
}

# run_remote <instance id> <command>   (runs as the machine user, streams output, returns exit code)
run_remote() {
    local id="$1" cmd="$2"
    local wrapped; wrapped="sudo -u $DATASETS_MACHINE_USER -i bash -lc $(printf '%q' "$cmd")"
    local params; params="$(jq -cn --arg c "$wrapped" '{commands: [$c]}')"
    local cid; cid="$("${AWS[@]}" ssm send-command --instance-ids "$id" --document-name AWS-RunShellScript \
        --comment "datasets" --timeout-seconds 172800 --parameters "$params" --query 'Command.CommandId' --output text)"
    local status printed=0
    while :; do
        sleep 5
        status="$("${AWS[@]}" ssm get-command-invocation --command-id "$cid" --instance-id "$id" --query Status --output text 2>/dev/null || echo Pending)"
        case "$status" in Pending|InProgress|Delayed) continue ;; esac
        break
    done
    "${AWS[@]}" ssm get-command-invocation --command-id "$cid" --instance-id "$id" --query '[StandardOutputContent, StandardErrorContent]' --output text | sed '/^None$/d'
    [ "$status" = Success ]
}

instance_id_or_die() { local inst; inst="$(find_instance)"; [ -n "$inst" ] || die "machine $NAME does not exist (run: lib/ec2.sh ensure)"; awk '{print $1}' <<<"$inst"; }

push_config() {
    local f="${DATASETS_CONFIG:-$REPO_ROOT/config.env}"; [ -f "$f" ] || die "$f not found"
    local tier=Standard; [ "$(stat -c %s "$f")" -le 4096 ] || tier=Advanced
    "${AWS[@]}" ssm put-parameter --name /datasets/config.env --type SecureString --tier "$tier" --overwrite --value "$(cat "$f")" >/dev/null
    log "config.env stored in SSM parameter /datasets/config.env ($tier tier)"
}

launch_fleet() {
    local count=1 type="t3.micro" spot=0 disk=30 user_data="" name="datasets-fleet"
    while [ $# -gt 0 ]; do
        case "$1" in
            --count) count="$2"; shift ;; --type) type="$2"; shift ;; --spot) spot=1 ;;
            --disk) disk="$(to_gb "$2")"; shift ;; --user-data) user_data="$2"; shift ;; --name) name="$2"; shift ;;
        esac; shift
    done
    [ -f "$user_data" ] || die "--user-data file required"
    check_iam
    local ami market=()
    ami="$("${AWS[@]}" ssm get-parameters --names "$AMI_PARAM" --query 'Parameters[0].Value' --output text)"
    [ "$spot" = 0 ] || market=(--instance-market-options '{"MarketType":"spot","SpotOptions":{"SpotInstanceType":"one-time","InstanceInterruptionBehavior":"terminate"}}')
    local launched=0 batch
    while [ "$launched" -lt "$count" ]; do
        batch=$(( count - launched )); [ "$batch" -le 100 ] || batch=100
        "${AWS[@]}" ec2 run-instances --image-id "$ami" --instance-type "$type" --count "$batch" \
            --iam-instance-profile "Name=$ROLE_NAME" --security-group-ids "$(sg_id)" "${market[@]}" \
            --instance-initiated-shutdown-behavior terminate \
            --block-device-mappings "[{\"DeviceName\":\"/dev/sda1\",\"Ebs\":{\"VolumeSize\":$disk,\"VolumeType\":\"gp3\",\"DeleteOnTermination\":true}}]" \
            --user-data "file://$user_data" \
            --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$name},{Key=datasets:role,Value=fleet}]" "ResourceType=volume,Tags=[{Key=Name,Value=$name},{Key=datasets:role,Value=fleet}]" \
            --query 'Instances[].InstanceId' --output text | tr '\t' '\n'
        launched=$(( launched + batch ))
    done
}

fleet_count() {
    local name="datasets-fleet"; [ "${1:-}" != --name ] || name="$2"
    "${AWS[@]}" ec2 describe-instances --filters "Name=tag:Name,Values=$name" "Name=instance-state-name,Values=pending,running" --query 'length(Reservations[].Instances[])' --output text
}
fleet_terminate() {
    local name="datasets-fleet"; [ "${1:-}" != --name ] || name="$2"
    local ids; ids="$("${AWS[@]}" ec2 describe-instances --filters "Name=tag:Name,Values=$name" "Name=instance-state-name,Values=pending,running,stopped" --query 'Reservations[].Instances[].InstanceId' --output text)"
    [ -n "$ids" ] && "${AWS[@]}" ec2 terminate-instances --instance-ids $ids >/dev/null && log "terminated: $ids" || log "no fleet instances"
}

cmd="${1:-}"; shift || true
case "$cmd" in
    ensure) ensure "$@" ;;
    exec) run_remote "$(instance_id_or_die)" "$*" ;;
    status) find_instance || echo "no machine" ;;
    ip) "${AWS[@]}" ec2 describe-instances --instance-ids "$(instance_id_or_die)" --query 'Reservations[0].Instances[0].PublicIpAddress' --output text ;;
    start) "${AWS[@]}" ec2 start-instances --instance-ids "$(instance_id_or_die)" >/dev/null && log started ;;
    stop) "${AWS[@]}" ec2 stop-instances --instance-ids "$(instance_id_or_die)" >/dev/null && log stopping ;;
    terminate) "${AWS[@]}" ec2 terminate-instances --instance-ids "$(instance_id_or_die)" >/dev/null && log terminating ;;
    push-config) push_config ;;
    bootstrap-iam) bootstrap_iam ;;
    launch-fleet) launch_fleet "$@" ;;
    fleet-count) fleet_count "$@" ;;
    fleet-terminate) fleet_terminate "$@" ;;
    *) sed -n '2,16p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
