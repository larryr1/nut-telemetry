# Automated NUT Monitoring and Setup Utility

This repository contains a variety of tools and scripts to automate the monitoring of Uninterruptable Power Supplies (UPSs) with a free and open source software called Network UPS Tools (NUT).

## Contents
`setup/nut-setup.sh` - Configures the system to do the following:
- Install a firewall and allow SSH only
- Configure NUT to start on boot
- Disable all shutdown and poweroff functionality of NUT
- The system never sleeps

`report-ups/report-ups.py` - Gathers all UPS data from the local NUT instance and sends it to a remote server for analytics.