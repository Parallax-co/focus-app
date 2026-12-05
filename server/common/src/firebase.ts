// Firebase Admin, shared by every service.
//
// Checking a login token (verifyIdToken) only needs the project id, because
// Firebase's public signing keys are fetched from Google. Anything that acts
// as an admin (making password reset links, reading users) needs a service
// account key file as well.
import fs from "node:fs";

import type { FastifyRequest } from "fastify";
import { cert, getApps, initializeApp, type App } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";

import { env, envFlag } from "./env.js";
import { HttpError } from "./errors.js";

type ServiceAccount = { project_id?: string; [key: string]: unknown };

function readServiceAccount(): ServiceAccount | null {
  const file = env("FIREBASE_SERVICE_ACCOUNT_FILE");
  if (file && fs.existsSync(file)) {
    return JSON.parse(fs.readFileSync(file, "utf8")) as ServiceAccount;
  }
  const base64 = env("FIREBASE_SERVICE_ACCOUNT_BASE64");
  if (base64) {
    return JSON.parse(Buffer.from(base64, "base64").toString("utf8")) as ServiceAccount;
  }
  return null;
}

let app: App | undefined;
let serviceAccountLoaded = false;

export function firebaseApp(): App {
  if (app) return app;
  if (getApps().length) return (app = getApps()[0]!);

  const serviceAccount = readServiceAccount();
  serviceAccountLoaded = serviceAccount !== null;
  const projectId = serviceAccount?.project_id ?? env("FIREBASE_PROJECT_ID");
  if (!projectId) {
    throw new Error("FIREBASE_PROJECT_ID (or a service account file) is required");
  }

  app = initializeApp(
    serviceAccount
      ? { credential: cert(serviceAccount as Parameters<typeof cert>[0]), projectId }
      : { projectId },
  );
  return app;
}

export function adminAuth() {
  return getAuth(firebaseApp());
}

/** True once a service account key has been loaded (needed for admin actions). */
export function hasServiceAccount(): boolean {
  firebaseApp();
  return serviceAccountLoaded;
}

/**
 * Returns the uid of the signed-in Orbit user who sent this request
 * ("Authorization: Bearer <Firebase ID token>"), or throws 401.
 *
 * DEV_SKIP_AUTH=true lets requests without a valid token through as
 * "dev-user", for testing on a PC with no login. Never set it on a server
 * that is reachable from the internet.
 */
export async function requireUser(req: FastifyRequest): Promise<string> {
  const match = String(req.headers.authorization ?? "").match(/^Bearer (.+)$/);
  const devSkip = envFlag("DEV_SKIP_AUTH");

  if (!match) {
    if (devSkip) return "dev-user";
    throw new HttpError(401, "로그인이 필요해요.");
  }

  try {
    const decoded = await adminAuth().verifyIdToken(match[1]!);
    return decoded.uid;
  } catch (error) {
    if (devSkip) return "dev-user";
    req.log.info({ err: error }, "login token rejected");
    throw new HttpError(401, "로그인이 만료되었어요. 다시 로그인해주세요.");
  }
}
