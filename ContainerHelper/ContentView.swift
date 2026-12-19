//
//  ContentView.swift
//  ContainerHelper
//
//  应用根视图：注入数据仓库，并在「特殊箱」与「全船集装箱」两个界面间切换。
//

import SwiftUI

/// 主界面模式：特殊箱（Excel） / 全船集装箱（BAPLIE）
enum AppMode: String {
    case specialCargo
    case fullShip
}

struct ContentView: View {
    @State private var store = ReeferStore()
    @AppStorage("appMode") private var appModeRaw = AppMode.fullShip.rawValue

    private var appMode: AppMode {
        AppMode(rawValue: appModeRaw) ?? .fullShip
    }

    var body: some View {
        Group {
            switch appMode {
            case .specialCargo:
                BayListView()
            case .fullShip:
                FullShipOverviewView()
            }
        }
        .environment(store)
    }
}

// MARK: - 切换按钮

/// 在「特殊箱显示」与「全船集装箱显示」之间切换
struct ModeSwitchButton: View {
    @AppStorage("appMode") private var appModeRaw = AppMode.fullShip.rawValue

    var body: some View {
        Button {
            let current = AppMode(rawValue: appModeRaw) ?? .specialCargo
            appModeRaw = (current == .specialCargo ? AppMode.fullShip : AppMode.specialCargo).rawValue
        } label: {
            Image(systemName: "rectangle.split.2x1")
        }
    }
}

#Preview {
    ContentView()
}
