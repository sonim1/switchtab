import { createPublicKey, verify } from "node:crypto";
import { readFileSync } from "node:fs";

function fail(message) {
    console.error(message);
    process.exit(66);
}

const key = process.env.SPARKLE_PUBLIC_ED_KEY ?? "";
if (!/^[A-Za-z0-9+/]{43}=$/.test(key)) {
    fail("SPARKLE_PUBLIC_ED_KEY must be a base64 Ed25519 public key");
}
const publicKey = createPublicKey({
    key: { kty: "OKP", crv: "Ed25519", x: Buffer.from(key, "base64").toString("base64url") },
    format: "jwk",
});
const feed = readFileSync(process.argv[2]);
// Sparkle signs the original XML bytes before its trailing signature comment.
const offset = feed.lastIndexOf("<!-- sparkle-signatures:\n");
if (offset < 0) fail("Missing Sparkle feed signature");
const footer = feed.subarray(offset).toString("utf8");
const signature = /^<!-- sparkle-signatures:\nedSignature: ([A-Za-z0-9+/]{86}==)\nlength: (\d+)\n-->\n?$/.exec(footer);
if (!signature || signature[0] !== footer || signature[2] !== String(offset)) {
    fail("Invalid Sparkle feed signature block or length");
}
if (!verify(null, feed.subarray(0, offset), publicKey, Buffer.from(signature[1], "base64"))) {
    fail("Invalid Sparkle feed signature");
}
