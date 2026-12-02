# 1.11.17 更新说明

## 问题

1.11.16 回滚到 pub 版 media_kit_video 2.0.1 后，Android 端恢复了声音，但所有站点都只有声音、没有画面。

## 根因

1.11.4 使用的 Flutter 引擎较旧，SurfaceProducer 在 setCallback() 后会回调 onSurfaceAvailable()。仓库在 668a33f「适配 Flutter 3.47 本地构建」之后改用 Flutter 3.47.1，引擎里的 ImageReaderSurfaceProducer 行为变了：

- setCallback() 只保存 callback，不再调用 onSurfaceAvailable()；
- setSize() 只更新 requestedWidth/requestedHeight，也不回调；
- 只有 release()/onTrimMemory 才调用 onSurfaceCleanup()。

media_kit_video 2.0.1 的 Android 播放链路依赖 videoParams 事件调用 VideoOutputManager.SetSurfaceSize，再由 native 的 onSurfaceAvailable() 发布 wid。但 VideoController.create() 先把 vo 设成 null，没有 wid 就不会解码视频，也就不会产生 videoParams，形成死锁：Dart 永远收不到 wid，widListener 一直把 vo 保持为 null，最后只剩音频。

## 这版的修复

不复制、不修改 media_kit_video 的 Dart/Java 源码，只在 App 层补一次 native 调用：

1. player.open() 完成后，通过 MethodChannel('com.alexmercerind/media_kit_video') 调用 VideoOutputManager.SetSurfaceSize；
2. 调用前先把 platform controller 的 rect 设为 1280x720，避免 widListener 把 android-surface-size 写成 1x1；
3. native setSurfaceSize 会创建/调整 SurfaceProducer 并显式调用 onSurfaceAvailable()，把 wid 回传给 Dart；
4. Dart 的 widListener 随即将 vo 从 null 切到 gpu，视频轨开始解码；
5. 如果第一次 SetSurfaceSize 因尺寸未变化被 native 直接 return，则改用 1281x721 再触发一次；
6. 整个过程不触碰音频设置，force-seekable 仍保持 1.11.16 的无条件开启。

这次只改 App 层，没有恢复 1.11.13 的 vendored 包，也没有恢复 1.11.15 的自定义 ForceSurfaceSize 补丁。

## 构建与产物

- 版本号：1.11.17+11117。
- Flutter 3.47.1 / Dart 3.13.1。
- flutter analyze --no-pub：No issues found。
- output/SimpleLive_1.11.17_Android_arm64-v8a.apk（versionCode 13117）
- output/SimpleLive_1.11.17_Android_armeabi-v7a.apk（versionCode 12117）
- 两个 APK 均通过 zipalign -c 4 与 apksigner verify；libmpv.so、libmediakitandroidhelper.so、libapp.so、libflutter.so 均在包内。

## 验证边界

当前构建环境没有可用的 Android 真机；x86_64 模拟器缺少硬件加速驱动，arm64 镜像不被 x86_64 主机上的 QEMU2 支持。因此本版完成了编译、静态检查、APK 结构与签名校验，但未做真机播放验证。

如果安装后仍然只有声音没有画面，请提供 logcat 中以下关键字附近的日志：

- VideoOutput（onSurfaceAvailable / newGlobalRef）
- media_kit（surface id / rect）
- libmpv（vo、wid、android-surface-size）

这些日志可以直接判断是 native Surface 没有创建，还是 wid 已回传但 mpv 没有切换 vo。
