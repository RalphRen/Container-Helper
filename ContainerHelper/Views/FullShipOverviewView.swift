//
//  FullShipOverviewView.swift
//  ContainerHelper
//
//  全船集装箱显示界面：2 列缩略图平铺 + 底部统计。
//  数据全部来自 BAPLIE（shipContainers），布局从数据派生，仅舱盖阈值读 deckStartTier。
//

import SwiftUI
import UniformTypeIdentifiers

// MARK: - 通用统计格

struct StatCell: View {
    let value: Int
    let label: String
    let color: Color
    /// 点击动作（可选）；nil 时不响应点击
    var action: (() -> Void)? = nil

    @ViewBuilder
    var body: some View {
        if let action {
            Button(action: action) { content }
                .buttonStyle(.plain)
        } else {
            content
        }
    }

    private var content: some View {
        VStack(spacing: 4) {
            Text("\(value)")
                .font(.title2.bold().monospacedDigit())
                .foregroundStyle(color)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

// MARK: - 全船舱位网格

struct ShipStowageGrid: View {
    @Environment(ReeferStore.self) private var store
    /// 本网格显示的 20 尺贝位（如 01 或 03）
    let bay: String
    /// 本组的 40 尺贝位（如 02）
    let fortyFootBay: String
    /// true = 40 尺箱在此网格画占位块（01 贝位），false = 显示色块（03 贝位）
    let showsFortyAsX: Bool
    /// true = 详情（显示坐标轴标签与箱号）；false = 缩略图（纯色块）
    var showsText: Bool = false
    /// 缩略图的可用总宽度（由上层 LazyVGrid 量得后传入）；nil / 0 时退回固定 9pt 列宽
    var thumbnailAvailableWidth: CGFloat? = nil

    /// 缩略图列宽：不超过原来的 9pt，列数多时压缩到可用宽度内，避免溢出相邻卡片
    static func thumbnailColumnWidth(availableWidth: CGFloat, columnCount: Int) -> CGFloat {
        guard availableWidth > 0, columnCount > 0 else { return 9 }
        return min(9, availableWidth / CGFloat(columnCount))
    }

    private var cellWidth: CGFloat {
        showsText ? 40 : Self.thumbnailColumnWidth(availableWidth: thumbnailAvailableWidth ?? 0,
                                                 columnCount: store.shipRowNumbers.count)
    }
    private var cellHeight: CGFloat { showsText ? 28 : 11 }
    private var labelWidth: CGFloat { showsText ? 26 : 0 }

    var body: some View {
        if showsText {
            detailedGrid
        } else {
            thumbnailCanvas
        }
    }

    // MARK: - 详情网格（带坐标轴标签与箱号）

    /// Bay 标题右侧计数：舱面 / 舱内（按该网格实际渲染的箱统计）
    private var deckHoldText: String {
        let counts = store.shipDeckHoldCount(bay: bay, fortyFootBay: fortyFootBay, showsFortyAsX: showsFortyAsX)
        return "舱面 \(counts.deck) / 舱内 \(counts.hold)"
    }

    private var detailedGrid: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text("Bay\(bay)")
                    .font(.subheadline.weight(.semibold))
                Text(deckHoldText)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            VStack(spacing: 2) {
                headerRow
                ForEach(store.shipDeckTierNumbers, id: \.self) { tier in
                    tierRow(tier)
                }
                if !store.shipDeckTierNumbers.isEmpty, !store.shipHoldTierNumbers.isEmpty {
                    hatchDivider
                }
                ForEach(store.shipHoldTierNumbers, id: \.self) { tier in
                    tierRow(tier)
                }
            }
        }
    }

    // MARK: - 缩略图（Canvas 一次性绘制，避免每格独立视图与查询）

    private var thumbnailCanvas: some View {
        let rows = store.shipRowNumbers
        let deckTiers = store.shipDeckTierNumbers
        let holdTiers = store.shipHoldTierNumbers
        let hatchHeight: CGFloat = 4
        let width = CGFloat(rows.count) * cellWidth
        let height = CGFloat(deckTiers.count + holdTiers.count) * cellHeight + hatchHeight

        return Canvas { context, _ in
            // 1. 色块（舱面 + 舱内）
            var y: CGFloat = 0
            for tier in deckTiers {
                drawRow(context, tier: tier, rows: rows, y: y)
                y += cellHeight
            }
            let holdTop = y + hatchHeight
            var holdY = holdTop
            for tier in holdTiers {
                drawRow(context, tier: tier, rows: rows, y: holdY)
                holdY += cellHeight
            }

            // 2. 细网格线（覆盖在色块之上）
            drawGrid(context, rows: rows, deckTiers: deckTiers, holdTiers: holdTiers,
                     width: width, height: height, hatchHeight: hatchHeight)

            // 3. 舱盖分隔线（最上层）
            if !deckTiers.isEmpty, !holdTiers.isEmpty {
                let hatchY = y + hatchHeight / 2
                var hatch = Path()
                hatch.move(to: CGPoint(x: 0, y: hatchY))
                hatch.addLine(to: CGPoint(x: width, y: hatchY))
                context.stroke(hatch, with: .color(Color(uiColor: .separator)), lineWidth: 1)
            }
        }
        .frame(width: width, height: height)
    }

    /// 画细网格线（绘制在色块之上，作为行列定位参考）
    private func drawGrid(_ context: GraphicsContext,
                          rows: [String],
                          deckTiers: [String],
                          holdTiers: [String],
                          width: CGFloat,
                          height: CGFloat,
                          hatchHeight: CGFloat) {
        var grid = Path()

        // 竖线：列边界
        for i in 0...rows.count {
            let x = CGFloat(i) * cellWidth
            grid.move(to: CGPoint(x: x, y: 0))
            grid.addLine(to: CGPoint(x: x, y: height))
        }

        // 横线：舱面层边界
        for i in 0...deckTiers.count {
            let y = CGFloat(i) * cellHeight
            grid.move(to: CGPoint(x: 0, y: y))
            grid.addLine(to: CGPoint(x: width, y: y))
        }

        // 横线：舱内层边界（偏移 hatchHeight）
        let holdTop = CGFloat(deckTiers.count) * cellHeight + hatchHeight
        for i in 0...holdTiers.count {
            let y = holdTop + CGFloat(i) * cellHeight
            grid.move(to: CGPoint(x: 0, y: y))
            grid.addLine(to: CGPoint(x: width, y: y))
        }

        context.stroke(grid, with: .color(Color(uiColor: .systemGray5)), lineWidth: 0.5)
    }

    private func drawRow(_ context: GraphicsContext, tier: String, rows: [String], y: CGFloat) {
        var x: CGFloat = 0
        for row in rows {
            if let color = thumbnailCellColor(row: row, tier: tier) {
                context.fill(Path(CGRect(x: x, y: y, width: cellWidth, height: cellHeight)),
                             with: .color(color))
            }
            x += cellWidth
        }
    }

    /// 缩略图单元格颜色：nil 表示空位（透明，不绘制）
    private func thumbnailCellColor(row: String, tier: String) -> Color? {
        // N2：与详细网格 cell() 一致，统一经 shipContainer(_:row:tier:) 归一化查询
        if let container = store.shipContainer(bay: bay, row: row, tier: tier) {
            return shipCellColor(container)
        }
        if let forty = store.shipContainer(bay: fortyFootBay, row: row, tier: tier) {
            return showsFortyAsX ? Color(uiColor: .quaternarySystemFill) : shipCellColor(forty)
        }
        return nil
    }

    private var headerRow: some View {
        HStack(spacing: 2) {
            Color.clear
                .frame(width: labelWidth, height: 14)
            ForEach(store.shipRowNumbers, id: \.self) { row in
                Text(row)
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(width: cellWidth, height: 14)
            }
        }
    }

    private func tierRow(_ tier: String) -> some View {
        HStack(spacing: 2) {
            if showsText {
                Text(tier)
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(width: labelWidth, height: cellHeight)
            }
            ForEach(store.shipRowNumbers, id: \.self) { row in
                cell(row: row, tier: tier)
            }
        }
    }

    private var hatchDivider: some View {
        HStack(spacing: 2) {
            if showsText {
                Text("舱盖")
                    .font(.system(size: 7))
                    .foregroundStyle(.tertiary)
                    .frame(width: labelWidth, height: 12)
            }
            Rectangle()
                .fill(Color(uiColor: .separator))
                .frame(height: 1)
                .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func cell(row: String, tier: String) -> some View {
        if let container = store.shipContainer(bay: bay, row: row, tier: tier) {
            filledCell(container)
        } else if let forty = store.shipContainer(bay: fortyFootBay, row: row, tier: tier) {
            if showsFortyAsX {
                placeholderCell
            } else {
                filledCell(forty)
            }
        } else {
            emptyCell
        }
    }

    @ViewBuilder
    private func filledCell(_ container: ShipContainer) -> some View {
        if showsText {
            Text(String(container.containerNumber.suffix(5)))
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(.white)
                .frame(width: cellWidth, height: cellHeight)
                .background(shipCellColor(container), in: RoundedRectangle(cornerRadius: 3))
                .clipped()
        } else {
            RoundedRectangle(cornerRadius: 2)
                .fill(shipCellColor(container))
                .frame(width: cellWidth, height: cellHeight)
        }
    }

    @ViewBuilder
    private var emptyCell: some View {
        if showsText {
            // 详情页：保留浅灰空位，便于辨识网格
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(uiColor: .tertiarySystemFill))
                .frame(width: cellWidth, height: cellHeight)
        } else {
            // 缩略图：空位去掉底色，仅用透明占位维持对齐
            Color.clear
                .frame(width: cellWidth, height: cellHeight)
        }
    }

    private var placeholderCell: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(Color(uiColor: .quaternarySystemFill))
            .frame(width: cellWidth, height: cellHeight)
    }

    /// 着色优先级：危险品红 > 冷箱蓝/紫 > 干箱灰
    private func shipCellColor(_ container: ShipContainer) -> Color {
        if container.isDangerous { return .red }
        if container.isReefer { return container.sizeCode == "40" ? .purple : .blue }
        return Color(uiColor: .systemGray3)
    }
}

// MARK: - 单组缩略图

struct ShipThumbnail: View {
    @Environment(ReeferStore.self) private var store
    let group: BayGroup
    /// 网格实测的单列宽度（由上层 LazyVGrid 的 onGeometryChange 量得）
    let columnWidth: CGFloat

    /// 扣掉左右各 8pt 内边距后可画缩略图的宽度
    private var thumbnailAvailableWidth: CGFloat { max(columnWidth - 16, 0) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(group.displayName)
                    .font(.caption.weight(.semibold))
                Spacer()
                Text("\(store.shipContainers(in: group).count)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            if store.isShipSpecial(group) {
                ShipStowageGrid(bay: group.fortyFootBay, fortyFootBay: group.fortyFootBay, showsFortyAsX: false,
                                thumbnailAvailableWidth: thumbnailAvailableWidth)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ShipStowageGrid(bay: group.twentyFootBayA, fortyFootBay: group.fortyFootBay, showsFortyAsX: true,
                                    thumbnailAvailableWidth: thumbnailAvailableWidth)
                    ShipStowageGrid(bay: group.twentyFootBayB, fortyFootBay: group.fortyFootBay, showsFortyAsX: false,
                                    thumbnailAvailableWidth: thumbnailAvailableWidth)
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - 全船概览

struct FullShipOverviewView: View {
    @Environment(ReeferStore.self) private var store
    @State private var path = NavigationPath()
    @State private var isShowingImporter = false
    @State private var isShowingImportAlert = false
    @State private var importAlertMessage = ""
    @State private var isShowingFilterBar = false
    @State private var listSheet: FullShipListKind? = nil
    @State private var shipGridWidth: CGFloat = 0

    /// 卡片之间的间距（原 12pt，缩小到 8pt）
    private static let cardSpacing: CGFloat = 8

    private var columns: [GridItem] {
        [
            GridItem(.flexible(), spacing: Self.cardSpacing),
            GridItem(.flexible(), spacing: Self.cardSpacing),
        ]
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if store.hasShipContainers {
                    populatedView
                } else {
                    emptyStateView
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("全船集装箱")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: BayGroup.self) { group in
                ShipStowagePlanView(group: group)
            }
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button {
                        isShowingImporter = true
                    } label: {
                        Image(systemName: "square.and.arrow.down")
                    }

                    Button {
                        isShowingFilterBar.toggle()
                    } label: {
                        Image(systemName: isShowingFilterBar
                              ? "line.3.horizontal.decrease.circle.fill"
                              : "line.3.horizontal.decrease.circle")
                    }
                    .disabled(!store.hasShipContainers)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 18) {
                        ModeSwitchButton()
                        NavigationLink {
                            SettingsView()
                        } label: {
                            Image(systemName: "gearshape")
                        }
                    }
                }
            }
            .fileImporter(isPresented: $isShowingImporter,
                          allowedContentTypes: [UTType(filenameExtension: "edi") ?? .data],
                          allowsMultipleSelection: false) { result in
                handleBAPLIEImport(result)
            }
            .alert("导入结果", isPresented: $isShowingImportAlert) {
                Button("好", role: .cancel) {}
            } message: {
                Text(importAlertMessage)
            }
            .sheet(item: $listSheet) { kind in
                NavigationStack {
                    FullShipContainerListView(kind: kind)
                }
            }
        }
    }

    private var populatedView: some View {
        ScrollView {
            if isShowingFilterBar {
                ShipFilterBar()
                    .padding(.horizontal)
                    .padding(.top, 12)
            }

            if store.shipGroups.isEmpty {
                emptyFilterResult
            } else {
                let columnWidth = max((shipGridWidth - Self.cardSpacing) / 2, 0)
                LazyVGrid(columns: columns, spacing: Self.cardSpacing) {
                    ForEach(store.shipGroups) { group in
                        NavigationLink(value: group) {
                            ShipThumbnail(group: group, columnWidth: columnWidth)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.width
                } action: { newWidth in
                    shipGridWidth = newWidth
                }
                .padding(.horizontal)
                .padding(.top, 12)
            }

            summaryBar
                .padding()
        }
    }

    /// 筛选结果为空时的占位提示
    private var emptyFilterResult: some View {
        VStack(spacing: 8) {
            Image(systemName: "line.3.horizontal.decrease.circle")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("无匹配集装箱")
                .font(.headline)
            Text("请调整筛选条件")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }

    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Image(systemName: "square.and.arrow.down")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("尚未导入 BAPLIE 文件")
                .font(.headline)
            VStack(spacing: 6) {
                Text("点击左上角导入按钮，选择 .edi 文件以显示整个装载计划")
                Text("导入后点按导入按钮旁的过滤按钮，可以修改筛选项目，默认显示本港装货图")
                Text("筛选无误后点击下方统计栏内冷箱/危险品数字，以显示筛选后的冷箱/危险品列表")
                Text("在冷箱列表页面点按右上角导入按钮，以将显示的冷箱列表导入至特殊箱显示功能")
                Text("冷箱列表页左上角筛选按钮可筛选非空冷箱")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private var summaryBar: some View {
        HStack(spacing: 8) {
            StatCell(value: store.shipContainerCount, label: "总箱数", color: .blue)
            StatCell(value: store.shipReeferCount, label: "冷箱", color: .purple) {
                listSheet = .reefer
            }
            StatCell(value: store.shipDangerousCount, label: "危险品", color: .red) {
                listSheet = .dangerous
            }
        }
    }

    // MARK: - BAPLIE 导入

    private func handleBAPLIEImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let didAccess = url.startAccessingSecurityScopedResource()
            defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                guard let text = decodeText(data) else {
                    importAlertMessage = "导入失败：无法读取文件编码"
                    isShowingImportAlert = true
                    return
                }
                let parsed = try BAPLIEReader.parse(text)
                let summary = store.importBAPLIEContainers(parsed.containers, departurePort: parsed.departurePort)
                importAlertMessage = "已导入全船集装箱：\(summary.message(unit: "集装箱"))"
                isShowingImportAlert = true
            } catch {
                importAlertMessage = "导入失败：\(error.localizedDescription)"
                isShowingImportAlert = true
            }
        case .failure(let error):
            importAlertMessage = "导入失败：\(error.localizedDescription)"
            isShowingImportAlert = true
        }
    }

    private func decodeText(_ data: Data) -> String? {
        if let text = String(data: data, encoding: .utf8) { return text }
        if let text = String(data: data, encoding: .isoLatin1) { return text }
        return String(data: data, encoding: .ascii)
    }
}

// MARK: - 全船筛选栏

struct ShipFilterBar: View {
    @Environment(ReeferStore.self) private var store

    var body: some View {
        @Bindable var store = store
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("筛选", systemImage: "line.3.horizontal.decrease.circle")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("重置") {
                    store.shipFilter = store.defaultShipFilter()
                }
                .font(.caption)
            }

            HStack(spacing: 12) {
                portPicker(title: "POL", selection: $store.shipFilter.selectedPOL,
                           options: store.shipPOLOptions)
                portPicker(title: "POD", selection: $store.shipFilter.selectedPOD,
                           options: store.shipPODOptions)
            }

            HStack(spacing: 16) {
                Toggle("仅冷箱", isOn: $store.shipFilter.isReeferOnly)
                    .tint(.purple)
                Toggle("仅危险品", isOn: $store.shipFilter.isDangerousOnly)
                    .tint(.red)
            }
            .font(.subheadline)
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 12))
    }

    private func portPicker(title: String, selection: Binding<String?>, options: [String]) -> some View {
        Picker(title, selection: selection) {
            Text("全部").tag(nil as String?)
            ForEach(options, id: \.self) { port in
                Text(port).tag(port as String?)
            }
        }
        .pickerStyle(.menu)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 全船冷箱/危险品列表

enum FullShipListKind: String, Identifiable {
    case reefer
    case dangerous

    var id: String { rawValue }

    var title: String {
        switch self {
        case .reefer: return "全船冷箱"
        case .dangerous: return "全船危险品"
        }
    }
}

struct FullShipContainerListView: View {
    @Environment(ReeferStore.self) private var store
    let kind: FullShipListKind
    @State private var isShowingImportAlert = false
    @State private var importAlertMessage = ""
    /// 仅显示有温度的冷箱（仅对冷箱列表生效，非持久化）
    @State private var showTemperatureOnly = false

    /// 原始列表（store 全船筛选后的结果）
    private var baseContainers: [ShipContainer] {
        switch kind {
        case .reefer: return store.shipReeferContainers
        case .dangerous: return store.shipDangerousContainers
        }
    }

    /// 展示列表：冷箱列表可再按“是否有温度”过滤；危险品不适用
    private var containers: [ShipContainer] {
        if kind == .reefer && showTemperatureOnly {
            return baseContainers.filter { $0.temperature != nil }
        }
        return baseContainers
    }

    var body: some View {
        List {
            if containers.isEmpty {
                Text("无匹配集装箱")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            } else {
                ForEach(containers) { container in
                    ShipContainerRow(container: container)
                }
            }
        }
        .navigationTitle("\(kind.title)（\(containers.count) 个）")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if kind == .reefer {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showTemperatureOnly.toggle()
                    } label: {
                        Image(systemName: showTemperatureOnly
                              ? "line.3.horizontal.decrease.circle.fill"
                              : "line.3.horizontal.decrease.circle")
                    }
                    .accessibilityLabel("仅显示非空冷箱")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        importToSpecialList()
                    } label: {
                        Image(systemName: "square.and.arrow.down.on.square")
                    }
                    .accessibilityLabel("导入到特殊箱列表")
                    .disabled(containers.isEmpty)
                }
            }
        }
        .alert("导入结果", isPresented: $isShowingImportAlert) {
            Button("好", role: .cancel) {}
        } message: {
            Text(importAlertMessage)
        }
    }

    /// 将当前列表（筛选后的可见冷箱）导入到特殊箱列表（整体覆盖）
    private func importToSpecialList() {
        let summary = store.importShipReefersToSpecialList(containers)
        importAlertMessage = "已导入冷箱：\(summary.message(unit: "冷箱"))；已覆盖特殊箱列表冷箱数据，并清空危险品与修改记录"
        isShowingImportAlert = true
    }
}
