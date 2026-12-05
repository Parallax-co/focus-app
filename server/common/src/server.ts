// The same Fastify setup for every service: JSON logs, CORS (for the
// Flutter web build), a /health route, and `{ error }` bodies on failure.
import cors from "@fastify/cors";
import Fastify, { type FastifyInstance } from "fastify";

import { env, envInt } from "./env.js";
import { HttpError } from "./errors.js";
import { closeRedis } from "./rate-limit.js";

function corsOrigin(): boolean | string[] {
  const value = env("CORS_ORIGINS", "*");
  return value === "*" ? true : value.split(",").map((origin) => origin.trim());
}

export async function createServer(service: string): Promise<FastifyInstance> {
  const app = Fastify({
    logger: { level: env("LOG_LEVEL", "info"), base: { service } },
    // Photos arrive as base64 data URLs inside the JSON body.
    bodyLimit: envInt("BODY_LIMIT_MB", 20) * 1024 * 1024,
    // The gateway sets X-Forwarded-For, so req.ip is the phone's address.
    trustProxy: true,
  });

  await app.register(cors, { origin: corsOrigin() });

  app.get("/health", async () => ({ ok: true, service }));

  app.setErrorHandler((error, req, reply) => {
    if (error instanceof HttpError) {
      return reply.status(error.status).send({ error: error.message });
    }
    const status = (error as { statusCode?: number }).statusCode;
    if (status && status >= 400 && status < 500) {
      return reply.status(status).send({ error: (error as Error).message });
    }
    req.log.error({ err: error }, "unhandled error");
    return reply.status(500).send({ error: "서버 오류가 발생했어요. 잠시 후 다시 시도해주세요." });
  });

  return app;
}

/** Listens on PORT (default 3000) and shuts down cleanly on docker stop. */
export async function startServer(app: FastifyInstance): Promise<void> {
  const port = envInt("PORT", 3000);
  await app.listen({ host: "0.0.0.0", port });

  const shutdown = async (signal: string) => {
    app.log.info(`${signal} received, shutting down`);
    await app.close();
    await closeRedis();
    process.exit(0);
  };
  process.once("SIGTERM", () => void shutdown("SIGTERM"));
  process.once("SIGINT", () => void shutdown("SIGINT"));
}
