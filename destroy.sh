#!/bin/bash
# Destroy all phases in reverse order: App → Addons → RDS → EKS → VPC
# Usage: ./destroy.sh [phase-number]
#   ./destroy.sh       — destroy all phases
#   ./destroy.sh 4     — destroy from phase 4 down to phase 1

set -euo pipefail

PHASES_DIR="$(cd "$(dirname "$0")/phases" && pwd)"
PHASES=("05-app" "04-addons" "03-rds" "02-eks" "01-vpc")
PHASE_NUMS=(5 4 3 2 1)

REGION="eu-west-3"
CLUSTER_NAME="kenyaemr-cluster"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

START_PHASE=${1:-5}

echo -e "${RED}=========================================${NC}"
echo -e "${RED} KenyaEMR Phased Destroy${NC}"
echo -e "${RED} Order: App → Addons → RDS → EKS → VPC${NC}"
echo -e "${RED}=========================================${NC}"
echo ""
echo -e "${YELLOW}This will destroy infrastructure. Press Ctrl+C to abort.${NC}"
echo ""
read -p "Type 'yes' to confirm: " CONFIRM
if [ "$CONFIRM" != "yes" ]; then
  echo "Aborted."
  exit 0
fi

# --- Pre-destroy: clean up ALBs created by the LB controller ---
# The LB controller creates ALBs from Ingress resources at runtime.
# These are NOT managed by Terraform, so we must delete them before
# destroying the addons/VPC phases, otherwise ENIs block subnet deletion.

cleanup_albs() {
  echo ""
  echo -e "${CYAN}--- Pre-destroy: Cleaning up ALBs created by LB controller ---${NC}"

  VPC_ID=$(aws ec2 describe-vpcs \
    --filters "Name=tag:Name,Values=${CLUSTER_NAME}-vpc" \
    --region "$REGION" \
    --query 'Vpcs[0].VpcId' --output text 2>/dev/null || true)

  if [ -z "$VPC_ID" ] || [ "$VPC_ID" = "None" ]; then
    echo -e "${YELLOW}[SKIP]${NC} VPC not found, no ALBs to clean up"
    return
  fi

  ALB_ARNS=$(aws elbv2 describe-load-balancers \
    --region "$REGION" \
    --query "LoadBalancers[?VpcId=='${VPC_ID}'].LoadBalancerArn" \
    --output text 2>/dev/null || true)

  if [ -z "$ALB_ARNS" ]; then
    echo -e "${YELLOW}[SKIP]${NC} No load balancers found in VPC ${VPC_ID}"
    return
  fi

  for arn in $ALB_ARNS; do
    echo -e "${RED}[DELETE]${NC} Deleting load balancer: $arn"
    aws elbv2 delete-load-balancer --load-balancer-arn "$arn" --region "$REGION" 2>/dev/null || true
  done

  # Clean up orphaned target groups
  TG_ARNS=$(aws elbv2 describe-target-groups \
    --region "$REGION" \
    --query "TargetGroups[?VpcId=='${VPC_ID}'].TargetGroupArn" \
    --output text 2>/dev/null || true)

  for arn in $TG_ARNS; do
    echo -e "${RED}[DELETE]${NC} Deleting target group: $arn"
    aws elbv2 delete-target-group --target-group-arn "$arn" --region "$REGION" 2>/dev/null || true
  done

  # Wait for ENIs to detach
  echo -e "${GREEN}[WAIT]${NC} Waiting 60s for ALB ENIs to detach..."
  sleep 60

  echo -e "${GREEN}[DONE]${NC} ALB cleanup complete"
}

# --- Pre-destroy: clean up security groups created by the LB controller ---

cleanup_lb_security_groups() {
  echo ""
  echo -e "${CYAN}--- Pre-destroy: Cleaning up LB controller security groups ---${NC}"

  VPC_ID=$(aws ec2 describe-vpcs \
    --filters "Name=tag:Name,Values=${CLUSTER_NAME}-vpc" \
    --region "$REGION" \
    --query 'Vpcs[0].VpcId' --output text 2>/dev/null || true)

  if [ -z "$VPC_ID" ] || [ "$VPC_ID" = "None" ]; then
    return
  fi

  # Find SGs tagged by the LB controller
  SG_IDS=$(aws ec2 describe-security-groups \
    --filters "Name=vpc-id,Values=${VPC_ID}" "Name=tag-key,Values=elbv2.k8s.aws/cluster" \
    --region "$REGION" \
    --query 'SecurityGroups[*].GroupId' --output text 2>/dev/null || true)

  for sg in $SG_IDS; do
    echo -e "${RED}[DELETE]${NC} Deleting LB security group: $sg"
    aws ec2 delete-security-group --group-id "$sg" --region "$REGION" 2>/dev/null || \
      echo -e "${YELLOW}[SKIP]${NC} Could not delete $sg (may still have dependencies)"
  done
}

for i in "${!PHASES[@]}"; do
  PHASE="${PHASES[$i]}"
  PHASE_NUM="${PHASE_NUMS[$i]}"

  if [ "$PHASE_NUM" -gt "$START_PHASE" ]; then
    echo -e "${YELLOW}[SKIP]${NC} Phase ${PHASE_NUM}: ${PHASE}"
    continue
  fi

  # Before destroying Phase 5 (app), delete Ingress resources so the LB controller
  # cleans up ALBs while it's still running
  if [ "$PHASE" = "05-app" ]; then
    echo ""
    echo -e "${CYAN}--- Pre-destroy: Deleting Ingress resources (triggers ALB cleanup) ---${NC}"
    for ns in $(kubectl get ns -o name 2>/dev/null | grep kenyaemr-tenant || true); do
      NS_NAME=$(echo "$ns" | cut -d/ -f2)
      kubectl delete ingress --all -n "$NS_NAME" --ignore-not-found=true 2>/dev/null || true
      echo -e "${GREEN}[OK]${NC} Deleted ingresses in $NS_NAME"
    done
    echo -e "${GREEN}[WAIT]${NC} Waiting 30s for LB controller to delete ALBs..."
    sleep 30
  fi

  # After destroying Phase 4 (addons), clean up any remaining ALBs and SGs
  # that the LB controller didn't get to
  if [ "$PHASE" = "03-rds" ]; then
    cleanup_albs
    cleanup_lb_security_groups
  fi

  # After destroying Phase 2 (EKS), clean up the EKS-managed cluster security group.
  # EKS creates this SG via AWSServiceRoleForAmazonEKS (named eks-cluster-sg-<cluster>-*).
  # If ALB ENIs were still referencing it during cluster deletion, EKS silently
  # fails to remove it, leaving it orphaned and blocking VPC deletion.
  if [ "$PHASE" = "01-vpc" ]; then
    echo ""
    echo -e "${CYAN}--- Post-EKS: Cleaning up orphaned EKS cluster security group ---${NC}"

    VPC_ID=$(aws ec2 describe-vpcs \
      --filters "Name=tag:Name,Values=${CLUSTER_NAME}-vpc" \
      --region "$REGION" \
      --query 'Vpcs[0].VpcId' --output text 2>/dev/null || true)

    if [ -n "$VPC_ID" ] && [ "$VPC_ID" != "None" ]; then
      EKS_SGS=$(aws ec2 describe-security-groups \
        --filters "Name=vpc-id,Values=${VPC_ID}" "Name=group-name,Values=eks-cluster-sg-${CLUSTER_NAME}-*" \
        --region "$REGION" \
        --query 'SecurityGroups[*].GroupId' --output text 2>/dev/null || true)

      # Also catch any non-default SGs still in the VPC
      ALL_SGS=$(aws ec2 describe-security-groups \
        --filters "Name=vpc-id,Values=${VPC_ID}" \
        --region "$REGION" \
        --query 'SecurityGroups[?GroupName!=`default`].GroupId' --output text 2>/dev/null || true)

      for sg in $EKS_SGS $ALL_SGS; do
        # Remove all ingress/egress rules first (clears cross-SG references)
        aws ec2 revoke-security-group-ingress --group-id "$sg" --region "$REGION" \
          --ip-permissions "$(aws ec2 describe-security-groups --group-ids "$sg" --region "$REGION" --query 'SecurityGroups[0].IpPermissions' --output json 2>/dev/null)" 2>/dev/null || true
        aws ec2 revoke-security-group-egress --group-id "$sg" --region "$REGION" \
          --ip-permissions "$(aws ec2 describe-security-groups --group-ids "$sg" --region "$REGION" --query 'SecurityGroups[0].IpPermissionsEgress' --output json 2>/dev/null)" 2>/dev/null || true

        echo -e "${RED}[DELETE]${NC} Deleting security group: $sg"
        aws ec2 delete-security-group --group-id "$sg" --region "$REGION" 2>/dev/null || \
          echo -e "${YELLOW}[SKIP]${NC} Could not delete $sg"
      done
    fi
  fi

  echo ""
  echo -e "${CYAN}--- Phase ${PHASE_NUM}: ${PHASE} ---${NC}"

  PHASE_DIR="${PHASES_DIR}/${PHASE}"

  if [ ! -d "$PHASE_DIR" ]; then
    echo -e "${YELLOW}[SKIP]${NC} Directory not found: ${PHASE_DIR}"
    continue
  fi

  # Skip if no state file exists (never deployed)
  if [ ! -f "${PHASE_DIR}/terraform.tfstate" ]; then
    echo -e "${YELLOW}[SKIP]${NC} No state file found for ${PHASE} (never deployed)"
    continue
  fi

  echo -e "${GREEN}[INIT]${NC} terraform init..."
  terraform -chdir="$PHASE_DIR" init -input=false

  echo -e "${RED}[DESTROY]${NC} terraform destroy..."
  terraform -chdir="$PHASE_DIR" destroy -auto-approve -input=false

  echo -e "${GREEN}[DONE]${NC} Phase ${PHASE_NUM}: ${PHASE} destroyed"
done

echo ""
echo -e "${GREEN}=========================================${NC}"
echo -e "${GREEN} All phases destroyed successfully${NC}"
echo -e "${GREEN}=========================================${NC}"
