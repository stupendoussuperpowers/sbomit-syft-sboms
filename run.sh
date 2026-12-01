#!/usr/bin/env bash
# Regenerate build.attestation.json. Linux only: needs witness, and root for the eBPF network trace.
# Usage: ./run.sh <signing-key.pem>
set -euo pipefail
key=${1:?usage: ./run.sh <signing-key.pem>}

# A fresh venv outside the repo, so the attested install paths don't exist in the scanned tree.
rm -rf /tmp/tenv && python3 -m venv /tmp/tenv

witness run --step docker-build -o build.attestation.json \
	--trace \
	--attestor-command-run-trace-backend=ebpf \
	--signer-file-key-path "$key" \
	-- /tmp/tenv/bin/pip install --no-cache-dir --no-deps \
	build==1.6.1 cffi==2.0.0 attrs==26.1.0 idna==3.7 six==1.16.0 rich==13.7.1 semver==3.0.1
