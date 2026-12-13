
#!/usr/bin/env bash

# ============================================================
# GOLEM OWL 2 DL and Logical Coherence Validator
# ============================================================
#
# Merges an OWL ontology with its import closure, resolving
# imports through their ontology IRIs (HTTP/HTTPS), validates
# the resulting ontology against the OWL 2 DL profile, and
# checks its logical consistency and coherence using HermiT.
#
# Temporary files are stored in RAM-backed storage (/dev/shm)
# and automatically removed when the script terminates.
#
# Requirements:
#   - Java
#   - ROBOT JAR
#
# Usage:
#   ./scripts/owl2dl_validator/validate.sh <ontology.ttl> <robot.jar>
#
# Optional environment variables:
#   ROBOT_MEMORY=4G
# ============================================================

set -Eeuo pipefail

# ------------------------------------------------------------
# Paths and configuration
# ------------------------------------------------------------

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd -- "$SCRIPT_DIR/../.." && pwd)"

MEMORY="${ROBOT_MEMORY:-4G}"

# ------------------------------------------------------------
# Utility functions
# ------------------------------------------------------------

error() {
    echo "ERROR: $*" >&2
    exit 1
}

# ------------------------------------------------------------
# Arguments
# ------------------------------------------------------------

if [[ $# -ne 2 ]]; then
    echo "Usage: $0 <ontology.ttl> <robot.jar>" >&2
    exit 1
fi

SOURCE="$1"
ROBOT_JAR="$2"

[[ -f "$SOURCE" ]] \
    || error "Ontology source not found: $SOURCE"

[[ "${SOURCE,,}" == *.ttl ]] \
    || error "The input file must have a .ttl extension: $SOURCE"

[[ -f "$ROBOT_JAR" ]] \
    || error "ROBOT JAR not found: $ROBOT_JAR"

# Resolve paths to absolute paths.
SOURCE_DIR="$(cd -- "$(dirname -- "$SOURCE")" && pwd)"
SOURCE="$SOURCE_DIR/$(basename -- "$SOURCE")"

ROBOT_DIR="$(cd -- "$(dirname -- "$ROBOT_JAR")" && pwd)"
ROBOT_JAR="$ROBOT_DIR/$(basename -- "$ROBOT_JAR")"

# ------------------------------------------------------------
# Dependency checks
# ------------------------------------------------------------

command -v java >/dev/null 2>&1 \
    || error "Java is required but was not found in PATH."

# ------------------------------------------------------------
# Temporary workspace (RAM-backed)
# ------------------------------------------------------------

TMP_BASE="${TMPDIR:-/dev/shm}"

[[ -d "$TMP_BASE" && -w "$TMP_BASE" ]] \
    || error "Temporary directory is not available or writable: $TMP_BASE"

TMP_DIR="$(mktemp -d "$TMP_BASE/golem-validator.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

CLOSURE="$TMP_DIR/golem-closure.owl"
PROFILE_REPORT="$TMP_DIR/profile-report.txt"

# ------------------------------------------------------------
# Header
# ------------------------------------------------------------

echo
echo "============================================================"
echo " GOLEM OWL 2 DL and Logical Coherence Validator"
echo "============================================================"
echo
echo "Repository: $ROOT_DIR"
echo "Source:     $SOURCE"
echo "ROBOT:      $ROBOT_JAR"
echo "Memory:     $MEMORY"
echo "Temporary:  $TMP_BASE"
echo

# ------------------------------------------------------------
# Step 1: Merge ontology and import closure
# ------------------------------------------------------------

echo "[1/5] Merging ontology and resolving import closure via HTTP..."
echo

java "-Xmx${MEMORY}" -jar "$ROBOT_JAR" merge \
    --input "$SOURCE" \
    --collapse-import-closure true \
    --output "$CLOSURE" \
    || error "ROBOT failed to merge the ontology and its import closure."

[[ -s "$CLOSURE" ]] \
    || error "Merged ontology was not generated or is empty."

echo
echo "Merge completed successfully."
echo "Import closure generated in temporary storage."
echo

# ------------------------------------------------------------
# Step 2: Validate OWL 2 DL profile
# ------------------------------------------------------------

echo "[2/5] Validating OWL 2 DL profile..."
echo

VALIDATION_EXIT=0

java "-Xmx${MEMORY}" -jar "$ROBOT_JAR" validate-profile \
    --input "$CLOSURE" \
    --profile DL \
    --output "$PROFILE_REPORT" \
    || VALIDATION_EXIT=$?

# ------------------------------------------------------------
# Step 3: Display validation report
# ------------------------------------------------------------

echo
echo "============================================================"
echo " OWL 2 DL Profile Validation Report"
echo "============================================================"
echo

if [[ -s "$PROFILE_REPORT" ]]; then
    cat "$PROFILE_REPORT"
else
    echo "No validation report was generated."
fi

echo
echo "============================================================"

# ------------------------------------------------------------
# Step 4: Determine OWL 2 DL profile validation result
# ------------------------------------------------------------

if [[ "$VALIDATION_EXIT" -eq 0 ]] \
    && [[ -s "$PROFILE_REPORT" ]] \
    && grep -Fq "Ontology and imports closure in profile" "$PROFILE_REPORT"; then

    echo "RESULT: PASS"
    echo "The ontology and its import closure conform to OWL 2 DL."

else

    echo "RESULT: FAIL"
    echo "OWL 2 DL profile validation failed."
    echo "Inspect the validation report above for details."
    echo "============================================================"
    exit 1

fi

# ------------------------------------------------------------
# Step 5: Check logical consistency and coherence with HermiT
# ------------------------------------------------------------

echo
echo "[5/5] Checking logical consistency and coherence with HermiT..."
echo

java "-Xmx${MEMORY}" -jar "$ROBOT_JAR" reason \
    --input "$CLOSURE" \
    --reasoner hermit \
    || error "HermiT reasoning failed. The ontology may be inconsistent, contain unsatisfiable classes, or have encountered a reasoning error."

echo
echo "============================================================"
echo " Validation result"
echo "============================================================"
echo
echo "RESULT: PASS"
echo
echo "The ontology and its import closure:"
echo "- Conform to the OWL 2 DL profile."
echo "- Are logically consistent."
echo "- Contain no unsatisfiable named classes."
echo
echo "============================================================"
