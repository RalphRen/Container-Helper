//
//  BayListView.swift
//  ContainerHelper
//
//  主界面：概览统计 → 搜索框 → 贝位组列表（统称 Bay02 / Bay06 …）。
//  搜索可输入全部或部分箱号；点击结果跳转到对应贝位组并打开该冷箱详情。
//

import SwiftUI
import UniformTypeIdentifiers

struct BayListView: View {
    @Environment(ReeferStore.self) private var store
    @State private var path = NavigationPath()
    @State private var searchText = ""
    @State private var isShowingImporter = false
    @State private var isShowingImportAlert = false
    @State private var importAlertMessage = ""
    @State private var isShowingFullShipConfirm = false
    @State private var hasLongPressed = false
    @State private var importMode = ImportMode.normal

    var body: some View {
        NavigationStack(path: $path) {
            List {
                summarySection
                searchSection
                if searchText.isEmpty {
                    groupsSection
                } else {
                    searchResultsSection
                }
            }
            .navigationTitle("特殊箱列表")
            .navigationDestination(for: BayGroup.self) { group in
                StowagePlanView(group: group)
            }
            .navigationDestination(for: ReeferContainer.self) { container in
                ReeferDetailView(container: container)
            }
            .navigationDestination(for: DangerousContainer.self) { container in
                DangerousDetailView(container: container)
            }
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button {
                        if hasLongPressed {
                            // 长按已触发，忽略随后的 touch-up 点按
                            hasLongPressed = false
                        } else {
                            importMode = .normal
                            isShowingImporter = true
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.down")
                    }
                    .simultaneousGesture(
                        LongPressGesture(minimumDuration: 0.5)
                            .onEnded { _ in
                                hasLongPressed = true
                                isShowingFullShipConfirm = true
                            }
                    )
                    .alert("提示", isPresented: $isShowingFullShipConfirm) {
                        Button("取消", role: .cancel) {
                            hasLongPressed = false
                        }
                        Button("确认") {
                            hasLongPressed = false
                            importMode = .fullShip
                            isShowingImporter = true
                        }
                    } message: {
                        Text("确认切换到全船冷箱显示功能")
                    }

                    NavigationLink {
                        ModificationLogView()
                    } label: {
                        Image(systemName: "clock.arrow.circlepath")
                    }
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
                          allowedContentTypes: [UTType(filenameExtension: "xlsx") ?? .spreadsheet],
                          allowsMultipleSelection: false) { result in
                switch importMode {
                case .normal:
                    handleImport(result)
                case .fullShip:
                    handleFullShipImport(result)
                }
            }
            .alert("导入结果", isPresented: $isShowingImportAlert) {
                Button("好", role: .cancel) {}
            } message: {
                Text(importAlertMessage)
            }
        }
    }

    private var visibleGroups: [BayGroup] {
        if store.layout.showsEmptyGroups { return store.groups }
        return store.groups.filter {
            !store.containers(in: $0).isEmpty || store.dangerousCount(in: $0) > 0
        }
    }

    private var searchResults: [ReeferContainer] {
        guard !searchText.isEmpty else { return [] }
        return store.containers
            .filter { $0.containerNumber.localizedCaseInsensitiveContains(searchText) }
            .sorted { $0.stowagePosition < $1.stowagePosition }
    }

    // MARK: - 概览统计

    private var summarySection: some View {
        Section {
            HStack(spacing: 8) {
                StatCell(value: store.totalContainerCount, label: "总箱数", color: .blue)
                if store.hasDangerousCargo {
                    StatCell(value: store.dangerousContainerCount, label: "危险品", color: .red)
                } else {
                    StatCell(value: store.groups.count, label: "贝位组", color: .indigo)
                }
                StatCell(value: store.twentyFootCount, label: "20 尺", color: .blue)
                StatCell(value: store.fortyFootCount, label: "40 尺", color: .purple)
            }
        }
    }

    // MARK: - 搜索框

    private var searchSection: some View {
        Section {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("输入箱号以搜索", text: $searchText)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: - 贝位组列表

    private var groupsSection: some View {
        Section {
            ForEach(visibleGroups) { group in
                NavigationLink(value: group) {
                    groupRow(group)
                }
            }
        }
    }

    // MARK: - 搜索结果

    private var searchResultsSection: some View {
        Section("搜索结果") {
            ForEach(searchResults) { container in
                Button {
                    let index = store.layout.groupIndex(forBay: container.bay)
                    path.append(BayGroup(index: index))
                    path.append(container)
                } label: {
                    GroupContainerRow(container: container)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func groupRow(_ group: BayGroup) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(group.displayName)
                    .font(.headline)
                groupSubtitle(group)
                    .font(.caption)
            }
            Spacer()
            Text("\(store.containers(in: group).count) 只")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func groupSubtitle(_ group: BayGroup) -> some View {
        HStack(spacing: 8) {
            if store.layout.isSpecial(group) {
                Text("仅 40 尺 \(store.fortyFootCount(in: group))").foregroundStyle(.purple)
            } else {
                Text("20 尺 \(store.twentyFootCount(in: group))").foregroundStyle(.blue)
                Text("40 尺 \(store.fortyFootCount(in: group))").foregroundStyle(.purple)
            }
            if store.hasDangerousCargo, store.dangerousCount(in: group) > 0 {
                Text("危险品 \(store.dangerousCount(in: group))").foregroundStyle(.red)
            }
        }
    }

    // MARK: - 导入

    /// R8：统一的导入提示消息展示
    private func showImportMessage(_ message: String) {
        importAlertMessage = message
        isShowingImportAlert = true
    }

    /// R8：统一的导入错误提示
    private func showImportError(_ error: Error) {
        showImportMessage("导入失败：\(error.localizedDescription)")
    }

    /// L3：统一的文件读取入口——处理文件选择结果、security-scoped 资源访问与错误提示
    private func loadXLSX(from result: Result<[URL], Error>) -> Data? {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return nil }
            let didAccess = url.startAccessingSecurityScopedResource()
            defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
            do {
                return try Data(contentsOf: url)
            } catch {
                showImportError(error)
                return nil
            }
        case .failure(let error):
            showImportError(error)
            return nil
        }
    }

    /// 普通导入：装船检查表 / 危险货物检查记录
    private func handleImport(_ result: Result<[URL], Error>) {
        // L3：文件读取与错误提示统一走 loadXLSX(from:)
        guard let data = loadXLSX(from: result) else { return }
        do {
            let sheets = try XLSXReader.sheetNames(in: data)

            if let sheet = ReeferLayout.checkSheet.matchingSheet(in: sheets) {
                let cells = try XLSXReader.cells(in: data, sheetName: sheet)
                let containers = ReeferImporter.parseCheckSheet(cells: cells)
                guard !containers.isEmpty else {
                    showImportMessage("未在「装船检查表」中解析到冷箱数据")
                    return
                }
                let summary = store.importContainers(containers)
                showImportMessage(summary.message(unit: "冷箱")
                    + "；已清空旧冷箱与危险品数据，可继续导入危险品数据")
            } else if let sheet = DangerousLayout.checkSheet.matchingSheet(in: sheets) {
                let cells = try XLSXReader.cells(in: data, sheetName: sheet)
                let dangerous = DangerousImporter.parseCheckSheet(cells: cells)
                guard !dangerous.isEmpty else {
                    showImportMessage("未在「危险货物检查记录」中解析到危险品数据")
                    return
                }
                let summary = store.importDangerousContainers(dangerous)
                showImportMessage(summary.message(unit: "危险品箱"))
            } else {
                showImportMessage("未找到「装船检查表」或「危险货物检查记录」工作表")
            }
        } catch {
            showImportError(error)
        }
    }

    /// 全船冷箱导入：读取所选文件的「冷箱」工作表并解析为全船冷箱数据
    private func handleFullShipImport(_ result: Result<[URL], Error>) {
        // L3：文件读取与错误提示统一走 loadXLSX(from:)
        guard let data = loadXLSX(from: result) else { return }
        do {
            let sheets = try XLSXReader.sheetNames(in: data)
            guard let sheet = ReeferLayout.reeferList.matchingSheet(in: sheets) else {
                showImportMessage("未找到「冷箱」工作表")
                return
            }
            let cells = try XLSXReader.cells(in: data, sheetName: sheet)
            let containers = ReeferImporter.parseReeferListSheet(cells: cells)
            guard !containers.isEmpty else {
                showImportMessage("未在「冷箱」工作表中解析到冷箱数据")
                return
            }
            let summary = store.importFullShipReefers(containers)
            showImportMessage("已切换到全船冷箱显示：\(summary.message(unit: "冷箱"))，已清空旧数据")
        } catch {
            showImportError(error)
        }
    }
}

// MARK: - 导入模式

private enum ImportMode {
    /// 普通导入：装船检查表 / 危险货物检查记录
    case normal
    /// 全船冷箱导入：冷箱工作表
    case fullShip
}
