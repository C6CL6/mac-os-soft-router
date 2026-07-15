# 本地测试支付环境操作指南

## 作用

这个环境验证以下自动流程：

`App 选择套餐 -> 浏览器模拟付款 -> 本地服务签发 -> App 自动激活`

它只监听本机 `127.0.0.1:8787`，不会连接真实支付平台，也不会产生真实扣款。

## 首次初始化

进入项目：

```bash
cd /Volumes/长城/codex练习/mac-os-soft-router-paid
```

初始化独立测试签名密钥：

```bash
./script/setup_test_payment_key.sh
```

脚本只允许成功一次。测试私钥保存在独立 Keychain service；加密备份和恢复码位于被 Git 忽略的：

```text
.local-test-payment/test-license-private.backup
.local-test-payment/test-license-recovery.txt
```

模拟服务运行时从这两份权限为 `0600` 的测试文件恢复密钥到内存，不会读取生产签发私钥。

## 启动

打开一个 Terminal 窗口并保持运行：

```bash
cd /Volumes/长城/codex练习/mac-os-soft-router-paid
./script/run_test_payment_server.sh
```

看到以下信息表示服务已就绪：

```text
测试支付服务已启动：http://127.0.0.1:8787
```

另开一个 Terminal 窗口运行：

```bash
cd /Volumes/长城/codex练习/mac-os-soft-router-paid
./script/build_and_run_test_payment.sh
```

测试 App 位于：

```text
dist/test-payment/Mac OS软路由-测试支付.app
```

## 成功流程

1. 在 App 左侧打开“授权”。
2. 在“本地测试购买”选择套餐。
3. 点击“打开测试收银台”。
4. 在浏览器确认套餐、测试金额和机器码尾号。
5. 点击“模拟付款成功”。
6. 返回 App，等待不超过 10 秒。
7. 确认显示“付款已确认，测试授权已自动激活”和新的到期日。

不需要复制授权申请码，也不需要复制授权码。

## 失败、取消和恢复

- **模拟付款失败**：App 显示失败原因，不生成授权，可重新下单。
- **取消订单**：App 显示订单已取消，不生成授权。
- **浏览器被关闭**：在 App 点击“重新打开”。
- **停止等待**：只停止 App 轮询，不改变服务器订单。
- **App 重启**：重新进入授权页后，App 继续查询保存的待处理订单。
- **服务未启动**：App 明确提示先启动本地测试支付服务。
- **等待超过 10 分钟**：订单变为过期，重新下单。

## 服务检查

健康检查：

```bash
curl http://127.0.0.1:8787/health
```

确认只监听 loopback：

```bash
lsof -nP -iTCP:8787 -sTCP:LISTEN
```

输出必须包含：

```text
127.0.0.1:8787 (LISTEN)
```

订单和签发账本保存在：

```text
.local-test-payment/orders.json
```

## 停止与重置

在服务 Terminal 中按 `Control-C` 停止服务。

只重置模拟订单记录：

```bash
rm -f /Volumes/长城/codex练习/mac-os-soft-router-paid/.local-test-payment/orders.json
```

不要删除测试私钥备份、测试恢复码或 `TestLicensePublicKey.swift`，否则现有测试授权将无法继续验证。

## 安全边界

- 测试版使用独立公私钥和独立授权 Keychain service。
- 正式 1.1.0 App 不接受测试授权。
- 测试 App 不覆盖正式 App 的试用或授权。
- 正式发布脚本拒绝 `TEST_PAYMENT=1` 或含 `TEST_PAYMENT` 的 `SWIFTFLAGS`。
- `.local-test-payment/` 不进入 Git。
- 当前分支不上传 GitHub，不更新 Netlify。

## 自动测试

```bash
swift test
swift test -Xswiftc -DINTERNAL_BUILD
swift test -Xswiftc -DTEST_PAYMENT
```

三种构建都必须是零失败。
