# One Dockerfile for every Node service. docker-compose picks the service
# with the SERVICE build argument (ai, auth, ...).
#
#   docker build --build-arg SERVICE=ai -t orbit-ai .

# ---- build: install everything, compile TypeScript ----
FROM node:24-alpine AS build
ARG SERVICE
WORKDIR /app

COPY package.json package-lock.json ./
COPY common/package.json common/
COPY services/ai/package.json services/ai/
COPY services/auth/package.json services/auth/
RUN npm ci

COPY tsconfig.base.json ./
COPY common common
COPY services/${SERVICE} services/${SERVICE}
RUN npm run build -w @orbit/common -w services/${SERVICE} \
 && npm prune --omit=dev

# ---- run: only compiled code and production packages ----
FROM node:24-alpine
ARG SERVICE
ENV NODE_ENV=production \
    SERVICE=${SERVICE}
WORKDIR /app

COPY --from=build /app/node_modules node_modules
COPY --from=build /app/common/package.json common/package.json
COPY --from=build /app/common/dist common/dist
COPY --from=build /app/services/${SERVICE}/package.json services/${SERVICE}/package.json
COPY --from=build /app/services/${SERVICE}/dist services/${SERVICE}/dist

USER node
EXPOSE 3000
HEALTHCHECK --interval=15s --timeout=3s --start-period=10s --retries=3 \
  CMD wget -qO- http://127.0.0.1:3000/health || exit 1
CMD ["sh", "-c", "exec node services/${SERVICE}/dist/index.js"]
