//
//  BAPLIEReader.swift
//  ContainerHelper
//
//  读取 BAPLIE（UN/EDIFACT 积载图）报文，解析全船集装箱数据。
//

import Foundation

// MARK: - 错误

enum BAPLIEReaderError: Error, LocalizedError {
    case notBaplie
    case noContainers

    var errorDescription: String? {
        switch self {
        case .notBaplie: return "文件不是有效的 BAPLIE 报文"
        case .noContainers: return "未在 BAPLIE 报文中解析到集装箱数据"
        }
    }
}

// MARK: - 解析结果

struct BAPLIEParseResult {
    /// BAPLIE 版本，如 "1.x"、"2.x"、"3.x"
    var version: String
    /// 离港地（报文头部 LOC+5）
    var departurePort: String
    /// 全船集装箱数据
    var containers: [ShipContainer]
}

// MARK: - BAPLIE 读取

enum BAPLIEReader {

    /// 解析 BAPLIE 报文文本，返回全船集装箱数据
    static func parse(_ text: String) throws -> BAPLIEParseResult {
        let delimiters = syntaxDelimiters(text)
        let segments = splitSegments(text, delimiters: delimiters)
        let messageCode = unhMessageCode(segments: segments, delimiters: delimiters)
        guard field(0, in: messageCode).uppercased() == "BAPLIE" else {
            throw BAPLIEReaderError.notBaplie
        }
        let version = detectVersion(segments: segments, delimiters: delimiters, messageCode: messageCode)
        let containers = parseSegments(segments, delimiters: delimiters, version: version)
        guard !containers.isEmpty else { throw BAPLIEReaderError.noContainers }
        let departurePort = extractDeparturePort(segments: segments, delimiters: delimiters)
        return BAPLIEParseResult(version: version.rawValue,
                                 departurePort: departurePort,
                                 containers: containers)
    }

    /// 提取报文头部的离港地（LOC+5 限定符）
    private static func extractDeparturePort(segments: [String], delimiters: Delimiters) -> String {
        for segment in segments {
            let parts = split(segment, separator: delimiters.element, release: delimiters.release)
            guard field(0, in: parts) == "LOC" else { continue }
            let qualifier = components(field(1, in: parts), separator: delimiters.component, release: delimiters.release).first ?? ""
            if qualifier == "5" {
                let code = components(field(2, in: parts), separator: delimiters.component, release: delimiters.release).first ?? ""
                return code.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return ""
    }

    // MARK: - 内部类型

    /// EDIFACT 服务字符串（UNA 段定义的分隔符）
    private struct Delimiters {
        let segment: UInt8
        let element: UInt8
        let component: UInt8
        let release: UInt8
    }

    /// BAPLIE 版本（影响装/卸港、温度等段的位置 qualifier 规则）
    private enum BaplieVersion: String {
        case v1 = "1.x"
        case v2 = "2.x"
        case v3 = "3.x"
    }

    /// 单个危险品信息（DGS 段）
    private struct DangerousGoods {
        var imoClass: String
        var unNumber: String
    }

    /// 箱属性累加器：装/卸港、温度、危险品（可能先于或后于 EQD 出现）
    private struct Attributes {
        var pol = ""
        var pod = ""
        var temperatures: [String] = []
        var dangerousGoods: [DangerousGoods] = []
    }

    /// 待映射为 ShipContainer 的中间结构（EQD 段生成，后续段回填属性）
    private struct ContainerDraft {
        var containerNumber: String
        var isoType: String
        var attributes: Attributes
    }

    /// 一个积载位置（LOC+147）下的集装箱组
    private struct LocationGroup {
        var stowage: StowagePosition
        var defaults = Attributes()
        var containers: [ContainerDraft] = []
    }

    // MARK: - 分隔符与分段

    private static func syntaxDelimiters(_ text: String) -> Delimiters {
        var bytes = Array(text.utf8)
        // N1：先跳过 UTF-8 BOM，再识别 UNA，避免带 BOM 的自定义分隔符被误判为默认分隔符
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { bytes.removeFirst(3) }
        guard bytes.count >= 9,
              bytes[0] == 85, bytes[1] == 78, bytes[2] == 65 else {
            return Delimiters(segment: 39, element: 43, component: 58, release: 63)
        }
        return Delimiters(segment: bytes[8], element: bytes[4], component: bytes[3], release: bytes[6])
    }

    /// 按分隔符切分；遇到转义符时，保留其后一个字符为数据（还原转义）
    private static func split(_ text: String, separator: UInt8, release: UInt8) -> [String] {
        let bytes = Array(text.utf8)
        var fields: [String] = []
        var current: [UInt8] = []
        var index = 0

        while index < bytes.count {
            let value = bytes[index]
            if value == release, index + 1 < bytes.count {
                current.append(bytes[index + 1])
                index += 2
            } else if value == separator {
                fields.append(String(decoding: current, as: UTF8.self))
                current.removeAll(keepingCapacity: true)
                index += 1
            } else {
                current.append(value)
                index += 1
            }
        }
        fields.append(String(decoding: current, as: UTF8.self))
        return fields
    }

    private static func splitSegments(_ text: String, delimiters: Delimiters) -> [String] {
        var bytes = Array(text.utf8)
        if bytes.starts(with: [239, 187, 191]) { bytes.removeFirst(3) } // UTF-8 BOM
        if bytes.starts(with: [85, 78, 65]), bytes.count >= 9 { bytes.removeFirst(9) } // UNA 段

        var segments: [String] = []
        var current: [UInt8] = []
        var index = 0
        while index < bytes.count {
            let value = bytes[index]
            if value == delimiters.release, index + 1 < bytes.count {
                current.append(value)
                current.append(bytes[index + 1])
                index += 2
            } else if value == delimiters.segment {
                let segment = String(decoding: current, as: UTF8.self)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !segment.isEmpty { segments.append(segment) }
                current.removeAll(keepingCapacity: true)
                index += 1
            } else {
                current.append(value)
                index += 1
            }
        }
        let finalSegment = String(decoding: current, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !finalSegment.isEmpty { segments.append(finalSegment) }
        return segments
    }

    private static func field(_ index: Int, in fields: [String]) -> String {
        fields.indices.contains(index) ? fields[index] : ""
    }

    private static func components(_ value: String, separator: UInt8, release: UInt8) -> [String] {
        split(value, separator: separator, release: release)
    }

    // MARK: - 版本识别

    /// UNH 段中的消息标识组件（如 BAPLIE:D:95B:UN:SMDG20），无 UNH 时返回空数组
    private static func unhMessageCode(segments: [String], delimiters: Delimiters) -> [String] {
        let elementCharacter = String(decoding: [delimiters.element], as: UTF8.self)
        guard let unh = segments.first(where: { $0.hasPrefix("UNH" + elementCharacter) }) else { return [] }
        let unhParts = split(unh, separator: delimiters.element, release: delimiters.release)
        return components(field(2, in: unhParts), separator: delimiters.component, release: delimiters.release)
    }

    private static func detectVersion(
        segments: [String],
        delimiters: Delimiters,
        messageCode: [String]
    ) -> BaplieVersion {
        let messageType = field(0, in: messageCode).uppercased()
        let messageVersion = field(1, in: messageCode)
        let release = field(2, in: messageCode).uppercased()
        let association = field(4, in: messageCode).uppercased()
        let allText = segments.joined(separator: "\n").uppercased()

        if association.contains("SMDG3") || association.contains("BAPLIE3") ||
            association.contains("3.1.1") || release == "13B" {
            return .v3
        }
        if association.contains("SMDG2") || association.contains("BAPLIE2") || association.contains("2.2") {
            return .v2
        }
        if messageType == "BAPLIE" && (messageVersion == "1" || release == "911") {
            return .v1
        }
        if association.contains("BAPLIE15") || association.contains("BAPLIE1.5") || allText.contains("BAPLIE15") {
            return .v1
        }

        var locationQualifiers = Set<String>()
        for segment in segments {
            let parts = split(segment, separator: delimiters.element, release: delimiters.release)
            guard field(0, in: parts) == "LOC" else { continue }
            let qualifier = components(field(1, in: parts), separator: delimiters.component, release: delimiters.release).first ?? ""
            locationQualifiers.insert(qualifier)
        }

        if locationQualifiers.contains("6") && !locationQualifiers.contains("9") { return .v1 }
        if locationQualifiers.contains("9"), locationQualifiers.contains("12"), !locationQualifiers.contains("11") {
            return .v3
        }
        if locationQualifiers.contains("9"), locationQualifiers.contains("11") { return .v2 }
        if release.hasPrefix("13") { return .v3 }
        if release.hasPrefix("95") || locationQualifiers.contains("9") { return .v2 }
        return .v1
    }

    // MARK: - 位置解析

    /// 解析 SMDG 积载位置为舱位（bay/row/tier，经 StowagePosition 归一化补零）
    private static func parseLocation(_ locationCode: String, agency: String) -> StowagePosition? {
        let chars = Array(locationCode)
        let bay: String
        let row: String
        let tier: String
        if agency == "87", chars.count >= 9 {
            bay = String(chars[2..<5])
            row = String(chars[5..<7])
            tier = String(chars[7..<9])
        } else if chars.count >= 7 {
            bay = String(chars[0..<3])
            row = String(chars[3..<5])
            tier = String(chars[5..<7])
        } else {
            return nil
        }
        // N1：拒绝非纯 ASCII 数字的位置，避免被 StowagePosition 静默补零成 "00"
        guard StowagePosition.isValid(bay: bay, row: row, tier: tier) else { return nil }
        return StowagePosition(bay: bay, row: row, tier: tier)
    }

    // MARK: - 字段回填

    private static func parseTemperature(
        _ parts: [String],
        delimiters: Delimiters,
        version: BaplieVersion
    ) -> String? {
        let qualifier = field(1, in: parts)
        guard qualifier == "2" || (version == .v1 && qualifier == "1") else { return nil }
        let values = components(field(2, in: parts), separator: delimiters.component, release: delimiters.release)
        let temperature = field(0, in: values).trimmingCharacters(in: .whitespacesAndNewlines)
        return temperature.isEmpty ? nil : temperature
    }

    private static func attach(
        _ segment: String,
        to attributes: inout Attributes,
        version: BaplieVersion,
        delimiters: Delimiters
    ) {
        let parts = split(segment, separator: delimiters.element, release: delimiters.release)
        let tag = field(0, in: parts)
        let loadQualifier = version == .v1 ? "6" : "9"
        let dischargeQualifier = version == .v1 ? "12" : "11"

        if tag == "LOC" {
            let qualifier = components(field(1, in: parts), separator: delimiters.component, release: delimiters.release).first ?? ""
            let code = components(field(2, in: parts), separator: delimiters.component, release: delimiters.release).first ?? ""
            if qualifier == loadQualifier, !code.isEmpty { attributes.pol = code }
            if qualifier == dischargeQualifier, !code.isEmpty { attributes.pod = code }
        } else if tag == "TMP" {
            if let temperature = parseTemperature(parts, delimiters: delimiters, version: version) {
                attributes.temperatures.append(temperature)
            }
        } else if tag == "DGS" {
            let regulation = field(1, in: parts)
            let classCode = components(field(2, in: parts), separator: delimiters.component, release: delimiters.release).first ?? ""
            let unNumber = components(field(3, in: parts), separator: delimiters.component, release: delimiters.release).first ?? ""
            if regulation == "IMD", !classCode.isEmpty {
                attributes.dangerousGoods.append(DangerousGoods(imoClass: classCode, unNumber: unNumber))
            }
        }
    }

    // MARK: - 主解析

    private static func parseSegments(
        _ segments: [String],
        delimiters: Delimiters,
        version: BaplieVersion
    ) -> [ShipContainer] {
        var result: [ShipContainer] = []
        var group: LocationGroup?
        var currentContainerIndex: Int?

        func closeGroup() {
            guard let finished = group else { return }
            result.append(contentsOf: finished.containers.map { makeShipContainer($0, stowage: finished.stowage) })
            group = nil
            currentContainerIndex = nil
        }

        for segment in segments {
            let parts = split(segment, separator: delimiters.element, release: delimiters.release)
            let tag = field(0, in: parts)
            let qualifier = components(field(1, in: parts), separator: delimiters.component, release: delimiters.release).first ?? ""

            if tag == "LOC", qualifier == "147" {
                closeGroup()
                let locationComposite = components(field(2, in: parts), separator: delimiters.component, release: delimiters.release)
                let position = field(0, in: locationComposite)
                let agency = field(2, in: locationComposite)
                guard let stowage = parseLocation(position, agency: agency) else { continue }
                group = LocationGroup(stowage: stowage)
                continue
            }

            guard group != nil else { continue }

            if tag == "CNT", qualifier == "8" {
                closeGroup()
                continue
            }

            if tag == "EQD" {
                let equipmentType = field(1, in: parts)
                guard equipmentType == "CN", var activeGroup = group else {
                    currentContainerIndex = nil
                    continue
                }
                let equipmentId = components(field(2, in: parts), separator: delimiters.component, release: delimiters.release).first ?? ""
                let containerNumber = equipmentId.filter { !$0.isWhitespace }
                let isoType = components(field(3, in: parts), separator: delimiters.component, release: delimiters.release).first ?? ""
                guard !containerNumber.isEmpty else {
                    currentContainerIndex = nil
                    continue
                }
                activeGroup.containers.append(
                    ContainerDraft(containerNumber: containerNumber, isoType: isoType, attributes: activeGroup.defaults)
                )
                currentContainerIndex = activeGroup.containers.indices.last
                group = activeGroup
                continue
            }

            guard var activeGroup = group else { continue }
            if let index = currentContainerIndex, activeGroup.containers.indices.contains(index) {
                attach(segment, to: &activeGroup.containers[index].attributes, version: version, delimiters: delimiters)
            } else {
                attach(segment, to: &activeGroup.defaults, version: version, delimiters: delimiters)
            }
            group = activeGroup
        }

        closeGroup()
        return result
    }

    // MARK: - 中间结构 → ShipContainer

    private static func makeShipContainer(_ draft: ContainerDraft, stowage: StowagePosition) -> ShipContainer {
        ShipContainer(
            containerNumber: draft.containerNumber,
            bay: stowage.bay,
            row: stowage.row,
            tier: stowage.tier,
            isoType: draft.isoType,
            pol: draft.attributes.pol,
            pod: draft.attributes.pod,
            temperature: firstTemperature(draft.attributes.temperatures),
            unNoImoClass: makeUnNoImoClass(draft.attributes.dangerousGoods)
        )
    }

    /// 取第一个可解析为数字的温度值；温度格式随报文而异，此处按纯数值解析
    private static func firstTemperature(_ values: [String]) -> Double? {
        for value in values {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if let degrees = Double(trimmed) { return degrees }
        }
        return nil
    }

    private static func makeUnNoImoClass(_ goods: [DangerousGoods]) -> String {
        let unNumbers = unique(goods.map(\.unNumber).filter { !$0.isEmpty })
        let classes = unique(goods.map(\.imoClass).filter { !$0.isEmpty })
        var parts: [String] = []
        if !unNumbers.isEmpty { parts.append("UN " + unNumbers.joined(separator: "; ")) }
        if !classes.isEmpty { parts.append(classes.joined(separator: "; ")) }
        return parts.joined(separator: " / ")
    }

    private static func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }
}
