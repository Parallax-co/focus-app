// Auth service: account help that needs Firebase admin rights.
import { createServer, env, hasServiceAccount, startServer } from "@orbit/common";

import { passwordResetRoutes } from "./routes/password-reset.js";

const app = await createServer("auth");
await app.register(passwordResetRoutes);

if (!hasServiceAccount()) app.log.warn("No Firebase service account: password reset will answer 503");
if (!env("RESEND_API_KEY")) app.log.warn("RESEND_API_KEY is empty: password reset will answer 503");

await startServer(app);
