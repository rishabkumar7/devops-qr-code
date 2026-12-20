#!/usr/bin/env bash
#
# Deletes everything this project created in AWS, in the right order:
#   1. The API on the cluster, which also removes its load balancer
#   2. Load balancers, target groups and security groups left behind
#   3. Everything Terraform manages
#
# Usage:
#   ./scripts/destroy.sh            delete everything (asks first)
#   ./scripts/destroy.sh --dry-run  only show what would be deleted

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INFRA="$ROOT/infra"
MANIFEST="$ROOT/k8s/api.yaml"
DRY_RUN=false

case "${1:-}" in
  "") ;;
  --dry-run) DRY_RUN=true ;;
  *) echo "Usage: $0 [--dry-run]" >&2; exit 1 ;;
esac

step() { printf '\n==> %s\n' "$1"; }
warn() { printf 'WARNING: %s\n' "$1" >&2; }
die()  { printf 'ERROR: %s\n' "$1" >&2; exit 1; }

# Reads a simple  name = "value"  line from terraform.tfvars
tfvar() {
  sed -nE "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*\"([^\"]+)\".*/\1/p" "$INFRA/terraform.tfvars"
}

for tool in aws kubectl terraform; do
  command -v "$tool" >/dev/null || die "$tool is not installed"
done

REGION="$(tfvar aws_region)"
CLUSTER="$(tfvar cluster_name)"
[ -n "$REGION" ] && [ -n "$CLUSTER" ] || die "aws_region or cluster_name is missing from infra/terraform.tfvars"
export AWS_PAGER=""

ACCOUNT="$(aws sts get-caller-identity --query Account --output text)" || die "not logged in to AWS"

# The load balancer controller puts this tag on everything it creates
TAG_KEY="elbv2.k8s.aws/cluster"

# Keeps only the load balancer or target group ARNs that belong to this cluster
only_this_cluster() {
  local arn owner
  for arn in "$@"; do
    owner="$(aws elbv2 describe-tags --region "$REGION" --resource-arns "$arn" \
      --query "TagDescriptions[0].Tags[?Key=='$TAG_KEY'].Value | [0]" --output text)"
    if [ "$owner" = "$CLUSTER" ]; then echo "$arn"; fi
  done
}

find_load_balancers() {
  local arns
  arns="$(aws elbv2 describe-load-balancers --region "$REGION" --query "LoadBalancers[].LoadBalancerArn" --output text)"
  only_this_cluster $arns
}

find_target_groups() {
  local arns
  arns="$(aws elbv2 describe-target-groups --region "$REGION" --query "TargetGroups[].TargetGroupArn" --output text)"
  only_this_cluster $arns
}

find_security_groups() {
  aws ec2 describe-security-groups --region "$REGION" --filters "Name=tag:$TAG_KEY,Values=$CLUSTER" \
    --query "SecurityGroups[].GroupId" --output text | tr '\t' '\n'
}

# AWS takes a few minutes to let go of a security group after its load balancer is deleted
delete_security_group() {
  local id="$1" try output
  for try in $(seq 1 20); do
    if output="$(aws ec2 delete-security-group --region "$REGION" --group-id "$id" 2>&1)"; then
      echo "Deleted $id"
      return 0
    fi
    case "$output" in
      *InvalidGroup.NotFound*) echo "$id is already gone"; return 0 ;;
      *DependencyViolation*)   echo "$id is still in use, retrying in 15s ($try/20)"; sleep 15 ;;
      *)                       warn "$output"; return 1 ;;
    esac
  done
  return 1
}

if output="$(aws eks describe-cluster --region "$REGION" --name "$CLUSTER" --query cluster.status --output text 2>&1)"; then
  CLUSTER_STATUS="$output"
else
  case "$output" in
    *ResourceNotFoundException*) CLUSTER_STATUS="not found" ;;
    *) die "could not check the cluster: $output" ;;
  esac
fi

load_balancers="$(find_load_balancers)"
target_groups="$(find_target_groups)"
security_groups="$(find_security_groups)"

step "What will be deleted"
echo "AWS account:  $ACCOUNT ($REGION)"
echo "EKS cluster:  $CLUSTER ($CLUSTER_STATUS)"
echo "Created by Kubernetes:"
found="$(printf '%s\n' "$load_balancers" "$target_groups" "$security_groups" | sed '/^$/d; s/^/  /')"
echo "${found:-  nothing}"
echo "Managed by Terraform:"
resources="$(terraform -chdir="$INFRA" state list | sed -E '/(^|\.)data\./d; s/^/  /')"
echo "${resources:-  nothing}"

if $DRY_RUN; then
  printf '\nDry run: nothing was deleted.\n'
  exit 0
fi

printf '\nThis permanently deletes the items above, including all files in the S3 buckets and images in ECR.\n'
read -r -p "Type 'yes' to continue: " answer
[ "$answer" = "yes" ] || { echo "Cancelled. Nothing was deleted."; exit 1; }

step "1/3 Removing the API from the cluster"
if [ "$CLUSTER_STATUS" = "ACTIVE" ]; then
  # A temporary kubectl config, so this can't talk to an old or different cluster
  KUBECONFIG="$(mktemp)"
  export KUBECONFIG
  trap 'rm -f "$KUBECONFIG"' EXIT
  aws eks update-kubeconfig --region "$REGION" --name "$CLUSTER" >/dev/null
  kubectl delete -f "$MANIFEST" --ignore-not-found --timeout=5m \
    || warn "could not remove everything from the cluster; cleaning up directly in AWS instead"
else
  echo "Cluster is $CLUSTER_STATUS, skipping"
fi

step "2/3 Removing leftovers from Kubernetes"
load_balancers="$(find_load_balancers)"
for arn in $load_balancers; do
  echo "Deleting load balancer $arn"
  aws elbv2 delete-load-balancer --region "$REGION" --load-balancer-arn "$arn"
done
for arn in $load_balancers; do
  aws elbv2 wait load-balancers-deleted --region "$REGION" --load-balancer-arns "$arn"
done

for arn in $(find_target_groups); do
  echo "Deleting target group $arn"
  aws elbv2 delete-target-group --region "$REGION" --target-group-arn "$arn"
done

for id in $(find_security_groups); do
  delete_security_group "$id" || warn "could not delete $id; if Terraform fails below, run this script again"
done
echo "Done"

step "3/3 Destroying everything Terraform manages"
echo "Terraform shows its plan and asks for one more 'yes'."
terraform -chdir="$INFRA" destroy

step "All done"
