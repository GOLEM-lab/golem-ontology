## OWL Ontology Validator

This script validates an OWL ontology through a set of configurable validation stages. It can be used both locally during development and in automated deployment workflows.

It uses [ROBOT](https://robot.obolibrary.org/) to parse the source ontology, resolve and merge its complete import closure, validate the OWL 2 DL profile, and perform logical reasoning with the HermiT reasoner.

### Validation stages

The validator supports three independent stages:

| Stage | Description |
|---|---|
| `--syntax` | Checks whether the input file can be parsed as a valid Turtle ontology. |
| `--profile` | Validates the ontology and its complete import closure against the OWL 2 DL profile. |
| `--coherence` | Checks logical consistency and class satisfiability using the HermiT reasoner. |
| `--full` | Runs all three validation stages. |

Multiple individual stages can be combined in a single execution.

### Requirements

- Java runtime.
- `curl` or `wget` for downloading ROBOT when it is not already cached.
- ROBOT is downloaded automatically; its JAR is not included in the repository.

The validator uses **ROBOT 1.9.11** by default. The downloaded JAR is stored outside the repository in a local cache.

### Usage

From the repository root:

```bash
./scripts/validator/validate.sh [OPTIONS] <ontology.ttl>
```

#### Examples

Run all validation stages:

```bash
./scripts/validator/validate.sh \
    --full \
    golem_dev/golem_source/golem_v2-0_dev.ttl
```

Check only Turtle syntax:

```bash
./scripts/validator/validate.sh \
    --syntax \
    golem_dev/golem_source/golem_v2-0_dev.ttl
```

Validate the OWL 2 DL profile:

```bash
./scripts/validator/validate.sh \
    --profile \
    golem_dev/golem_source/golem_v2-0_dev.ttl
```

Check logical consistency and coherence:

```bash
./scripts/validator/validate.sh \
    --coherence \
    golem_dev/golem_source/golem_v2-0_dev.ttl
```

Combine individual stages:

```bash
./scripts/validator/validate.sh \
    --profile \
    --coherence \
    golem_dev/golem_source/golem_v2-0_dev.ttl
```

Display available options:

```bash
./scripts/validator/validate.sh --help
```

### Options

| Option | Description |
|---|---|
| `--syntax` | Run Turtle syntax validation. |
| `--profile` | Run OWL 2 DL profile validation. |
| `--coherence` | Run consistency and class satisfiability checks. |
| `--full` | Run all validation stages. |
| `--robot PATH` | Specify a custom ROBOT executable JAR. |
| `--memory SIZE` | Configure the Java heap allocation. |
| `--help` | Display usage information. |

The Java heap allocation can also be configured through the `ROBOT_MEMORY` environment variable.

The default allocation is `8G`. The `--memory` option takes precedence over `ROBOT_MEMORY`.

### ROBOT management and caching

The validator uses ROBOT **1.9.11** by default.

If no custom JAR is specified through `--robot` or the `ROBOT_JAR` environment variable, the script automatically downloads ROBOT when it is not already available in the local cache.

The default cache location is:

```text
~/.cache/golem-validator/robot/robot-1.9.11.jar
```

The cache location follows the XDG Base Directory convention and can be overridden through `XDG_CACHE_HOME`.

This approach avoids storing the ROBOT JAR in the repository and allows developers to reuse the same downloaded version across local validation runs.

### Execution and temporary files

The validator creates a temporary workspace for intermediate files, including the merged import closure and validation reports.

Temporary files are automatically removed when execution terminates.

The script terminates immediately with a non-zero exit status if any requested validation stage fails.

### GitHub Actions

The same validation script is executed in GitHub Actions. ROBOT is downloaded automatically to the runner's temporary cache when necessary.

Example workflow step:

```yaml
- name: Validate OWL ontology
  shell: bash
  env:
    ROBOT_MEMORY: 8G
  run: |
    set -euo pipefail

    export XDG_CACHE_HOME="$RUNNER_TEMP/golem-validator-cache"

    ttl_file="${{ steps.release.outputs.ttl_file }}"

    ./scripts/validator/validate.sh \
      --full \
      "$ttl_file"
```

The ROBOT JAR is stored in the runner's temporary directory rather than the repository. No separate ROBOT download step or externally managed machine is required.

The same validation procedure is therefore used locally and during deployment, ensuring consistency between development and publication workflows.