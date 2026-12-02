#!/bin/bash

# Setup script for UPS monitor PCs
# Larry Rowe 12/1/2026

if ! command -v sudo >/dev/null 2>&1; then
    echo Please install \"sudo\" before running this script.
    echo sudo can be installed with \"apt install sudo\"
    exit 1
fi

echo Installing desktop environment
sudo apt install -y xfce4 lightdm xfce4-terminal mousepad network-manager

echo Installing UFW
sudo apt install -y ufw

echo Allowing SSH on the firewall
sudo /sbin/ufw allow ssh

echo Installing Network UPS Tools \(NUT\) client and server
sudo apt install -y --no-install-recommends nut-server nut-client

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

echo
echo The system has been configured and is ready for UPSs to be added. Would you like to start the UPS import wizard now?