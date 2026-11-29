# 本地编译说明（Windows + Android）

本项目 = Flutter 前端（simple_live_app / simple_live_tv_app）+ 纯 Dart 核心库（simple_live_core）+ 命令行（simple_live_console）。
当前验证分支：`dev-local` @ `668a33f`（app 1.11.8 / TV 1.6.6）。master 分支仍可用 3.38.10 构建，见文末说明。

## 1. 工具链位置（全部在 D 盘）

| 组件 | 路径 | 版本/说明 |
| --- | --- | --- |
| Flutter（dev 用） | `D:\Flutter\flutter-3.47.1` | 3.47.1 / Dart 3.13.1；AGENTS.md 指定 3.47.1 |
| Flutter（master 用，保留） | `D:\Flutter\flutter-3.38.10` | 3.38.10 / Dart 3.10.9 |
| 旧 Flutter（保留） | `D:\Flutter\flutter` | 3.24.5，PATH 里仍指向它，构建时必须写全路径 |
| Pub 缓存 | `D:\Flutter\pub-cache` | 构建时导出 PUB_CACHE |
| Android SDK | `D:\AndroidSDK` | platforms 36/36.1、build-tools 36.1.0、cmdline-tools latest |
| Android NDK | `D:\AndroidSDK\ndk\28.2.13676358` | 两个 Flutter 版本都适用；另装有 30.0.14904198 |
| JDK（Gradle 用） | `D:\Android\jbr` | OpenJDK 21.0.10；机器 JAVA_HOME 是 jdk25，Gradle 8.14 不支持，必须覆盖 |
| Gradle 缓存 | `D:\Gradle\caches` | GRADLE_USER_HOME；含 gradle-8.12-all、gradle-8.14-all（手动 seed） |
| NuGet CLI | `D:\tools\nuget\nuget.exe` | 8.0.0，flutter_inappwebview_windows / permission_handler_windows 需要 |
| NuGet 包缓存 | `D:\Nuget\packages` | 已导出 NUGET_PACKAGES |
| VS Build Tools | `D:\Program Files\Microsoft Visual Studio\18\BuildTools` | MSVC 14.51.36231 + Windows SDK 10.0.22621.0 |

预下载的 C/C++ 三方件（Windows 端 libmpv / ANGLE，GitHub 直连被重置，走 ghproxy 镜像取得）：

| 文件 | 路径 | MD5 |
| --- | --- | --- |
| mpv-dev-x86_64-20230924-git-652a1dd.7z | `D:\tools\mpv\` | a832ef24b3a6ff97cd2560b5b9d04cd8 |
| ANGLE.7z | `D:\tools\mpv\` | e866f13e8d552348058afaafe869b1ed |

## 2. 构建命令

```bash
export FLUTTER=D:/Flutter/flutter-3.47.1/bin/flutter.bat
export PUB_CACHE=D:/Flutter/pub-cache
export JAVA_HOME=D:/Android/jbr
export ANDROID_HOME=D:/AndroidSDK
export NUGET_PACKAGES=D:/Nuget/packages
export PATH="D:\\tools\\nuget;$PATH"   # 注意：MSYS 下用反斜杠+分号，冒号形式不会被转换成 Windows PATH
export CFLAGS="/utf-8"
export CXXFLAGS="/utf-8 /D_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS"

cd simple_live_app
"$FLUTTER" pub get
"$FLUTTER" build windows --release
"$FLUTTER" build apk --release
```

产物（dev 最新代码实测）：
- Windows：`simple_live_app/build/windows/x64/runner/Release/simple_live_app.exe`（整目录 ~86 MB，libmpv-2.dll、dart_quickjs.dll 等已就位）
- Android：`simple_live_app/build/app/outputs/flutter-apk/app-release.apk`（117.1 MB，com.xycz.simple_live 1.11.8 / 11108，minSdk 24 / target 36）
- TV：`simple_live_tv_app/build/app/outputs/flutter-apk/app-release.apk`（103.7 MB，com.xycz.simple_live_tv 1.6.6）

## 3. 踩过的坑与对应修复

1. **media_kit_libs_windows_video 下载 mpv/ANGLE 失败**：插件的 CMakeLists 用 `file(DOWNLOAD)` 从 github releases 取包，网络重置后得到 0 字节文件并报 "Integrity check failed"。修复：把两个 7z 预先放到 `simple_live_app/build/windows/x64/`（scripts/build_local.sh 会自动复制）。
2. **NuGet 缺失**：`flutter_inappwebview_windows` 用 `find_program(NUGET nuget)`，`permission_handler_windows` 直接 FetchContent 下载 nuget.exe。修复：把 nuget.exe 放到 `D:\tools\nuget` 并加入 PATH；注意 CMake 缓存里会留 `NUGET-NOTFOUND`，换 PATH 后要删掉 `build/windows/x64/CMakeCache.txt` 重新 configure。
3. **C4819 + /WX**：插件源码含非 GBK 字符，被视为错误。修复：`CFLAGS/CXXFLAGS=/utf-8`。
4. **MSVC 14.51 移除 `<experimental/coroutine>`**：inappwebview 用 /await 编译报 STL1011。修复：`/D_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS`。
5. **auto_orientation_v2 的 Kotlin/Java 目标不一致（dev + Flutter 3.47）**：Flutter 现在会自动给插件应用 KGP，插件 Java 目标 17、Kotlin 默认跟 JDK 21，报 "Inconsistent JVM Target Compatibility"。修复：`simple_live_app/android/build.gradle.kts` 对该子项目 `tasks.withType<KotlinCompile> { compilerOptions.jvmTarget.set(JvmTarget.JVM_17) }`。master + Flutter 3.38 还需手动 apply KGP。
6. **dynamic_color / auto_orientation_v2 的 AGP9 写法**：dev 分支的 pubspec 已固定 `dynamic_color: ^1.8.1`、`auto_orientation_v2: ^2.4.6`，无需再改；master 分支必须手动固定，否则 `kotlin { compilerOptions { ... } }` 在 AGP 8.x 下报 Unresolved reference。
7. **lintVitalAnalyzeRelease 文件锁**：AGP 8.11 的 lint 在 `build/<plugin>/intermediates/lint-cache/.../migrated-jars` 上偶发 "另一个程序正在使用此文件"，清缓存/停 daemon 均会复现。修复：`simple_live_app/android/build.gradle.kts` 中禁用所有 `lintVital*` 任务（仅本地构建，lint 仍可单独跑 `flutter analyze`）。
8. **Gradle 8.14 发行版下载失败**：wrapper 从 services.gradle.org 跳到 GitHub release，直连被重置。修复：从 `https://mirrors.cloud.tencent.com/gradle/gradle-8.14-all.zip` 下载后解压进 `D:\Gradle\caches\wrapper\dists\gradle-8.14-all\c2qonpi39x1mddn7hk5gh9iqj\`（该目录名是 URL 的 MD5 base36），并保留 `gradle-8.14-all.zip.ok`。
9. **GitHub 直连 `Recv failure: Connection was reset`**：pub 的 git 依赖（dart_quickjs）用每进程 `GIT_CONFIG_*` 把 github.com 重写到 ghproxy.net，未改全局 git config。
10. **签名**：仓库的 release signingConfig 强依赖 `android/key.properties`（已 gitignore）。本机写入的是 debug.keystore 配置，仅供本地编译，不用于发布。
11. **PATH 上的旧 Flutter**：`flutter`/`dart` 仍解析到 `D:\Flutter\flutter`（3.24.5，Dart 3.5 不满足 core 的 >=3.10），所有命令都写所用 Flutter 的全路径。

## 4. 一键脚本

`scripts/build_local.sh` 固化了上面所有环境变量与规避动作，默认使用 3.47.1（可用 `FLUTTER=` 覆盖）：

```bash
bash scripts/build_local.sh windows   # 复制 mpv/ANGLE 7z -> pub get -> 清 CMakeCache -> build windows
bash scripts/build_local.sh android   # pub get -> build apk
bash scripts/build_local.sh tv        # TV 端 apk
bash scripts/build_local.sh all       # windows + android
```

## 5. 额外缓存（可选）

TV 端 `media_kit_libs_android_video` 会在 Gradle 阶段从 GitHub 拉 4 个 libmpv jar，直连可能失败。已把校验过的副本放在
`D:\tools\mpv\android\`（MD5 与插件内声明一致）：

| jar | MD5 |
| --- | --- |
| default-arm64-v8a.jar | 83df25b61193af8fa815e373143ac9af |
| default-armeabi-v7a.jar | 22e21526fefc0a2b8f17adbec9f57590 |
| default-x86_64.jar | 6fa26bf0459b11f1c0b0dbc29e5b940d |
| default-x86.jar | 0d742b756dc9d1fcd84ea271d8b68f32 |

若 Gradle 下载卡住，把它们复制到 `<包>/build/media_kit_libs_android_video/v1.1.7/` 再重跑即可。
构建日志统一放在 `D:\tools\build-logs\`。

## 6. 全新机器/全新 pub 缓存注意

`simple_live_core` 依赖 git 包 `dart_quickjs`，github.com 直连会 `Recv failure: Connection was reset`。脚本已默认导出镜像配置；手工执行时：

```bash
export GIT_CONFIG_COUNT=1
export GIT_CONFIG_KEY_0="url.https://ghproxy.net/https://github.com/.insteadOf"
export GIT_CONFIG_VALUE_0="https://github.com/"
"$FLUTTER" pub get
```

Flutter 3.47.1 安装包（1.93 GB）：`https://storage.flutter-io.cn/flutter_infra_release/releases/stable/windows/flutter_windows_3.47.1-stable.zip`，解压后目录改名 `flutter-3.47.1`，首次运行会自建工具。
Gradle 8.14 若缓存丢失，从腾讯镜像下载并按第 8 条 seed；Windows 首次构建前确认 `D:\tools\nuget\nuget.exe` 与 `D:\tools\mpv\*.7z` 存在（脚本只负责复制，不负责下载）。

## 7. 分支与本地改动

- 当前分支 `dev-local`（HEAD `668a33f`，本次改动未提交时的工作分支）。切分支前 master 的本地修复已存入 `stash@{0}`（message: local build fixes before dev switch）。
- dev 分支自带的 pubspec 版本与 Flutter 3.47 工具链已覆盖大部分旧修复；仍保留的本地改动只有 `simple_live_app/android/build.gradle.kts`（Kotlin jvmTarget 17 + 禁用 lintVital）。