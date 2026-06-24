# 时间待办

时间待办是一个 SwiftUI 原生待办事项应用，覆盖 iPhone、Mac 和 WidgetKit 小组件。它尝试把“说一句话添加事项”做得更自然：从语音或文字里提取事项、时间、时间段、地点和紧急度，并能同步到系统日历与提醒事项。

## 功能

- 待办事项：标题、备注、时间点或时间段、地点、经纬度、紧急度、完成状态。
- 语音输入：停顿 2 秒后自动结束识别并录入。
- 中文解析：从输入中提取时间、地点、紧急程度和事项标题。
- 地点搜索：用 MapKit 查询地点，支持候选位置选择。
- 日历同步：可把事项加入系统日历，也可以撤销关联。
- 提醒事项同步：通过 Apple Reminders 在 Mac 和 iPhone 间同步数据。
- 小组件：macOS / iOS WidgetKit 展示近期待办，并支持完成操作。
- Mac 菜单栏：右上角菜单栏快速打开、文字输入和语音输入。

## 技术栈

- Swift 6
- SwiftUI
- WidgetKit
- EventKit
- MapKit
- Speech / AVFoundation
- Swift Package Manager
- XcodeGen

## 快速开始

准备环境：

- macOS 14 或更新版本
- Xcode 16 或更新版本
- Homebrew
- XcodeGen

```bash
brew install xcodegen
xcode-select -p
```

生成 Xcode 工程：

```bash
Scripts/generate-xcode-project.sh
open TodoCalendar.xcodeproj
```

运行解析 smoke tests：

```bash
swift run TodoCalendarSmokeTests
```

## Mac 运行

在 Xcode 中选择 `TodoCalendarMac` scheme，然后运行即可。

也可以用命令行构建：

```bash
xcodebuild -project TodoCalendar.xcodeproj \
  -scheme TodoCalendarMac \
  -configuration Release \
  -destination 'platform=macOS,arch=arm64' \
  build
```

构建完成后，产物通常在 Xcode DerivedData 的 `Build/Products/Release/时间待办.app` 下。

## Mac 菜单栏

Mac 版启动后会在系统右上角菜单栏显示入口。菜单栏窗口支持：

- 快速录音添加事项
- 文字输入添加事项
- 查看近期待办
- 打开主窗口

如果菜单栏图标没有出现，先确认 `时间待办` 仍在运行，再退出并重新打开 App。

## 配置 Apple 签名

开源仓库默认使用示例 Bundle ID 和 App Group：

```text
com.example.TodoCalendar
group.com.example.TodoCalendar
```

真机、macOS App Group 和小组件都需要换成你自己的 Apple Team ID、Bundle ID 和 App Group。可以运行：

```bash
Scripts/configure-signing.sh TEAM_ID com.yourname.TodoCalendar group.com.yourname.TodoCalendar
```

然后重新生成工程：

```bash
Scripts/generate-xcode-project.sh
```

在 Xcode 里确认这些 target 都启用了同一个 App Group：

- `TodoCalendar`
- `TodoCalendarMac`
- `TodoCalendarWidgets`
- `TodoCalendarWidgetsMac`

## iPhone 安装

1. 用 Xcode 打开 `TodoCalendar.xcodeproj`。
2. 选择 scheme `TodoCalendar`。
3. 选择你的 iPhone 作为运行设备。
4. 在 `Signing & Capabilities` 中选择你的 Team。
5. 点击 Run。

如果用命令行安装，可以在设备连接后执行：

```bash
xcodebuild -project TodoCalendar.xcodeproj \
  -scheme TodoCalendar \
  -configuration Release \
  -destination 'platform=iOS,name=YOUR_DEVICE_NAME' \
  -allowProvisioningUpdates \
  build
```

构建后可以用 Xcode 直接 Run，也可以用 `devicectl` 安装生成的 `.app`。

## 小组件

安装并打开一次 App 后，小组件才会出现在系统的小组件列表里。

iPhone 添加方式：

1. 长按主屏幕空白处。
2. 点击左上角 `+`。
3. 搜索 `时间待办`。
4. 选择尺寸并添加。

macOS 添加方式：

1. 打开通知中心或桌面小组件编辑界面。
2. 搜索 `时间待办`。
3. 拖到桌面或通知中心。

小组件读取 App 通过 App Group 写入的共享数据。如果小组件为空，通常是 App Group 没有配置一致，或者主 App 还没有启动过。

## 同步说明

当前跨设备同步使用 Apple Reminders 作为中转：

- App 会使用一个专用提醒事项清单保存同步数据。
- Mac 和 iPhone 登录同一个 Apple ID 并开启提醒事项同步后，可以互相看到新增、完成和删除。
- 日历同步只负责把事项写入系统日历，不作为主数据源。

这个设计不需要 CloudKit entitlement，适合个人开发者账号本地安装测试。

## 权限

应用会请求这些系统权限：

- 麦克风与语音识别：用于语音输入和语音撤销。
- 位置：用于搜索和保存事项地点。
- 日历：用于把事项同步到系统日历。
- 提醒事项：用于导入提醒事项和跨设备同步。

## 语音示例

```text
明天 9 点紧急去公司交合同
后天 3 点在上海虹桥站接人
下午 2 点到 4 点在图书馆复习六级
去西安电子科技大学考试
撤销
```

## 解析规则

语音和文字输入会尽量拆出：

- 事项标题：真正要做的事情。
- 时间：支持时间点和时间段。
- 地点：例如学校、楼号、教室、车站、公司等。
- 紧急度：普通、紧急、非常紧急等。

无法明确定位的地点不会自动强行写入经纬度，可以在 App 中手动搜索候选地点。

## 常见问题

### 生成工程失败

确认安装了 XcodeGen：

```bash
brew install xcodegen
```

### 真机运行签名失败

确认已经执行：

```bash
Scripts/configure-signing.sh TEAM_ID com.yourname.TodoCalendar group.com.yourname.TodoCalendar
Scripts/generate-xcode-project.sh
```

然后在 Xcode 的 `Signing & Capabilities` 里选择自己的 Team。

### 小组件不显示数据

检查主 App 和 Widget extension 是否使用同一个 App Group。改完签名或 App Group 后，需要重新安装 App，并打开主 App 一次。

### 语音无法使用

确认系统已经授予麦克风和语音识别权限。macOS 可在 `System Settings > Privacy & Security` 中检查。

## 开源说明

这个仓库不包含个人证书、Provisioning Profile、DerivedData 或本机生成的 Xcode 工程。`TodoCalendar.xcodeproj` 由 `project.yml` 生成，不建议直接提交。

欢迎提交 issue 和 pull request。适合继续完善的方向：

- 更自然的中文时间解析。
- 更稳定的地点抽取。
- Siri / App Intents。
- CloudKit 同步。
- 更多小组件尺寸。

## License

MIT
