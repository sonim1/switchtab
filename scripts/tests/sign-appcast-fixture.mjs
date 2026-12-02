import { generateKeyPairSync, sign } from "node:crypto";
import { appendFileSync, readFileSync, writeFileSync } from "node:fs";

const [keyPath, feedPath] = process.argv.slice(2);
if (feedPath) {
    const content = readFileSync(feedPath);
    const signature = sign(null, content, readFileSync(keyPath)).toString("base64");
    appendFileSync(feedPath, `<!-- sparkle-signatures:\nedSignature: ${signature}\nlength: ${content.length}\n-->\n`);
} else {
    const { privateKey, publicKey } = generateKeyPairSync("ed25519");
    writeFileSync(keyPath, privateKey.export({ format: "pem", type: "pkcs8" }), { mode: 0o600 });
    console.log(Buffer.from(publicKey.export({ format: "jwk" }).x, "base64url").toString("base64"));
}
