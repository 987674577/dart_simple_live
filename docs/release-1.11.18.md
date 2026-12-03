# 1.11.18 更新说明

## 回到第一次修复成功的播放配置

第一次修好「有声音没画面」的版本是 1.11.7（提交 71f3606）。这次不再叠加新的 Surface 补丁，而是把播放器配置恢复到那个版本。

1.11.7 对抖音 Android 做的关键调整是：

- 抖音直播是不可 seek 的 FLV，关闭 Android 全局的 force-seekable；
- 其它站点保持原来的 force-seekable 行为；
- 抖音单独使用 attachSurfaceAfterVideoParameters 配置。

1.11.16 回滚播放栈时，把这段抖音专用配置一起删掉了，所以抖音又回到有声音没画面。1.11.17 又加了「起播后显式调用 SetSurfaceSize」的实验路径，但这不是第一次修复成功的那条路径。

1.11.18 的处理：

- 恢复 71f3606 的 forceSeekableOnAndroid / attachSurfaceAfterVideoParameters 字段；
- 恢复抖音 Android 的覆盖：forceSeekableOnAndroid = false；
- 删除 1.11.17 新增的 attachAndroidSurface 方法及其调用；
- 保留退出直播间前 stop()、等待一帧再 dispose() 的独立修复；
- 保留快手 canonical id、关注状态和后续功能改动。

验证：simple_live_app/lib/modules/live_room/player/player_controller.dart 与 71f3606 逐行一致（git diff 为空），live_room_controller 的播放相关行也与 71f3606 一致。

## 构建与产物

- 版本号：1.11.18+11118。
- Flutter 3.47.1 / Dart 3.13.1。
- 先 flutter clean，再 pub get，再 build apk --release --split-per-abi。
- flutter analyze --no-pub：No issues found。

产物：

- output/SimpleLive_1.11.18_Android_arm64-v8a.apk（versionCode 13118）
- output/SimpleLive_1.11.18_Android_armeabi-v7a.apk（versionCode 12118）
- output/SHA256SUMS.txt

两个 APK 均通过 zipalign -c 4 与 apksigner verify；libmpv.so、libmediakitandroidhelper.so、libapp.so、libflutter.so 均在包内；classes.dex 中不再包含 1.11.15 的 ForceSurfaceSize/getSurfaceInfo 补丁符号。

## 验证边界

当前环境没有 Android 真机，未做真机播放验证。若安装后仍有站点只有声音没有画面，请按站点分别记录，并提供：

adb logcat -c
# 打开对应直播间，等 10 秒
adb logcat -d | grep -E "VideoOutput|media_kit|libmpv|AndroidRuntime"

这样可以区分是抖音的 force-seekable 路径，还是所有站点共用的 Surface 发布路径。
