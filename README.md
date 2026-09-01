# MC Pixel Todo · 我的世界像素风待办

[🇺🇸 English](README_EN.md)

![License](https://img.shields.io/badge/License-MIT-green.svg)
![Stars](https://img.shields.io/github/stars/10086ggqq/mc_pixel_todo?style=social)
![Version](https://img.shields.io/badge/version-1.4.1-blue.svg)
![Flutter](https://img.shields.io/badge/Flutter-3.27%2B-02569B?logo=flutter)

一款以 Minecraft 像素美术风格打造的**四象限待办 + 番茄钟专注**管理应用：用「颜色即象限」的直觉方式给任务分派轻重缓急，用经验值与等级系统把「完成任务」变成一场放置方块的冒险。支持 Android / Windows / Web 三端运行，数据本地存储，无需注册、不联网。

## 功能特性

- [x] **四象限矩阵** —— 红（重要且紧急）/ 黄（重要不紧急）/ 蓝（紧急不重要）/ 绿（都不重要）四色对应四个象限，拖拽任务卡即可切换象限，优先级随颜色自动派生
- [x] **无限层级任务树** —— 任务下可继续嵌套子任务，默认折叠、同级拖拽排序；父任务折叠时以「最后一个未完成子任务」作为封面，当前该做什么一目了然
- [x] **每日打卡** —— 任意待办可设为「每天做一遍」，当日打卡后自动从今日待办中隐去，并统计连续打卡天数
- [x] **习惯养成** —— 为每日打卡设定目标天数（如 60 天），卡片上实时显示金色进度条，达成后自动完成并发放额外经验奖励
- [x] **番茄钟专注计时** —— 双击任务即可进入倒计时/正计时专注模式，熄屏后按墙钟时间结算，时长不丢失；专注完成后任务自动勾选，并支持撰写复盘笔记
- [x] **游戏化成长系统** —— 完成任务 / 打卡 / 专注均获得经验值，自动升级并解锁成就徽章
- [x] **数据可视化** —— 完成趋势图、四象限分布、专注时长统计、任务词云等多维图表
- [x] **文件夹管理** —— 多彩文件夹归类任务，计数随「隐藏/显示已完成」动态切换（待办数 / 总数）
- [x] **Android 桌面小组件** —— 四象限待办数量小部件，不打开 App 也能看到今天该聚焦哪个象限
- [x] **明暗双主题** —— 像素风浅色 / 深色主题自由切换
- [x] **数据导入导出** —— 一键备份/恢复 JSON 数据，跨设备迁移无忧

## 安装与使用

### 1. 环境要求

| 依赖 | 版本要求 |
| ---- | -------- |
| Flutter SDK | >= 3.27（Dart ^3.6.0） |
| Android 构建目标 | Android SDK 34+（Gradle 8 已内置 wrapper） |
| Windows 构建目标 | Visual Studio 2022（含 C++ 桌面开发工作负载） |
| Web 构建目标 | 任意现代浏览器（Chrome / Edge / Firefox） |

验证环境是否就绪：

```bash
flutter doctor
```

### 2. 获取代码并安装依赖

```bash
git clone https://github.com/10086ggqq/mc_pixel_todo.git
cd mc_pixel_todo
flutter pub get
```

### 3. 运行

```bash
# 以调试模式运行（自动选择已连接的设备/模拟器）
flutter run

# 指定平台运行
flutter run -d chrome        # Web
flutter run -d windows       # Windows
flutter run -d <android-id>  # Android（flutter devices 查看设备 id）
```

### 4. 构建发布版本

```bash
flutter build apk --release   # Android APK
flutter build web --release   # Web 静态资源（部署到任意静态服务器）
flutter build windows --release
```

> **注意**：仓库不包含 Android 签名密钥（`key.properties` 与 `*.jks` 已被 `.gitignore` 排除）。构建 release APK 前，请参照 [Flutter 官方文档](https://docs.flutter.dev/deployment/android#signing-the-app) 自行生成签名并放置到 `android/` 目录，或临时将 `android/app/build.gradle` 中的签名配置改为 debug。

### 5. 运行测试

```bash
flutter test
```

## 技术栈

| 技术 | 用途 | 版本 |
| ---- | ---- | ---- |
| Flutter | 跨平台 UI 框架（Android / Windows / Web） | >= 3.27 |
| Dart | 开发语言 | ^3.6.0 |
| provider | 状态管理（ChangeNotifier + Consumer） | ^6.1.2 |
| shared_preferences | 本地持久化存储（无后端、纯离线） | ^2.3.3 |
| google_fonts | 像素字体（Press Start 2P，已本地打包离线可用） | ^6.2.1 |
| intl | 日期时间格式化 | ^0.19.0 |
| file_picker + archive | 数据导入导出（JSON 备份） | ^8.1.6 / ^3.6.1 |
| path_provider | 各平台文件路径 | ^2.1.4 |
| Kotlin | Android 原生桌面小组件（AppWidgetProvider） | - |
| flutter_test | 单元测试与 Widget 测试 | SDK 内置 |

## 项目结构

```text
mc_pixel_todo/
├── lib/                                # Dart 源码
│   ├── main.dart                       # 应用入口与根组件
│   ├── core/
│   │   ├── palette.dart                # 像素配色方案与象限颜色定义
│   │   ├── pixel_widgets.dart          # 像素风基础组件（按钮/卡片/对话框/颜色选择器）
│   │   └── theme.dart                  # 明暗主题与字体配置
│   ├── data/
│   │   └── repository.dart             # SharedPreferences 持久化与数据导入导出
│   ├── models/
│   │   └── models.dart                 # 数据模型（任务/文件夹/专注记录/设置）与序列化
│   ├── presentation/
│   │   ├── shell.dart                  # 底部导航骨架（待办/四象限/可视化/我的）
│   │   ├── todo/
│   │   │   ├── todo_page.dart          # 待办主页：文件夹导航 + 无限层级任务树
│   │   │   ├── task_editor.dart        # 新建/编辑任务（颜色即象限、打卡、习惯）
│   │   │   └── task_detail_page.dart   # 任务详情：子任务管理、打卡、专注记录
│   │   ├── quadrant/
│   │   │   └── quadrant_page.dart      # 四象限矩阵页（宽屏十字轴 / 窄屏纵向堆叠）
│   │   ├── timer/
│   │   │   └── timer_dialog.dart       # 番茄钟专注计时对话框
│   │   ├── stats/
│   │   │   ├── stats_page.dart         # 数据可视化（趋势/分布/统计）
│   │   │   ├── pixel_charts.dart       # 像素风图表组件
│   │   │   ├── word_cloud_page.dart    # 任务词云
│   │   │   └── review_editor.dart      # 专注复盘笔记编辑器
│   │   ├── profile/                    # 个人中心：等级/成就/设置/导入导出
│   │   ├── widgets/
│   │   │   ├── task_tile.dart          # 任务卡片（待办与四象限共用）
│   │   │   └── active_timer_bar.dart   # 全局浮动计时条
│   │   └── task_routes.dart            # 页面路由与弹窗封装
│   ├── services/                       # 文件 IO 与 Web 下载适配
│   └── state/
│       └── app_state.dart              # 全局状态：任务/计时/打卡/经验值
├── android/
│   └── app/src/main/kotlin/.../
│       ├── MainActivity.kt             # Android 入口
│       └── QuadrantWidgetProvider.kt   # 桌面四象限小组件（读取本地数据渲染）
├── test/
│   ├── widget_test.dart                # 25 个回归测试（模型/状态/页面）
│   └── screenshot_test.dart            # README 截图生成（golden 截图）
├── web/                                # Web 平台资源（manifest / 图标）
├── windows/                            # Windows 平台工程
├── google_fonts/                       # 本地打包的像素字体（离线可用）
├── asset/                              # 应用图标等静态资源
└── pubspec.yaml                        # 依赖与版本声明（当前 1.4.1+7）
```

## 效果截图

| 待办主页 | 四象限矩阵 |
| -------- | ---------- |
| ![待办主页](docs/screenshots/todo.png) | ![四象限](docs/screenshots/quadrant.png) |

| 专注计时 | 数据可视化 |
| -------- | ---------- |
| ![专注计时](docs/screenshots/timer.png) | ![可视化](docs/screenshots/stats.png) |

## License

本项目基于 [MIT License](https://opensource.org/licenses/MIT) 开源。

![License](https://img.shields.io/badge/License-MIT-green.svg)

> 应用内的像素美术风格致敬 Minecraft，本项目与 Mojang / Microsoft 无关联，仅为其美术风格的爱好者作品。

## 贡献指南

欢迎提交 Issue 与 Pull Request！

### 提交 Issue

- **Bug 报告**：请使用「Bug」标签，并包含以下信息：
  - 复现步骤（越详细越好）
  - 期望行为与实际行为
  - 运行平台与版本（Android / Windows / Web，App 版本号）
  - 如有报错，请附完整日志
- **功能请求**：请使用「Feature」标签，描述你期望的使用场景，而不仅仅是实现方式

### 提交 Pull Request

1. Fork 本仓库
2. 基于最新 `main` 创建特性分支：`git checkout -b feature/你的功能名`
3. 提交改动，并确保 `flutter analyze` 与 `flutter test` 全部通过
4. 在 PR 中说明改动内容与动机，关联相关 Issue（如 `Closes #12`）
5. 等待 Review，根据反馈迭代后合并

> 提交信息建议使用中文或英文的「类型: 摘要」格式，如 `fix: 修复熄屏后计时冻结` 或 `feat: 新增习惯养成进度条`。
