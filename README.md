# shorthair · 原生 iOS 客户端（SwiftUI）

仿照 [shorthair 博客](https://home.shorthair.dpdns.org:8443)「信笺白纸 × 樱花浅紫 / 冬日雪夜磨砂」双视觉风格打造的原生 iOS 17+ 后台管理 App，直连现有博客后端 `v2.1.1`（无需修改服务器代码）。

---

## 核心功能一览

- **微信朋友圈级发说说体验（核心）**
  - 顶部「取消 / 发表」导航栏，取消时弹出「保留草稿 / 不保留 / 继续编辑」，自动本地保存草稿、下次秒恢复。
  - **3×3 九宫格配图**：选图后**后台并发压缩上传**、单格实时环形进度条、失败一键重试、**长按拖拽换序**、点击全屏双指缩放灯箱预览。
  - **原生相机 + 短视频 + 剪贴板粘贴**：直接调用 iPhone 相机拍照片/录视频，相册选短视频带实时百分比上传进度，截图复制后可一键粘贴进九宫格。
  - **分享网易云歌曲**：支持「搜网易云曲库」（歌名/歌手/自动识别剪贴板网易云链接或 ID）与「从我的歌单选」，内置原生 `AVPlayer` 在线试听（静音开关打开也能播）。
- **说说信笺流 & 悬浮迷你播放器**
  - 复刻网页信笺白纸卡片与冬日雪夜磨砂玻璃双主题，支持图文/音乐/视频筛选、全文搜索、站内评论与历史 QQ 空间评论查看、全屏原图保存相册、一键删除。
  - 点击历史说说里的歌曲卡片即可在 App 内直接播放，底部自动浮出毛玻璃迷你播放条。
- **心情表 & 原生 Swift Charts 图表**
  - 内置全部 12 张博客心情贴纸（0ms 本地秒加载），支持左右滑切月、点选日期贴贴纸、秒同步服务器 `/api/admin/data/moods`。
  - 集成苹果原生 `Swift Charts`：**本月开心指数走势曲线** + **心情分布排行柱状图**。
- **实时只读终端日志**
  - 1:1 复刻后台暗黑终端：运行时长 / 内存 RSS / 报错警告 / 安全拦截 KPI，每 2 秒增量拉取（切页/切后台自动暂停省电）。
  - 分类筛选、IP/路径过滤、白名单只读诊断命令（`status` / `health` / `security` / `errors` / `help` / `clear`）、一键系统分享导出 `.log`。
- **站点远程控制 & 安全保护**
  - 手机端随手切换线上博客首页壁纸、节日降雪氛围、鼠标拖尾。
  - 管理员会话 Cookie 与可选密码全部加密存入 **iOS 钥匙串（Keychain）**，支持 **面容 ID / 密码解锁** 与会话自动续签。

---

## 在 Windows 上零 Mac 一键云端编译 `.ipa`

本工程已自带 `project.yml`（XcodeGen）和 `.github/workflows/build-ios-ipa.yml`（GitHub Actions macOS-15 自动编译脚本）：

1. 在 GitHub 上新建一个**私有仓库**（推荐 Private，例如 `shorthair-ios`）。
2. 将本目录（`ios/Shorthair`）推送到该仓库的 `main` 分支：
   ```bash
   git init -b main
   git add .
   git commit -m "feat: initial native SwiftUI iOS studio app"
   git remote add origin https://github.com/<你的用户名>/shorthair-ios.git
   git push -u origin main
   ```
3. 打开 GitHub 仓库顶部 **Actions** 标签页，等待约 2~3 分钟编译完成。
4. 点进构建记录，在底部 **Artifacts** 下载 **`Shorthair-iOS-IPA`**，解压即可得到 `Shorthair-unsigned.ipa`。

---

## 安装到 iPhone 的 4 种方式

| 方式 | 适用设备 | 是否会 7 天过期 | 说明 |
|---|---|---|---|
| **巨魔商店（TrollStore）** | 支持巨魔的 iOS 版本 | 永不过期 | 直接 AirDrop / 文件打开 `Shorthair-unsigned.ipa` 安装即可 |
| **SideStore（推荐免费方案）** | 任意 iPhone（iOS 17+） | 手机端 Wi-Fi 一键自动续签 | 首次连电脑装 SideStore，之后每周在手机上自动刷新签名，不用再连电脑 |
| **Sideloadly / 爱思助手** | 任意 iPhone | 普通 Apple ID 7 天续签 | Windows 插数据线拖入 `.ipa` 即可签名安装 |
| **付费证书 / 自签（全能签 ESign）** | 任意 iPhone | 按证书有效期（通常 1 年） | 手机导入 `.ipa` 直接签名安装 |

> 如果后续使用 Mac + Xcode 开发调试，在本目录运行 `brew install xcodegen && xcodegen generate`，双击生成的 `Shorthair.xcodeproj` 即可真机运行。
