# 1.11.14 更新说明

## 修复

- 修复 Android 端 1.11.13 出现的“音画全无”：1.11.13 在 `VideoOutput` 构造函数里主动调用 `onSurfaceAvailable()`，此时 Flutter 的 `ImageReaderSurfaceProducer` 还没有有效尺寸（0x0），`ImageReader.Builder` 拒绝非正数宽高，`VideoOutputManager.Create` 直接抛异常，`VideoController` 创建中断，播放器还没开始推流就被拆掉。1.11.14 不再在构造函数里发布 Surface；`VideoOutputManager.Create` 先把 SurfaceProducer 的尺寸修正到至少 1x1，再返回 texture id、native surface 和尺寸。
- 恢复 Android 视频纹理挂载：Dart 侧拿到 `Create` 返回的 surface 信息后，设置 texture id、rect 和 wid，并在所有 mpv 属性（`vo=null`、`hwdec`、`vid=auto` 等）设置完成后再强制应用一次 `vo=gpu`，避免 create 与 resize 回调互相覆盖。
- 去掉直播流上的 `player.seek(0)`：直播不是可 seek 的媒体，挂载 Surface 时 seek 到 0 会让 mpv 重建管线，表现为声音中断。只有点播且 position、duration 都大于 0 时才恢复进度。
- 保留兜底：如果 `Create` 阶段仍拿不到 surface，使用 2x2 的强制 resize 触发一次 `VideoOutput.Resize`；如果 Surface 分配失败，只记录错误并继续，让音频先播起来，不再让视频问题中断整个播放器。
- 双重兜底：`VideoOutputManager.Create` 捕获纹理/Surface 异常并返回空信息，Dart 侧同样捕获平台异常；即使视频纹理不可用，mpv 仍会继续初始化音频链路。

## 说明

- 根因来自 Flutter 3.47 的 `ImageReaderSurfaceProducer.setCallback()` 不再调用 `onSurfaceAvailable()`，而 media_kit_video 2.0.1 依赖该回调发布 wid。仓库内本地插件的修改只影响 Android Surface 时序，其他平台逻辑不变。
- 当前环境没有可用的 Android 真机或可启动的模拟器（x86_64 TCG 初始化崩溃，arm64 镜像不被 x86_64 主机上的 QEMU2 支持），因此本次只完成编译、静态检查和 APK 结构核对，未做真机播放验证。安装后如果仍有异常，请提供 `adb logcat -s VideoOutput VideoOutputManager media_kit mpv AudioTrack` 的输出。

## 构建

- 版本号：1.11.14+11114。
- Flutter 3.47.1 / Dart 3.13.1。
- 本地构建：`scripts/build_local.sh android`。

## 产物

- `output/SimpleLive_1.11.14_Android_arm64-v8a.apk`
- `output/SimpleLive_1.11.14_Android_armeabi-v7a.apk`
- `output/SHA256SUMS.txt`
