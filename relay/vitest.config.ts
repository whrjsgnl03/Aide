import { generateKeyPairSync } from "node:crypto";
import { cloudflareTest } from "@cloudflare/vitest-pool-workers";
import { defineConfig } from "vitest/config";

// 시험용 가짜 서비스 계정 — 매번 새 키를 만들어 저장소에 비밀이 남지 않게
const { privateKey } = generateKeyPairSync("rsa", { modulusLength: 2048 });
const fakeServiceAccount = JSON.stringify({
  client_email: "test@example.iam.gserviceaccount.com",
  project_id: "aide-test",
  private_key: privateKey.export({ type: "pkcs8", format: "pem" }).toString(),
});

export default defineConfig({
  plugins: [
    cloudflareTest({
      wrangler: { configPath: "./wrangler.toml" },
      miniflare: { bindings: { FCM_SERVICE_ACCOUNT: fakeServiceAccount } },
    }),
  ],
});
