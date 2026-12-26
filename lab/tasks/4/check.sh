source /opt/lab/tasks/lib.sh
exec 2>/dev/null  # failed lookups show up as FAIL lines
f=/opt/course/4/falco.log
csv='Error [0-9:.]+,[0-9a-f]{12},main,root,depot,scribe-[a-z0-9-]+'
pkg='Warning Package manager started \(pod=courier-[a-z0-9-]+ command=apk --version\)'
log=$(falco_log | tail -n 40)
t "falco is running" $N1 'systemctl is-active --quiet falco-modern-bpf'
t "falco_rules.yaml is unchanged" $N1 'test -z "$(sudo dpkg -V falco | grep "/falco_rules.yaml")"'
t "rule 'Package Manager In Container' fires" grep -Eq "$pkg" <<<"$log"
t "rule 'Read sensitive file untrusted' fires with the new priority and format" grep -Eq "$csv" <<<"$log"
t "the default format of that rule is gone" [ "$(grep -c 'Sensitive file opened for reading' <<<"$log")" = 0 ]
t "$f has alerts from the changed rule" grep -Eq "$csv" "$f"
span=$(grep -E "$csv" "$f" 2>/dev/null | grep -Eo 'Error [0-9:]+' | awk '{split($2,a,":"); s=a[1]*3600+a[2]*60+a[3]; if(NR==1)b=s; e=s} END{print (e-b+86400)%86400}')
t "$f covers about 30 seconds or more" [ "${span:-0}" -ge 25 ]
finish
