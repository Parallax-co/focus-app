// AI service: /api/summarize and /api/generate-quiz.
import { createServer, env, envFlag, startServer } from "@orbit/common";

import { openaiModel } from "./openai.js";
import { quizRoutes } from "./routes/quiz.js";
import { summarizeRoutes } from "./routes/summarize.js";

const app = await createServer("ai");
await app.register(summarizeRoutes);
await app.register(quizRoutes);

if (envFlag("AI_MOCK")) app.log.warn("AI_MOCK=true: answering with canned text, OpenAI is not called");
else if (!env("OPENAI_API_KEY")) app.log.warn("OPENAI_API_KEY is empty: AI routes will answer 503");
else app.log.info(`OpenAI model: ${openaiModel()}`);
if (envFlag("DEV_SKIP_AUTH")) app.log.warn("DEV_SKIP_AUTH=true: requests without login are allowed. Local testing only!");

await startServer(app);
