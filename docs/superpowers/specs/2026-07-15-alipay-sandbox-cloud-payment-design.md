# 支付宝沙箱云端自动授权设计

## 目标

把现有仅限本机的测试支付流程升级为可联网联调的支付宝沙箱版本：Mac App 通过 HTTPS 创建订单，用户在支付宝沙箱完成电脑网站支付，云端验证交易后签发机器绑定授权，App 轮询并自动激活。

本阶段只处理支付宝沙箱资金，不接入生产支付宝账户，不上传 GitHub，不更新正式 Netlify 网站。

## 不可变安全约束

1. 系统只能收款，不能付款。
2. 支付宝接口白名单仅允许 `alipay.trade.page.pay` 和 `alipay.trade.query`。
3. 不实现自动退款、商家转账、自动扣款、分账、提现、代付、红包或资金发放。
4. 退款只能由管理员本人登录支付宝商家后台手工处理。
5. 支付宝应用私钥、软件授权签发私钥和 Supabase 服务密钥只存在于 Netlify Functions 的运行时环境变量中。
6. 私钥不得进入 Mac App、网页前端、Supabase 表、日志、Git 仓库、构建产物或聊天记录。
7. 沙箱和生产环境使用不同的 APPID、密钥、数据库数据和构建配置。

## 架构

```text
Mac App
  | POST /api/v1/vpn-payment/orders
  v
Netlify Functions
  |-- Supabase PostgreSQL: 订单、交易、试用台账、授权结果
  |-- 支付宝沙箱: 电脑网站支付和交易查询
  |-- License issuer: 机器绑定授权签发
  v
支付宝沙箱收银台
  | 异步通知
  v
Netlify Functions 验签、主动查单、幂等签发
  | GET /api/v1/vpn-payment/orders/:id
  v
Mac App 自动激活
```

## 仓库边界

### Mac App

仓库：`/Volumes/长城/codex练习/mac-os-soft-router-paid`

分支：`alipay-sandbox-cloud-payment`

职责：

- 使用可配置的 HTTPS 支付服务地址。
- 创建订单并打开返回的收银台地址。
- 轮询订单状态并自动激活云端签发的 `MOSR2` 授权。
- 保留“高级支持”中的手工授权兜底。
- 沙箱构建使用独立 Keychain service，不覆盖正式授权状态。

### 云端支付服务

网站仓库：`/Volumes/长城 1/codex练习/Codex-office/atube-lab`

实施时使用独立 worktree 和分支，避免覆盖该仓库当前未提交的网页改动。

职责：

- Netlify Functions 提供创建订单、收银台跳转、订单查询和支付宝异步通知接口。
- Supabase PostgreSQL 保存交易状态及授权台账。
- 服务端维护套餐价格，拒绝客户端提交金额。
- 支付宝签名、验签和交易查询全部在服务端完成。

## API 设计

### `POST /api/v1/vpn-payment/orders`

输入：

- `authorizationRequest`：机器绑定授权申请。
- `plan`：`ten`、`month`、`quarter` 或 `year`。
- `appVersion`：客户端版本。
- `clientRequestID`：客户端幂等键。

处理：

1. 解析并校验授权申请。
2. 从服务端套餐表读取名称、天数和金额。
3. 以 `clientRequestID` 幂等创建订单。
4. 生成支付宝 `alipay.trade.page.pay` 沙箱请求。
5. 返回订单号和本站收银台跳转地址。

客户端不能提交或覆盖价格。

### `GET /api/v1/vpn-payment/orders/:id`

返回订单状态：`pending`、`paid`、`licensed`、`failed`、`cancelled` 或 `expired`。

只有状态为 `licensed` 时返回机器绑定授权码。接口必须验证订单查询凭证，不能仅凭可枚举订单号读取授权。

### `GET /api/v1/vpn-payment/checkout/:id`

读取未过期订单并重定向到已签名的支付宝沙箱电脑网站支付地址。该接口不能改变价格、套餐或机器码。

### `POST /api/v1/vpn-payment/alipay-notify`

处理支付宝异步通知：

1. 使用支付宝公钥进行 RSA2 验签。
2. 核对通知 APPID、商户 PID、订单号、金额和交易状态。
3. 调用 `alipay.trade.query` 主动查询订单。
4. 比较主动查询和异步通知结果。
5. 使用数据库唯一约束保证同一支付宝交易号只处理一次。
6. 签发授权并持久化后才返回支付宝要求的成功响应。
7. 任一校验失败时不得签发授权，日志不得记录密钥或完整授权申请。

## 数据模型

### `vpn_payment_orders`

- `id`：服务端订单 UUID，主键。
- `public_token_hash`：订单查询凭证摘要。
- `client_request_id`：客户端幂等键，唯一。
- `machine_code_hash`：机器码摘要。
- `authorization_request`：签发所需申请数据，加密或受服务端访问策略保护。
- `plan`：套餐代码。
- `amount_fen`：服务端确定的人民币分值。
- `status`：订单状态。
- `alipay_trade_no`：支付宝交易号，唯一且可空。
- `license_key`：签发结果，受服务端访问策略保护。
- `license_expires_at`：授权到期时间。
- `created_at`、`paid_at`、`licensed_at`、`expires_at`：审计时间。

### `vpn_machine_trial_ledger`

- `machine_code_hash`：主键。
- `trial_days_consumed`：已经使用的试用天数。
- `trial_bonus_consumed`：是否已经发放过剩余试用期。
- `current_license_expires_at`：当前授权到期时间。
- `updated_at`：更新时间。

数据库操作使用服务端角色，前端和 Mac App 不直接访问 Supabase。

## 套餐

| 套餐 | 金额 | 购买时长 |
|---|---:|---:|
| 10 天 | 4.8 元 | 10 天 |
| 30 天 | 9.8 元 | 30 天 |
| 90 天 | 19.8 元 | 90 天 |
| 1 年 | 59.8 元 | 365 天 |

首次购买时，只补足该机器尚未使用的 15 天试用期；已经使用多少天就扣除多少天。每台机器只享受一次试用，续费不重复增加试用期。

## 密钥与配置

Netlify 沙箱部署使用以下运行时环境变量，变量值不得写入仓库：

- `VPN_PAYMENT_ENV=sandbox`
- `ALIPAY_SANDBOX_APP_ID`
- `ALIPAY_SANDBOX_MERCHANT_PID`
- `ALIPAY_SANDBOX_APP_PRIVATE_KEY`
- `ALIPAY_SANDBOX_PUBLIC_KEY`
- `ALIPAY_SANDBOX_GATEWAY`
- `VPN_LICENSE_SIGNING_PRIVATE_KEY`
- `SUPABASE_URL`
- `SUPABASE_SERVICE_ROLE_KEY`
- `VPN_PAYMENT_PUBLIC_BASE_URL`

支付模块启动时必须拒绝缺失配置，并验证 `VPN_PAYMENT_ENV` 与支付宝网关属于同一环境。

## 错误处理

- 支付宝不可用：订单保持 `pending`，App 显示可重试信息。
- 用户关闭收银台：不签发授权，订单到期后标记 `expired`。
- 重复回调：返回成功但不重复签发。
- 金额或商户不匹配：记录安全事件摘要并拒绝签发。
- 主动查单失败：不信任单独的回调，稍后重试。
- 授权签发失败：订单保留 `paid`，允许服务端重试，不要求用户再次付款。
- 数据库失败：不得向支付宝确认处理成功。

## 测试策略

### 单元测试

- 套餐价格只能来自服务端。
- API 白名单拒绝非收款和查单方法。
- 回调验签、APPID、PID、金额和订单状态逐项失败测试。
- 重复回调和重复客户端请求保持幂等。
- 每台机器只补一次剩余试用期。
- 日志脱敏，不包含密钥和完整授权码。

### 集成测试

- 本地 Netlify Functions 连接独立 Supabase 测试项目。
- 支付宝沙箱创建订单、打开收银台、付款、回调、主动查单、签发授权。
- Mac App 从 HTTPS 服务轮询并自动激活。
- 取消、超时、金额篡改、伪造回调和重复付款均不能错误签发。

### 安全验收

- 仓库扫描不含支付宝私钥、授权签发私钥或 Supabase service role key。
- 云端代码不包含退款、转账、扣款、分账、提现、代付和资金发放 API。
- Mac App 二进制不包含任何服务端私钥。
- 沙箱测试不会访问生产支付宝网关。

## 完成标准

1. 支付宝沙箱付款后，Mac App 自动获得并激活正确期限的机器绑定授权。
2. 同一交易和同一回调不能重复签发。
3. 金额、商户、APPID、签名或主动查单任一不一致时均拒绝签发。
4. 系统不存在任何自动付款或自动退款能力。
5. 所有密钥仅存在于受控环境变量中，Git 和发布包扫描为零泄露。
6. 完整测试通过后仅提供本地和沙箱验收，不自动发布正式网站或生产支付版本。
