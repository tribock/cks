source /opt/lab/tasks/lib.sh
if [[ "$(cosign version 2>/dev/null)" != *"$COSIGN_VERSION"* ]]; then
  echo "Installing cosign $COSIGN_VERSION on cks-cp"
  tmp=$(mktemp -d)
  curl -fsSL --retry 3 -o "$tmp/cosign-linux-amd64" "https://github.com/sigstore/cosign/releases/download/$COSIGN_VERSION/cosign-linux-amd64" \
    && curl -fsSL --retry 3 "https://github.com/sigstore/cosign/releases/download/$COSIGN_VERSION/cosign_checksums.txt" | grep ' cosign-linux-amd64$' | (cd "$tmp" && sha256sum -c --quiet -) \
    && sudo install -m 755 "$tmp/cosign-linux-amd64" /usr/local/bin/cosign || die "Could not install cosign"
  rm -rf "$tmp"
fi
course 5
d=/opt/course/5
mkdir -p $d/vendor
manifest() { cat <<YAML
apiVersion: apps/v1
kind: Deployment
metadata:
  name: $1
  namespace: harbor
spec:
  replicas: $2
  selector:
    matchLabels: {app: $1}
  template:
    metadata:
      labels: {app: $1}
    spec:
      containers:
      - name: $1
        image: registry.example.com/harbor/$1:$3
YAML
}
manifest billing 2 2.4.1 > $d/billing.yaml
manifest crane 1 1.8.0 > $d/vendor/crane.yaml
manifest dock 3 1.8.2 > $d/vendor/dock.yaml
manifest tide 2 1.7.9 > $d/vendor/tide.yaml
key=$(mktemp -d)  # the vendor's private key is thrown away
export COSIGN_PASSWORD=vendor
(cd "$key" && cosign generate-key-pair) >/dev/null 2>&1 || die "Could not create the vendor key"
cp "$key/cosign.pub" $d/vendor/vendor.pub
for m in crane dock tide; do
  cosign sign-blob --yes --use-signing-config=false --tlog-upload=false --key "$key/cosign.key" \
    --bundle $d/vendor/$m.bundle $d/vendor/$m.yaml >/dev/null 2>&1 || die "Could not sign $m.yaml"
done
rm -rf "$key"
sed -i 's/replicas: 3/replicas: 4/' $d/vendor/dock.yaml
touch -r $d/vendor/tide.yaml $d/vendor/*
echo "Task 5 is ready. Start with: ./lab.sh ssh cks-cp"
