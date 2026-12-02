# sybomit

Try out [SBOMit](https://github.com/sbomit/sbomit) in syft: enrich (and optionally prune) an SBOM using the
in-toto/witness attestation of the build that produced it.

The project here is the `python-conditional-dependencies` controlled example from the SBOMit SCORED '26
evaluation. Its `requirements.txt` guards each dependency with an environment marker:

```
idna==3.18; sys_platform == "linux"
colorama==0.4.6; sys_platform == "win32"
importlib-metadata==8.7.1; python_version < "3.10"
```

A static scan can't know which of these a build installs, so syft reports all three. `build.py` creates a
venv, installs the requirements and the build tools, and builds a wheel. On Linux with Python 3.14, only
`idna` applies. `build.attestation.json` is a signed witness attestation of that build, with an eBPF trace
of the files it touched and a trace of its network traffic.

## Setup

SBOMit lives on the `sbomit-task` branch of a syft fork. Build it into `./bin`:

```bash
git clone -b sbomit-task https://github.com/stupendoussuperpowers/syft ../syft
go -C ../syft build -o "$PWD/bin/syft" ./cmd/syft
```

## Run

Each `.syft.<name>.yaml` is one scenario. `./run.sh` runs them all and writes a pretty-printed SBOM per
scenario to `sboms/<name>.json`, with a debug log in `out/scan-<name>.log`. To run one:

```bash
./bin/syft scan dir:.                        # default: .syft.yaml (every option annotated)
./bin/syft scan dir:. -c .syft.prune.yaml    # any scenario
```

| scenario | what it shows | packages |
|---|---|---|
| `off` | baseline: syft alone | `idna`, `colorama`, `importlib-metadata` |
| `default` | the attestation is auto-discovered in the scan target | 8: `idna` corroborated, 5 build inputs added (`build`, `packaging`, `pip`, `pyproject-hooks`, `setuptools`) |
| `intree` | the in-tree attestation named explicitly | same as default |
| `host` | a name matching nothing in the scan target (it's excluded) is read from the host | same as default; the attestation is recorded at its absolute path, with digests |
| `missing` | an existing attestation next to one that doesn't exist | **fails** (exit 1): `unable to read attestation "does-not-exist.attestation.json"` |
| `prune` | prune what the attestation doesn't corroborate | 6: `colorama` and `importlib-metadata` removed |
| `accept-download` | `pip: [download]` with prune: only packages pip downloaded count | 5: as prune, minus `pip` |

In `accept-download`, `pip` is dropped because the venv came with its bundled copy, so the build never
downloaded it. Everything else was fetched from PyPI.

## What happens

**Enrich.** The attestation shows the build installing `idna` 3.18 into the venv and fetching it from PyPI,
so syft's `idna` is corroborated. It gets an `evident-by` relationship to the attestation that carries the
evidence and digests. The build also installed tools no manifest mentions (`build`, `setuptools`, ...).
Those are added, since they ran during the build and shaped the wheel.

**Prune.** The attestation defines what the build was. `colorama` and `importlib-metadata` are declared,
but their markers didn't match, so the build never installed them and prune removes them. Prune only
touches ecosystems sbomit can resolve (pypi, conda, golang, cargo, npm, maven), and never removes a package
without a version, since there's nothing to match it against.

**Accept rules.** Per package manager, `accept` sets which evidence alone is enough to add a package or
keep it from prune: `path` (an attested file the package installed) or `download` (the registry artifact
was fetched). The defaults are `'*': [path]` and `npm: [path, download]`. Entries override them key by
key.

## Inspect

```bash
# what SBOMit decided: [+] added, [~] corroborated, [-] evidence not accepted, [x] pruned
grep 'sbomit:' out/scan-prune.log | sed -E 's/^.*sbomit:/sbomit:/'

# what changed against the baseline
diff <(jq -r '.artifacts[] | "\(.name)@\(.version) \(.foundBy)"' sboms/off.json | sort) \
     <(jq -r '.artifacts[] | "\(.name)@\(.version) \(.foundBy)"' sboms/prune.json | sort)

# the evidence the attestation recorded for idna
jq '(.artifacts | map({key: .id, value: .name}) | from_entries) as $a
  | .artifactRelationships[] | select(.metadata.kind == "in-toto-attestation" and $a[.parent] == "idna")
  | .metadata.evidence' sboms/default.json
```

## Regenerating the attestation

On Linux with [witness](https://github.com/in-toto/witness), as root for the eBPF tracer:

```bash
sudo -E env "PATH=$PATH" ./generate-att.sh <signing-key.pem>
SYFT=./bin/syft-linux ./run.sh   # with a Linux build of syft
```

`generate-att.sh` creates a CA for witness's network-trace proxy on first run, in `witness_nettrace_proxy/`,
and points pip at it. It records only the material, command-run, network-trace and product attestors. It
doesn't record witness's default environment and git attestors (hostname, env vars).

The build leaves `.build/`, `build/`, `dist/` and `src/*.egg-info` in the tree. The configs exclude them;
otherwise syft would catalog the build's own venv and the project itself.
