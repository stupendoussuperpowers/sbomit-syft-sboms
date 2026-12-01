# One file per layer, so the agreement log shows a different layer for each location.
FROM scratch
COPY services/api/requirements.txt /app/api/requirements.txt
COPY services/worker/requirements.txt /app/worker/requirements.txt
COPY services/legacy/requirements.txt /app/legacy/requirements.txt
COPY build.attestation.json /build.attestation.json
