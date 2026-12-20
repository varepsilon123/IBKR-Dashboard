# Deploy to a VM (Oracle Cloud Always Free)

Production build behind Caddy (automatic HTTPS + password). Only ports 80/443 are open; the iBeam
gateway (5000) is never published, because once 2FA is approved anyone reaching it can trade.

1. Oracle Cloud → Compute → Create instance
   - Image: Ubuntu 24.04 · Shape: VM.Standard.A1.Flex (Ampere), 2 OCPU / 12 GB
     (if A1 is out of capacity: VM.Standard.E2.1.Micro, 1 GB RAM; cloud-init adds 4 GB swap so it runs, slowly)
   - Assign a public IPv4 address · add your SSH public key
   - Advanced options → Management → paste `deploy/cloud-init.sh` as the initialization script
2. Instance's subnet → Security list → Ingress rules: add TCP 80 and TCP 443 from `0.0.0.0/0`
3. SSH in: `ssh ubuntu@<public-ip>`, wait for `ls ~/IBKR-Dashboard` (cloud-init takes ~3 min), then
   `~/IBKR-Dashboard/deploy/setup.sh` (asks for IBKR + dashboard credentials)
4. Open the printed `https://<ip-with-dashes>.sslip.io`, log in, approve the IBKR 2FA push.

Update: `cd ~/IBKR-Dashboard && git pull && docker compose -f docker-compose.yml -f deploy/docker-compose.cloud.yml up -d --build`
