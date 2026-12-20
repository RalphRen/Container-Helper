<div align="center">
  <img src="docs/assets/app-icon.jpeg" width="140" alt="集装箱助手 App 图标" />

  <h1>集装箱助手 <sub>Container Helper</sub></h1>

  <p><strong>免费的 iOS / iPadOS 离线集装箱积载查看工具</strong><br />
  将 Excel 配载表与 BAPLIE 报文，变成清晰可查的贝位平面图。</p>

  <p>
    <img alt="iOS 18.0+" src="https://img.shields.io/badge/iOS-18.0%2B-0A84FF?logo=apple&amp;logoColor=white" />
    <img alt="Swift 5" src="https://img.shields.io/badge/Swift-5-F05138?logo=swift&amp;logoColor=white" />
    <img alt="SwiftUI" src="https://img.shields.io/badge/UI-SwiftUI-34C759" />
    <img alt="Offline" src="https://img.shields.io/badge/data-offline-2EA043" />
    <img alt="No third-party dependencies" src="https://img.shields.io/badge/dependencies-none-6E7781" />
    <img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-3DA639" />
  </p>
</div>

---

集装箱助手面向船员、配载与理货现场，提供两种互补的工作视图：

- **特殊箱**：导入 Excel 冷箱检查表与危险货物检查记录，查看冷箱温度、通风、UN/IMO、装卸港与舱位；冷箱的温度及舱位可修改并自动留痕。
- **全船集装箱**：导入 UN/EDIFACT BAPLIE 1.x / 2.x / 3.x 报文，以 Bay 组缩略图总览全船积载，按 POL / POD、冷箱、危险品筛选，并查看每个箱位。

## 界面预览

<table>
  <tr>
    <td width="50%" align="center">
      <img src="docs/screenshots/special-cargo.png" width="320" alt="特殊箱列表界面：15 条内置示例冷箱，按 Bay02、Bay06、Bay10 汇总" />
      <br /><sub>特殊箱列表 · 内置示例数据</sub>
    </td>
    <td width="50%" align="center">
      <img src="docs/screenshots/full-ship.png" width="320" alt="全船集装箱界面：四个 Bay 组的缩略图，统计 104 个箱、15 个冷箱、15 个危险品" />
      <br /><sub>全船集装箱 · 虚构演示数据</sub>
    </td>
  </tr>
</table>

> 截图来自 iPhone 16 Pro（iOS 18）模拟器。全船截图为临时生成的虚构演示数据，未使用真实船舶业务数据。

## 功能一览

### 特殊箱

- 普通导入读取 `.xlsx` 的「装船检查表」（冷箱）或「危险货物检查记录」；长按导入按钮可读取「冷箱」清单工作表。
- 首页汇总总箱数、20 尺与 40 尺；有危险品数据时显示危险品数量，否则显示贝位组数。可按完整或部分箱号搜索冷箱，并直接跳到对应详情。
- 按 Bay 组查看舱内 / 舱面平面图、本组冷箱与危险品列表；点按箱位进入详情。
- 冷箱详情可修改温度与 Bay / Row / Tier，通风只读。位置输入会校验并补零；舱位被占用时会提示，但修改仍会保存。
- 每次有效修改都会记录时间、箱号与变更摘要，最新在前，可一键清空。
- 危险品详情只读，显示 UN NO./IMO CLASS、装港 / 卸港与位置缩略图。

### 全船集装箱

- 导入扩展名为 `.edi` 的 UN/EDIFACT BAPLIE 1.x / 2.x / 3.x 报文，自动识别版本与分隔符，解析箱号、ISO 类型、舱位、装卸港、设定温度及 DGS 危险品信息。
- 根据导入数据自适应生成 Bay 组、列和层：两列缩略图总览，点入后查看带坐标与箱号后五位的完整网格。
- 支持装港 POL、卸港 POD、仅冷箱、仅危险品筛选；报文头 `LOC+5` 的离港地若出现在 POL 选项中，启动时默认筛选该港。
- 底部统计总箱数、冷箱数与危险品数；点按「冷箱」或「危险品」可打开当前筛选下的全船清单，冷箱清单还可只看带温度的箱。
- 可将当前可见的冷箱导入特殊箱列表（会覆盖特殊箱冷箱，并清空危险品与修改记录）。
- 全船集装箱为只读展示，不提供编辑。

### 船型设置

- 特殊箱的船型可在「设置」中调整：Bay 组数、列数、舱内层数、舱面起始层、舱面层数，以及是否显示舱内、是否显示空 Bay。
- 可配置「特殊 Bay」：这些 Bay 组只显示 40 尺贝位，没有前后两个 20 尺小 Bay。
- 全船视图的 Bay 组、列与层直接由 BAPLIE 数据推导；仅「舱面起始层」用于区分舱面层与舱内层。

## 导入速查

| 目标数据 | 文件 / 工作表 | 读取内容 |
| --- | --- | --- |
| 特殊箱 · 冷箱 | `.xlsx` →「装船检查表」 | 箱号、位置、设定温度、通风 |
| 特殊箱 · 危险品 | `.xlsx` →「危险货物检查记录」 | 位置、箱主码 + 序列号、UN NO./IMO CLASS、装港 / 卸港 |
| 全船冷箱清单 | `.xlsx` →「冷箱」 | 位置、箱号、设定温度、通风 |
| 全船集装箱 | `.edi` → BAPLIE 1.x / 2.x / 3.x | 箱号、ISO 类型、舱位、装卸港、设定温度、DGS |

- 「特殊箱」的导入入口在左上角；「全船集装箱」同样使用左上角导入按钮。全船冷箱清单使用**长按**导入按钮的入口。
- 普通导入一次处理一张工作表。若同一个 `.xlsx` 同时含「装船检查表」和「危险货物检查记录」，会优先读取「装船检查表」；两类数据请分开导入。
- 表名需与上表一致。解析时会扫描前 15 行并按关键词识别可配置的表头列；未识别到时回退到内置列位。
- 只支持 `.xlsx`，不支持旧版 `.xls`。BAPLIE 文件选择器接受 `.edi` 扩展名；文本按 UTF-8 → ISO-8859-1 → ASCII 依次尝试解码。
- 导入时会按箱号与舱位去重（保留首次出现），并在结果提示中给出成功数量与跳过的重复数量。

### 一次导入会影响什么？

| 操作 | 影响范围 |
| --- | --- |
| 「装船检查表」冷箱导入 | 替换特殊箱冷箱；清空特殊箱危险品与修改记录；保留船型设置和全船数据 |
| 「冷箱」清单导入（长按） | 同冷箱导入，并按数据扩展特殊箱的船型布局 |
| 「危险货物检查记录」导入 | 只替换特殊箱危险品列表 |
| BAPLIE 导入 | 只替换全船集装箱与离港地，并重置全船筛选；不影响特殊箱数据 |
| 全船冷箱列表 → 导入到特殊箱 | 用当前可见冷箱覆盖特殊箱冷箱，清空危险品与修改记录，并扩展特殊箱船型布局 |

## 平面图与编号约定

- **Bay 组**：`01 / 02 / 03` 为一组，统称 Bay02；`05 / 06 / 07` 统称 Bay06，以此类推。编号为 4 的倍数的 Bay 是过道，不放箱。
- **Row**：图面从左到右依次为左侧偶数行（从大到小）、`00`、右侧奇数行（从小到大）。
- **Tier**：舱内层从 `02` 起按偶数编号；舱面层从「舱面起始层」起按偶数编号（默认 `82`）。平面图用舱盖线分隔舱面与舱内。
- **40 尺箱**：记在 40 尺 Bay（如 `02`），显示在相邻 20 尺 B Bay（`03`）的网格中，并在 A Bay（`01`）的对应位置画占位符。

| 图形 | 含义 |
| --- | --- |
| 蓝色 | 20 尺冷箱 |
| 紫色 | 40 尺冷箱 |
| 红色 | 危险品 |
| 灰色 | 干箱（全船视图） |
| 浅灰 / 空白 | 空位 |
| X / 浅色占位 | 40 尺箱在 20 尺 A Bay 的占位 |

## 快速开始

- Xcode 16 或更高版本
- iOS / iPadOS 18.0 或更高版本（支持 iPhone 与 iPad）
- 无第三方依赖，无需执行包管理器安装步骤

```bash
git clone https://github.com/RalphRen/Container-Helper.git
cd Container-Helper
open ContainerHelper.xcodeproj
```

在 Xcode 中选择 `ContainerHelper` scheme，再选择 iOS 模拟器或真机，按 ⌘R 运行。

- 真机运行前，请在 Signing & Capabilities 中选择自己的 Team；Bundle ID 可在需要时修改。
- 全新安装默认显示「全船集装箱」的空状态。点右上角的视图切换按钮进入「特殊箱」，即可看到内置的 15 条示例冷箱。

## 工程结构

```text
ContainerHelper/
├── ContainerHelperApp.swift       # @main 入口
├── ContentView.swift              # 两种视图切换并注入数据仓库
├── Models/
│   ├── ShipContainer.swift
│   ├── ReeferContainer.swift
│   ├── DangerousContainer.swift
│   ├── ShipLayout.swift
│   ├── StowagePosition.swift
│   └── ModificationRecord.swift
├── Services/
│   ├── BAPLIEReader.swift          # BAPLIE 解析器
│   └── XLSXReader.swift            # 原生 ZIP + XML 的 .xlsx 解析与导入
├── Store/
│   └── ReeferStore.swift           # @Observable 状态、索引、持久化与导入
└── Views/                          # 列表、舱位网格、详情、筛选、设置与修改记录
ContainerHelperTests/              # 单元测试
ContainerHelperUITests/            # UI 启动测试
ContainerHelper.xcodeproj/
docs/                              # GitHub Pages 公开页、公开截图与演示文件
```

- `BAPLIEReader` 把 EDI 文本解析为 `BAPLIEParseResult`（版本、离港地与 `[ShipContainer]`），处理 UNA 分隔符、转义符、BOM、1.x / 2.x / 3.x 的定位限定符差异。
- `XLSXReader` 不依赖第三方库，直接解包 ZIP、读取 sharedStrings 与 inlineStr 单元格，再按工作表布局把行映射为冷箱 / 危险品 / 冷箱清单模型；同时限制单条目 256 MB 和工作表 200 万个单元格。
- `ReeferStore` 是单一数据源：维护按舱位索引的字典与全船布局缓存，解析导入结果、去重、更新修改记录，并把完整状态写成一个 JSON 快照存到 `UserDefaults`（键 `specialCargoState.v1`）。
- 全船缩略图使用 SwiftUI `Canvas` 绘制；不同视图共享 `StowagePosition` 与 `ShipLayout` 的校验和编号规则。

```mermaid
flowchart LR
    XLSX[".xlsx 配载表"] --> XR["XLSXReader"]
    XR --> Importers["ReeferImporter<br/>DangerousImporter"]
    EDI[".edi BAPLIE"] --> BP["BAPLIEReader"]
    Importers --> Store["ReeferStore"]
    BP --> Store
    Store <--> DB[("UserDefaults<br/>状态快照")]
    Store --> UI["SwiftUI Views"]
```

## 数据与隐私

- 完全离线：源码不使用网络 API，没有账号、广告、统计或第三方 SDK。
- 只有通过系统文件选择器主动选择文件时，才读取该文件；解析结果和修改记录仅保存在本机 App 沙盒的 `UserDefaults` 中。
- 修改记录可在应用内一键清空；卸载应用会清除全部本地数据。
- 全新安装会载入 15 条内置示例冷箱；导入数据后会替换示例数据。

## 测试

测试位于 `ContainerHelperTests/` 与 `ContainerHelperUITests/`：覆盖位置字符串解析与校验、20 / 40 尺分类，以及应用启动与启动性能。

```bash
xcodebuild test \
  -project ContainerHelper.xcodeproj \
  -scheme ContainerHelper \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro,OS=18.0'
```

请按本机安装的模拟器名称和系统版本调整 `destination`。当前版本已在 Xcode 16 / iOS 18.0 模拟器上跑通。

## 已知边界

- 界面目前仅提供简体中文，运行环境为 iOS / iPadOS 18.0+。
- 只读范围：全船集装箱、危险品信息；可编辑范围：特殊箱冷箱的温度与 Bay / Row / Tier。通风为只读字段。
- 本工具用于配载信息的辅助查看与记录，不替代船方配载软件、码头系统或正式积载图；实际作业请以正式文件为准。
- 自动测试覆盖范围有限：目前主要覆盖位置解析、尺寸分类和启动流程，复杂导入与状态变更仍以人工验证为主。

## 许可与反馈

本项目基于 [MIT License](LICENSE) 开源，版权归 Zhaoqing Ren 所有。你可以自由使用、修改、分发和商用，但需保留版权声明与许可声明。

遇到问题或有改进建议，请提交 [GitHub Issue](https://github.com/RalphRen/Container-Helper/issues)。
