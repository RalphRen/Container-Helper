//
//  XLSXReader.swift
//  ContainerHelper
//
//  读取 .xlsx 文件（ZIP + XML），并解析「装船检查表」为冷箱数据。
//

import Foundation
import zlib

// MARK: - 错误

enum XLSXReaderError: Error, LocalizedError {
    case invalidArchive
    case sheetNotFound(String)
    case sheetTooLarge

    var errorDescription: String? {
        switch self {
        case .invalidArchive: return "文件不是有效的 .xlsx 文件"
        case .sheetNotFound(let name): return "未找到工作表「\(name)」"
        case .sheetTooLarge: return "工作表超出支持范围（单元格数量过多）"
        }
    }
}

// MARK: - XLSX 读取

enum XLSXReader {

    /// 返回工作簿中所有工作表名称（用于判断导入的文件属于冷箱还是危险品）
    static func sheetNames(in data: Data) throws -> [String] {
        let files = try unzip(data)
        guard let workbook = files["xl/workbook.xml"] else { throw XLSXReaderError.invalidArchive }
        return Array(parseSheetNames(workbook).keys)
    }

    /// 读取指定工作表，返回二维数组（行 × 列，值为字符串或 nil）
    static func cells(in data: Data, sheetName: String) throws -> [[String?]] {
        let files = try unzip(data)

        guard let workbook = files["xl/workbook.xml"] else { throw XLSXReaderError.invalidArchive }
        let nameToRId = parseSheetNames(workbook)
        guard let rId = nameToRId[sheetName] else { throw XLSXReaderError.sheetNotFound(sheetName) }

        guard let rels = files["xl/_rels/workbook.xml.rels"] else { throw XLSXReaderError.invalidArchive }
        let ridToTarget = parseRelationships(rels)
        guard let target = ridToTarget[rId] else { throw XLSXReaderError.sheetNotFound(sheetName) }

        let sheetPath = "xl/" + target
        guard let sheet = files[sheetPath] else { throw XLSXReaderError.sheetNotFound(sheetName) }

        let sharedStrings = parseSharedStrings(files["xl/sharedStrings.xml"])
        return try parseSheet(sheet, sharedStrings: sharedStrings)
    }

    // MARK: - ZIP 解包

    private struct ZipEntry {
        let name: String
        let method: Int
        let compressedSize: Int
        let uncompressedSize: Int
        let localHeaderOffset: Int
    }

    /// S2：单个条目最大解压后大小（防恶意文件一次性分配耗尽内存）
    static let maxEntrySize = 256 * 1024 * 1024
    /// S2：工作表最大单元格总数（约 16 MB 内存），超出即视为异常
    static let maxSheetCells = 2_000_000

    private static func unzip(_ data: Data) throws -> [String: Data] {
        let b = [UInt8](data)
        guard let eocd = findEOCD(b) else { throw XLSXReaderError.invalidArchive }
        // S1：所有偏移与长度读取均做边界校验，损坏文件抛错而非崩溃
        guard eocd + 22 <= b.count,
              let count = u16(b, eocd + 10),
              let cdOffset = u32(b, eocd + 16),
              cdOffset >= 0, cdOffset < b.count else {
            throw XLSXReaderError.invalidArchive
        }

        var entries: [ZipEntry] = []
        var pos = cdOffset
        for _ in 0..<count {
            guard pos + 46 <= b.count, u32(b, pos) == 0x02014b50 else { break }
            guard let method = u16(b, pos + 10),
                  let csize = u32(b, pos + 20),
                  let usize = u32(b, pos + 24),
                  let nameLen = u16(b, pos + 28),
                  let extraLen = u16(b, pos + 30),
                  let commentLen = u16(b, pos + 32),
                  let localOffset = u32(b, pos + 42) else { break }
            let nameStart = pos + 46
            let nameEnd = nameStart + nameLen
            guard nameEnd <= b.count else { break }
            let name = String(bytes: b[nameStart..<nameEnd], encoding: .utf8) ?? ""
            entries.append(ZipEntry(name: name, method: method, compressedSize: csize,
                                    uncompressedSize: usize, localHeaderOffset: localOffset))
            pos += 46 + nameLen + extraLen + commentLen
        }

        var files: [String: Data] = [:]
        for e in entries {
            if let content = extract(b, entry: e) {
                files[e.name] = content
            }
        }
        return files
    }

    private static func findEOCD(_ b: [UInt8]) -> Int? {
        guard b.count >= 22 else { return nil }
        var i = b.count - 22
        while i >= 0 {
            if b[i] == 0x50 && b[i+1] == 0x4b && b[i+2] == 0x05 && b[i+3] == 0x06 {
                // 校验注释长度与文件末尾对齐，避免数据中的伪签名被误认
                if let commentLen = u16(b, i + 20), i + 22 + commentLen == b.count {
                    return i
                }
            }
            i -= 1
        }
        return nil
    }

    private static func extract(_ b: [UInt8], entry: ZipEntry) -> Data? {
        let pos = entry.localHeaderOffset
        guard pos >= 0, pos + 30 <= b.count, u32(b, pos) == 0x04034b50,
              let nameLen = u16(b, pos + 26),
              let extraLen = u16(b, pos + 28) else { return nil }
        let dataStart = pos + 30 + nameLen + extraLen
        let end = dataStart + entry.compressedSize
        guard dataStart <= b.count, end <= b.count else { return nil }
        let compressed = Array(b[dataStart..<end])
        if entry.method == 0 {
            return Data(compressed)
        } else if entry.method == 8 {
            return inflateRaw(Data(compressed), uncompressedSize: entry.uncompressedSize)
        }
        return nil
    }

    /// 原始 DEFLATE 解压（ZIP method 8）
    private static func inflateRaw(_ compressed: Data, uncompressedSize: Int) -> Data? {
        guard uncompressedSize > 0 else { return Data() }
        // S2：拒绝异常巨大的条目，防止一次性分配耗尽内存
        guard uncompressedSize <= XLSXReader.maxEntrySize else { return nil }
        var stream = z_stream()
        guard inflateInit2_(&stream, -15, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
            return nil
        }
        defer { inflateEnd(&stream) }

        var output = Data(count: uncompressedSize)
        var status: Int32 = Z_OK

        compressed.withUnsafeBytes { (srcRaw: UnsafeRawBufferPointer) in
            output.withUnsafeMutableBytes { (dstRaw: UnsafeMutableRawBufferPointer) in
                let src = srcRaw.bindMemory(to: UInt8.self)
                let dst = dstRaw.bindMemory(to: UInt8.self)
                stream.next_in = UnsafeMutablePointer(mutating: src.baseAddress)
                stream.avail_in = uInt(src.count)
                stream.next_out = dst.baseAddress
                stream.avail_out = uInt(dst.count)
                status = inflate(&stream, Z_FINISH)
            }
        }

        guard status == Z_STREAM_END else { return nil }
        let written = uncompressedSize - Int(stream.avail_out)
        output.removeSubrange(written..<uncompressedSize)
        return output
    }

    // MARK: - 字节读取（小端）

    private static func u16(_ b: [UInt8], _ i: Int) -> Int? {
        guard i >= 0, i + 1 < b.count else { return nil }
        return Int(b[i]) | (Int(b[i+1]) << 8)
    }

    private static func u32(_ b: [UInt8], _ i: Int) -> Int? {
        guard i >= 0, i + 3 < b.count else { return nil }
        return Int(b[i]) | (Int(b[i+1]) << 8) | (Int(b[i+2]) << 16) | (Int(b[i+3]) << 24)
    }

    // MARK: - XML 解析

    private static func parseSheetNames(_ data: Data) -> [String: String] {
        final class P: NSObject, XMLParserDelegate {
            var map: [String: String] = [:]
            func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                        qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
                if elementName == "sheet", let name = attributeDict["name"],
                   let rid = attributeDict["r:id"] ?? attributeDict["id"] {
                    map[name] = rid
                }
            }
        }
        let p = P()
        let parser = XMLParser(data: data)
        parser.delegate = p
        parser.parse()
        return p.map
    }

    private static func parseRelationships(_ data: Data) -> [String: String] {
        final class P: NSObject, XMLParserDelegate {
            var map: [String: String] = [:]
            func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                        qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
                if elementName == "Relationship", let id = attributeDict["Id"], let target = attributeDict["Target"] {
                    map[id] = target
                }
            }
        }
        let p = P()
        let parser = XMLParser(data: data)
        parser.delegate = p
        parser.parse()
        return p.map
    }

    private static func parseSharedStrings(_ data: Data?) -> [String] {
        guard let data else { return [] }
        final class P: NSObject, XMLParserDelegate {
            var strings: [String] = []
            private var current = ""
            private var inSi = false
            private var inT = false
            func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                        qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
                if elementName == "si" { current = ""; inSi = true }
                // S3：不再于每个 <t> 重置 current，同一 <si> 内的多段文本累加
                else if elementName == "t" && inSi { inT = true }
            }
            func parser(_ parser: XMLParser, foundCharacters string: String) {
                if inT { current += string }
            }
            func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
                        qualifiedName qName: String?) {
                if elementName == "t" { inT = false }
                else if elementName == "si" { strings.append(current); inSi = false }
            }
        }
        let p = P()
        let parser = XMLParser(data: data)
        parser.delegate = p
        parser.parse()
        return p.strings
    }

    private static func parseSheet(_ data: Data, sharedStrings: [String]) throws -> [[String?]] {
        final class P: NSObject, XMLParserDelegate {
            let sharedStrings: [String]
            var grid: [Int: [Int: String?]] = [:]
            private var cellRef = ""
            private var cellType: String?
            private var inV = false
            private var valueText = ""
            private var inInline = false
            private var inInlineT = false
            private var inlineText = ""
            /// S2：单元格总数上限保护，超出则中止解析
            private var cellCount = 0
            /// 供外部 parseSheet 主体读取，须保持 internal 可见性
            var overflowed = false

            init(sharedStrings: [String]) { self.sharedStrings = sharedStrings }

            func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                        qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
                if elementName == "c" {
                    cellRef = attributeDict["r"] ?? ""
                    cellType = attributeDict["t"]
                    valueText = ""
                    inlineText = ""
                } else if elementName == "v" {
                    inV = true
                    valueText = ""
                } else if elementName == "is" {
                    inInline = true
                } else if elementName == "t" && inInline {
                    inInlineT = true
                }
            }

            func parser(_ parser: XMLParser, foundCharacters string: String) {
                if inV { valueText += string }
                if inInlineT { inlineText += string }
            }

            func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
                        qualifiedName qName: String?) {
                if elementName == "v" {
                    inV = false
                } else if elementName == "t" {
                    inInlineT = false
                } else if elementName == "is" {
                    inInline = false
                } else if elementName == "c" {
                    cellCount += 1
                    if cellCount > XLSXReader.maxSheetCells {
                        overflowed = true
                        return
                    }
                    let (r, c) = Self.parseRef(cellRef)
                    var value: String? = nil
                    if cellType == "s" {
                        if let idx = Int(valueText), idx >= 0, idx < sharedStrings.count {
                            value = sharedStrings[idx]
                        }
                    } else if cellType == "inlineStr" {
                        value = inlineText
                    } else {
                        value = valueText.isEmpty ? nil : valueText
                    }
                    grid[r, default: [:]][c] = value
                }
            }

            /// S1/S2：超出 Excel 上限后停止增长，防止 Int 溢出；越界单元格由上层丢弃
            static func parseRef(_ ref: String) -> (Int, Int) {
                var col = 0, row = 0
                for ch in ref.utf8 {
                    if ch >= 65 && ch <= 90 {
                        if col <= 16_384 { col = col * 26 + Int(ch - 64) }
                    } else if ch >= 48 && ch <= 57 {
                        if row <= 1_048_576 { row = row * 10 + Int(ch - 48) }
                    }
                }
                return (max(row - 1, 0), max(col - 1, 0))
            }
        }

        let p = P(sharedStrings: sharedStrings)
        let parser = XMLParser(data: data)
        parser.delegate = p
        parser.parse()

        // S2：按实际行列范围校验总单元格数，防止超大二维数组分配
        guard !p.overflowed else { throw XLSXReaderError.sheetTooLarge }
        let maxRow = p.grid.keys.max() ?? -1
        let maxCol = p.grid.values.flatMap(\.keys).max() ?? -1
        guard maxRow >= 0, maxCol >= 0 else { return [] }
        guard (maxRow + 1) * (maxCol + 1) <= XLSXReader.maxSheetCells else {
            throw XLSXReaderError.sheetTooLarge
        }

        var result = Array(repeating: Array(repeating: String?.none, count: maxCol + 1), count: maxRow + 1)
        for (r, rowCells) in p.grid {
            for (c, v) in rowCells {
                result[r][c] = v
            }
        }
        return result
    }
}

// MARK: - 工作表列映射配置

/// 冷箱字段角色
enum ReeferField: Hashable {
    /// 箱号
    case number
    /// 积载位置
    case position
    /// 设定温度
    case temperature
    /// 通风
    case ventilation
}

/// 危险品字段角色
enum DangerousField: Hashable {
    /// 积载位置
    case position
    /// 箱主代码（4 位）
    case ownerCode
    /// 序列号（7 位）
    case serial
    /// UN NO./IMO CLASS
    case unClass
    /// 装港 / 卸港
    case port
}

/// 表头识别的最低命中字段数：某行命中字段数低于此值不被采信，整体回退方案 A。
fileprivate let minimumHeaderHits = 2

/// 表头文本归一化：忽略大小写，仅保留字母与数字（去空格、标点、括号），
/// 使 "CNTR  NO"、"SETTING TEMP."、"VENT (Cbm/H)"、"S.T." 等能与关键字稳定匹配。
fileprivate func normalizedHeaderText(_ s: String) -> String {
    s.uppercased().filter { $0.isLetter || $0.isNumber }
}

/// 单个工作表的「角色 → 列号」映射；表名（可含别名）也集中在此，便于后续改名。
struct SheetLayout<Field: Hashable> {
    /// 工作表名（可含别名）
    let sheetNames: [String]
    /// 角色 → 0-based 列号（兜底；固定字段也取此值）
    let columns: [Field: Int]
    /// 表头关键字：角色 → 关键字列表（只列可自动识别的字段）
    let headerKeywords: [Field: [String]]
    /// 显式固定字段：即使命中关键字也不自动覆盖，始终使用 columns
    let pinnedFields: Set<Field>

    init(sheetNames: [String],
         columns: [Field: Int],
         headerKeywords: [Field: [String]] = [:],
         pinnedFields: Set<Field> = []) {
        self.sheetNames = sheetNames
        self.columns = columns
        self.headerKeywords = headerKeywords
        self.pinnedFields = pinnedFields
    }

    func column(_ field: Field) -> Int? { columns[field] }

    /// 在给定工作表名列表中，返回第一个命中的工作表名；无命中返回 nil
    func matchingSheet(in names: [String]) -> String? {
        names.first { sheetNames.contains($0) }
    }

    /// 方案 B：扫描前 maxHeaderRows 行，按关键字把表头文字映射为角色列号；
    /// 命中且非固定字段覆盖兜底列号，其余回退 columns。
    func resolveColumns(cells: [[String?]], maxHeaderRows: Int = 15) -> [Field: Int] {
        var map = columns
        let detected = Self.detectHeader(cells: cells,
                                         keywords: headerKeywords,
                                         maxRows: maxHeaderRows,
                                         minHits: minimumHeaderHits)
        for (field, col) in detected where !pinnedFields.contains(field) {
            map[field] = col
        }
        return map
    }

    /// 在前 maxRows 行中寻找「命中关键字最多」的表头行；命中数 >= minHits 才采信。
    private static func detectHeader(cells: [[String?]],
                                     keywords: [Field: [String]],
                                     maxRows: Int,
                                     minHits: Int) -> [Field: Int] {
        let normalized = keywords.mapValues { $0.map(normalizedHeaderText) }
        var best: [Field: Int] = [:]
        var bestScore = 0
        for row in cells.prefix(maxRows) {
            var hit: [Field: Int] = [:]
            for (field, keys) in normalized {
                for (col, raw) in row.enumerated() {
                    guard let raw, !raw.isEmpty else { continue }
                    let text = normalizedHeaderText(raw)
                    guard !text.isEmpty else { continue }
                    if keys.contains(where: { text.contains($0) }) {
                        hit[field] = col
                        break
                    }
                }
            }
            if hit.count > bestScore {
                best = hit
                bestScore = hit.count
            }
        }
        return bestScore >= minHits ? best : [:]
    }
}

/// 冷箱工作表布局（列号为 0-based）
enum ReeferLayout {
    /// 装船检查表：B=箱号 C=位置 E=设定温度 I=通风
    static let checkSheet: SheetLayout<ReeferField> = SheetLayout(
        sheetNames: ["装船检查表"],
        columns: [.number: 1, .position: 2, .temperature: 4, .ventilation: 8],
        headerKeywords: [
            .number: ["CNTR NO", "箱号"],
            .position: ["PSTN", "位置"],
            .ventilation: ["VENT", "通风"],
        ],
        pinnedFields: [.temperature])

    /// 冷箱（全船清单）：B=位置 C=箱号 F=温度 J=通风
    static let reeferList: SheetLayout<ReeferField> = SheetLayout(
        sheetNames: ["冷箱"],
        columns: [.number: 2, .position: 1, .temperature: 5, .ventilation: 9],
        headerKeywords: [
            .number: ["CNTR NO", "箱号"],
            .position: ["CELL NO", "位置"],
            .temperature: ["S.T.", "设定温度"],
            .ventilation: ["VENT", "通风"],
        ])
}

/// 危险品工作表布局（列号为 0-based）
enum DangerousLayout {
    /// 危险货物检查记录：A=位置 B=箱主码 C=序列号 D=UN/CLASS F=装港/卸港
    static let checkSheet: SheetLayout<DangerousField> = SheetLayout(
        sheetNames: ["危险货物检查记录"],
        columns: [.position: 0, .ownerCode: 1, .serial: 2, .unClass: 3, .port: 5],
        headerKeywords: [
            .position: ["积载位置", "位置"],
            .unClass: ["UN NO./IMO CLASS"],
            .port: ["装港 / 卸港"],
        ],
        pinnedFields: [.ownerCode, .serial])
}

// MARK: - 装船检查表 → 冷箱

enum ReeferImporter {
    /// 解析「装船检查表」单元格：
    static func parseCheckSheet(cells: [[String?]]) -> [ReeferContainer] {
        parseReeferRows(cells: cells, layout: ReeferLayout.checkSheet)
    }

    /// 解析「冷箱」工作表（全船冷箱清单）单元格：
    static func parseReeferListSheet(cells: [[String?]]) -> [ReeferContainer] {
        parseReeferRows(cells: cells, layout: ReeferLayout.reeferList)
    }

    /// R3：通用冷箱行解析（列索引可配置），两种工作表共用；
    /// 位置统一由 StowagePosition 解析校验（5–6 位纯数字），异常行跳过。
    private static func parseReeferRows(cells: [[String?]],
                                        layout: SheetLayout<ReeferField>) -> [ReeferContainer] {
        let columns = layout.resolveColumns(cells: cells)
        guard let numberColumn = columns[.number],
              let positionColumn = columns[.position],
              let temperatureColumn = columns[.temperature],
              let ventilationColumn = columns[.ventilation],
              let maxColumn = [numberColumn, positionColumn,
                               temperatureColumn, ventilationColumn].max() else {
            return []
        }

        var result: [ReeferContainer] = []
        for row in cells {
            guard row.count > maxColumn else { continue }
            let number = cell(row, numberColumn)
            let posText = cell(row, positionColumn)
            guard !number.isEmpty, !posText.isEmpty else { continue }
            guard let parsedPosition = StowagePosition(parsing: posText) else { continue }

            let temp = Double(cell(row, temperatureColumn))
            let vent = parseVentilation(cell(row, ventilationColumn))

            result.append(ReeferContainer(containerNumber: number,
                                          bay: parsedPosition.bay,
                                          row: parsedPosition.row,
                                          tier: parsedPosition.tier,
                                          temperature: temp,
                                          ventilation: vent))
        }
        return result
    }

    private static func cell(_ row: [String?], _ index: Int) -> String {
        guard index < row.count, let value = row[index] else { return "" }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parseVentilation(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        let lower = trimmed.lowercased()
        if lower == "close" || lower == "closed" || trimmed == "关" {
            return "关"
        }
        return trimmed
    }
}

// MARK: - 危险货物检查记录 → 危险品箱

enum DangerousImporter {
    /// 解析「危险货物检查记录」单元格：
    static func parseCheckSheet(cells: [[String?]]) -> [DangerousContainer] {
        let layout = DangerousLayout.checkSheet
        let columns = layout.resolveColumns(cells: cells)
        guard let positionColumn = columns[.position],
              let ownerColumn = columns[.ownerCode],
              let serialColumn = columns[.serial],
              let unClassColumn = columns[.unClass],
              let portColumn = columns[.port],
              let maxColumn = [positionColumn, ownerColumn, serialColumn,
                               unClassColumn, portColumn].max() else {
            return []
        }

        var result: [DangerousContainer] = []
        for row in cells {
            guard row.count > maxColumn else { continue }
            let position = cell(row, positionColumn)
            let owner = cell(row, ownerColumn)
            let serial = padSerial(cell(row, serialColumn))
            let unClass = cell(row, unClassColumn)
            let port = cell(row, portColumn)

            let number = owner + serial
            // L6：跳过表头、空行与合计行：必须有箱号且积载位置为 5/6 位纯数字
            guard !number.isEmpty else { continue }
            guard let parsedPosition = StowagePosition(parsing: position),
                  Int(position) ?? 0 > 0 else { continue }

            let bay = parsedPosition.bay
            let rowStr = parsedPosition.row
            let tier = parsedPosition.tier

            result.append(DangerousContainer(
                containerNumber: number,
                bay: bay,
                row: rowStr,
                tier: tier,
                unNoImoClass: unClass,
                loadUnloadPort: port
            ))
        }
        return result
    }

    private static func cell(_ row: [String?], _ index: Int) -> String {
        guard index < row.count, let value = row[index] else { return "" }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// S5：序列号补全为 7 位。纯字符串补零、不经过 Int 转换，
    /// 避免超长数字溢出后被错误转换为 "0000000"；超 7 位异常值原样保留。
    private static func padSerial(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, t.allSatisfy({ $0.isNumber }) else { return t }
        guard t.count <= 7 else { return t }
        return String(repeating: "0", count: 7 - t.count) + t
    }
}
