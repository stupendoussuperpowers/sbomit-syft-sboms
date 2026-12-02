#!/usr/bin/env bash
# Regenerate build.attestation.json: run build.py under witness, tracing files (eBPF) and network (proxy).
# Linux only; run as root for the eBPF tracer.
# Usage: sudo ./generate-att.sh <signing-key.pem>
set -euo pipefail
cd "$(dirname "$0")"
key=${1:?usage: sudo ./generate-att.sh <signing-key.pem>}
ca=witness_nettrace_proxy

# A CA for the network-trace proxy, generated once. pip is told to trust it.
if [[ ! -f $ca/ca_cert.pem ]]; then
	mkdir -p $ca
	witness run --step generate-network-trace-ca --signer-file-key-path "$key" --experimental \
		-a network-trace --attestor-network-trace-generate-ca=true \
		--attestor-network-trace-ca-cert-path $ca/ca_cert.pem \
		--attestor-network-trace-ca-key-path $ca/ca_key.pem \
		-o /dev/null -- true
fi
export PIP_CERT=$PWD/$ca/ca_cert.pem

rm -rf .build dist
# `-a network-trace` replaces witness's default attestors, so environment and git (hostname, env vars)
# are not recorded.
witness run --step build --signer-file-key-path "$key" --experimental \
	--trace --attestor-command-run-trace-backend=ebpf \
	-a network-trace \
	--attestor-network-trace-enable-http-inspection=true \
	--attestor-network-trace-generate-ca=false \
	--attestor-network-trace-ca-cert-path "$PWD/$ca/ca_cert.pem" \
	--attestor-network-trace-ca-key-path "$PWD/$ca/ca_key.pem" \
	-o build.attestation.json \
	-- python3 build.py
