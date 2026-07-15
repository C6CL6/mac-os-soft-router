# 支付宝沙箱云端自动授权 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 将本机模拟支付升级为支付宝沙箱电脑网站支付，付款经云端验签和主动查单后签发机器绑定授权，并保证整个软件系统只能收款、不能付款或自动退款。

**Architecture:** Mac App 通过 HTTPS 调用 Netlify Functions；Netlify 使用支付宝官方 Node SDK 访问沙箱的 `alipay.trade.page.pay` 和 `alipay.trade.query`，使用 Supabase PostgreSQL 保存订单和试用台账，使用与 Swift `MOSR2` 格式兼容的 P-256 签名模块签发授权。支付宝密钥、授权签发私钥和 Supabase service role key 只保存在独立沙箱 Netlify 站点的运行时环境变量中。

**Tech Stack:** Swift 5.9、SwiftUI、CryptoKit、TypeScript 5.8、Netlify Functions、支付宝官方 `alipay-sdk`、Supabase PostgreSQL、Vitest、Node.js 22。

## Global Constraints

- 系统只能收款，支付宝方法白名单仅允许 `alipay.trade.page.pay` 和 `alipay.trade.query`。
- 不实现自动退款、商家转账、自动扣款、分账、提现、代付、红包或资金发放。
- 退款只能由管理员本人登录支付宝商家后台手工处理。
- 支付宝应用私钥、软件授权签发私钥和 Supabase service role key 不得进入客户端、日志、数据库、Git 或构建产物。
- 沙箱和生产使用不同 APPID、密钥、数据库、Netlify 站点、Keychain service 和构建配置。
- 所有新 worktree、项目和生成文件均位于 `/Volumes/长城/codex练习` 下。
- 本计划只发布独立沙箱后端，不上传 GitHub，不更新正式 Netlify 网站，不接生产支付宝账户。

---

## File Map

### Mac App repo

Root: `/Volumes/长城/codex练习/mac-os-soft-router-paid`

- Modify `Sources/LicenseCore/PaymentModels.swift`: 云端订单 token 和 `paid` 状态。
- Modify `Sources/MacMiniVPNGatewayApp/Services/PaymentClient.swift`: HTTPS、订单 token、可执行错误文案。
- Create `Sources/MacMiniVPNGatewayApp/Services/PendingPaymentPersistence.swift`: Keychain 保存待处理订单凭证。
- Modify `Sources/MacMiniVPNGatewayApp/Stores/TestPaymentPurchaseStore.swift`: 泛化为沙箱购买流程并持久化 token。
- Modify `Sources/MacMiniVPNGatewayApp/Stores/LicenseStore.swift`: 注入沙箱支付客户端。
- Modify `Sources/MacMiniVPNGatewayApp/Views/LicenseView.swift`: 沙箱文案和真实支付宝跳转状态。
- Modify `Sources/MacMiniVPNGatewayApp/Services/LicenseService.swift`: 独立沙箱 Keychain service。
- Create `Sources/MacMiniVPNGatewayApp/Configuration/SandboxCloudLicensePublicKey.swift`: 云端沙箱授权验证公钥。
- Create `Sources/MacMiniVPNGatewayApp/Configuration/PaymentServiceConfiguration.swift`: 从 App bundle 读取 HTTPS 服务地址。
- Create `script/build_and_run_alipay_sandbox.sh`: 生成沙箱 App bundle 并注入服务地址。
- Modify `Tests/MacMiniVPNGatewayAppTests/PaymentClientTests.swift`: token、HTTPS 和自动激活测试。
- Create `Tests/MacMiniVPNGatewayAppTests/PendingPaymentPersistenceTests.swift`: 待处理订单 Keychain 测试。
- Modify `Tests/MacMiniVPNGatewayAppTests/PublicBuildSurfaceTests.swift`: 编译开关和私钥泄漏防线。

### Web backend worktree

Source repo: `/Volumes/长城 1/codex练习/Codex-office/atube-lab`

Worktree: `/Volumes/长城/codex练习/worktrees/atube-lab-alipay-sandbox`

- Modify `package.json`, `pnpm-lock.yaml`: 官方支付宝 SDK 和 Supabase SDK。
- Create `netlify/payment/config.ts`: 环境变量读取与沙箱一致性校验。
- Create `netlify/payment/domain.ts`: 套餐、订单、通知和返回模型。
- Create `netlify/payment/http.ts`: JSON、表单和无缓存响应。
- Create `netlify/payment/redaction.ts`: 日志脱敏。
- Create `netlify/payment/alipayGateway.ts`: 只收款支付宝包装层。
- Create `netlify/payment/licenseCodec.ts`: Swift 兼容的 `MOSRREQ1`/`MOSR2` 编解码和 P-256 签名。
- Create `netlify/payment/licenseIssuer.ts`: 试用补足、续费和到期时间计算。
- Create `netlify/payment/orderRepository.ts`: 仓储接口和 Supabase 实现。
- Create `netlify/payment/paymentService.ts`: 创建、查询、支付确认和幂等签发。
- Create `netlify/functions/vpn-payment-orders.ts`: 创建订单。
- Create `netlify/functions/vpn-payment-order.ts`: 查询订单。
- Create `netlify/functions/vpn-payment-checkout.ts`: 跳转支付宝收银台。
- Create `netlify/functions/vpn-payment-alipay-notify.ts`: 支付宝异步通知。
- Create `netlify/functions/vpn-payment-return.ts`: 用户回到本站后的无敏感信息提示页。
- Create `supabase/migrations/202607150001_vpn_payment.sql`: 表、索引、RLS 和原子认领函数。
- Create `netlify/tests/payment/*.test.ts`: 单元与函数测试。
- Create `docs/ALIPAY_SANDBOX_OPERATIONS.md`: 沙箱部署、密钥轮换和人工退款边界。

---

### Task 1: Isolate the backend worktree and install server dependencies

**Files:**
- Modify: `package.json`
- Modify: `pnpm-lock.yaml`

**Interfaces:**
- Consumes: existing `atube-lab` Netlify Functions and Vitest setup.
- Produces: isolated backend branch with `alipay-sdk` and `@supabase/supabase-js` available.

- [ ] **Step 1: Create the isolated website worktree**

Run from `/Volumes/长城 1/codex练习/Codex-office/atube-lab`:

```bash
git worktree add -b alipay-sandbox-cloud-payment \
  /Volumes/长城/codex练习/worktrees/atube-lab-alipay-sandbox main
```

Expected: the dirty main working tree remains untouched and the new worktree is on `alipay-sandbox-cloud-payment`.

- [ ] **Step 2: Install server dependencies in the worktree**

```bash
pnpm add alipay-sdk @supabase/supabase-js
```

Expected: lockfile pins resolved versions; do not install an unofficial Alipay package.

- [ ] **Step 3: Run the untouched website tests**

```bash
pnpm test
```

Expected: existing tests pass before payment code is introduced.

- [ ] **Step 4: Commit dependency isolation**

```bash
git add package.json pnpm-lock.yaml
git commit -m "build: add sandbox payment dependencies"
```

---

### Task 2: Add server-authoritative payment domain and safe configuration

**Files:**
- Create: `netlify/payment/domain.ts`
- Create: `netlify/payment/config.ts`
- Create: `netlify/payment/redaction.ts`
- Test: `netlify/tests/payment/domain.test.ts`
- Test: `netlify/tests/payment/config.test.ts`
- Test: `netlify/tests/payment/redaction.test.ts`

**Interfaces:**
- Produces: `PaymentPlan`, `PLAN_CATALOG`, `PaymentConfig`, `loadPaymentConfig()`, `redactPaymentLog()`.
- Consumes: only Node environment variables; no browser-visible Vite variables.

- [ ] **Step 1: Write failing tests for server prices and method allowlist**

```ts
expect(PLAN_CATALOG.quarter).toEqual({ name: '90 天', amountFen: 1980, durationDays: 90 })
expect(ALLOWED_ALIPAY_METHODS).toEqual(['alipay.trade.page.pay', 'alipay.trade.query'])
expect(JSON.stringify(ALLOWED_ALIPAY_METHODS)).not.toMatch(/refund|transfer|fund|agreement|settle/)
```

- [ ] **Step 2: Run the domain test and verify RED**

```bash
pnpm vitest run netlify/tests/payment/domain.test.ts
```

Expected: module-not-found failure for `netlify/payment/domain.ts`.

- [ ] **Step 3: Implement the exact catalog and types**

```ts
export type PaymentPlan = 'ten' | 'month' | 'quarter' | 'year'
export const PLAN_CATALOG = {
  ten: { name: '10 天', amountFen: 480, durationDays: 10 },
  month: { name: '30 天', amountFen: 980, durationDays: 30 },
  quarter: { name: '90 天', amountFen: 1980, durationDays: 90 },
  year: { name: '1 年', amountFen: 5980, durationDays: 365 },
} as const
export const ALLOWED_ALIPAY_METHODS = [
  'alipay.trade.page.pay',
  'alipay.trade.query',
] as const
```

- [ ] **Step 4: Write failing config and redaction tests**

Tests must prove that missing variables fail closed, a production gateway is rejected when `VPN_PAYMENT_ENV=sandbox`, and strings resembling PEM keys, `MOSR2` licenses or service-role JWTs become `[REDACTED]`.

- [ ] **Step 5: Implement fail-closed configuration**

`loadPaymentConfig(env)` returns only:

```ts
type PaymentConfig = {
  environment: 'sandbox'
  publicBaseURL: URL
  alipayAppID: string
  alipayMerchantPID: string
  alipayPrivateKey: string
  alipayPublicKey: string
  alipayGateway: 'https://openapi-sandbox.dl.alipaydev.com/gateway.do'
  licensePrivateKeyRawBase64: string
  supabaseURL: URL
  supabaseServiceRoleKey: string
}
```

Reject `http:`, non-sandbox gateways, blank values and production mode.

- [ ] **Step 6: Run focused tests and commit**

```bash
pnpm vitest run netlify/tests/payment/domain.test.ts netlify/tests/payment/config.test.ts netlify/tests/payment/redaction.test.ts
git add netlify/payment netlify/tests/payment
git commit -m "feat: add sandbox payment domain"
```

---

### Task 3: Add Supabase schema and atomic order repository

**Files:**
- Create: `supabase/migrations/202607150001_vpn_payment.sql`
- Create: `netlify/payment/orderRepository.ts`
- Test: `netlify/tests/payment/orderRepository.test.ts`

**Interfaces:**
- Produces: `PaymentOrderRepository`, `SupabasePaymentOrderRepository`, `claimPaidOrder()`, `completeLicense()`.
- Consumes: `PaymentPlan` and `PaymentConfig` from Task 2.

- [ ] **Step 1: Write failing repository contract tests**

Cover: idempotent `clientRequestID`, unique `alipayTradeNo`, hashed status/checkout tokens, one trial bonus per machine hash, and retry of a `paid` but not yet `licensed` order.

- [ ] **Step 2: Run the repository tests and verify RED**

```bash
pnpm vitest run netlify/tests/payment/orderRepository.test.ts
```

Expected: missing repository module.

- [ ] **Step 3: Add the migration**

The SQL must create:

```sql
create table public.vpn_payment_orders (
  id uuid primary key,
  client_request_id uuid not null unique,
  status_token_hash text not null,
  checkout_token_hash text not null,
  machine_code_hash text not null,
  authorization_request text not null,
  plan text not null check (plan in ('ten','month','quarter','year')),
  amount_fen integer not null check (amount_fen > 0),
  status text not null check (status in ('pending','paid','licensed','failed','cancelled','expired')),
  alipay_trade_no text unique,
  license_id uuid,
  license_key text,
  license_expires_at timestamptz,
  created_at timestamptz not null default now(),
  paid_at timestamptz,
  licensed_at timestamptz,
  expires_at timestamptz not null
);

create table public.vpn_machine_trial_ledger (
  machine_code_hash text primary key,
  trial_bonus_consumed boolean not null default false,
  latest_license_expires_at timestamptz,
  first_issued_at timestamptz,
  updated_at timestamptz not null default now()
);
```

Enable RLS on both tables and create no anon/authenticated policies. Add a `security definer` RPC that locks the order and ledger rows, records a verified trade exactly once, fixes `license_id` and `license_expires_at`, and returns the stable issuance payload for signing.

- [ ] **Step 4: Implement the repository adapter**

Hash tokens and machine codes with SHA-256 before lookup. The service-role client is created inside Netlify only. Map unique violations to idempotent success or explicit conflict; never retry by inserting a second order.

- [ ] **Step 5: Run repository tests and commit**

```bash
pnpm vitest run netlify/tests/payment/orderRepository.test.ts
git add supabase/migrations netlify/payment/orderRepository.ts netlify/tests/payment/orderRepository.test.ts
git commit -m "feat: add payment order repository"
```

---

### Task 4: Wrap the official Alipay SDK with a receive-only API

**Files:**
- Create: `netlify/payment/alipayGateway.ts`
- Test: `netlify/tests/payment/alipayGateway.test.ts`
- Test: `netlify/tests/payment/noOutgoingMoney.test.ts`

**Interfaces:**
- Produces: `AlipayReceiveOnlyGateway.createPagePayment()`, `queryTrade()`, `verifyNotification()`.
- Consumes: `PaymentConfig`, official `AlipaySdk`, `ALLOWED_ALIPAY_METHODS`.

- [ ] **Step 1: Write failing gateway tests**

The fake SDK must assert:

```ts
expect(calls[0].method).toBe('alipay.trade.page.pay')
expect(calls[0].bizContent.product_code).toBe('FAST_INSTANT_TRADE_PAY')
expect(calls[0].bizContent.total_amount).toBe('19.80')
expect(calls[1].method).toBe('alipay.trade.query')
```

Also test invalid callback signatures and missing `trade_no`, `out_trade_no`, `total_amount`, `app_id` or `seller_id`.

- [ ] **Step 2: Run tests and verify RED**

```bash
pnpm vitest run netlify/tests/payment/alipayGateway.test.ts netlify/tests/payment/noOutgoingMoney.test.ts
```

- [ ] **Step 3: Implement the receive-only wrapper**

Instantiate the official SDK with sandbox `gateway`, `signType: 'RSA2'`, `keyType: 'PKCS8'`, application private key and Alipay public key. Expose only these methods:

```ts
interface AlipayReceiveOnlyGateway {
  createPagePayment(input: {
    orderID: string
    subject: string
    amountFen: number
    notifyURL: URL
    returnURL: URL
  }): string
  queryTrade(orderID: string): Promise<VerifiedAlipayTrade>
  verifyNotification(fields: URLSearchParams): VerifiedAlipayNotification
}
```

Do not expose the raw SDK object. Do not add generic `execute(method)` or dynamic method strings.

- [ ] **Step 4: Add static source scanning**

`noOutgoingMoney.test.ts` scans `netlify/payment` and `netlify/functions` and fails on:

```text
alipay.trade.refund
alipay.fund
alipay.trade.royalty
alipay.user.agreement
transfer
payout
withdraw
```

Allow the words only inside the scanner's own denylist file.

- [ ] **Step 5: Run focused tests and commit**

```bash
pnpm vitest run netlify/tests/payment/alipayGateway.test.ts netlify/tests/payment/noOutgoingMoney.test.ts
git add netlify/payment/alipayGateway.ts netlify/tests/payment
git commit -m "feat: add receive-only alipay gateway"
```

---

### Task 5: Port the machine-bound license issuer to TypeScript

**Files:**
- Create: `netlify/payment/licenseCodec.ts`
- Create: `netlify/payment/licenseIssuer.ts`
- Create: `netlify/tests/payment/fixtures/license-interop.json`
- Test: `netlify/tests/payment/licenseCodec.test.ts`
- Test: `netlify/tests/payment/licenseIssuer.test.ts`
- Modify: `Tests/LicenseCoreTests/LicenseCodecTests.swift`

**Interfaces:**
- Produces: `decodeAuthorizationRequest()`, `signMOSR2()`, `issueLicense()`.
- Consumes: raw 32-byte P-256 private key from configuration and repository ledger state.

- [ ] **Step 1: Add a non-production cross-language fixture and failing tests**

The fixture contains only a fixed test P-256 key, its x9.63 public key, one `MOSRREQ1` request and one valid `MOSR2` license. TypeScript verifies the request and signature; Swift verifies the same `MOSR2` fixture with CryptoKit.

- [ ] **Step 2: Verify both sides fail before implementation**

```bash
pnpm vitest run netlify/tests/payment/licenseCodec.test.ts
swift test --filter LicenseCodecTests
```

Expected: TypeScript module missing and Swift fixture test missing/unsupported until the fixture loader is added.

- [ ] **Step 3: Implement exact Swift-compatible encoding**

Requirements:

- `MOSRREQ1.{base64url(JSON)}` decoding.
- Sorted JSON keys matching Swift `.sortedKeys`.
- `MOSR2.{base64url(payload)}.{base64url(DER ECDSA signature)}`.
- P-256 ECDSA with SHA-256 and DER signature output.
- Machine code validation identical to `MOSR-MAC-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX`.

Derive the public point from the raw private scalar using Node `createECDH('prime256v1')`, create a JWK key object, and sign with `crypto.sign('sha256', payload, key)`.

- [ ] **Step 4: Implement issuance rules**

Match Swift behavior exactly: UTC natural days, add only unused portion of the one-time 15-day trial, renew active licenses from current expiry, and set expiry to 23:59:59 UTC of the final day.

- [ ] **Step 5: Run TypeScript and Swift interoperability tests**

```bash
pnpm vitest run netlify/tests/payment/licenseCodec.test.ts netlify/tests/payment/licenseIssuer.test.ts
swift test --filter LicenseCodecTests
```

- [ ] **Step 6: Commit both repository changes separately**

Web worktree:

```bash
git add netlify/payment/licenseCodec.ts netlify/payment/licenseIssuer.ts netlify/tests/payment
git commit -m "feat: add cloud license issuer"
```

Mac repo:

```bash
git add Tests/LicenseCoreTests/LicenseCodecTests.swift
git commit -m "test: verify cloud license compatibility"
```

---

### Task 6: Implement order creation, status and checkout functions

**Files:**
- Create: `netlify/payment/http.ts`
- Create: `netlify/payment/paymentService.ts`
- Create: `netlify/functions/vpn-payment-orders.ts`
- Create: `netlify/functions/vpn-payment-order.ts`
- Create: `netlify/functions/vpn-payment-checkout.ts`
- Create: `netlify/functions/vpn-payment-return.ts`
- Test: `netlify/tests/payment/orderFunctions.test.ts`

**Interfaces:**
- Produces: the create/status/checkout HTTP contract consumed by Mac App.
- Consumes: `PaymentOrderRepository`, `AlipayReceiveOnlyGateway`, `PLAN_CATALOG`.

- [ ] **Step 1: Write failing function tests**

Test:

- client body cannot submit `amount` or override server price;
- duplicate `clientRequestID` returns the original order;
- create response includes separate `statusToken` and tokenized `checkoutURL`;
- status requires `Authorization: Bearer {statusToken}`;
- checkout requires a separate checkout token and redirects only pending orders;
- expired orders cannot open the checkout;
- responses use `Cache-Control: no-store` and never include authorization requests.

- [ ] **Step 2: Run and verify RED**

```bash
pnpm vitest run netlify/tests/payment/orderFunctions.test.ts
```

- [ ] **Step 3: Implement thin Netlify handlers**

Routes:

```text
POST /api/v1/vpn-payment/orders
GET  /api/v1/vpn-payment/orders/:id
GET  /api/v1/vpn-payment/checkout/:id
GET  /api/v1/vpn-payment/return
```

Generate 32-byte random status and checkout tokens, store SHA-256 hashes, return the raw tokens only once, and set order expiry to 30 minutes.

- [ ] **Step 4: Run tests and commit**

```bash
pnpm vitest run netlify/tests/payment/orderFunctions.test.ts
git add netlify/payment/http.ts netlify/payment/paymentService.ts netlify/functions netlify/tests/payment/orderFunctions.test.ts
git commit -m "feat: add sandbox payment order api"
```

---

### Task 7: Verify callbacks, query Alipay and issue licenses idempotently

**Files:**
- Create: `netlify/functions/vpn-payment-alipay-notify.ts`
- Test: `netlify/tests/payment/alipayNotify.test.ts`
- Modify: `netlify/payment/paymentService.ts`

**Interfaces:**
- Produces: callback handler that returns plain `success` only after durable processing.
- Consumes: notification verifier, active query, atomic repository claim, cloud license issuer.

- [ ] **Step 1: Write the complete callback failure matrix**

Tests must independently reject: bad RSA2 signature, wrong APPID, wrong seller PID, missing order, wrong amount, non-success trade status, mismatched active-query result and reused Alipay trade number.

Also prove:

- duplicate valid callbacks return `success` without a second license;
- a crash after `paid` can retry signing the same stored license payload;
- database failure returns `failure`, never `success`;
- logs contain only order IDs and redacted error categories.

- [ ] **Step 2: Run and verify RED**

```bash
pnpm vitest run netlify/tests/payment/alipayNotify.test.ts
```

- [ ] **Step 3: Implement the callback sequence**

Exact order:

1. Parse `application/x-www-form-urlencoded`.
2. Verify RSA2 signature.
3. Validate `app_id`, `seller_id`, `out_trade_no`, `total_amount` and success status.
4. Call `alipay.trade.query`.
5. Compare query result with notification and stored order.
6. Atomically claim the trade and freeze license payload fields.
7. Sign `MOSR2` and persist it.
8. Return `text/plain; charset=utf-8` body `success`.

- [ ] **Step 4: Run all backend tests and commit**

```bash
pnpm test
git add netlify/functions/vpn-payment-alipay-notify.ts netlify/payment/paymentService.ts netlify/tests/payment/alipayNotify.test.ts
git commit -m "feat: issue licenses from verified alipay payments"
```

---

### Task 8: Harden the Mac payment protocol and persistence

**Files:**
- Modify: `Sources/LicenseCore/PaymentModels.swift`
- Modify: `Sources/MacMiniVPNGatewayApp/Services/PaymentClient.swift`
- Create: `Sources/MacMiniVPNGatewayApp/Services/PendingPaymentPersistence.swift`
- Modify: `Sources/MacMiniVPNGatewayApp/Stores/TestPaymentPurchaseStore.swift`
- Test: `Tests/MacMiniVPNGatewayAppTests/PaymentClientTests.swift`
- Test: `Tests/MacMiniVPNGatewayAppTests/PendingPaymentPersistenceTests.swift`

**Interfaces:**
- Produces: `CreatePaymentOrderResponse.statusToken`, token-authenticated `fetchStatus`, Keychain pending-order state.
- Consumes: the Task 6 API.

- [ ] **Step 1: Write failing Swift tests**

Assert that status requests carry `Authorization: Bearer token`, non-HTTPS production-like URLs are rejected, `.paid` continues polling without activation, `.licensed` activates exactly once, and pending credentials round-trip through an isolated test Keychain service.

- [ ] **Step 2: Run and verify RED**

```bash
swift test --filter 'PaymentClientTests|PendingPaymentPersistenceTests'
```

- [ ] **Step 3: Modify the shared models**

Add `.paid` to `PaymentOrderStatus`, `statusToken` to `CreatePaymentOrderResponse`, and require `fetchStatus(orderID:statusToken:)`.

- [ ] **Step 4: Implement secure pending-order persistence**

Persist `orderID`, `statusToken` and checkout URL in Keychain service `com.a-tube.mac-mini-vpn-gateway.payment.alipay-sandbox`; do not use UserDefaults for the bearer token.

- [ ] **Step 5: Generalize user-facing messages**

Replace localhost-only errors with actionable cloud messages. Keep the local test build behavior under `TEST_PAYMENT`; add separate behavior under `ALIPAY_SANDBOX_PAYMENT`.

- [ ] **Step 6: Run focused and full Swift tests, then commit**

```bash
swift test --filter 'PaymentClientTests|PendingPaymentPersistenceTests'
swift test
git add Sources/LicenseCore Sources/MacMiniVPNGatewayApp/Services Sources/MacMiniVPNGatewayApp/Stores Tests/MacMiniVPNGatewayAppTests
git commit -m "feat: support tokenized cloud payment orders"
```

---

### Task 9: Add the isolated Alipay sandbox App build

**Files:**
- Create: `Sources/MacMiniVPNGatewayApp/Configuration/SandboxCloudLicensePublicKey.swift`
- Create: `Sources/MacMiniVPNGatewayApp/Configuration/PaymentServiceConfiguration.swift`
- Modify: `Sources/MacMiniVPNGatewayApp/Services/LicenseService.swift`
- Modify: `Sources/MacMiniVPNGatewayApp/Stores/LicenseStore.swift`
- Modify: `Sources/MacMiniVPNGatewayApp/Views/LicenseView.swift`
- Create: `script/build_and_run_alipay_sandbox.sh`
- Modify: `Tests/MacMiniVPNGatewayAppTests/PublicBuildSurfaceTests.swift`

**Interfaces:**
- Produces: `Mac OS软路由-支付宝沙箱.app` with isolated license state and HTTPS endpoint.
- Consumes: cloud sandbox public key and Task 8 client.

- [ ] **Step 1: Write failing public-surface tests**

Tests must prove:

- `ALIPAY_SANDBOX_PAYMENT` is separate from `TEST_PAYMENT` and `INTERNAL_BUILD`;
- sandbox UI says `支付宝沙箱` and `不会产生真实扣款`;
- the build does not expose administrator billing override;
- no source or built App contains `ALIPAY_SANDBOX_APP_PRIVATE_KEY`, `SUPABASE_SERVICE_ROLE_KEY` or the license private key.

- [ ] **Step 2: Run and verify RED**

```bash
swift test --filter PublicBuildSurfaceTests
```

- [ ] **Step 3: Add sandbox public-key and Keychain isolation**

The cloud license public key is generated from a dedicated sandbox signing key. Use license Keychain service `com.a-tube.mac-mini-vpn-gateway.license.alipay-sandbox`; do not reuse local-test or production state.

- [ ] **Step 4: Implement bundle configuration**

`PaymentServiceConfiguration` reads `VPNPaymentServiceBaseURL` from `Info.plist`, requires HTTPS, and fails with a Chinese configuration error if absent or invalid.

- [ ] **Step 5: Add the build script**

`script/build_and_run_alipay_sandbox.sh` must:

1. require `PAYMENT_SERVICE_BASE_URL=https://...`;
2. compile with `-DALIPAY_SANDBOX_PAYMENT`;
3. create `dist/alipay-sandbox/Mac OS软路由-支付宝沙箱.app`;
4. write the public URL into `Info.plist`;
5. ad-hoc sign and launch the App;
6. scan the bundle for forbidden private-key markers.

- [ ] **Step 6: Run three build configurations**

```bash
swift test
swift test -Xswiftc -DTEST_PAYMENT
swift test -Xswiftc -DALIPAY_SANDBOX_PAYMENT
```

Expected: all configurations pass and keep separate Keychain state.

- [ ] **Step 7: Commit**

```bash
git add Sources/MacMiniVPNGatewayApp script/build_and_run_alipay_sandbox.sh Tests/MacMiniVPNGatewayAppTests
git commit -m "feat: add alipay sandbox app build"
```

---

### Task 10: Provision isolated Supabase and Netlify sandbox services

**Files:**
- Modify: none containing secrets.
- Create locally outside Git: `/Volumes/长城/codex练习/mac-os-soft-router-secrets/alipay-sandbox-recovery.md`

**Interfaces:**
- Produces: dedicated Supabase project, dedicated Netlify sandbox site, runtime secrets and stable HTTPS base URL.
- Consumes: migration and Functions from previous tasks.

- [ ] **Step 1: Create a dedicated Supabase sandbox project**

Use a project named `atube-soft-router-sandbox`. Before the final browser action that creates the project, request user confirmation. Save recovery information only in the external secret directory with permissions `0700` for the directory and `0600` for the file.

- [ ] **Step 2: Apply the migration and verify RLS**

Use the Supabase SQL editor or CLI to apply only `202607150001_vpn_payment.sql`. Verify anon access to both tables is denied and service-role access succeeds.

- [ ] **Step 3: Create a separate Netlify sandbox site**

Create the dedicated site with the exact requested name `atube-soft-router-sandbox-a-tube`. If Netlify reports that exact name is unavailable, stop and obtain a new name from the user instead of silently choosing one. Do not link or deploy to the production `atube-lab` site. Request confirmation immediately before site creation/deployment.

- [ ] **Step 4: Generate the dedicated cloud license key locally**

Generate a new P-256 signing key under `/Volumes/长城/codex练习/mac-os-soft-router-secrets`, derive its public x9.63 key for the App, and create an encrypted backup plus recovery code. Never print the private key or recovery code in terminal logs.

- [ ] **Step 5: Transfer secrets to Netlify only after action-time confirmation**

Set the exact environment variables listed in the design. This transmits the Alipay sandbox application private key, license signing private key and Supabase service role key to the dedicated Netlify sandbox site, so request explicit confirmation immediately before entering them.

- [ ] **Step 6: Deploy the sandbox backend**

Run a draft deploy first, inspect Functions logs without printing secrets, then promote the same verified deploy to the isolated sandbox site. Do not deploy the website's production frontend changes.

- [ ] **Step 7: Verify health and security**

Create one unpaid order and verify database insertion, HTTPS, no-store headers, token-protected status, and absence of secrets in response bodies and logs.

---

### Task 11: Run the real Alipay sandbox end-to-end test

**Files:**
- Create: `docs/ALIPAY_SANDBOX_OPERATIONS.md` in the web worktree.
- Modify: `README.md` in the Mac repo with sandbox test commands only.

**Interfaces:**
- Produces: verified sandbox payment-to-license flow and operator runbook.
- Consumes: deployed sandbox backend and sandbox App build.

- [ ] **Step 1: Build and open the sandbox App**

```bash
PAYMENT_SERVICE_BASE_URL="$VPN_PAYMENT_PUBLIC_BASE_URL" \
  ./script/build_and_run_alipay_sandbox.sh
```

- [ ] **Step 2: Complete one 90-day sandbox payment**

Use only the buyer account shown inside支付宝开放平台的“沙箱账号”页面. Do not use the user's real Alipay account, bank card or real payment password.

- [ ] **Step 3: Verify the complete path**

Confirm:

- order is server-priced at 19.8 sandbox yuan;
- callback signature and active query pass;
- order transitions `pending -> paid -> licensed`;
- App automatically activates a machine-bound license;
- remaining one-time trial days are added exactly once;
- a duplicate callback does not extend the license again.

- [ ] **Step 4: Run negative security cases**

Replay callback, alter amount, use wrong token, close checkout, query an expired order, and submit an invalid authorization request. None may issue a license.

- [ ] **Step 5: Scan repositories and build artifacts**

```bash
rg -n --hidden -g '!node_modules/**' -g '!.git/**' \
  'BEGIN (RSA )?PRIVATE KEY|SUPABASE_SERVICE_ROLE_KEY=|MOSR2\.' .
```

Expected: only test fixtures, denylist tests and documentation variable names; no real values.

```bash
strings 'dist/alipay-sandbox/Mac OS软路由-支付宝沙箱.app/Contents/MacOS/MacMiniVPNGatewayApp' \
  | rg 'PRIVATE KEY|service_role|alipay.trade.refund|alipay.fund'
```

Expected: no matches.

- [ ] **Step 6: Run final suites**

Web worktree:

```bash
pnpm test
pnpm run build
```

Mac repo:

```bash
swift test
swift test -Xswiftc -DTEST_PAYMENT
swift test -Xswiftc -DALIPAY_SANDBOX_PAYMENT
```

- [ ] **Step 7: Write the runbook and commit locally**

Document service URLs, environment variable names without values, sandbox test procedure, key rotation, incident response, manual refund-only policy and rollback. Commit both repos locally; do not push.

---

## Execution Checkpoints

1. After Tasks 1-5: review cryptography, receive-only API surface and database atomicity.
2. After Tasks 6-9: review HTTP contract and Mac App isolation before any cloud credentials are transmitted.
3. Before Task 10 secret entry: request action-time confirmation naming the exact secrets and the dedicated Netlify destination.
4. Before the first sandbox payment: verify the browser is on `open.alipay.com` sandbox and uses only the sandbox buyer account.
5. After Task 11: stop with local commits and sandbox deployment; wait for explicit approval before GitHub, production Netlify or real Alipay work.
