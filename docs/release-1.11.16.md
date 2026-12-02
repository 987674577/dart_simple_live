# 1.11.16 更新说明

## 这次不是继续调参数，是回滚播放栈

1.11.13 起把 media_kit_video 2.0.1 从 pub 复制进 simple_live_app/packages/media_kit_video，并在 VideoOutput / AndroidVideoController 里加入了自定义 Surface 挂载逻辑。这段代码位于所有站点共用的播放路径上：只要它阻塞或挂错纹理，哔哩哔哩、斗鱼、虎牙、抖音、快手会一起没有声音和画面。

1.11.4 使用的是 pub 上的 media_kit_video 2.0.1，没有这层自定义代码。因此 1.11.16 直接删除 vendored 包，恢复 pub 依赖，并把 Android 播放配置退回 1.11.4 的行为：

- media_kit_video: ^2.0.0，由 pub 解析为 2.0.1；
- 删除 simple_live_app/packages/media_kit_video 整棵源码；
- 恢复 force-seekable=yes 的无条件 Android 设置；
- 恢复 androidAttachSurfaceAfterVideoParameters: false；
- 移除抖音专用的 forceSeekableOnAndroid / attachSurfaceAfterVideoParameters 覆盖。

退出直播间前先 stop()、等待一帧再 dispose() 的独立修复保留，它只影响退出，不参与起播。

## 已知边界

- 1.11.4 的已知状态是：除抖音外，各站点 Android 端可正常音画；抖音有声音、可能没有画面。1.11.16 先恢复到这个基线，不再让自定义 Surface 代码影响所有站点。
- 抖音无画面需要单独修，但必须先保证其他站点恢复，不能再用全局播放路径做实验。
- 当前构建环境没有可用 Android 真机，x86_64 模拟器缺少硬件加速驱动，arm64 镜像不被 x86_64 主机上的 QEMU2 支持；本次完成编译、静态检查和 APK 结构核对，未做真机播放验证。

## 构建

- 版本号：1.11.16+11116。
- Flutter 3.47.1 / Dart 3.13.1。
- flutter analyze --no-pub：No issues found。

## 产物

- output/SimpleLive_1.11.16_Android_arm64-v8a.apk
- output/SimpleLive_1.11.16_Android_armeabi-v7a.apk
- output/SHA256SUMS.txt
