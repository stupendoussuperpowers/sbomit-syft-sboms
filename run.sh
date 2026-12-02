#!/usr/bin/env bash
# Run every scenario config, then pretty-print each SBOM it wrote (out/sbom-<name>.json) to sboms/<name>.json.
# Debug logs stay in out/scan-<name>.log.
# Usage: ./run.sh            (SYFT=./bin/syft-linux ./run.sh on the VM)
set -uo pipefail
cd "$(dirname "$0")"
syft=${SYFT:-./bin/syft}
mkdir -p sboms out

for config in .syft*.yaml; do
	name=${config#.syft.}
	name=${name%yaml}
	name=${name%.}
	name=${name:-default}
	if "$syft" scan dir:. -c "$config" > /dev/null 2>&1; then
		sbom=out/sbom-$name.json
		[[ $name == default ]] && sbom=out/sbom.json
		jq . "$sbom" > "sboms/$name.json"
		echo "ok      $config -> sboms/$name.json"
	else
		echo "failed  $config (expected for .syft.missing.yaml)"
	fi
done
