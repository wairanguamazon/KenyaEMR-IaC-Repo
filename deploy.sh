#!/bin/bash
# Deploy all phases in order: VPC → EKS → RDS → Addons → App
# Usage: ./deploy.sh [phase-number]
#   ./deploy.sh        — deploy all phases
#   ./deploy.sh 3      — deploy from phase 3 onward

set -euo pipefail

PHASES_DIR="$(cd "$(dirname "$0")/phases" && pwd)"
PHASES=("01-vpc" "02-eks" "03-rds" "04-addons" "05-app")

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

START_PHASE=${1:-1}

echo -e "${CYAN}=========================================${NC}"
echo -e "${CYAN} KenyaEMR Phased Deploy${NC}"
echo -e "${CYAN} Order: VPC → EKS → RDS → Addons → App${NC}"
echo -e "${CYAN}=========================================${NC}"
echo ""

for i in "${!PHASES[@]}"; do
  PHASE_NUM=$((i + 1))
  PHASE="${PHASES[$i]}"

  if [ "$PHASE_NUM" -lt "$START_PHASE" ]; then
    echo -e "${YELLOW}[SKIP]${NC} Phase ${PHASE_NUM}: ${PHASE}"
    continue
  fi

  echo ""
  echo -e "${CYAN}--- Phase ${PHASE_NUM}: ${PHASE} ---${NC}"

  PHASE_DIR="${PHASES_DIR}/${PHASE}"

  if [ ! -d "$PHASE_DIR" ]; then
    echo -e "${RED}[ERROR]${NC} Directory not found: ${PHASE_DIR}"
    exit 1
  fi

  echo -e "${GREEN}[INIT]${NC} terraform init..."
  terraform -chdir="$PHASE_DIR" init -input=false

  echo -e "${GREEN}[APPLY]${NC} terraform apply..."
  terraform -chdir="$PHASE_DIR" apply -auto-approve -input=false

  echo -e "${GREEN}[DONE]${NC} Phase ${PHASE_NUM}: ${PHASE} complete"
done

echo ""
echo -e "${GREEN}=========================================${NC}"
echo -e "${GREEN} All phases deployed successfully${NC}"
echo -e "${GREEN}=========================================${NC}"
