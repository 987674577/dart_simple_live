# 1.11.11 更新说明

## 新增

- 抖音账号支持扫码登录。在「我的 - 账号管理 - 抖音」中选择「扫码登录」，使用抖音 App 扫描页面中的二维码，确认后自动读取并保存登录 Cookie，无需手动粘贴。登录入口在 Windows、macOS、Android、iOS 均可用；Linux 保留手动 Cookie 方式。
- 扫码页使用抖音创作者中心的官方登录页，二维码由抖音 passport 下发；App 只负责检测登录 Cookie 并保存，不在本地重建签名或轮询协议。

## 说明

- 扫码成功后会自动访问创作者中心与抖音主站激活会话，检测到 sessionid / sessionid_ss 后保存并返回；只有 sid_guard / sid_tt 等中间态 Cookie 时会先激活会话，最多重试 3 次。
- 进入扫码页时会清理 WebView 中旧的抖音域 Cookie，避免复用上一次登录账号或保存过期 sessionid。
- 已登录状态下不会重复保存；可点右上角「刷新二维码」重新取码，或点「保存」手动触发一次 Cookie 读取。
- 抖音搜索仍需要完整登录 Cookie；扫码登录会保存完整 Cookie，替代此前仅保存 ttwid 的方式。Web 登录在未检测到 sessionid 时会提示并拒绝保存不完整 Cookie。

## 构建

- 版本号：1.11.11+11111。
- Flutter 3.47.1 / Dart 3.13.1。
- 本地构建：`scripts/build_local.sh windows`、`scripts/build_local.sh android`。
