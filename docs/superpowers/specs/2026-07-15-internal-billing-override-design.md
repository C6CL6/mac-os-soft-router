# 内部收费开关隔离设计

## 目标

在保留 `offsite-paid-edition` 公开版分支不变的前提下，从当前工作区建立
`paid-release-hardened` 分支。正式发布构建始终启用收费限制，不向用户展示
“管理员控制”或“启用收费限制”；只有带 `INTERNAL_BUILD` 编译标记的内部构建
可以关闭收费限制。

## 构建边界

- 默认 `swift build`、`swift build -c release` 和 `script/release.sh` 都属于正式构建。
- 内部构建必须显式传入 `-Xswiftc -DINTERNAL_BUILD`。
- 正式构建不读取旧版 `license.billingGateEnabled=false`，而是始终把收费限制视为开启。
- 内部构建保留原有 UserDefaults 开关，便于测试、演示和本机手动放行。

## 代码结构

- 新增 `BuildConfiguration`，集中暴露只读的 `allowsBillingOverride`。
- `LicenseService` 根据 `BuildConfiguration.allowsBillingOverride` 决定是否允许读写收费开关。
- `LicenseView` 和 `SettingsView` 仅在内部构建中编译管理员收费控件。
- 正式构建即使残留旧版偏好设置，也不能关闭收费限制。

## 测试

- 正式构建测试：写入旧版关闭值后，状态仍为收费开启，过期试用仍阻止网关控制。
- 正式构建源码检查：用户可见视图中没有无条件展示收费开关。
- 内部构建测试：使用 `swift test -Xswiftc -DINTERNAL_BUILD`，确认管理员仍可关闭收费限制。
- 完整执行默认与内部两套测试，并分别完成默认与内部 SwiftPM 构建。

## 已知边界

该设计防止普通用户通过界面或修改 UserDefaults 关闭收费限制，但不能阻止拥有管理员或
root 权限的用户修改二进制、重新编译公开源码，或绕过 App 直接调用底层网关脚本。
纯本地 macOS 软件无法提供绝对不可破解的收费控制。
