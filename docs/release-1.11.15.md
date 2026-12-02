# 1.11.15 更新说明

## 修复

- 修复 Android 端 1.11.13 / 1.11.14 的“音画全无”。这两版在 `VideoController.create()` 阶段就调用 `SurfaceProducer.getSurface()` 并强制应用 `wid`，Flutter 3.47 的 `ImageReaderSurfaceProducer` 会在 `Create` 内重入 `VideoOutput.Resize`，Dart 侧随后调用 `setProperty`；平台线程被占住时 `player.open()` 也发不出去，表现为音频和视频一起没有。
- 1.11.15 恢复“先起播、后挂 Surface”的顺序：`VideoOutputManager.Create` 只创建 `SurfaceProducer`，不再调用 `getSurface()`；`AndroidVideoController.create()` 不再等待 `widListener()`，也不在 `Create` 里发布 wid。
- 新增 `VideoOutputManager.ForceSurfaceSize`：等 `player.state.playing` 为 true 后，再用 1280x720 强制触发一次 `onSurfaceAvailable()`。这样音频链路先建立，视频纹理后挂载；即使 Surface 创建失败，也只记录错误，不会中断音频。
- `widListener()` 全程 try/catch；挂载时不再把 `vo` 先切回 null，避免正在播放的音频被二次重建；继续不使用 `player.seek()`，直播流不因 seek 重建管线。
- 保留 1.11.14 的 `VideoOutput` 尺寸兜底和异常捕获；`Create` 失败时返回 null，Dart 侧继续播放音频。

## 说明

- 根因是 Flutter 3.47 的 `SurfaceProducer.setCallback()` 不再主动回调 `onSurfaceAvailable()`，而 media_kit_video 2.0.1 依赖该回调发布 wid；此前在 Create 阶段手动补回调，反而把平台线程和 `player.open()` 串行化了。
- 当前构建环境没有可用的 Android 真机，x86_64 模拟器缺少硬件加速驱动，arm64 镜像不被 x86_64 主机上的 QEMU2 支持，因此本次完成编译、静态检查和 APK 结构核对，未做真机播放验证。
- 如果安装 1.11.15 后仍异常，请在“设置 → 其他设置 → 日志记录”开启日志，复现一次后把日志文件（应用支持目录下的 `log/*.log`）或 `adb logcat -s VideoOutput VideoOutputManager MediaKitVideoPlugin media_kit mpv AudioTrack` 的输出提供给开发者。

## 构建

- 版本号：1.11.15+11115。
- Flutter 3.47.1 / Dart 3.13.1。
- 本地构建：`scripts/build_local.sh android`，并额外生成 split-per-abi 包。

## 产物

- `output/SimpleLive_1.11.15_Android_arm64-v8a.apk`
- `output/SimpleLive_1.11.15_Android_armeabi-v7a.apk`
- `output/SHA256SUMS.txt`
