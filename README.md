# AniCh Native (iOS 7.0+)

原生 UIKit 重构版 AniCh 客户端，去除所有自定义美化贴图，保留全部核心功能，支持 **iOS 7.0+**（`armv7` + `arm64` 通用）与 iPhone / iPad 多屏适配。

## 功能特性
- 纯原生 UIKit：4 标签栏（搜索 / 收藏 / 历史 / 设置）、原生列表、搜索栏与分组详情页
- 完整兼容原版 Protobuf + JSON 协议与 VOD 解码，支持自定义 API 地址及旧 iOS TLS 证书信任
- 搜索历史记录、番剧本地收藏、番剧观看历史与播放进度自动记忆（详情页支持一键续播）
- 原生系统全屏播放器（`MPMoviePlayerViewController`）与 `AVPlayer` 双模式，支持倍速及锁定竖屏下的「横屏/竖屏」一键切换（自动隐藏/点击呼出，退出自动恢复竖屏）
- 断点续传缓存管理（`Documents/AniCh_videos`）、长按封面保存相册、角色/制作人员与云端收藏

## 构建方式
依赖 Apple Command Line Tools 与外部 iOS SDK（可通过 `--sdk` 参数或 `IOS_SDK_PATH` 环境变量指定）：

```sh
python3 scripts/build.py --sdk /path/to/iPhoneOS10.3.sdk
python3 scripts/test.py
python3 scripts/verify_artifact.py
```
