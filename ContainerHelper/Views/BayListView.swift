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
    @State private var isShowingClearConfirm = false

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if store.isSpecialCargoEmpty {
                    emptyStateView
                } else {
                    List {
                        if store.isShowingSampleData {
                            sampleDataBanner
                        }
                        summarySection
                        searchSection
                        if searchText.isEmpty {
                            groupsSection
                        } else {
                            searchResultsSection
                        }
                    }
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
                        isShowingImporter = true
                    } label: {
                        Image(systemName: "square.and.arrow.down")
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
                handleImport(result)
            }
            .alert("导入结果", isPresented: $isShowingImportAlert) {
                Button("好", role: .cancel) {}
            } message: {
                Text(importAlertMessage)
            }
            .alert("确认清除", isPresented: $isShowingClearConfirm) {
                Button("取消", role: .cancel) {}
                Button("清除", role: .destructive) {
                    store.clearSpecialCargoData()
                }
            } message: {
                Text("将清空特殊箱的冷箱、危险品与修改记录，且不可撤销。")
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

    // MARK: - 空态与示例数据提示

    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Image(systemName: "shippingbox")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("尚未导入特殊箱数据")
                .font(.headline)
            VStack(spacing: 6) {
                Text("请从全船集装箱界面导入冷箱数据，以供显示")
                Text("或点击左上角导入按钮，选择 COSCO版「装船检查表」或「危险货物检查记录」的 .xlsx 文件")
                Text("冷箱的温度与位置可在详情页修改，并自动记录修改留痕")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)

            HStack(spacing: 12) {
                Button {
                    isShowingImporter = true
                } label: {
                    Label("导入数据", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.borderedProminent)

                Button {
                    store.loadSampleData()
                } label: {
                    Label("载入示例数据", systemImage: "shippingbox.and.arrow.backward")
                }
                .buttonStyle(.bordered)
            }
            .padding(.top, 8)

            Text("示例数据仅用于演示，非真实配载")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private var sampleDataBanner: some View {
        Section {
            HStack(spacing: 8) {
                Label("示例数据 · 非真实配载", systemImage: "info.circle")
                    .font(.subheadline)
                    .foregroundStyle(.orange)
                Spacer()
                Button("清除") {
                    isShowingClearConfirm = true
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.red)
            }
        }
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
                    guard let index = store.layout.groupIndex(forBay: container.bay) else { return }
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
                let wasSample = store.isShowingSampleData
                let summary = store.importDangerousContainers(dangerous)
                var message = summary.message(unit: "危险品箱")
                if wasSample { message += "；已清除示例冷箱" }
                showImportMessage(message)
            } else {
                showImportMessage("未找到「装船检查表」或「危险货物检查记录」工作表")
            }
        } catch {
            showImportError(error)
        }
    }

}
