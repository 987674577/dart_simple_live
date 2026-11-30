# 1.11.12 更新说明

## 新增

- 抖音支持扫码登录：应用内只显示一个二维码，使用抖音 App 扫码并在手机上确认后，自动保存登录 Cookie。
- 账号管理页的抖音一栏显示当前登录昵称；App 启动时和运行期间每 10 分钟检查一次登录状态，失效时自动清除并提示重新登录。
- 抖音登录成功后先展示成功页和昵称，再返回账号管理，避免在 WebView 仍处于活跃状态时直接退出。

## 修复

- 修复抖音登录成功后退出扫码页时 Windows 客户端偶发闪退的问题：先把 WebView 从 widget 树中移除，再关闭路由。
- 修复账号管理页在已登录抖音后，抖音入口消失且页面下方出现大块灰色空白的问题。
- 修复退出抖音登录后再次进入扫码登录时，WebView 一直停在「正在准备扫码登录…」、不显示二维码的问题。原因是 Windows WebView2 的 `deleteCookies` 在某个 URL 没有 Cookie 时不会回调，清理流程永久挂起；改为按 URL 读取 Cookie 后逐条删除，并给清理流程加 5 秒超时，超时也继续加载登录页。

## 原因

- 抖音列表项放在 `Obx` 中，但只在未登录分支读取 `hasCookie.value`；当本地已保存带 sessionid 的完整 Cookie 时，条件短路导致本次构建没有读取任何可观察变量。GetX 因此抛出 "improper use of a GetX has been detected"，Release 模式用灰色 ErrorWidget 占位，表现为抖音行消失、下方灰色。
- 现在每次构建都会读取 `hasCookie.value` 与 `isLogin.value`，再显示「已登录 / 仅 ttwid / 未登录」，抖音入口在三种状态下都能正常显示和更新。

## 说明

- 抖音登录状态改为 `RxBool isLogin`，`setCookie` / `clearCookie` 会同步刷新；扫码登录返回账号页后，状态会立即更新，不需要重新进入页面。

## 搜索

- 修复抖音直播搜索不可用：搜索请求不再强制附加 `a_bogus`（签名请求会触发 `verify_check`，返回空列表），改为携带登录 Cookie 的未签名请求；兼容 `rawdata` 为 JSON 字符串或对象、缺失 `lives`/`cover` 等返回结构，避免解析异常。
- 修复快手直播搜索不可用：`liveStream` 接口返回 `result=10` 时，改用 `overview` 的 `liveStreams`/`authors`，再按首个 `categories` 进入 `gameboard/list` / `non-gameboard/list` 拉取该分类直播间，并对房间和主播去重。
- 已在 Windows Release 实测：抖音搜索 `dnf` 返回多页直播间；快手搜索 `dnf` 返回 12 个直播间；`王者荣耀` 在核心层测试中分别返回 6 个和 1 个直播间。

## 构建

- 版本号：1.11.12+11112。
- Flutter 3.47.1 / Dart 3.13.1。
- 本地构建：`scripts/build_local.sh windows`、`scripts/build_local.sh android`。
