const fields = ["service", "version", "build", "os", "architecture", "email", "message"];

function validEmail(email) {
  const parts = email.split("@");
  if (email.length > 254 || parts.length !== 2) return false;
  const [local, domain] = parts;
  return local.length <= 64 && domain.includes(".")
    && local.split(".").every(atom => /^[a-zA-Z0-9!#$%&'*+/=?^_`{|}~-]+$/.test(atom))
    && domain.split(".").every(label => /^[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$/.test(label));
}

function validFeedback(data) {
  return data && Object.keys(data).length === fields.length
    && fields.every(key => typeof data[key] === "string")
    && data.service === "SwitchTab"
    && /^\d{1,6}(?:\.\d{1,6}){1,2}$/.test(data.version)
    && /^\d{1,12}$/.test(data.build)
    && /^macOS \d{1,3}\.\d{1,3}(?:\.\d{1,3})?$/.test(data.os)
    && ["Apple Silicon", "Intel"].includes(data.architecture)
    && validEmail(data.email)
    && data.message.trim() !== ""
    && !/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]/.test(data.message)
    && new TextEncoder().encode(data.message).length <= 8192;
}

async function readFeedback(request) {
  if (request.headers.get("Content-Type")?.split(";")[0].trim().toLowerCase() !== "application/json") return null;
  const decoder = new TextDecoder("utf-8", { fatal: true });
  let bytes = 0;
  let json = "";
  for await (const chunk of request.body) {
    bytes += chunk.byteLength;
    if (bytes > 20 * 1024) return null;
    json += decoder.decode(chunk, { stream: true });
  }
  return JSON.parse(json + decoder.decode());
}

function supportEmail({ service, version, build, os, architecture, email, message }) {
  return {
    from: "feedback@royjen.com",
    to: "admin@royjen.com",
    replyTo: email,
    subject: `[SwitchTab] User Feedback · v${version}`,
    text: `Service      ${service}
Version      ${version}
Build        ${build}
OS           ${os}
Architecture ${architecture}
Email        ${email}

────────────────────────────

${message}`
  };
}

export default {
  async fetch(request, env) {
    if (request.url !== "https://switchtab.royjen.com/api/feedback") return new Response(null, { status: 404 });
    if (request.method !== "POST") return new Response(null, { status: 405, headers: { Allow: "POST" } });
    const data = await readFeedback(request).catch(() => null);
    if (!validFeedback(data)) return new Response(null, { status: 400 });

    try {
      const key = request.headers.get("CF-Connecting-IP") || "unknown";
      const { success } = await env.LIMITER.limit({ key });
      if (!success) return new Response(null, { status: 429, headers: { "Retry-After": "60" } });
      const { messageId } = await env.EMAIL.send(supportEmail(data));
      return new Response(null, { status: messageId ? 204 : 503 });
    } catch {
      return new Response(null, { status: 503 });
    }
  }
};
