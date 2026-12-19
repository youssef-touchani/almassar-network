#!/bin/bash
set -e
cd "$(dirname "$0")"
bash 99_teardown.sh > /dev/null
for s in 00_network 01_firewall_nat 02_dhcp 03_services; do bash "$s.sh"; done
