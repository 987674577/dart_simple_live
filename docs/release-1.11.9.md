# 1.11.9 更新说明

## 修复

- 修复快手直播间默认清晰度不生效的问题。快手清晰度列表此前按 level 升序排列，而播放器约定首项为最高清晰度；现在改为降序排列，默认清晰度的「最高 / 中等 / 最低」选择与其它站点保持一致。

## 构建

- 版本号：1.11.9+11109。
- Flutter 3.47.1 / Dart 3.13.1。
- 本地构建：`scripts/build_local.sh windows`、`scripts/build_local.sh android`。
