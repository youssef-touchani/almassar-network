#!/bin/bash
# ===========================================================
# RUN ALL - Executes all setup scripts in order
# ===========================================================

cd "$(dirname "$0")"   # go to the folder where this script lives

echo "==== ALMASSAR Full Network Deploy ===="
echo ""

for script in 00_setup_network.sh 01_dhcp_setup.sh 02_dns_setup.sh \
              03_nat_setup.sh 04_https_setup.sh 05_ftps_setup.sh; do
    echo ">>> Running $script ..."
    bash "$script"
    echo ""
done

echo ">>> Running tests..."
bash 06_test_all.sh
