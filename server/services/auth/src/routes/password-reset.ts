// POST /api/request-password-reset
// body:  { email }
// reply: { ok: true }   (the same whether or not the account exists)
import { adminAuth, env, hasServiceAccount, HttpError, rateLimit } from "@orbit/common";
import type { FastifyInstance } from "fastify";
import { Resend } from "resend";

const HOUR_SECONDS = 60 * 60;

function escapeHtml(value: string): string {
  return value
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#039;");
}

function resetEmail(email: string, resetUrl: string) {
  const safeEmail = escapeHtml(email);
  const html = `
  <div style="margin:0;padding:0;background:#F3F5FA;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',sans-serif;color:#141B33;">
    <div style="max-width:520px;margin:0 auto;padding:32px 20px;">
      <div style="background:#ffffff;border-radius:16px;padding:28px;border:1px solid rgba(37,82,204,0.14);">
        <div style="font-size:13px;font-weight:800;letter-spacing:1.4px;text-transform:uppercase;color:#2552CC;margin-bottom:14px;">Orbit</div>
        <h1 style="font-size:24px;line-height:1.25;margin:0 0 12px;">비밀번호 재설정</h1>
        <p style="font-size:15px;line-height:1.6;margin:0 0 18px;color:#4A5370;">아래 Orbit 계정의 비밀번호 재설정 요청을 받았어요.</p>
        <p style="font-size:14px;line-height:1.5;margin:0 0 24px;font-weight:700;">${safeEmail}</p>
        <a href="${resetUrl}" style="display:inline-block;background:#2552CC;color:#ffffff;text-decoration:none;font-weight:800;font-size:15px;padding:14px 22px;border-radius:999px;">비밀번호 재설정하기</a>
        <p style="font-size:13px;line-height:1.6;margin:24px 0 0;color:#6B7390;">요청하지 않았다면 이 메일은 무시하셔도 돼요.</p>
      </div>
      <p style="font-size:12px;line-height:1.5;margin:18px 4px 0;color:#8A90A6;">이 링크는 한 번만 쓸 수 있고, 시간이 지나면 만료돼요.</p>
    </div>
  </div>`;
  const text = `Orbit 비밀번호 재설정:\n\n${resetUrl}\n\n요청하지 않았다면 이 메일은 무시하셔도 돼요.`;
  return { html, text };
}

export async function passwordResetRoutes(app: FastifyInstance) {
  app.post<{ Body: { email?: unknown } }>("/api/request-password-reset", async (req) => {
    const email = String(req.body?.email ?? "").trim().toLowerCase();
    if (!email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      throw new HttpError(400, "올바른 이메일을 입력해주세요.");
    }

    const resendKey = env("RESEND_API_KEY");
    if (!resendKey || !hasServiceAccount()) {
      req.log.error("password reset is not configured (RESEND_API_KEY or service account missing)");
      throw new HttpError(503, "비밀번호 재설정 기능을 지금 쓸 수 없어요. 잠시 후 다시 시도해주세요.");
    }

    // Stop this route being used to flood an inbox or spam many addresses.
    await rateLimit(`reset-ip:${req.ip}`, 10, HOUR_SECONDS);
    await rateLimit(`reset-email:${email}`, 3, HOUR_SECONDS);

    // Don't reveal whether an account exists for this address.
    try {
      await adminAuth().getUserByEmail(email);
    } catch {
      return { ok: true };
    }

    const firebaseLink = await adminAuth().generatePasswordResetLink(email);
    const oobCode = new URL(firebaseLink).searchParams.get("oobCode");
    if (!oobCode) throw new Error("Firebase did not return an oobCode");

    const appUrl = env("APP_PUBLIC_URL", "https://monotask-lock-in.vercel.app");
    const resetUrl = `${appUrl}/reset-password?oobCode=${encodeURIComponent(oobCode)}&email=${encodeURIComponent(email)}`;

    const { html, text } = resetEmail(email, resetUrl);
    const result = await new Resend(resendKey).emails.send({
      from: env("RESEND_FROM", "Orbit <onboarding@resend.dev>"),
      to: email,
      subject: "Orbit 비밀번호 재설정",
      html,
      text,
    });
    if (result.error) {
      req.log.error({ err: result.error }, "resend failed");
      throw new HttpError(502, "메일을 보내지 못했어요. 잠시 후 다시 시도해주세요.");
    }

    req.log.info("password reset email sent");
    return { ok: true };
  });
}
