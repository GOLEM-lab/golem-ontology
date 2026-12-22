
# ============================================================
# GOLEM Ontology Validator
# ============================================================

FROM eclipse-temurin:17-jre-jammy

# ------------------------------------------------------------
# Configuration
# ------------------------------------------------------------

ARG ROBOT_VERSION=1.9.11

ENV ROBOT_JAR=/opt/robot/robot.jar
ENV ROBOT_MEMORY=8G

WORKDIR /workspace

# ------------------------------------------------------------
# System dependencies
# ------------------------------------------------------------

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bash \
        ca-certificates \
        curl \
        coreutils \
        grep \
    && rm -rf /var/lib/apt/lists/*

# ------------------------------------------------------------
# ROBOT
# ------------------------------------------------------------

RUN mkdir -p /opt/robot \
    && curl --fail --location --silent --show-error \
        "https://github.com/ontodev/robot/releases/download/v${ROBOT_VERSION}/robot.jar" \
        --output "${ROBOT_JAR}" \
    && test -s "${ROBOT_JAR}"

# ------------------------------------------------------------
# Default configuration
# ------------------------------------------------------------

CMD ["--help"]
