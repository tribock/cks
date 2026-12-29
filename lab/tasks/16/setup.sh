source /opt/lab/tasks/lib.sh
# Start without a firewall.
sudo ufw --force reset >/dev/null || die "Could not reset ufw"
sudo find /etc/ufw -name '*.rules.20*' -delete  # backups that 'ufw reset' leaves behind
sudo sed -i 's/^DEFAULT_INPUT_POLICY=.*/DEFAULT_INPUT_POLICY="ACCEPT"/' /etc/default/ufw
sudo mkdir -p /opt/metro/reports
sudo find /opt/metro/reports -mindepth 1 -delete
sudo chown -R candidate: /opt/metro
# Services that should not be reachable from outside.
sudo mkdir -p /srv/exposed
echo 'internal data' | sudo tee /srv/exposed/index.html >/dev/null
for p in 8088 9100; do
sudo tee /etc/systemd/system/exposed-$p.service >/dev/null <<UNIT
[Unit]
Description=Exposed service on port $p for task 16
[Service]
ExecStart=/usr/bin/python3 -m http.server $p --directory /srv/exposed
DynamicUser=yes
Restart=always
[Install]
WantedBy=multi-user.target
UNIT
done
# Safety net: without a rule for SSH nobody could log in to repair the firewall, so turn it off again.
sudo tee /usr/local/sbin/ufw-rescue >/dev/null <<'SH'
#!/bin/bash
mark=/run/ufw-rescue
if ufw status | grep -q '^Status: active' && ! ufw show added | grep -qiE '^ufw (allow|limit) .*(\b22\b|ssh)'; then
  if [[ -e $mark ]]; then logger -t ufw-rescue "no rule allows SSH; disabling ufw"; ufw disable; rm -f $mark; else touch $mark; fi
else
  rm -f $mark
fi
SH
sudo chmod 755 /usr/local/sbin/ufw-rescue
sudo tee /etc/systemd/system/ufw-rescue.service >/dev/null <<'UNIT'
[Unit]
Description=Turn off ufw if it locks out SSH (task 16)
[Service]
Type=oneshot
ExecStart=/usr/local/sbin/ufw-rescue
UNIT
sudo tee /etc/systemd/system/ufw-rescue.timer >/dev/null <<'UNIT'
[Unit]
Description=Turn off ufw if it locks out SSH (task 16)
[Timer]
OnActiveSec=1min
OnUnitActiveSec=1min
AccuracySec=5s
[Install]
WantedBy=timers.target
UNIT
sudo systemctl daemon-reload
sudo systemctl enable -q --now exposed-8088 exposed-9100 ufw-rescue.timer || die "Could not start the services for task 16"
echo "Task 16 is ready. Start with: ./lab.sh ssh cks-cp"
