# sybomit

[SBOMit](https://github.com/sbomit/sbomit) in syft: enrich (and optionally prune) an SBOM using the
in-toto/witness attestation of the build that produced it.

## Preamble & Setup

This is the `python-conditional-dependencies` example from the SBOMit SCORED '26 evaluation. Its
`requirements.txt` guards each dependency with an environment marker:

```
idna==3.18; sys_platform == "linux"
colorama==0.4.6; sys_platform == "win32"
importlib-metadata==8.7.1; python_version < "3.10"
```

syft can't tell which of these a build installs, so it reports all three. `build.py` creates a venv,
installs the requirements and build tools, and builds a wheel. On Linux only `idna` is installed.
`build.attestation.json` is a witness attestation of that build, covering the files it touched and its
network traffic.

## Options

SBOMit is configured under `sbomit:` in a syft config. `.syft.yaml` has every option, annotated:

```yaml
sbomit:
  enable: true
  attestations: []   # paths/globs in the scan target, or host paths. Empty: auto-discover *.attestation.json etc.
  prune: false       # remove packages the attestations don't corroborate
  accept:            # per package manager, which evidence is enough to add/keep a package
    pip: [download]  #   path: it installed files; download: its registry artifact was fetched
```

`accept` entries override the defaults (`'*': [path]`, `npm: [path, download]`) key by key, so only list
what you want to change. To try a variation, copy a `.syft.<name>.yaml`, edit its `sbomit:` block, and run
`./bin/syft scan dir:. -c .syft.<name>.yaml`.

## Outputs

Each scenario's SBOM is in `sboms/<name>.json`:

| scenario | config | result |
|---|---|---|
| [`off`](sboms/off.json) | SBOMit off | `idna`, `colorama`, `importlib-metadata` |
| [`default`](sboms/default.json) | auto-discover the attestation | `idna` corroborated, build tools added (`build`, `packaging`, `pip`, `pyproject-hooks`, `setuptools`) |
| [`intree`](sboms/intree.json) | `attestations: [build.attestation.json]` | same as default |
| [`host`](sboms/host.json) | the attestation read from outside the scan target | same as default |
| `missing` | one of the named attestations doesn't exist | the scan fails |
| [`prune`](sboms/prune.json) | `prune: true` | `colorama` and `importlib-metadata` removed |
| [`accept-download`](sboms/accept-download.json) | `prune: true`, `pip: [download]` | as prune, minus `pip` (it came with the venv, never downloaded) |

Corroborated and added packages have an `evident-by` relationship to the attestation, carrying the
evidence it recorded (installed paths, downloads, digests).
