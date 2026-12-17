# syntax=docker/dockerfile:1
FROM node:24-bookworm-slim
WORKDIR /app
COPY package.json package-lock.json ./
RUN --mount=type=secret,id=npm_ca \
    if [ -f /run/secrets/npm_ca ]; then export NODE_EXTRA_CA_CERTS=/run/secrets/npm_ca; fi && \
    npm ci --omit=dev --no-audit --no-fund --fetch-retries=0 --fetch-timeout=30000
COPY topology.json events.mjs ./
RUN mkdir -p /app/target && chown 10001:10001 /app/target
USER 10001:10001
ENTRYPOINT ["node","events.mjs"]
CMD ["topology","apply"]
