#!/bin/bash
# cloud-init user data for the shared datasets machine (rendered by lib/ec2.sh).
set -euxo pipefail
REPO_URL="__REPO_URL__"
BRANCH="__BRANCH__"
RUN_USER="__USER__"
REGION="__REGION__"
RUNS_WRITER="__RUNS_WRITER__"

export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y git jq curl unzip
if ! command -v aws >/dev/null; then
    curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-$(uname -m).zip" -o /tmp/awscliv2.zip
    (cd /tmp && unzip -q awscliv2.zip && ./aws/install)
fi

mkdir -p /etc/datasets && touch /etc/datasets/machine
id -u "$RUN_USER" >/dev/null 2>&1 || useradd -m -s /bin/bash "$RUN_USER"
install -d -o "$RUN_USER" -g "$RUN_USER" /opt/datasets
if [ ! -d /opt/datasets/.git ]; then
    sudo -u "$RUN_USER" git clone -q -b "$BRANCH" "$REPO_URL" /opt/datasets
else
    sudo -u "$RUN_USER" git -C /opt/datasets pull -q --ff-only
fi

# Credentials and endpoints come from SSM Parameter Store (lib/ec2.sh push-config).
aws ssm get-parameter --region "$REGION" --with-decryption --name /datasets/config.env \
    --query Parameter.Value --output text > /opt/datasets/config.env
chown "$RUN_USER:$RUN_USER" /opt/datasets/config.env && chmod 600 /opt/datasets/config.env

cd /opt/datasets
sudo -u "$RUN_USER" -H lib/install-prereqs.sh
if [ "$RUNS_WRITER" = 1 ]; then
    infra/writer/install.sh
fi
lib/cron.sh install
touch /etc/datasets/bootstrapped
