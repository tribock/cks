source /opt/lab/tasks/lib.sh
exec 2>/dev/null  # failed lookups show up as FAIL lines
d=/opt/course/5
t "keys/cosign.key is an encrypted cosign private key" grep -q 'BEGIN ENCRYPTED .*PRIVATE KEY' $d/keys/cosign.key
t "keys/cosign.key opens with the given password and belongs to keys/cosign.pub" [ "$(COSIGN_PASSWORD=harbor-2027 cosign public-key --key $d/keys/cosign.key)" = "$(cat $d/keys/cosign.pub || echo missing)" ]
t "billing.yaml is unchanged" [ "$(sha256sum < $d/billing.yaml)" = "$(sed 's/crane/billing/g; s/replicas: 1/replicas: 2/; s/1\.8\.0/2.4.1/' $d/vendor/crane.yaml | sha256sum)" ]
t "billing.bundle is a valid signature for billing.yaml" cosign verify-blob --insecure-ignore-tlog=true --key $d/keys/cosign.pub --bundle $d/billing.bundle $d/billing.yaml
t "verify.txt holds the successful verification" grep -q 'Verified OK' $d/verify.txt
t "tampered names the changed manifest" [ "$(tr -d '[:space:]' < $d/tampered)" = dock.yaml ]
finish
