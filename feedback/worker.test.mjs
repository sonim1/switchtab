import assert from "node:assert/strict";
import { test } from "node:test";
import worker from "./worker.mjs";

const endpoint = "https://switchtab.royjen.com/api/feedback";
const feedback = {
  service: "SwitchTab",
  version: "1.2.0",
  build: "120",
  os: "macOS 26.1",
  architecture: "Apple Silicon",
  email: "user@example.com",
  message: "업데이트 확인할 때 간헐적으로\n앱이 멈추는 문제가 있습니다."
};

function request(data, url = endpoint) {
  return new Request(url, {
    method: "POST",
    headers: { "Content-Type": "application/json", "CF-Connecting-IP": "192.0.2.1" },
    body: typeof data === "string" ? data : JSON.stringify(data)
  });
}

function fixture() {
  const sent = [];
  const keys = [];
  const env = {
    EMAIL: { async send(mail) { sent.push(mail); return { messageId: "test" }; } },
    LIMITER: { async limit({ key }) { keys.push(key); return { success: true }; } }
  };
  return { sent, keys, env };
}

test("sends one plain text message with the requested layout and reply address", async () => {
  const { sent, keys, env } = fixture();
  const response = await worker.fetch(request(feedback), env);
  assert.equal(response.status, 204);
  assert.deepEqual(keys, ["192.0.2.1"]);
  assert.deepEqual(sent, [{
    from: "feedback@royjen.com",
    to: "admin@royjen.com",
    replyTo: "user@example.com",
    subject: "[SwitchTab] User Feedback · v1.2.0",
    text: `Service      SwitchTab
Version      1.2.0
Build        120
OS           macOS 26.1
Architecture Apple Silicon
Email        user@example.com

────────────────────────────

업데이트 확인할 때 간헐적으로
앱이 멈추는 문제가 있습니다.`
  }]);
});

test("validates every field before sending and does not accept additional fields", async () => {
  const { sent, env } = fixture();
  for (const patch of [
    { service: "UpdateBar" }, { version: "1.0\r\nBcc: x@y.com" }, { build: 120 },
    { build: "120\n" }, { os: "macOS 26.1\n" }, { architecture: "Other" },
    { email: "a@b.com\r\nBcc: b@c.com" }, { email: "a@b.com,other@c.com" },
    { email: "a..b@c.com" }, { email: "user@domain" }, { email: "x@-bad.com" },
    { email: "x".repeat(65) + "@b.com" }, { message: undefined }, { message: " \n\t" },
    { message: "hello\0world" }, { message: "한".repeat(2731) }, { to: "user@example.com" }
  ]) {
    const response = await worker.fetch(request({ ...feedback, ...patch }), env);
    assert.equal(response.status, 400, JSON.stringify(patch).slice(0, 80));
  }
  assert.deepEqual(sent, []);
});

test("accepts plus addressing and 8192 message bytes", async () => {
  const { env, sent } = fixture();
  const data = { ...feedback, email: "user+mac@a.example.com", message: "한".repeat(2730) + "\nx" };
  assert.equal((await worker.fetch(request(data), env)).status, 204);
  assert.equal(sent[0].replyTo, data.email);
  assert.ok(sent[0].text.endsWith(data.message));
});

test("rejects unsupported requests and oversized bodies", async () => {
  const { env, sent } = fixture();
  assert.equal((await worker.fetch(new Request(endpoint), env)).status, 405);
  assert.equal((await worker.fetch(request(feedback, endpoint + "/other"), env)).status, 404);
  const plain = request(feedback);
  plain.headers.set("Content-Type", "text/plain");
  assert.equal((await worker.fetch(plain, env)).status, 400);
  for (const invalid of ["null", "[]", "{", " ".repeat(65536) + JSON.stringify(feedback)]) {
    assert.equal((await worker.fetch(request(invalid), env)).status, 400);
  }
  assert.deepEqual(sent, []);
});

test("fails closed for rate limits, missing bindings, or provider errors", async () => {
  const { env, sent } = fixture();
  const blocked = { ...env, LIMITER: { limit: async () => ({ success: false }) } };
  assert.equal((await worker.fetch(request(feedback), blocked)).status, 429);
  const fail = async () => { throw new Error(feedback.email); };
  for (const bindings of [
    { EMAIL: env.EMAIL }, { LIMITER: env.LIMITER }, { ...env, LIMITER: { limit: fail } },
    { ...env, EMAIL: { send: fail } }, { ...env, EMAIL: { send: async () => ({}) } }
  ]) {
    const response = await worker.fetch(request(feedback), bindings);
    assert.equal(response.status, 503);
    assert.equal(await response.text(), "");
  }
  assert.deepEqual(sent, []);
});
