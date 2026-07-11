import Foundation

enum NavigationSection: String, CaseIterable, Identifiable, Hashable {
    case dashboard
    case topology
    case devices
    case operations
    case license
    case logs
    case diagnostics
    case help

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .dashboard:
            return "仪表盘"
        case .topology:
            return "拓扑图"
        case .diagnostics:
            return "诊断"
        case .devices:
            return "设备"
        case .operations:
            return "操作"
        case .license:
            return "授权"
        case .logs:
            return "日志"
        case .help:
            return "帮助"
        }
    }

    var subtitle: String {
        switch self {
        case .dashboard:
            return "网关总览"
        case .topology:
            return "链路状态"
        case .diagnostics:
            return "测速排障"
        case .devices:
            return "近似活跃"
        case .operations:
            return "启停与自启"
        case .license:
            return "试用与收费"
        case .logs:
            return "状态输出"
        case .help:
            return "使用说明"
        }
    }

    var systemImage: String {
        switch self {
        case .dashboard:
            return "gauge.with.dots.needle.67percent"
        case .topology:
            return "point.3.connected.trianglepath.dotted"
        case .diagnostics:
            return "stethoscope"
        case .devices:
            return "desktopcomputer.and.macbook"
        case .operations:
            return "switch.2"
        case .license:
            return "key.fill"
        case .logs:
            return "doc.text.magnifyingglass"
        case .help:
            return "questionmark.circle"
        }
    }
}
