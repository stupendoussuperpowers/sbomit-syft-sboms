# sybomit

A small repo for trying out [SBOMit](https://github.com/sbomit/sbomit) in syft: enriching (and optionally
pruning) an SBOM using the in-toto/witness attestation of the build that produced it.

`build.attestation.json` is a signed witness attestation of this `pip install`, with a network trace:

```bash
pip install --no-cache-dir --no-deps \
  build==1.6.1 cffi==2.0.0 attrs==26.1.0 idna==3.7 six==1.16.0 rich==13.7.1 semver==3.0.1
```

The manifests in this repo are chosen to disagree with that build in specific ways (see [Cases](#cases)).

## Setup

SBOMit lives on the `sbomit-task` branch of a syft fork. Build it into `./bin`:

```bash
git clone -b sbomit-task https://github.com/stupendoussuperpowers/syft ../syft
go -C ../syft build -o "$PWD/bin/syft" ./cmd/syft
```

## Run

Each `.syft.<name>.yaml` is one scenario. Every run writes `out/sbom-<name>.json` and a debug log
`out/scan-<name>.log`.

```bash
./bin/syft scan dir:.                        # default: .syft.yaml (every option annotated)
./bin/syft scan dir:. -c .syft.prune.yaml    # any scenario

for c in .syft.*.yaml; do ./bin/syft scan dir:. -c "$c" > /dev/null; done   # all of them
```

| config | what it shows | result |
|---|---|---|
| `.syft.yaml` | default: attestations auto-discovered in the scan target | 4 added, 6 corroborated, 14 packages |
| `off` | baseline with SBOMit off | 10 packages |
| `intree` | the attestation named explicitly | same as default |
| `outside-globs` | a named in-tree file the default globs wouldn't pick up (`build.statement.json`, the same statement without its DSSE envelope) | same as default |
| `host` | a name matching nothing in the scan target (it's excluded) is read from the host | same as default; the location has no leading `/` |
| `mixed` | one attestation from the scan target, one from the host | both used, 16 corroborations |
| `missing` | an existing attestation next to one that doesn't exist | **fails** (exit 1): `unable to read attestation "does-not-exist.attestation.json"` |
| `prune` | prune packages no attestation corroborates | 4 pruned (npm `web` and `semver`, `attrs` 25.0.0, `idna` 3.6), 10 packages |
| `intree-prune` | explicit attestation and prune | same as `prune` |
| `accept` | `pip: [path, download]` | same as default: pip downloads add nothing here |
| `accept-strict` | `pip: [download]` with prune | 4 rejected, 10 pruned, 0 packages: none of pip's download evidence is accepted on its own |

## Inspect

```bash
# what SBOMit decided: [+] added, [~] corroborated, [-] evidence not accepted, [x] pruned
grep 'sbomit:' out/scan-prune.log | sed -E 's/^.*sbomit:/sbomit:/'

# what changed against the baseline
diff <(jq -r '.artifacts[] | "\(.name)@\(.version) \(.type) \(.foundBy)"' out/sbom-off.json | sort) \
     <(jq -r '.artifacts[] | "\(.name)@\(.version) \(.type) \(.foundBy)"' out/sbom-prune.json | sort)

# which packages are linked to an attestation, and where syft found them
jq -r '(.artifacts | map({key: .id, value: .}) | from_entries) as $a
  | .artifactRelationships[] | select(.metadata.kind == "in-toto-attestation") | $a[.parent]
  | "\(.name)@\(.version) \(.type) \(.locations[0].path)"' out/sbom.json | sort -u
```

## Cases

| Built | In this repo | Case | Default | With prune |
|---|---|---|---|---|
| `build` 1.6.1 | `services/api` | exact match | corroborated | kept |
| `six` 1.16.0 | `services/api` | exact match | corroborated | kept |
| `cffi` 2.0.0 | `services/api`, `services/worker`, `venv` | duplicates | all three corroborated | kept |
| `attrs` 26.1.0 | 25.0.0 in `services/legacy` | A@X vs A@Y | 26.1.0 added, 25.0.0 untouched | 25.0.0 pruned |
| `idna` 3.7 | 3.7 in `services/api`, 3.6 in `services/legacy` | both versions present | only 3.7 corroborated | 3.6 pruned |
| `rich` 13.7.1 | nowhere | new package | added | kept |
| `semver` 3.0.1 (pypi) | 3.0.1 (npm) in `web` | same name, other ecosystem | pypi added, npm untouched | npm pruned |
| `pip` 24.0 | nowhere | build tool from the venv itself | added | kept |

`web/` is a second build target the attestation doesn't cover. That's what prune is for: the attestation
defines the build's scope, so `web/`'s npm packages are dropped.

## Regenerating the attestation

`./run.sh <signing-key.pem>` reruns the build under witness. It's Linux only and needs root for the eBPF
trace. The attestation records the build machine's environment (hostname, env vars).

## Images and layers

Directory scans have no layers. For real layer IDs, build the image and scan that:

```bash
docker build -t sbomit-testbed .
./bin/syft scan docker:sbomit-testbed --select-catalogers +python-package-cataloger
```

Image scans don't read `requirements.txt` by default, hence `--select-catalogers`. Without it nothing
matches, and every attested package is added as new.
