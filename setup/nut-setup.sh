#!/bin/bash

# Setup script for UPS monitor PCs
# Larry Rowe 12/1/2026

if ! command -v sudo >/dev/null 2>&1; then
    echo Please install \"sudo\" before running this script.
    echo sudo can be installed with \"apt install sudo\"
    exit 1
fi

echo Installing desktop environment, utilities, python3, pip, ufw, and nut-client+nut-server. Please wait. This will take several minutes depending on your internet connection.
sleep 3
sudo apt-get install -y xfce4 lightdm xfce4-terminal mousepad network-manager python3-pip python3.13-venv ufw
sleep 3
echo Installing Network UPS Tools \(NUT\) client and server
sudo apt-get install -y --no-install-recommends nut-server nut-client

echo Allowing SSH on the firewall
sudo /sbin/ufw allow ssh

echo Disabling NUT shutdown system
echo - setting MODE=none to MODE=neserver
sudo sed -i "s/^MODE=.*/MODE=netserver/" /etc/nut/nut.conf

echo - disabling shutdown monitoring service
sudo systemctl disable --now nut-monitor.service
sudo systemctl mask nut-monitor.service

echo - rewriting shutdown configuration
sudo echo "MINSUPPLIES 0
SUHTDOWNCMD \"/bin/true\"" | sudo tee /etc/nut/upsmon.conf > /dev/null

echo - removing shutdown flag files
sudo rm -f /etc/killpower /run/nut/killpower

echo Preventing remote control of UPSs
sudo echo "# Devices are read-only remotely" | sudo tee /etc/nut/upsd.users > /dev/null

echo Checking for NUT shutdown hook
if find /usr/lib/systemd/system-shutdown -iname '*nut*' | grep -q "/usr/lib/systemd/system-shutdown/nutshutdown"; then
    echo "- NUT shutdown hook found, disabling"
    sudo dpkg-divert --local --rename --add --divert /usr/lib/systemd/nutshutdown.disabled /usr/lib/systemd/system-shutdown/nutshutdown
fi

echo Enabling localhost read-only access to NUT
sudo echo "LISTEN 127.0.0.1 3493" | sudo tee -a /etc/nut/upsd.conf > /dev/null

echo Starting the NUT server
sudo systemctl enable --not nut-server.service
sudo systemctl restart nut-server.service

echo Disabling sleep targets
sudo systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target

echo Disabling sleep in systemd
sudo mkdir -p /etc/systemd/sleep.conf.d
sudo echo "[Sleep]
AllowSuspend=no
AllowHibernation=no
AllowSuspendThenHibernate=no
AllowHybridSleep=no" | sudo tee /etc/systemd/sleep.conf.d/99-nosleep.conf > /dev/null

echo Disabling sleep in logind
sudo mkdir -p /etc/systemd/logind.conf.d
sudo echo "[Login]
IdleAction=ignore
HandleSuspendKey=ignore
HandleSuspendKeyLongPress=ignore
HandleHibernateKey=ignore
HandleLidSwitch=ignore
HandleLidSwitchExternalPower=ignore
HandleLidSwitchDocked=ignore" | sudo tee /etc/systemd/logind.conf.d/99-power.conf > /dev/null

echo Creating systemd service for status reporting to central server
echo - writing /etc/systemd/system/report-ups.service
sudo tee /etc/systemd/system/report-ups.service > /dev/null << EOF
[Unit]
Description=NUT Status Reporter
After=network.target

[Service]
Type=simple
ExecStart=/opt/report-ups/venv/bin/python /opt/report-ups/report-ups.py
Restart=always

[Install]
WantedBy=multi-user.target
EOF

echo Setting up report-ups application
echo - copying files to /opt/report-ups
sudo mkdir -p /opt/report-ups
sudo cp -r report-ups/* /opt/report-ups/
echo - copying the sample .env file to /opt/report-ups/.env
sudo cp report-ups/.env.sample /opt/report-ups/.env
echo - setting permissions
sudo chown -R root:root /opt/report-ups
echo - creating virtual environment
sudo python3 -m venv /opt/report-ups/venv
echo - installing requirements
sudo /opt/report-ups/venv/bin/pip install -r /opt/report-ups/requirements.txt
echo - enabling report-ups service
sudo systemctl enable --now report-ups.service

echo
echo The Nano editor will be opened. Please configure it as needed for your environment. The most important setting is the REPORT_SERVER_TELEMETRY_URL, which should be set to the URL of the central server that will receive the UPS telemetry data.
echo Exit and save the file with Ctrl+X, then Y, then Enter when you are done.
sudo nano /opt/report-ups/.env

echo
echo The system has been configured and is ready for UPSs to be added. Would you like to start the UPS import wizard now?
while true; do
    read -p "Start the wizard? (y/n): " yn
    case $yn in
        [Yy]* ) sudo /opt/report-ups/venv/bin/python3 /opt/report-ups/import-ups.py; break;;
        [Nn]* ) echo "You can run the wizard later with: sudo /opt/report-ups/venv/bin/python3 /opt/report-ups/import-ups.py"; exit;;
        * ) echo "Please answer yes or no.";;
    esac
done

echo
echo The setup is complete. Please disconnect any UPSs from the system prior to the reboot, then you may reconnect them.
echo
echo Reboot now?
while true; do
    read -p "Reboot now? (y/n): " yn
    case $yn in
        [Yy]* ) sudo reboot; break;;
        [Nn]* ) echo "You can reboot later with: sudo reboot"; exit;;
        * ) echo "Please answer yes or no.";;
    esac
done