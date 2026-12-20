#!/bin/bash
# Oracle Cloud "Initialization script" (cloud-init) for Ubuntu 24.04: Docker, firewall, repo checkout.
# Runs once as root at first boot. No secrets here; run deploy/setup.sh over SSH afterwards.
set -e
curl -fsSL https://get.docker.com | sh
usermod -aG docker ubuntu
# Oracle's Ubuntu images block everything except SSH in iptables, on top of the VCN security list
iptables -I INPUT 6 -m state --state NEW -p tcp --dport 80 -j ACCEPT
iptables -I INPUT 6 -m state --state NEW -p tcp --dport 443 -j ACCEPT
netfilter-persistent save || true
git clone -b claude/dashboard-function-summaries-5aeauk https://github.com/varepsilon123/IBKR-Dashboard.git /home/ubuntu/IBKR-Dashboard
chown -R ubuntu:ubuntu /home/ubuntu/IBKR-Dashboard
