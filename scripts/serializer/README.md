# GOLEM Serialization Build

This directory contains the scripts used to generate and validate RDF serializations of the GOLEM ontology, using Turtle (`.ttl`) as the canonical source format.

The serializer can be executed both locally during development and in automated GitHub Actions workflows.

## Requirements

- Python 3
- Bash

The build script automatically creates a temporary Python virtual environment and installs a pinned version of [RDFLib](https://rdflib.readthedocs.io/) (`7.1.4`).

The virtual environment is created in system temporary storage, outside the repository, and removed automatically when the build terminates.

No manual dependency installation is required.

## Usage

From the repository root, run:

```bash
./scripts/serializer/serialize.sh <ontology.ttl>
```

The script accepts a relative or absolute path to a Turtle file. It is not restricted to the GOLEM release naming convention.

### Examples

Serialize a release ontology:

```bash
./scripts/serializer/serialize.sh \
    releases/v2-0/golem_v2-0.ttl
```

Serialize a development ontology:

```bash
./scripts/serializer/serialize.sh \
    golem_dev/golem_source/golem_v2-0_dev.ttl
```

The generated files are stored in the same directory as the input Turtle file.

## What the script does

The build process:

1. Creates a temporary Python virtual environment outside the repository.
2. Installs the pinned RDFLib version (`7.1.4`).
3. Parses the canonical Turtle ontology.
4. Generates an RDF/XML serialization (`.owl`).
5. Generates a JSON-LD serialization (`.jsonld`).
6. Parses the generated serializations.
7. Compares the Turtle, RDF/XML, and JSON-LD graphs.
8. Verifies that all three graphs are isomorphic.
9. Removes the temporary Python virtual environment.

The build terminates with a non-zero exit status if parsing, serialization, or graph-isomorphism validation fails.

The Turtle file is therefore treated as the **canonical source**, while RDF/XML and JSON-LD are generated artifacts.

## Expected output

For the input:

```text
releases/v2-0/golem_v2-0.ttl
```

the script generates:

```text
releases/v2-0/
├── golem_v2-0.ttl
├── golem_v2-0.owl
└── golem_v2-0.jsonld
```

For the input:

```text
golem_dev/golem_source/golem_v2-0_dev.ttl
```

the script generates:

```text
golem_dev/golem_source/
├── golem_v2-0_dev.ttl
├── golem_v2-0_dev.owl
└── golem_v2-0_dev.jsonld
```

## Execution and temporary files

The serializer uses the same execution model locally and in GitHub Actions:

- The input Turtle file is read from the repository working tree.
- Generated serializations are written alongside the input file.
- The temporary Python environment is created in system temporary storage.
- Temporary files are automatically removed when execution terminates.

No generated serializations are written to the temporary workspace.

## GitHub Actions

The publication workflow invokes the same serializer script used during local development.

After identifying the release Turtle file, the workflow constructs its full path using the release directory and filename:

```yaml
- name: Generate RDF serializations
  shell: bash
  run: |
    set -euo pipefail

    release_dir="${{ steps.release.outputs.release_dir }}"
    ttl_filename="${{ steps.release.outputs.ttl_filename }}"

    ttl_file="${release_dir}/${ttl_filename}"

    ./scripts/serializer/serialize.sh "$ttl_file"
```

The Python virtual environment and RDFLib dependency are managed automatically by the serializer. No separate Python environment setup or dependency installation step is required.

The generated files are available in the runner's repository checkout after successful execution. 

