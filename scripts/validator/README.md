# OWL Ontology Validator

This script validates an OWL ontology through a set of configurable validation stages. It can be used locally during development and in automated deployment workflows, either directly on the host system or through Docker.

It uses [ROBOT](https://robot.obolibrary.org/) to parse the source ontology, resolve and merge its complete import closure, validate the OWL 2 DL profile, and perform logical reasoning with the HermiT reasoner.

## Validation stages

The validator supports three independent stages:

| Stage | Description |
|---|---|
| `--syntax` | Checks whether the input file can be parsed as a valid Turtle ontology. |
| `--profile` | Validates the ontology and its complete import closure against the OWL 2 DL profile. |
| `--coherence` | Checks logical consistency and class satisfiability using the HermiT reasoner. |
| `--full` | Runs all three validation stages. |

Multiple individual stages can be combined in a single execution.

## Requirements

### Native execution

- Bash.
- Java runtime.
- `curl` or `wget` for downloading ROBOT when it is not already cached.

ROBOT is downloaded automatically when required; its JAR is not included in the repository.

### Docker execution

- Docker Engine or a compatible Docker installation.
- Docker Compose is not required.

The repository provides a Dockerfile at `docker/validator/Dockerfile`, which defines an environment containing Java 17 and ROBOT 1.9.11.

The image can be built locally and reused for subsequent validation runs.

## Usage

The validator can be executed directly on the host system or inside the provided Docker image.

### Native execution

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

### Docker execution

First, build the validator image from the repository root:

```bash
docker build \
    --build-arg ROBOT_VERSION=1.9.11 \
    --tag golem-validator:1.9.11 \
    --file docker/validator/Dockerfile \
    .
```

The repository root is used as the build context, while the Dockerfile defines the Java runtime and ROBOT installation.

Once the image has been built, run the validator by mounting the repository into the container:

```bash
docker run --rm \
    --user "$(id -u):$(id -g)" \
    -e ROBOT_MEMORY=8G \
    -e HOME=/tmp/golem-home \
    -e XDG_CACHE_HOME=/tmp/golem-cache \
    -v "$(pwd):/workspace" \
    -w /workspace \
    golem-validator:1.9.11 \
    ./scripts/validator/validate.sh \
    --full \
    golem_dev/golem_source/golem_v2-0_dev.ttl
```

The repository is mounted at `/workspace`, making the ontology source files and imported ontologies accessible to the validator.

The container runs using the host user's numeric UID and GID to avoid creating root-owned files in the mounted repository. Temporary home and cache directories are configured inside the container.

The same invocation can be used with any supported validation option and ontology source path.

## Options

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

## ROBOT management and caching

The validator uses ROBOT **1.9.11** by default.

When executed natively, if no custom JAR is specified through `--robot` or the `ROBOT_JAR` environment variable, the script automatically downloads ROBOT when it is not already available in the local cache.

The default cache location is:

```text
~/.cache/golem-validator/robot/robot-1.9.11.jar
```

The cache location follows the XDG Base Directory convention and can be overridden through `XDG_CACHE_HOME`.

This approach avoids storing the ROBOT JAR in the repository and allows developers to reuse the same downloaded version across local validation runs.

When executed through Docker, the ROBOT JAR is already included in the image at `/opt/robot/robot.jar`. The `ROBOT_JAR` environment variable is configured accordingly, so no additional download or cache is required at runtime.

## Execution and temporary files

The validator creates a temporary workspace for intermediate files, including the merged import closure and validation reports.

Temporary files are automatically removed when execution terminates.

The script terminates immediately with a non-zero exit status if any requested validation stage fails.

## GitHub Actions

The release publication workflow uses the Docker-based validator to provide a consistent validation environment.

The workflow builds the image from `docker/validator/Dockerfile` and executes the validation script inside the resulting container.

The selected release ontology and the repository's imported ontologies are made available through a mounted workspace.

Example workflow steps:

```yaml
- name: Build GOLEM validator image
  shell: bash
  run: |
    set -euo pipefail

    docker build \
      --build-arg ROBOT_VERSION=1.9.11 \
      --tag golem-validator:1.9.11 \
      --file docker/validator/Dockerfile \
      .

- name: Validate ontology in Docker
  shell: bash
  env:
    ROBOT_MEMORY: 8G
  run: |
    set -euo pipefail

    ttl_file="${{ steps.release.outputs.ttl_file }}"

    docker run --rm \
      --user "$(id -u):$(id -g)" \
      --env ROBOT_MEMORY \
      --env HOME=/tmp/golem-home \
      --env XDG_CACHE_HOME=/tmp/golem-cache \
      --volume "$GITHUB_WORKSPACE:/workspace" \
      --workdir /workspace \
      golem-validator:1.9.11 \
      ./scripts/validator/validate.sh \
      --full \
      "$ttl_file"
```

The image is built directly by the workflow and does not need to be published to an external container registry.
