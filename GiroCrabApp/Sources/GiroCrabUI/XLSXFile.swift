import Foundation

/// A small writer for Excel files (Office Open XML): cells with formulas, styles, outline levels
/// and charts. No dependency: the parts are stored uncompressed in a ZIP.
struct XLSXFile {
    struct Style: Hashable {
        enum Number: Int { case general = 0, percent = 9, date = 14, euro = 164, month = 165 }
        var bold = false
        var italic = false
        var size = 11
        var color = "000000"
        var fill: String?
        var number = Number.general
        var indent = 0
        var centered = false
        var line = false
    }

    enum Value: Equatable {
        case text(String)
        case number(Double)
        /// Formula with the value it has now, so viewers without a calculation show it, too.
        case formula(String, Double)
        case textFormula(String, String)
        case blank
    }

    struct Cell { let column: Int; let value: Value; let style: Style }

    struct Row {
        var number: Int
        var cells: [Cell] = []
        var level = 0
        var height: Double?
    }

    struct Chart {
        enum Kind { case stackedColumns, bars, line, pie
            /// One bar per row, its parts add up to 100 %.
            case shares
            var isFlat: Bool { self == .bars || self == .shares }
        }
        struct Series { let name: String; let categories: String; let values: String; let color: String }
        let kind: Kind
        let title: String
        let series: [Series]
        /// Colours of the single pieces (pie, bars).
        var pointColors: [String] = []
        /// Column and row of the upper left corner, counted from 0, and the size in cells.
        let at: (column: Int, row: Int)
        var size: (columns: Int, rows: Int) = (8, 18)
    }

    struct Sheet {
        let name: String
        var widths: [Int: Double] = [:]
        var rows: [Row] = []
        /// First cell that scrolls, e.g. "D5".
        var freeze: (columns: Int, rows: Int)?
        /// Cells and the formula that colours them orange.
        var highlights: [(range: String, formula: String)] = []
        var autoFilter: String?
        var charts: [Chart] = []
        var landscape = true
    }

    var sheets: [Sheet] = []

    // MARK: - References

    /// 1 → A, 27 → AA.
    static func column(_ n: Int) -> String {
        var n = n, out = ""
        while n > 0 { out = String(UnicodeScalar(UInt8(65 + (n - 1) % 26))) + out; n = (n - 1) / 26 }
        return out
    }

    /// Sheet name as it stands in a formula.
    static func quoted(_ sheet: String) -> String { "'" + sheet.replacingOccurrences(of: "'", with: "''") + "'!" }

    /// Excel allows 31 characters without `[]:*?/\` and no name twice.
    static func sheetName(_ name: String, taken: [String]) -> String {
        let clean = String(name.map { "[]:*?/\\'".contains($0) ? " " : $0 }).trimmingCharacters(in: .whitespacesAndNewlines)
        let base = clean.isEmpty ? "Blatt" : clean
        var out = String(base.prefix(31)), n = 2
        while taken.contains(where: { $0.lowercased() == out.lowercased() }) { out = "\(base.prefix(27)) \(n)"; n += 1 }
        return out
    }

    /// Days since 30 December 1899 for an ISO day.
    static func serial(_ iso: String) -> Double? {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        guard let day = calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2])),
              let zero = calendar.date(from: DateComponents(year: 1899, month: 12, day: 30)) else { return nil }
        return (day.timeIntervalSince(zero) / 86_400).rounded()
    }

    static func escape(_ text: String) -> String {
        var out = ""
        for u in text.unicodeScalars {
            switch u {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            // control characters are not allowed in XML
            case _ where u.value < 32 && u != "\n" && u != "\t", "\u{FFFE}", "\u{FFFF}": continue
            default: out.unicodeScalars.append(u)
            }
        }
        return out
    }

    // MARK: - Parts

    private static let head = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
    private static let main = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
    private static let rel = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    private static let package = "http://schemas.openxmlformats.org/package/2006"

    func data() -> Data {
        var styles: [Style] = [Style()]
        var index: [Style: Int] = [Style(): 0]
        func id(_ s: Style) -> Int {
            if let i = index[s] { return i }
            styles.append(s); index[s] = styles.count - 1
            return styles.count - 1
        }
        var parts: [(String, String)] = []
        var types = "", chartNumber = 0, drawingNumber = 0
        for (i, sheet) in sheets.enumerated() {
            let n = i + 1
            var xml = Self.head + "<worksheet xmlns=\"\(Self.main)\" xmlns:r=\"\(Self.rel)\"><sheetPr><outlinePr summaryBelow=\"0\"/><pageSetUpPr fitToPage=\"1\"/></sheetPr>"
            xml += "<sheetViews><sheetView showGridLines=\"0\" workbookViewId=\"0\"\(i == 0 ? " tabSelected=\"1\"" : "")>"
            if let f = sheet.freeze {
                let pane = f.columns > 0 ? "bottomRight" : "bottomLeft"
                xml += "<pane \(f.columns > 0 ? "xSplit=\"\(f.columns)\" " : "")ySplit=\"\(f.rows)\" topLeftCell=\"\(Self.column(f.columns + 1))\(f.rows + 1)\" activePane=\"\(pane)\" state=\"frozen\"/><selection pane=\"\(pane)\"/>"
            }
            xml += "</sheetView></sheetViews><sheetFormatPr defaultRowHeight=\"15\" outlineLevelRow=\"\(sheet.rows.map(\.level).max() ?? 0)\"/>"
            if !sheet.widths.isEmpty {
                xml += "<cols>" + sheet.widths.sorted { $0.key < $1.key }.map { "<col min=\"\($0.key)\" max=\"\($0.key)\" width=\"\($0.value)\" customWidth=\"1\"/>" }.joined() + "</cols>"
            }
            xml += "<sheetData>"
            for row in sheet.rows.sorted(by: { $0.number < $1.number }) {
                xml += "<row r=\"\(row.number)\""
                if row.level > 0 { xml += " outlineLevel=\"\(row.level)\"" }
                if let h = row.height { xml += " ht=\"\(h)\" customHeight=\"1\"" }
                xml += ">"
                for c in row.cells.sorted(by: { $0.column < $1.column }) {
                    let start = "<c r=\"\(Self.column(c.column))\(row.number)\" s=\"\(id(c.style))\""
                    switch c.value {
                    case .blank: xml += start + "/>"
                    case .number(let v): xml += start + "><v>\(v)</v></c>"
                    case .text(let t): xml += start + " t=\"inlineStr\"><is><t xml:space=\"preserve\">\(Self.escape(t))</t></is></c>"
                    case .formula(let f, let v): xml += start + "><f>\(Self.escape(f))</f><v>\(v)</v></c>"
                    case .textFormula(let f, let v): xml += start + " t=\"str\"><f>\(Self.escape(f))</f><v>\(Self.escape(v))</v></c>"
                    }
                }
                xml += "</row>"
            }
            xml += "</sheetData>"
            if let filter = sheet.autoFilter { xml += "<autoFilter ref=\"\(filter)\"/>" }
            for (p, h) in sheet.highlights.enumerated() {
                xml += "<conditionalFormatting sqref=\"\(h.range)\"><cfRule type=\"expression\" dxfId=\"0\" priority=\"\(p + 1)\"><formula>\(Self.escape(h.formula))</formula></cfRule></conditionalFormatting>"
            }
            xml += "<pageMargins left=\"0.4\" right=\"0.4\" top=\"0.5\" bottom=\"0.5\" header=\"0.3\" footer=\"0.3\"/><pageSetup paperSize=\"9\" orientation=\"\(sheet.landscape ? "landscape" : "portrait")\" fitToHeight=\"0\"/>"
            if !sheet.charts.isEmpty {
                drawingNumber += 1
                xml += "<drawing r:id=\"rId1\"/>"
                parts.append(("xl/worksheets/_rels/sheet\(n).xml.rels", relations([("drawing", "../drawings/drawing\(drawingNumber).xml")])))
                var anchors = "", links: [(String, String)] = []
                for (k, chart) in sheet.charts.enumerated() {
                    chartNumber += 1
                    links.append(("chart", "../charts/chart\(chartNumber).xml"))
                    parts.append(("xl/charts/chart\(chartNumber).xml", Self.xml(chart)))
                    types += "<Override PartName=\"/xl/charts/chart\(chartNumber).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.drawingml.chart+xml\"/>"
                    anchors += "<xdr:twoCellAnchor><xdr:from><xdr:col>\(chart.at.column)</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>\(chart.at.row)</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from><xdr:to><xdr:col>\(chart.at.column + chart.size.columns)</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>\(chart.at.row + chart.size.rows)</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:to><xdr:graphicFrame macro=\"\"><xdr:nvGraphicFramePr><xdr:cNvPr id=\"\(k + 2)\" name=\"\(Self.escape(chart.title))\"/><xdr:cNvGraphicFramePr/></xdr:nvGraphicFramePr><xdr:xfrm><a:off x=\"0\" y=\"0\"/><a:ext cx=\"0\" cy=\"0\"/></xdr:xfrm><a:graphic><a:graphicData uri=\"http://schemas.openxmlformats.org/drawingml/2006/chart\"><c:chart xmlns:c=\"http://schemas.openxmlformats.org/drawingml/2006/chart\" r:id=\"rId\(k + 1)\"/></a:graphicData></a:graphic></xdr:graphicFrame><xdr:clientData/></xdr:twoCellAnchor>"
                }
                parts.append(("xl/drawings/drawing\(drawingNumber).xml", Self.head + "<xdr:wsDr xmlns:xdr=\"http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing\" xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\" xmlns:r=\"\(Self.rel)\">\(anchors)</xdr:wsDr>"))
                parts.append(("xl/drawings/_rels/drawing\(drawingNumber).xml.rels", relations(links)))
                types += "<Override PartName=\"/xl/drawings/drawing\(drawingNumber).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.drawing+xml\"/>"
            }
            parts.append(("xl/worksheets/sheet\(n).xml", xml + "</worksheet>"))
            types += "<Override PartName=\"/xl/worksheets/sheet\(n).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
        }
        let book = Self.head + "<workbook xmlns=\"\(Self.main)\" xmlns:r=\"\(Self.rel)\"><sheets>"
            + sheets.enumerated().map { "<sheet name=\"\(Self.escape($0.element.name))\" sheetId=\"\($0.offset + 1)\" r:id=\"rId\($0.offset + 1)\"/>" }.joined()
            + "</sheets>" + filterNames() + "<calcPr calcId=\"191029\" fullCalcOnLoad=\"1\"/></workbook>"
        let links = sheets.indices.map { ("worksheet", "worksheets/sheet\($0 + 1).xml") } + [("styles", "styles.xml")]
        let content = Self.head + "<Types xmlns=\"\(Self.package)/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/><Override PartName=\"/xl/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml\"/>\(types)</Types>"
        let all = [("[Content_Types].xml", content), ("_rels/.rels", relations([("officeDocument", "xl/workbook.xml")])),
                   ("xl/workbook.xml", book), ("xl/_rels/workbook.xml.rels", relations(links)), ("xl/styles.xml", Self.xml(styles))] + parts
        return Self.zip(all.map { ($0.0, Data($0.1.utf8)) })
    }

    /// Excel keeps the range of a filter as a hidden name, too.
    private func filterNames() -> String {
        let names = sheets.enumerated().compactMap { i, s -> String? in
            guard let f = s.autoFilter else { return nil }
            let fixed = f.split(separator: ":").map { part in "$" + part.prefix { $0.isLetter } + "$" + part.drop { $0.isLetter } }.joined(separator: ":")
            return "<definedName name=\"_xlnm._FilterDatabase\" localSheetId=\"\(i)\" hidden=\"1\">\(Self.escape(Self.quoted(s.name)))\(fixed)</definedName>"
        }
        return names.isEmpty ? "" : "<definedNames>" + names.joined() + "</definedNames>"
    }

    private func relations(_ list: [(type: String, target: String)]) -> String {
        Self.head + "<Relationships xmlns=\"\(Self.package)/relationships\">"
            + list.enumerated().map { "<Relationship Id=\"rId\($0.offset + 1)\" Type=\"\(Self.rel)/\($0.element.type)\" Target=\"\($0.element.target)\"/>" }.joined() + "</Relationships>"
    }

    private static func xml(_ styles: [Style]) -> String {
        var fonts: [String] = [], fills = ["<fill><patternFill patternType=\"none\"/></fill>", "<fill><patternFill patternType=\"gray125\"/></fill>"]
        func place(_ x: String, in list: inout [String]) -> Int {
            if let i = list.firstIndex(of: x) { return i }
            list.append(x); return list.count - 1
        }
        let xfs = styles.map { s -> String in
            let font = place("<font>\(s.bold ? "<b/>" : "")\(s.italic ? "<i/>" : "")<sz val=\"\(s.size)\"/><color rgb=\"FF\(s.color)\"/><name val=\"Calibri\"/><family val=\"2\"/></font>", in: &fonts)
            let fill = s.fill.map { place("<fill><patternFill patternType=\"solid\"><fgColor rgb=\"FF\($0)\"/></patternFill></fill>", in: &fills) } ?? 0
            var align = ""
            if s.centered { align = "<alignment horizontal=\"center\" vertical=\"center\" wrapText=\"1\"/>" }
            if s.indent > 0 { align = "<alignment horizontal=\"left\" indent=\"\(s.indent)\"/>" }
            return "<xf numFmtId=\"\(s.number.rawValue)\" fontId=\"\(font)\" fillId=\"\(fill)\" borderId=\"\(s.line ? 1 : 0)\" xfId=\"0\" applyNumberFormat=\"1\" applyFont=\"1\" applyFill=\"1\" applyBorder=\"1\"\(align.isEmpty ? "/>" : " applyAlignment=\"1\">\(align)</xf>")"
        }
        let euro = "#,##0.00\\ \"€\";\\-#,##0.00\\ \"€\";\\-"
        return head + "<styleSheet xmlns=\"\(main)\"><numFmts count=\"2\"><numFmt numFmtId=\"164\" formatCode=\"\(escape(euro))\"/><numFmt numFmtId=\"165\" formatCode=\"mmm\"/></numFmts>"
            + "<fonts count=\"\(fonts.count)\">\(fonts.joined())</fonts><fills count=\"\(fills.count)\">\(fills.joined())</fills>"
            + "<borders count=\"2\"><border><left/><right/><top/><bottom/><diagonal/></border><border><left/><right/><top/><bottom style=\"thin\"><color rgb=\"FFD9D9D9\"/></bottom><diagonal/></border></borders>"
            + "<cellStyleXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/></cellStyleXfs><cellXfs count=\"\(xfs.count)\">\(xfs.joined())</cellXfs>"
            + "<cellStyles count=\"1\"><cellStyle name=\"Normal\" xfId=\"0\" builtinId=\"0\"/></cellStyles>"
            + "<dxfs count=\"1\"><dxf><font><color rgb=\"FF8A4A00\"/></font><fill><patternFill patternType=\"solid\"><fgColor rgb=\"FFFCE4C8\"/><bgColor rgb=\"FFFCE4C8\"/></patternFill></fill></dxf></dxfs></styleSheet>"
    }

    private static func xml(_ chart: Chart) -> String {
        func fill(_ hex: String) -> String { "<a:solidFill><a:srgbClr val=\"\(hex)\"/></a:solidFill>" }
        let series = chart.series.enumerated().map { i, s -> String in
            var x = "<c:ser><c:idx val=\"\(i)\"/><c:order val=\"\(i)\"/><c:tx><c:strRef><c:f>\(escape(s.name))</c:f></c:strRef></c:tx>"
            switch chart.kind {
            case .line: x += "<c:spPr><a:ln w=\"28575\" cap=\"rnd\">\(fill(s.color))<a:round/></a:ln></c:spPr><c:marker><c:symbol val=\"none\"/></c:marker>"
            case .pie:
                x += chart.pointColors.enumerated().map { "<c:dPt><c:idx val=\"\($0.offset)\"/><c:bubble3D val=\"0\"/><c:spPr>\(fill($0.element))<a:ln w=\"12700\">\(fill("FFFFFF"))</a:ln></c:spPr></c:dPt>" }.joined()
                x += "<c:dLbls><c:numFmt formatCode=\"0%\" sourceLinked=\"0\"/><c:spPr><a:noFill/><a:ln><a:noFill/></a:ln></c:spPr><c:txPr><a:bodyPr wrap=\"none\"/><a:lstStyle/><a:p><a:pPr><a:defRPr sz=\"900\"/></a:pPr><a:endParaRPr lang=\"de-DE\"/></a:p></c:txPr><c:dLblPos val=\"outEnd\"/><c:showLegendKey val=\"0\"/><c:showVal val=\"0\"/><c:showCatName val=\"0\"/><c:showSerName val=\"0\"/><c:showPercent val=\"1\"/><c:showBubbleSize val=\"0\"/><c:showLeaderLines val=\"0\"/></c:dLbls>"
            default: x += "<c:spPr>\(fill(s.color))</c:spPr><c:invertIfNegative val=\"0\"/>"
                x += chart.pointColors.enumerated().map { "<c:dPt><c:idx val=\"\($0.offset)\"/><c:invertIfNegative val=\"0\"/><c:bubble3D val=\"0\"/><c:spPr>\(fill($0.element))</c:spPr></c:dPt>" }.joined()
            }
            x += "<c:cat><c:\(chart.kind == .pie || chart.kind.isFlat ? "str" : "num")Ref><c:f>\(escape(s.categories))</c:f></c:\(chart.kind == .pie || chart.kind.isFlat ? "str" : "num")Ref></c:cat><c:val><c:numRef><c:f>\(escape(s.values))</c:f></c:numRef></c:val>"
            return x + (chart.kind == .line ? "<c:smooth val=\"0\"/>" : "") + "</c:ser>"
        }.joined()
        let axes = "<c:axId val=\"1001\"/><c:axId val=\"1002\"/>"
        var plot: String
        switch chart.kind {
        case .stackedColumns: plot = "<c:barChart><c:barDir val=\"col\"/><c:grouping val=\"stacked\"/><c:varyColors val=\"0\"/>\(series)<c:gapWidth val=\"60\"/><c:overlap val=\"100\"/>\(axes)</c:barChart>"
        case .bars: plot = "<c:barChart><c:barDir val=\"bar\"/><c:grouping val=\"clustered\"/><c:varyColors val=\"0\"/>\(series)<c:gapWidth val=\"45\"/>\(axes)</c:barChart>"
        case .shares: plot = "<c:barChart><c:barDir val=\"bar\"/><c:grouping val=\"percentStacked\"/><c:varyColors val=\"0\"/>\(series)<c:gapWidth val=\"45\"/><c:overlap val=\"100\"/>\(axes)</c:barChart>"
        case .line: plot = "<c:lineChart><c:grouping val=\"standard\"/><c:varyColors val=\"0\"/>\(series)<c:marker val=\"1\"/>\(axes)</c:lineChart>"
        case .pie: plot = "<c:pieChart><c:varyColors val=\"1\"/>\(series)<c:firstSliceAng val=\"0\"/></c:pieChart>"
        }
        if chart.kind != .pie {
            let flat = chart.kind.isFlat
            plot += "<c:catAx><c:axId val=\"1001\"/><c:scaling><c:orientation val=\"\(flat ? "maxMin" : "minMax")\"/></c:scaling><c:delete val=\"0\"/><c:axPos val=\"\(flat ? "l" : "b")\"/><c:numFmt formatCode=\"\(flat ? "General" : "mmm")\" sourceLinked=\"0\"/><c:majorTickMark val=\"none\"/><c:minorTickMark val=\"none\"/><c:tickLblPos val=\"low\"/><c:crossAx val=\"1002\"/><c:crosses val=\"autoZero\"/><c:auto val=\"0\"/></c:catAx>"
            plot += "<c:valAx><c:axId val=\"1002\"/><c:scaling><c:orientation val=\"minMax\"/></c:scaling><c:delete val=\"0\"/><c:axPos val=\"\(flat ? "t" : "l")\"/><c:majorGridlines><c:spPr><a:ln w=\"6350\">\(fill("E3E3E6"))</a:ln></c:spPr></c:majorGridlines><c:numFmt formatCode=\"\(chart.kind == .shares ? "0%" : escape("#,##0\\ \"€\""))\" sourceLinked=\"0\"/><c:majorTickMark val=\"none\"/><c:minorTickMark val=\"none\"/><c:tickLblPos val=\"nextTo\"/><c:spPr><a:ln><a:noFill/></a:ln></c:spPr><c:crossAx val=\"1001\"/><c:crosses val=\"autoZero\"/></c:valAx>"
        }
        let legend = chart.kind == .bars ? "" : "<c:legend><c:legendPos val=\"\(chart.kind == .pie ? "r" : "b")\"/><c:overlay val=\"0\"/></c:legend>"
        return head + "<c:chartSpace xmlns:c=\"http://schemas.openxmlformats.org/drawingml/2006/chart\" xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\" xmlns:r=\"\(rel)\"><c:roundedCorners val=\"0\"/><c:chart><c:title><c:tx><c:rich><a:bodyPr/><a:p><a:pPr><a:defRPr sz=\"1300\" b=\"1\"/></a:pPr><a:r><a:rPr lang=\"de-DE\" sz=\"1300\" b=\"1\"/><a:t>\(escape(chart.title))</a:t></a:r></a:p></c:rich></c:tx><c:overlay val=\"0\"/></c:title><c:autoTitleDeleted val=\"0\"/><c:plotArea><c:layout/>\(plot)</c:plotArea>\(legend)<c:plotVisOnly val=\"0\"/><c:dispBlanksAs val=\"gap\"/></c:chart></c:chartSpace>"
    }

    // MARK: - ZIP

    private static let crcTable: [UInt32] = (0..<256).map { i in
        (0..<8).reduce(UInt32(i)) { c, _ in c & 1 == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
    }

    static func crc32(_ data: Data) -> UInt32 {
        ~data.reduce(0xFFFF_FFFF) { crcTable[Int(($0 ^ UInt32($1)) & 0xFF)] ^ ($0 >> 8) }
    }

    private static func zip(_ files: [(name: String, data: Data)]) -> Data {
        var out = Data(), directory = Data()
        func put16(_ v: Int, _ d: inout Data) { d.append(contentsOf: [UInt8(v & 255), UInt8(v >> 8 & 255)]) }
        func put32(_ v: UInt32, _ d: inout Data) { d.append(contentsOf: (0..<4).map { UInt8(v >> (8 * UInt32($0)) & 255) }) }
        for f in files {
            let name = Data(f.name.utf8), offset = UInt32(out.count), crc = crc32(f.data)
            var fields = Data()
            put16(20, &fields); put16(0x0800, &fields); put16(0, &fields)
            put16(0, &fields); put16(0x0021, &fields) // 1 January 1980: the file itself tells nothing about the time
            put32(crc, &fields); put32(UInt32(f.data.count), &fields); put32(UInt32(f.data.count), &fields)
            put16(name.count, &fields); put16(0, &fields)
            put32(0x0403_4B50, &out); out += fields + name + f.data
            put32(0x0201_4B50, &directory); put16(20, &directory); directory += fields
            put16(0, &directory); put16(0, &directory); put16(0, &directory); put32(0, &directory); put32(offset, &directory)
            directory += name
        }
        let start = UInt32(out.count)
        out += directory
        put32(0x0605_4B50, &out); put16(0, &out); put16(0, &out); put16(files.count, &out); put16(files.count, &out)
        put32(UInt32(directory.count), &out); put32(start, &out); put16(0, &out)
        return out
    }
}
