# 1.11.13 更新说明

## 修复

- 修复 Android 端所有直播只有声音、没有画面的问题。Flutter 3.47 的 `ImageReaderSurfaceProducer.setCallback()` 不再立即回调 `onSurfaceAvailable()`，而 media_kit_video 2.0.1 依赖这个回调发布 texture id 和 native Surface；回调缺失时 `vo` 一直保持 `null`，视频纹理不会挂载。
- 将 `media_kit_video` 固定为仓库内的本地插件 `simple_live_app/packages/media_kit_video`：Android `VideoOutput` 构造时主动发布初始 Surface，并在 Dart 侧完成初始属性后再次应用 Surface，避免 `vo=null` 覆盖回调结果。
- 修复关注页快手主播的开播状态：关注记录统一使用主播 id（canonical id），不再把直播流 id 当作房间 id；旧记录在开播时会自动迁移。
- 快手首页 `home/list` 的返回结构兼容 map 与双层 list 两种形态，按“同时包含 id、author、playUrls 的节点”递归提取直播间，避免固定层级解析得到空列表。
- 快手开播状态优先使用首页正在直播列表按主播 id/直播流 id 兜底，再尝试 `liveroom/status`，减少匿名 `livedetail` 返回 `result=2` 时的误判。

## 说明

- Android 音频/画面修复已通过反编译 APK 确认：`VideoOutput.<init>` 在 `setCallback` 后调用 `onSurfaceAvailable`。当前环境没有连接 Android 设备，仍需安装 `app-release.apk` 做最终实机确认。
- 本地插件只修改 Android 的 Surface 回调时序，其他平台的播放逻辑不变。

## 构建

- 版本号：1.11.13+11113。
- Flutter 3.47.1 / Dart 3.13.1。
- 本地构建：`scripts/build_local.sh android`。

## 产物

- `output/SimpleLive_1.11.13_Android_arm64-v8a.apk`
- `output/SimpleLive_1.11.13_Android_armeabi-v7a.apk`
- `output/SimpleLive_1.11.13_Windows_x64.zip`
- `output/SHA256SUMS.txt`
