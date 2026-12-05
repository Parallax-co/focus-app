// Fixed-window rate limit kept in Redis (the "redis" container).
// Each key counts requests; the count disappears when its window ends.
import { Redis } from "ioredis";

import { env } from "./env.js";
import { HttpError } from "./errors.js";

let redis: Redis | undefined;

export function redisClient(): Redis {
  if (!redis) {
    redis = new Redis(env("REDIS_URL", "redis://redis:6379"), {
      // Commands sent while (re)connecting wait in a queue; if Redis is really
      // down they fail after a couple of retries and the request gets 503.
      maxRetriesPerRequest: 2,
      connectTimeout: 3000,
    });
    redis.on("error", (error) => console.error("[redis]", error.message));
  }
  return redis;
}

/**
 * Counts one request for `key` and throws 429 once more than `limit`
 * requests arrive within `windowSeconds`. If Redis can't be reached the
 * request is refused (503) rather than let through, so a Redis outage can't
 * turn into an unlimited OpenAI bill.
 */
export async function rateLimit(
  key: string,
  limit: number,
  windowSeconds: number,
  message = "요청이 너무 많아요. 잠시 후 다시 시도해주세요.",
): Promise<void> {
  const redisKey = `rl:${key}`;
  let count: number;
  try {
    const [[, incremented], [, ttl]] = (await redisClient()
      .multi()
      .incr(redisKey)
      .ttl(redisKey)
      .exec()) as [[null, number], [null, number]];
    count = incremented;
    if (ttl < 0) await redisClient().expire(redisKey, windowSeconds);
  } catch (error) {
    console.error("[rate-limit] redis unavailable:", (error as Error).message);
    throw new HttpError(503, "서버가 잠시 바빠요. 잠시 후 다시 시도해주세요.");
  }
  if (count > limit) throw new HttpError(429, message);
}

export async function closeRedis(): Promise<void> {
  if (redis) await redis.quit().catch(() => undefined);
}
