import Foundation

/// Hàm slice-2: tra cứu, văn bản, ngày giờ, điều kiện/thống kê, logic mở rộng.
/// Quy ước sai số đối số / ép kiểu giống slice-1 (`#VALUE!`); lỗi trong đối số lan truyền nguyên vẹn.

/// Dùng nội bộ để thoát sớm với một giá trị lỗi.
private struct Abort: Error { let value: CellValue }

private func fail(_ e: String) -> Abort { Abort(value: .error(e)) }

/// Vùng đã đọc thành lưới giá trị (hàng trước, cột sau).
private struct Grid {
    var sheet: String?
    var origin: CellReference?
    var rows: [[CellValue]]
    // M7 lat 429: so o logic cua luoi truoc khi cat canh sheet
    // (toan cot = 1048576) — ghep cap so sanh so o logic nhu Excel,
    // luoi cat chi la toi uu doc.
    var logicalCount: Int? = nil
    var nRows: Int { rows.count }
    var nCols: Int { rows.first?.count ?? 0 }
    var flat: [CellValue] { rows.flatMap { $0 } }
    var logicalFlatCount: Int { logicalCount ?? flat.count }
}

private let maxGridCells = 4_000_000

extension FormulaEvaluator {

    // MARK: Điểm vào

    /// Hàm có thể trả về tham chiếu (INDEX, CHOOSE, INDIRECT, OFFSET,
    /// TRIMRANGE) — dùng được làm đối số vùng của SUM...
    func callReference(_ name: String, _ args: [FormulaExpr]) -> EvalValue? {
        guard name == "INDEX" || name == "CHOOSE" || name == "INDIRECT" || name == "OFFSET" || name == "TRIMRANGE" else { return nil }
        do {
            switch name {
            case "INDEX": return try index(args)
            case "CHOOSE": return try choose(args)
            case "OFFSET": return try offset(args)
            case "TRIMRANGE": return try trimRange(args)
            default: return try indirect(args)
            }
        } catch let a as Abort {
            return .scalar(a.value)
        } catch {
            return .scalar(.error(FormulaErrors.value))
        }
    }

    func callSlice2(_ name: String, _ args: [FormulaExpr]) -> CellValue? {
        do {
            return try dispatch(name, args)
        } catch let a as Abort {
            return a.value
        } catch {
            return .error(FormulaErrors.value)
        }
    }

    private func dispatch(_ name: String, _ a: [FormulaExpr]) throws -> CellValue? {
        switch name {
        // Thông tin / kiểm tra loại (không lan truyền lỗi trong đối số)
        case "ISBLANK", "ISNUMBER", "ISTEXT", "ISLOGICAL", "ISERROR", "ISERR", "ISNA", "ISEVEN", "ISODD",
             "ISNONTEXT", "ISTHAIDIGIT", "N", "T", "TYPE", "ERROR.TYPE":
            return try info(name, a)
        // M7 lát 87: ISOMITTED kiểm tra tên tham số LAMBDA (không tính giá trị),
        // không đi chung đường info() (đường đó tính đối số trước).
        case "ISOMITTED": return try isOmitted(a)
        case "XOR": return try xor(a)
        // Tra cứu
        case "VLOOKUP": return try vhlookup(a, vertical: true)
        case "HLOOKUP": return try vhlookup(a, vertical: false)
        case "MATCH": return try match(a)
        case "XLOOKUP": return try xlookup(a)
        case "XMATCH": return try xmatch(a)
        case "LOOKUP": return try lookup(a)
        // Tham chiếu (hàng/cột)
        case "ROW", "COLUMN": return try rowColumn(name == "ROW", a)
        case "ROWS", "COLUMNS": return try rowsColumns(name == "ROWS", a)
        case "AREAS": return try areasFn(a)
        case "ADDRESS": return try address(a)
        case "FORMULATEXT": return try formulaText(a)
        case "COUNTBLANK": return try countBlank(a)
        // Văn bản
        case "LEFT", "RIGHT": return try leftRight(name == "LEFT", a)
        case "MID": return try mid(a)
        case "LEN": try need(a, 1...1); return .number(Double(us(try tx(a[0])).count))
        case "FIND", "SEARCH": return try findSearch(name == "SEARCH", a)
        case "UPPER": try need(a, 1...1); return .string(try tx(a[0]).uppercased())
        case "LOWER": try need(a, 1...1); return .string(try tx(a[0]).lowercased())
        case "TRIM":
            try need(a, 1...1)
            return .string(try tx(a[0]).split(separator: " ", omittingEmptySubsequences: true).joined(separator: " "))
        case "SUBSTITUTE": return try substitute(a)
        case "REPLACE": return try replace(a)
        case "TEXT": return try text(a)
        case "DOLLAR": return try dollar(a)
        case "FIXED": return try fixed(a)
        case "CONCAT": return try concat(a)
        case "TEXTJOIN": return try textjoin(a)
        case "TEXTBEFORE": return try textBeforeAfter(before: true, a)
        case "TEXTAFTER": return try textBeforeAfter(before: false, a)
        case "CLEAN": try need(a, 1...1); return .string(cleanText(try tx(a[0])))
        case "PROPER": try need(a, 1...1); return .string(properText(try tx(a[0])))
        case "REPT": return try rept(a)
        case "T": return try tFn(a[0])
        case "CODE": return try codePoint(a, unicode: false)
        case "CHAR": return try charFromCode(a, unicode: false)
        case "UNICODE": return try codePoint(a, unicode: true)
        case "UNICHAR": return try charFromCode(a, unicode: true)
        case "NUMBERVALUE": return try numberValue(a)
        // Web / văn bản châu Á (M7 lát 80, INBOX-MAC #17)
        case "ENCODEURL": return try encodeURL(a)
        case "JIS": return try jisFn(a)
        // M7 lát 81: ASC — đối xứng JIS.
        case "ASC": return try ascFn(a)
        case "BAHTTEXT": return try bahtText(a)
        // Hàm Thái còn lại (M7 lát 86, INBOX-MAC #17): THAIDIGIT đổi chữ số
        // Ả Rập → chữ số Thái; THAINUMSOUND = BAHTTEXT; THAINUMSTRING = chữ
        // Thái không kèm đơn vị tiền; THAISTRINGLENGTH đếm cụm chữ (grapheme).
        case "THAIDIGIT", "THAINUMSOUND", "THAINUMSTRING", "THAISTRINGLENGTH":
            return try thaiText(name, a)
        case "FILTERXML": return try filterXML(a)
        // Văn bản byte đôi DBCS (M7 lát 83, INBOX-MAC #17)
        case "LENB": return try lenB(a)
        case "LEFTB": return try leftRightB(left: true, a)
        case "RIGHTB": return try leftRightB(left: false, a)
        case "MIDB": return try midB(a)
        case "FINDB": return try findSearchB(search: false, a)
        case "SEARCHB": return try findSearchB(search: true, a)
        case "REPLACEB": return try replaceB(a)
        case "PHONETIC": return try phonetic(a)
        // Ngẫu nhiên + so sánh/chuyển đổi cơ số / chuỗi lũy thừa (M7 lát 76, INBOX-MAC #17)
        case "RAND": return try randFn(a)
        case "RANDBETWEEN": return try randBetween(a)
        case "EXACT": return try exactFn(a)
        case "BASE": return try baseFn(a)
        case "DECIMAL": return try decimalFn(a)
        case "SERIESSUM": return try seriesSum(a)
        case "HYPERLINK": return try hyperlinkFn(a)
        // Ngày giờ
        case "DATE": return try date(a)
        case "YEAR", "MONTH", "DAY": return try ymd(name, a)
        case "TODAY": try need(a, 0...0); return .number(context.nowSerial.rounded(.down))
        case "NOW": try need(a, 0...0); return .number(context.nowSerial)
        case "EDATE", "EOMONTH": return try monthShift(name == "EOMONTH", a)
        case "DATEDIF": return try datedif(a)
        case "WEEKDAY": return try weekday(a)
        // Ngày Thái — lịch Phật giáo (M7 lát 85, INBOX-MAC #17)
        case "THAIYEAR", "THAIMONTHOFYEAR", "THAIDAYOFWEEK": return try thaiDate(name, a)
        case "WEEKNUM": return try weeknum(a)
        case "NETWORKDAYS": return try networkdays(a)
        case "WORKDAY": return try workday(a)
        // Ngày giờ — cuối tuần tùy chọn (M7 lát 78, INBOX-MAC #17)
        case "NETWORKDAYS.INTL": return try networkdaysIntl(a)
        case "WORKDAY.INTL": return try workdayIntl(a)
        // Ngày giờ (M7 lát 48, INBOX-MAC #17)
        case "TIME": return try timeFn(a)
        case "HOUR", "MINUTE", "SECOND": return try hms(name, a)
        case "DATEVALUE": return try dateValue(a)
        case "TIMEVALUE": return try timeValue(a)
        case "DAYS": return try days(a)
        case "DAYS360": return try days360(a)
        case "YEARFRAC": return try yearfrac(a)
        case "ISOWEEKNUM": return try isoWeeknum(a)
        // Toán
        case "ROUNDUP", "ROUNDDOWN": return try roundDir(name == "ROUNDUP", a)
        // Làm tròn về đồng baht nguyên (M7 lát 86, INBOX-MAC #17): 1 đối số
        // theo MS-XLSX §2.2, tương đương ROUNDDOWN/ROUNDUP với num_digits = 0.
        case "ROUNDBAHTDOWN", "ROUNDBAHTUP": return try roundBaht(name == "ROUNDBAHTUP", a)
        case "MROUND": return try mround(a)
        case "CEILING": return try ceilingFloor(ceiling: true, math: false, a)
        case "FLOOR": return try ceilingFloor(ceiling: false, math: false, a)
        case "CEILING.MATH": return try ceilingFloor(ceiling: true, math: true, a)
        case "FLOOR.MATH": return try ceilingFloor(ceiling: false, math: true, a)
        // Làm tròn chính xác / cắt cụt (M7 lát 79, INBOX-MAC #17)
        case "CEILING.PRECISE", "ISO.CEILING": return try preciseCeilFloor(ceiling: true, a)
        case "FLOOR.PRECISE": return try preciseCeilFloor(ceiling: false, a)
        case "TRUNC": return try truncFn(a)
        case "EVEN": return try evenOdd(even: true, a)
        case "ODD": return try evenOdd(even: false, a)
        case "SIGN":
            try need(a, 1...1)
            let sx = try nm(a[0])
            return .number(sx > 0 ? 1 : sx < 0 ? -1 : 0)
        case "QUOTIENT": return try quotient(a)
        // Toán tổ hợp (M7 lát 49, INBOX-MAC #17)
        case "FACT": return try fact(a)
        case "FACTDOUBLE": return try factDouble(a)
        case "COMBIN": return try combin(a)
        case "COMBINA": return try combina(a)
        case "PERMUT": return try permut(a)
        case "PERMUTATIONA": return try permutationa(a)
        case "GCD": return try gcdFn(a)
        case "LCM": return try lcmFn(a)
        case "MULTINOMIAL": return try multinomial(a)
        // Tổng bình phương (M7 lát 50, INBOX-MAC #17)
        case "SUMSQ": return try sumsq(a)
        case "SUMX2MY2": return try sumX2(a, .x2my2)
        case "SUMX2PY2": return try sumX2(a, .x2py2)
        case "SUMXMY2": return try sumX2(a, .xmy2)
        case "INT": try need(a, 1...1); return .number((try nm(a[0])).rounded(.down))
        case "MOD": return try mod(a)
        case "POWER": return try power(a)
        case "EXP", "LN", "LOG10", "LOG": return try logExp(name, a)
        case "SQRT":
            try need(a, 1...1)
            let x = try nm(a[0])
            return x < 0 ? .error(FormulaErrors.num) : .number(x.squareRoot())
        // Lượng giác / góc / SQRTPI (M7 lát 52, INBOX-MAC #17)
        // Lượng giác nghịch đảo + đối ứng (M7 lát 64)
        case "ACOS", "ASIN", "ATAN", "COS", "SIN", "TAN",
             "ACOSH", "ASINH", "ATANH", "COSH", "SINH", "TANH",
             "ACOT", "ACOTH", "COT", "COTH", "CSC", "CSCH", "SEC", "SECH",
             "DEGREES", "RADIANS", "SQRTPI": return try trig(name, a)
        case "ATAN2": return try atan2Fn(a)
        case "PI": try need(a, 0...0); return .number(.pi)
        case "ROMAN": return try roman(a)
        case "ARABIC": return try arabic(a)
        // Kỹ thuật (M7 lát 53, INBOX-MAC #17)
        case "BIN2DEC": return try baseToDec(a, base: 2, bits: 10)
        case "OCT2DEC": return try baseToDec(a, base: 8, bits: 30)
        case "HEX2DEC": return try baseToDec(a, base: 16, bits: 40)
        case "DEC2BIN": return try decToBase(a, base: 2, bits: 10)
        case "DEC2OCT": return try decToBase(a, base: 8, bits: 30)
        case "DEC2HEX": return try decToBase(a, base: 16, bits: 40)
        case "BIN2HEX": return try baseToBase(a, fromBase: 2, fromBits: 10, toBase: 16, toBits: 40)
        case "BIN2OCT": return try baseToBase(a, fromBase: 2, fromBits: 10, toBase: 8, toBits: 30)
        case "HEX2BIN": return try baseToBase(a, fromBase: 16, fromBits: 40, toBase: 2, toBits: 10)
        case "HEX2OCT": return try baseToBase(a, fromBase: 16, fromBits: 40, toBase: 8, toBits: 30)
        case "OCT2BIN": return try baseToBase(a, fromBase: 8, fromBits: 30, toBase: 2, toBits: 10)
        case "OCT2HEX": return try baseToBase(a, fromBase: 8, fromBits: 30, toBase: 16, toBits: 40)
        case "BITAND": return try bitOp(.and, a)
        case "BITOR": return try bitOp(.or, a)
        case "BITXOR": return try bitOp(.xor, a)
        case "BITLSHIFT": return try bitShift(left: true, a)
        case "BITRSHIFT": return try bitShift(left: false, a)
        case "DELTA": return try delta(a)
        case "GESTEP": return try gestep(a)
        case "ERF": return try erfFn(complement: false, precise: false, a)
        case "ERF.PRECISE": return try erfFn(complement: false, precise: true, a)
        case "ERFC": return try erfFn(complement: true, precise: false, a)
        case "ERFC.PRECISE": return try erfFn(complement: true, precise: true, a)
        // Số phức (M7 lát 54, INBOX-MAC #17)
        case "COMPLEX": return try complexFn(a)
        case "IMREAL", "IMAGINARY", "IMABS", "IMARGUMENT": return try imReal(name, a)
        case "IMCONJUGATE": return try imConjugate(a)
        case "IMSUM": return try imSum(a)
        case "IMSUB": return try imSub(a)
        case "IMPRODUCT": return try imProduct(a)
        case "IMDIV": return try imDiv(a)
        case "IMEXP": return try imExp(a)
        case "IMLN": return try imLn(a)
        case "IMLOG10": return try imLogBase(10, a)
        case "IMLOG2": return try imLogBase(2, a)
        case "IMSQRT": return try imSqrt(a)
        case "IMPOWER": return try imPower(a)
        case "IMSIN", "IMCOS", "IMTAN", "IMSINH", "IMCOSH", "IMTANH",
             "IMSEC", "IMCSC", "IMCOT", "IMSECH", "IMCSCH": return try imTrig(name, a)
        // Đổi đơn vị (M7 lát 55, INBOX-MAC #17)
        case "CONVERT": return try convertFn(a)
        // Thống kê thứ tự
        case "MEDIAN": return try median(a)
        case "LARGE", "SMALL": return try largeSmall(name == "LARGE", a)
        case "RANK": return try rank(a)
        case "RANK.EQ": return try rank(a)
        case "RANK.AVG": return try rankAvg(a)
        case "PROB": return try prob(a)
        case "STANDARDIZE": return try standardize(a)
        case "NORM.S.DIST": return try normSDist(a)
        case "NORM.DIST": return try normDist(a)
        case "NORM.S.INV": return try normSInv(a)
        case "NORM.INV": return try normInv(a)
        // Phân phối rời rạc (M7 lát 65, INBOX-MAC #17)
        case "BINOM.DIST": return try binomDist(a)
        case "BINOM.DIST.RANGE": return try binomDistRange(a)
        case "BINOM.INV": return try binomInv(a)
        case "POISSON.DIST": return try poissonDist(a)
        case "HYPGEOM.DIST": return try hypgeomDist(a)
        case "NEGBINOM.DIST": return try negbinomDist(a)
        // Phân phối liên tục t / chi-square / F / mũ (M7 lát 66, INBOX-MAC #17)
        case "T.DIST": return try tDist(a)
        case "T.DIST.2T": return try tDist2T(a)
        case "T.DIST.RT": return try tDistRT(a)
        case "T.INV": return try tInv(a)
        case "T.INV.2T": return try tInv2T(a)
        case "CHISQ.DIST": return try chisqDist(a)
        case "CHISQ.DIST.RT": return try chisqDistRT(a)
        case "CHISQ.INV": return try chisqInv(a)
        case "CHISQ.INV.RT": return try chisqInvRT(a)
        case "F.DIST": return try fDist(a)
        case "F.DIST.RT": return try fDistRT(a)
        case "F.INV": return try fInv(a)
        case "F.INV.RT": return try fInvRT(a)
        case "EXPON.DIST": return try exponDist(a)
        // Phân phối log-chuẩn / gamma / beta / Weibull (M7 lát 67, INBOX-MAC #17)
        case "LOGNORM.DIST": return try lognormDist(a)
        case "LOGNORM.INV": return try lognormInv(a)
        case "GAMMA.DIST": return try gammaDist(a)
        case "GAMMA.INV": return try gammaInv(a)
        case "BETA.DIST": return try betaDist(a)
        case "BETA.INV": return try betaInv(a)
        case "WEIBULL.DIST": return try weibullDist(a)
        // Tên tương thích cũ (trước Excel 2010) — bí danh của các hàm .DIST
        // (M7 lát 79, INBOX-MAC #17). Tên cũ lưu trần trong XLSX, không _xlfn.
        case "NORMDIST": return try normDist(a)
        case "NORMSDIST": return try normsDist(a)
        case "NORMINV": return try normInv(a)
        case "NORMSINV": return try normSInv(a)
        case "LOGNORMDIST": return try lognormDistLegacy(a)
        case "LOGINV": return try lognormInv(a)
        case "EXPONDIST": return try exponDist(a)
        case "WEIBULL": return try weibullDist(a)
        case "GAMMADIST": return try gammaDist(a)
        case "GAMMAINV": return try gammaInv(a)
        case "BETADIST": return try betaDistLegacy(a)
        case "BETAINV": return try betaInv(a)
        case "CHIDIST": return try chisqDistRT(a)
        case "CHIINV": return try chisqInvRT(a)
        case "FDIST": return try fDistRT(a)
        case "FINV": return try fInvRT(a)
        case "TDIST": return try tDistLegacy(a)
        case "TINV": return try tInv2T(a)
        case "BINOMDIST": return try binomDist(a)
        case "CRITBINOM": return try binomInv(a)
        case "POISSON": return try poissonDist(a)
        case "NEGBINOMDIST": return try negbinomDistLegacy(a)
        case "HYPGEOMDIST": return try hypgeomDistLegacy(a)
        case "GAMMALN", "GAMMALN.PRECISE": return try gammaLnFn(a)
        // Kiểm định giả thuyết / khoảng tin cậy (M7 lát 68, INBOX-MAC #17)
        case "CONFIDENCE", "CONFIDENCE.NORM": return try confidenceNorm(a)
        case "CONFIDENCE.T": return try confidenceT(a)
        case "Z.TEST", "ZTEST": return try zTest(a)
        case "F.TEST", "FTEST": return try fTest(a)
        case "T.TEST", "TTEST": return try tTest(a)
        case "CHISQ.TEST", "CHITEST": return try chisqTest(a)
        case "PHI": return try phiFn(a)
        case "GAUSS": return try gaussFn(a)
        case "PERCENTILE", "PERCENTILE.INC": return try percentileInc(a)
        case "QUARTILE", "QUARTILE.INC": return try quartileInc(a)
        case "PERCENTILE.EXC": return try percentileExc(a)
        case "QUARTILE.EXC": return try quartileExc(a)
        case "STDEV", "STDEV.S": return try stdev(sample: true, a)
        case "STDEVP", "STDEV.P": return try stdev(sample: false, a)
        case "VAR", "VAR.S": return try variance(sample: true, a)
        case "VARP", "VAR.P": return try variance(sample: false, a)
        case "MODE", "MODE.SNGL": return try mode(a)
        case "AVEDEV": return try avedev(a)
        case "DEVSQ": return try devsq(a)
        case "GEOMEAN": return try geomean(a)
        case "HARMEAN": return try harmean(a)
        case "TRIMMEAN": return try trimmean(a)
        case "SKEW": return try skew(population: false, a)
        case "SKEW.P": return try skew(population: true, a)
        case "KURT": return try kurt(a)
        case "PERCENTRANK", "PERCENTRANK.INC": return try percentRank(exclusive: false, a)
        case "PERCENTRANK.EXC": return try percentRank(exclusive: true, a)
        case "SLOPE": return try slopeIntercept(slope: true, a)
        case "INTERCEPT": return try slopeIntercept(slope: false, a)
        case "RSQ": return try rsq(a)
        case "FORECAST", "FORECAST.LINEAR": return try forecast(a)
        // Dự báo ETS (M7 lát 82, INBOX-MAC #17)
        case "FORECAST.ETS": return try forecastETS(a)
        case "FORECAST.ETS.SEASONALITY": return try etsSeasonality(a)
        case "FORECAST.ETS.CONFINT": return try etsConfint(a)
        case "FORECAST.ETS.STAT": return try etsStat(a)
        case "CORREL", "PEARSON": return try correl(a)
        case "STEYX": return try steyx(a)
        case "COVARIANCE.S": return try covariance(sample: true, a)
        case "COVARIANCE.P": return try covariance(sample: false, a)
        case "COVAR", "COVARIANCE": return try covariance(sample: false, a)
        case "GAMMA": return try gammaFn(a)
        case "FISHER": return try fisher(a)
        case "FISHERINV": return try fisherinv(a)
        // Tổng hợp có chọn lọc (M7 lát 72, INBOX-MAC #17)
        case "SUBTOTAL": return try subtotal(a)
        case "AGGREGATE": return try aggregateFn(a)
        // Hàm Bessel kỹ thuật (M7 lát 73, INBOX-MAC #17)
        case "BESSELI", "BESSELJ", "BESSELK", "BESSELY": return try bessel(name, a)
        // Thống kê "A" — gồm chữ/logic (M7 lát 74, INBOX-MAC #17)
        case "AVERAGEA": return try averageA(a)
        case "MINA": return try minA(a)
        case "MAXA": return try maxA(a)
        case "STDEVA": return try stdevA(sample: true, a)
        case "STDEVPA": return try stdevA(sample: false, a)
        case "VARA": return try varA(sample: true, a)
        case "VARPA": return try varA(sample: false, a)
        // Điều kiện / thống kê
        case "SUMIF", "AVERAGEIF": return try sumifSingle(name == "AVERAGEIF", a)
        case "COUNTIF": return try countif(a)
        case "SUMPRODUCT": return try sumproduct(a)
        case "SUMIFS": return try sumifs(a)
        case "COUNTIFS": return try countifs(a)
        case "MAXIFS": return try ifsStat(.max, a)
        case "MINIFS": return try ifsStat(.min, a)
        case "AVERAGEIFS": return try ifsStat(.average, a)
        // Cơ sở dữ liệu (M7 lát 57, INBOX-MAC #17)
        case "DSUM": return try dbAggregate(.sum, a)
        case "DAVERAGE": return try dbAggregate(.average, a)
        case "DCOUNT": return try dbAggregate(.count, a)
        case "DCOUNTA": return try dbAggregate(.countA, a)
        case "DMAX": return try dbAggregate(.max, a)
        case "DMIN": return try dbAggregate(.min, a)
        case "DPRODUCT": return try dbAggregate(.product, a)
        case "DGET": return try dbGet(a)
        case "DVAR": return try dbAggregate(.varS, a)
        case "DVARP": return try dbAggregate(.varP, a)
        case "DSTDEV": return try dbAggregate(.stdevS, a)
        case "DSTDEVP": return try dbAggregate(.stdevP, a)
        // Tài chính
        case "PMT": return try pmt(a)
        case "FV": return try fv(a)
        case "PV": return try pv(a)
        case "NPV": return try npv(a)
        case "IRR": return try irr(a)
        case "RATE": return try rateFn(a)
        case "NPER": return try nperFn(a)
        case "IPMT": return try ipmt(a)
        case "PPMT": return try ppmt(a)
        // Tài chính — giá trị thời gian/lãi suất (M7 lát 56)
        case "CUMIPMT": return try cumulative(principal: false, a)
        case "CUMPRINC": return try cumulative(principal: true, a)
        case "EFFECT": return try effect(a)
        case "NOMINAL": return try nominal(a)
        case "FVSCHEDULE": return try fvSchedule(a)
        case "ISPMT": return try ispmt(a)
        case "MIRR": return try mirr(a)
        case "PDURATION": return try pduration(a)
        case "RRI": return try rri(a)
        case "XNPV": return try xnpv(a)
        case "XIRR": return try xirr(a)
        case "EUROCONVERT": return try euroConvert(a)
        case "DOLLARDE": return try dollarDeFr(toFraction: false, a)
        case "DOLLARFR": return try dollarDeFr(toFraction: true, a)
        // Tài chính — khấu hao + chứng khoán (M7 lát 58)
        case "DDB": return try ddb(a)
        case "SYD": return try syd(a)
        case "VDB": return try vdb(a)
        case "DISC": return try disc(a)
        case "INTRATE": return try intrate(a)
        case "RECEIVED": return try received(a)
        case "PRICEDISC": return try priceDisc(a)
        case "YIELDDISC": return try yieldDisc(a)
        case "TBILLPRICE": return try tbillPrice(a)
        case "TBILLYIELD": return try tbillYield(a)
        case "TBILLEQ": return try tbillEq(a)
        case "ACCRINTM": return try accrintm(a)
        case "PRICEMAT": return try priceMat(a)
        case "YIELDMAT": return try yieldMat(a)
        // Tài chính — ngày coupon (M7 lát 59, golden batch 7)
        case "COUPPCD": return try coupPcd(a)
        case "COUPNCD": return try coupNcd(a)
        case "COUPNUM": return try coupNum(a)
        case "COUPDAYBS": return try coupDayBs(a)
        case "COUPDAYS": return try coupDays(a)
        case "COUPDAYSNC": return try coupDaysNc(a)
        // Tài chính — trái phiếu có coupon (M7 lát 60, golden batch 7)
        case "PRICE": return try bondPrice(a)
        case "YIELD": return try bondYield(a)
        case "DURATION": return try bondDuration(a)
        case "MDURATION": return try bondMDuration(a)
        case "ACCRINT": return try accrint(a)
        // Tài chính — khấu hao Pháp (M7 lát 61, golden batch 7)
        case "AMORLINC": return try amorLinc(a)
        case "AMORDEGRC": return try amorDegrc(a)
        // Tài chính — khấu hao đường thẳng + trái phiếu kỳ lẻ (M7 lát 62)
        case "SLN": return try sln(a)
        case "ODDFPRICE": return try oddfPrice(a)
        case "ODDFYIELD": return try oddfYield(a)
        case "ODDLPRICE": return try oddlPrice(a)
        case "ODDLYIELD": return try oddlYield(a)
        // Tài chính — khấu hao số dư cố định (M7 lát 63)
        case "DB": return try db(a)
        // Logic
        case "IFERROR", "IFNA": return try ifError(onlyNA: name == "IFNA", a)
        case "IFS": return try ifs(a)
        case "SWITCH": return try switchFn(a)
        // Thông tin chỉ M7 có (các hàm IS*/N/T/TYPE đã về info() sau khi #26 gộp)
        case "ISREF": return try isRef(a)
        case "ISFORMULA": return try isFormula(a)
        default: return nil
        }
    }

    // MARK: Tiện ích đối số

    private func need(_ a: [FormulaExpr], _ r: ClosedRange<Int>) throws {
        guard r.contains(a.count) else { throw fail(FormulaErrors.value) }
    }

    /// Giá trị đơn; lỗi → ném để lan truyền.
    private func sc(_ e: FormulaExpr) throws -> CellValue {
        let v = scalar(eval(e))
        if case .error = v { throw Abort(value: v) }
        return v
    }

    private func nm(_ e: FormulaExpr) throws -> Double {
        guard let d = number(try sc(e)) else { throw fail(FormulaErrors.value) }
        return d
    }

    private func tx(_ e: FormulaExpr) throws -> String { FormulaEvaluator.text(try sc(e)) }

    private func bl(_ e: FormulaExpr) throws -> Bool {
        guard let b = bool(try sc(e)) else { throw fail(FormulaErrors.value) }
        return b
    }

    private func us(_ s: String) -> [Unicode.Scalar] { Array(s.unicodeScalars) }

    private func str<S: Sequence>(_ a: S) -> String where S.Element == Unicode.Scalar {
        var v = String.UnicodeScalarView()
        v.append(contentsOf: a)
        return String(v)
    }

    /// Hướng cắt vùng tra cứu theo vùng dùng (M7 lát 230, #11 lỗi 2): tra cứu
    /// dọc (VLOOKUP/MATCH cột) chỉ cần cắt HÀNG thừa, tra cứu ngang chỉ cần
    /// cắt CỘT thừa — chiều còn lại giữ nguyên để `col_index`/`row_index`
    /// và kiểm vector không đổi (vd. VLOOKUP qua $C:$E không có dữ liệu vẫn
    /// phải #N/A chứ không thành #REF! vì mất cột).
    private enum LookupTrim { case rows, cols }

    /// Cắt vùng tra cứu theo hàng/cột cuối có dữ liệu (M7 lát 230, #11 lỗi 2,
    /// hợp nhất với `usedExtent` của p9 — xem `FormulaEvaluator`):
    /// Excel chỉ tìm trong vùng đã dùng — VLOOKUP qua $A:$E khi dữ liệu chỉ
    /// tới B5 không quét 1M hàng trống (vừa #VALUE! vì vượt `maxGridCells`,
    /// vừa ~200 ms/công thức). Giữ thêm 1 hàng/cột trống sau vùng dùng để
    /// VLOOKUP("") vẫn khớp ô trống đầu tiên sau dữ liệu như Excel; giữ cả
    /// ô tràn (không nằm trong inputs) qua lưới tràn; vùng không có dữ liệu
    /// thì giữ 1 hàng/cột đầu để khóa "" vẫn khớp và khóa khác vẫn #N/A.
    /// `extent` là (hàng, cột) lớn nhất có ô — vùng dùng được coi như bắt đầu
    /// từ gốc sheet khi xét giao nhau (chỉ ảnh hưởng kích thước lưới, không
    /// đổi kết quả tra cứu).
    private func trimmedLookupRange(range: CellRange, extent: (maxRow: Int, maxColumn: Int), spillCells: [CellReference: CellValue], direction: LookupTrim) -> CellRange {
        switch direction {
        case .rows:
            var last = range.start.row
            if range.start.row <= extent.maxRow && range.start.column <= extent.maxColumn { last = max(last, min(range.end.row, extent.maxRow)) }
            for ref in spillCells.keys where range.contains(ref) { last = max(last, ref.row) }
            let endRow = min(range.end.row, last + 1)
            return CellRange(range.start, CellReference(column: range.end.column, row: endRow))
        case .cols:
            var last = range.start.column
            if range.start.row <= extent.maxRow && range.start.column <= extent.maxColumn { last = max(last, min(range.end.column, extent.maxColumn)) }
            for ref in spillCells.keys where range.contains(ref) { last = max(last, ref.column) }
            let endCol = min(range.end.column, last + 1)
            return CellRange(range.start, CellReference(column: endCol, row: range.end.row))
        }
    }

    /// Số hàng đủ dùng cho một nhóm vùng tham chiếu đi cùng nhau (SUMIF: vùng tiêu chí + vùng cộng, căn theo
    /// vị trí): sau hàng cuối có dữ liệu của MỌI sheet liên quan thì cả nhóm toàn ô trống. nil = không cắt
    /// (có đối số không phải tham chiếu, hoặc không biết phạm vi dữ liệu).
    /// `sameHeight`: mọi vùng phải cao bằng nhau (SUMIFS/COUNTIFS) — nếu không thì không cắt để giữ #VALUE!.
    /// Trả nil cả khi không cắt được gì (đã đủ ngắn).
    /// M7: mở rộng tới hàng tràn xa nhất trong vùng — ô tràn (lát 125) không nằm trong inputs nên
    /// `usedExtent` không thấy; không mở rộng thì SUMIF/COUNTIF qua vùng chứa SEQUENCE sẽ cắt mất phần tràn.
    func rowsNeeded(_ exprs: [FormulaExpr], sameHeight: Bool = false) -> Int? {
        var need = 1, height: Int?, tallest = 0
        for e in exprs {
            guard case .ref(let sh, let r) = eval(e), let ext = context.usedExtent(sheet: sh) else { return nil }
            let h = r.end.row - r.start.row + 1
            if sameHeight, let height, height != h { return nil }
            height = h; tallest = max(tallest, h)
            need = max(need, ext.maxRow - r.start.row + 1)
            for ref in spillOverlay(sheet: sh, range: r).keys {
                need = max(need, ref.row - r.start.row + 1)
            }
        }
        return need < tallest ? need : nil
    }

    /// Số ô bị cắt bỏ (toàn ô trống) khi dựng `e` với `maxRows` hàng.
    func clippedEmptyCells(_ e: FormulaExpr, maxRows: Int?) -> Int {
        guard let m = maxRows, case .ref(_, let r) = eval(e) else { return 0 }
        let h = r.end.row - r.start.row + 1
        return h > m ? (h - m) * (r.end.column - r.start.column + 1) : 0
    }

    /// Lưới giá trị của một đối số: vùng → các ô trong vùng; hằng mảng / mảng trả
    /// về → các phần tử; vô hướng → lưới 1×1.
    /// M7 lát 91: `requireRange` dùng cho họ hàm *IF(S) — vùng tiêu chí / vùng
    /// cộng phải là tham chiếu thật; hằng mảng hoặc mảng trả về → #VALUE!
    /// (COUNTIF({1,2,2,3},2), SUMIF({1,2,3},">1") theo Excel).
    /// M7 lát 230: `trim` cắt vùng tra cứu theo vùng dùng (chỉ VLOOKUP/HLOOKUP/
    /// MATCH/LOOKUP — họ *IF(S) và COUNTBLANK KHÔNG cắt vì tiêu chí "" và
    /// ô trống ngoài vùng dùng vẫn được đếm như Excel).
    /// p9: `maxRows` cắt hàng cho họ *IF(S)/SUMPRODUCT (qua `rowsNeeded`) — ô trống
    /// bị cắt được bù lại bằng `clippedEmptyCells` ở COUNTIF/COUNTIFS.
    private func grid(_ e: FormulaExpr, requireRange: Bool = false, trim: LookupTrim? = nil, maxRows: Int? = nil) throws -> Grid {
        guard let cache = context.aggregateCache, let key = cacheKey(e, trim: trim, maxRows: maxRows) else {
            return try buildGrid(e, requireRange: requireRange, trim: trim, maxRows: maxRows)
        }
        if let held = cache.grids[key] {
            return Grid(sheet: key.sheet, origin: key.range.start, rows: held.rows, logicalCount: held.logicalCount)
        }
        let events = context.cycleEvents
        let g = try buildGrid(e, requireRange: requireRange, trim: trim, maxRows: maxRows)
        if cache.isRepeated(key), context.cycleEvents == events, g.sheet == key.sheet, g.origin == key.range.start {
            cache.hold(g.rows, logicalCount: g.logicalFlatCount, for: key)
        }
        return g
    }

    /// Khóa đệm của một vùng VIẾT THẲNG và đủ lớn. Vùng sinh từ OFFSET/INDIRECT không có khóa: nó không nằm trong phụ thuộc
    /// tĩnh nên ô bên trong chưa chắc đã tính xong.
    private func cacheKey(_ e: FormulaExpr, trim: LookupTrim?, maxRows: Int?) -> FormulaAggregateCache.RangeKey? {
        guard case .range(let name, let r) = e,
              (r.end.row - r.start.row + 1) * (r.end.column - r.start.column + 1) >= FormulaAggregateCache.minimumCells,
              let sheet = context.resolveSheet(name) else { return nil }
        let direction: Int
        switch trim { case nil: direction = 0; case .rows: direction = 1; case .cols: direction = 2 }
        return .init(sheet: sheet, range: r, trim: direction, maxRows: maxRows ?? -1)
    }

    /// Khớp đúng (chế độ 0) như `lookupIndex`, qua chỉ mục dùng chung khi có thể; `cells` chỉ được trải ra khi thật sự cần.
    private func exactMatchIndex(_ key: CellValue, in cells: () -> [CellValue], cacheKey: FormulaAggregateCache.RangeKey?) -> Int? {
        guard let cache = context.aggregateCache, let cacheKey, cache.grids[cacheKey] != nil else {
            return lookupIndex(key, in: cells(), mode: 0)
        }
        if cache.firstIndexes[cacheKey] == nil { cache.firstIndexes[cacheKey] = .init(cells()) }
        let index = cache.firstIndexes[cacheKey]!
        switch key {
        case .number(let d): return index.numbers[d]
        case .string(let s) where !s.isEmpty && !WildcardPattern(s).hasWildcards:
            if let found = index.texts[FormulaAggregateCache.FirstIndex.textKey(s)] { return found }
            // Không thấy trong chỉ mục là không có, trừ khi có chữ mà phép so sánh và phép viết thường không chắc trùng nhau.
            if index.textsArePlain, FormulaAggregateCache.FirstIndex.isPlain(s) { return nil }
        default: break
        }
        return lookupIndex(key, in: cells(), mode: 0)
    }

    private func buildGrid(_ e: FormulaExpr, requireRange: Bool, trim: LookupTrim?, maxRows: Int?) throws -> Grid {
        // M7 lat 427: grid() la ngu canh ep mang (SUMPRODUCT va ho
        // tong hop doc luoi) — ham vo huong trong bieu thuc nang
        // tren vung thuong nhu Excel.
        // M7 lat 431: nhanh IF/IFS/SWITCH/CHOOSE duoc chon la tham
        // chieu mot vung (vd. database toan cot CW:DA qua IF) doc
        // thang qua mo ta tham chieu nhu .ref — eval qua ifArray
        // materialize du 1048576 hang x 5 cot vuot tran 4M thanh
        // #VALUE! trong khi tham chieu truc tiep cat theo vung dung.
        let forcedValue: EvalValue
        if case .call(let fname, _) = e,
           ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()),
           let d = multiAreaDescriptor(of: e), case .single(let sh, let rg) = d {
            forcedValue = .ref(sheet: sh, range: rg)
        } else {
            forcedValue = evalForced(e)
        }
        switch forcedValue {
        case .scalar(let v):
            if case .error = v { throw Abort(value: v) }
            return Grid(sheet: nil, origin: nil, rows: [[v]])
        case .lambda, .omitted: throw fail(FormulaErrors.value)
        case .array(let rows), .areas(let rows, _):
            if requireRange {
                // M7 lát 236: cửa sổ tràn là tham chiếu theo Excel (A1#,
                // OFFSET/INDEX/TRIMRANGE/LAMBDA qua tên trên tràn) nên họ
                // *IF(S) nhận; hằng mảng và mảng do hàm trả về (SEQUENCE,
                // TRANSPOSE, ...) vẫn #VALUE! như lát 91 đã khóa.
                // M7 lát 334: giao nhau bằng khoảng trắng của các tham chiếu
                // (kể cả giao tràn 3D) cũng là tham chiếu theo Excel nên họ
                // *IF(S) nhận; multiAreaDescriptor chỉ khác nil khi cả hai
                // toán hạng đều có mô tả tham chiếu và giao nhau thật —
                // hằng mảng / kết quả hàm vẫn #VALUE! như cũ.
                let isWindow: Bool
                if case .spill = e { isWindow = true }
                else if case .spaceIntersect = e { isWindow = multiAreaDescriptor(of: e) != nil }
                else { isWindow = spillWindow(of: e) != nil || threeDSpillWindows(of: e) != nil }
                guard isWindow else { throw fail(FormulaErrors.value) }
            }
            // M7 lat 430: luoi xep chong (.areas tu 3D/hop nhat toan
            // cot) tren 1M o cat hang trong o duoi nhu duong .ref
            // lat 427 cat theo vung dung + 1 — o trong sau du lieu
            // cuoi khong doi ket qua doc luoi, nhung giu nguyen thi
            // SERIESSUM 3D toan cot day luy thua 2^i toi tran
            // (#NUM!) trong khi toan cot don le (duong .ref da cat)
            // cho 1290. Chi cat hang duoi (duoi phang theo thu tu
            // doc): vi tri he so/o trong vung du lieu giu nguyen
            // (Data2 co du lieu o hang 3 van o chi so 1048578 nhu
            // Excel xep chong day du); khong cat cot (o trong giua
            // cac hang dau van la vi tri he so). Mang thuong (.array,
            // vd. nhanh IF toan cot) khong cat — ghep cap lat 429
            // dem o trong cho phia .ref bi cat. logicalCount giu so
            // o truoc cat cho ghep cap.
            if case .areas = forcedValue {
                let cellCount = rows.reduce(0) { $0 + $1.count }
                if cellCount > 1_000_000 {
                    var trimmed = rows
                    while trimmed.count > 1, let last = trimmed.last, last.allSatisfy({ $0 == .empty }) {
                        trimmed.removeLast()
                    }
                    return Grid(sheet: nil, origin: nil, rows: trimmed, logicalCount: cellCount)
                }
            }
            return Grid(sheet: nil, origin: nil, rows: rows)
        case .ref(let sh, let r):
            var eff = r
            // Lưới tràn tính trên vùng đầy đủ TRƯỚC khi cắt để lấy cả ô tràn
            // ngoài vùng dùng (neo SEQUENCE ở A1 tràn tới A5 nhưng inputs chỉ có A1).
            var fullOverlay: [CellReference: CellValue]? = nil
            if let trim, let ext = context.usedExtent(sheet: sh) {
                fullOverlay = spillOverlay(sheet: sh, range: r)
                eff = trimmedLookupRange(range: r, extent: ext, spillCells: fullOverlay!, direction: trim)
            }
            if let m = maxRows, eff.end.row - eff.start.row + 1 > m {
                eff = CellRange(eff.start, CellReference(column: eff.end.column, row: eff.start.row + max(m, 1) - 1))
            }
            var nr = eff.end.row - eff.start.row + 1, nc = eff.end.column - eff.start.column + 1
            let logicalCells = nr * nc
            // M7 lat 427: tham chieu cham canh sheet vuot 1M o (toan
            // cot 1048576 o < tran luoi 4M nen truoc day khong cat,
            // moi lan doc luoi dung 1M hang) cung cat theo vung dung
            // + 1 nhu materialize lat 426 — o trong ngoai vung dung
            // khong doi ket qua ho tong hop/doc luoi (SUMPRODUCT/
            // GCD/LCM/TEXTJOIN TRUE/tra cuu), vi tri van tuyet doi
            // nho goc eff.start giu nguyen.
            let touchesEdge = eff.end.row == CellReference.maxRow || eff.end.column == CellReference.maxColumn
            if nr * nc > maxGridCells || (touchesEdge && nr * nc > 1_000_000), let ext = context.usedExtent(sheet: sh) {
                // M7 lat 426: tham chieu cham canh sheet (toan cot/hang)
                // vuot gioi han luoi thi cat theo vung dung + 1 o trong
                // guard (giu o tran qua overlay) nhu duong trim o tren;
                // goc eff.start giu nguyen nen vi tri tra cuu van tuyet
                // doi. Vung lon that van #VALUE! nhu cu.
                let ov = fullOverlay ?? spillOverlay(sheet: sh, range: eff)
                fullOverlay = ov
                var endRow = eff.end.row, endCol = eff.end.column
                if eff.end.row == CellReference.maxRow {
                    var last = ext.maxRow
                    for ref in ov.keys where eff.contains(ref) { last = max(last, ref.row) }
                    endRow = min(endRow, max(last + 1, eff.start.row))
                }
                if eff.end.column == CellReference.maxColumn {
                    var last = ext.maxColumn
                    for ref in ov.keys where eff.contains(ref) { last = max(last, ref.column) }
                    endCol = min(endCol, max(last + 1, eff.start.column))
                }
                eff = CellRange(eff.start, CellReference(column: endCol, row: endRow))
                nr = eff.end.row - eff.start.row + 1
                nc = eff.end.column - eff.start.column + 1
            }
            guard nr * nc <= maxGridCells else { throw fail(FormulaErrors.value) }
            // M7 lát 125: vùng thường bao neo tràn đọc cả giá trị tràn.
            let overlay = fullOverlay ?? spillOverlay(sheet: sh, range: eff)
            var rows: [[CellValue]] = []
            rows.reserveCapacity(nr)
            for row in eff.start.row...eff.end.row {
                var line: [CellValue] = []
                line.reserveCapacity(nc)
                for col in eff.start.column...eff.end.column {
                    let ref = CellReference(column: col, row: row)
                    line.append(overlay[ref] ?? context.cellValue(sheet: sh, ref: ref))
                }
                rows.append(line)
            }
            return Grid(sheet: sh, origin: eff.start, rows: rows, logicalCount: logicalCells)
        }
    }

    // MARK: So khớp tra cứu

    private static func cmpSame(_ a: CellValue, _ b: CellValue) -> Int? {
        switch (a, b) {
        case (.number(let x), .number(let y)): return x < y ? -1 : (x > y ? 1 : 0)
        case (.string, .string), (.bool, .bool): return FormulaEvaluator.compare(a, b)
        default: return nil
        }
    }

    /// 0: khớp đúng (có ký tự đại diện cho văn bản); 1: lớn nhất ≤ khóa (tăng dần); -1: nhỏ nhất ≥ khóa (giảm dần).
    /// M7 lát 90: mode ±1 dùng TÌM NHỊ PHÂN như Excel (không quét tuyến tính,
    /// không dừng sớm ở phần tử đầu tiên lớn hơn khóa) — trên dữ liệu chưa sắp,
    /// kết quả theo đúng đường đi của tìm nhị phân (golden batch12/13:
    /// MATCH(2000000,B1:B5,1)=5, VLOOKUP(2,C1:C5,1,TRUE)=2,
    /// LOOKUP(2,C1:C4,B1:B4)=1800000; LibreOffice quét tuyến tính nên cho 1 /
    /// #N/A ở các ca này — probe-lat90.log). Trùng lặp: lấy lần xuất hiện
    /// CUỐI (LO đồng ý: MATCH(2,{1,2,2,2,3},1)=4).
    // Nội bộ module (không private) để xlookupArray ở FormulaEvaluator.swift
    // (M7 lát 110) dùng chung đường khớp với XLOOKUP vô hướng.
    func lookupIndex(_ key: CellValue, in vec: [CellValue], mode: Int) -> Int? {
        switch mode {
        case 0:
            if case .string(let s) = key {
                let w = WildcardPattern(s)
                for (i, v) in vec.enumerated() {
                    // M7 lát 230: khóa "" khớp ô trống như Excel (VLOOKUP("",
                    // A:A,1,FALSE) = 0 khi gặp ô trống đầu tiên sau dữ liệu).
                    if s.isEmpty, case .empty = v { return i }
                    guard case .string(let t) = v else { continue }
                    if w.hasWildcards ? w.matches(t) : FormulaEvaluator.cmpSame(v, key) == 0 { return i }
                }
                return nil
            }
            for (i, v) in vec.enumerated() where FormulaEvaluator.cmpSame(v, key) == 0 { return i }
            return nil
        case 1:
            return binaryApproxIndex(key, in: vec, larger: false)
        default:
            return binaryApproxIndex(key, in: vec, larger: true)
        }
    }

    /// Tìm nhị phân cho khớp gần đúng cổ điển (MATCH/VLOOKUP/LOOKUP/HLOOKUP).
    /// larger=false (mode 1, tăng dần): lớn nhất ≤ khóa; larger=true (mode -1,
    /// giảm dần): nhỏ nhất ≥ khóa. So sánh toàn phần (số < chuỗi < logic) như
    /// XMATCH nhị phân; trùng lặp → lần xuất hiện CUỐI (đi tiếp sang phải khi
    /// gặp giá trị bằng khóa). Không thấy → nil (#N/A ở nơi gọi).
    private func binaryApproxIndex(_ key: CellValue, in vec: [CellValue], larger: Bool) -> Int? {
        var lo = 0, hi = vec.count - 1
        var best: Int? = nil
        while lo <= hi {
            let mid = (lo + hi) / 2
            let c = Self.cmpTotal(vec[mid], key)
            if larger {
                // Giảm dần: vec[mid] ≥ khóa → ứng viên, tìm tiếp bên phải (giá
                // trị nhỏ hơn nhưng vẫn ≥ khóa); vec[mid] < khóa → bên trái.
                if c >= 0 { best = mid; lo = mid + 1 } else { hi = mid - 1 }
            } else {
                // Tăng dần: vec[mid] ≤ khóa → ứng viên, tìm tiếp bên phải;
                // vec[mid] > khóa → bên trái.
                if c <= 0 { best = mid; lo = mid + 1 } else { hi = mid - 1 }
            }
        }
        return best
    }

    /// XLOOKUP(lookup_value, lookup_array, return_array, [if_not_found], [match_mode], [search_mode]).
    /// match_mode: 0 khớp đúng (mặc định), -1 đúng hoặc nhỏ hơn gần nhất, 1 đúng hoặc lớn hơn gần nhất, 2 ký tự đại diện.
    /// search_mode: 1 từ đầu (mặc định), -1 từ cuối; 2/-2 (nhị phân) tính như 1/-1 — cùng kết quả trên dữ liệu đã sắp.
    /// Đường vô hướng này chỉ nhận return_array vector cùng hướng và cùng độ dài với lookup_array;
    /// return_array 2D (trả cả hàng/cột) do xlookupArray xử lý trước (M7 lát 110).
    private func xlookup(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...6)
        let key = try sc(a[0])
        let lg = try grid(a[1])
        let rg = try grid(a[2])
        guard lg.nRows == 1 || lg.nCols == 1 else { throw fail(FormulaErrors.value) }
        let horizontal = lg.nRows == 1 && lg.nCols > 1
        // M7 lát 284: return_array là vectơ cùng ĐỘ DÀI với lookup_array
        // thì khớp theo vị trí, KHÔNG bắt cùng hướng — Excel cho lookup
        // ngang 1×N trả về từ cột N×1 (và ngược lại), vd. XLOOKUP("hai",
        // {"mot","hai","ba"}, {1;2;3}) = 2. Trước đây nhánh ngang bắt
        // rg.nRows == 1 nên mọi XLOOKUP tra cứu theo tên chuỗi đều #VALUE!.
        let n = horizontal ? lg.nCols : lg.nRows
        guard rg.nRows == 1 || rg.nCols == 1, rg.flat.count == n else {
            throw fail(FormulaErrors.value)
        }
        let rvec: [CellValue] = rg.flat
        var lvec = lg.flat, rvecW = rvec
        let matchMode = a.count >= 5 ? Int(try nm(a[4]).rounded(.towardZero)) : 0
        let searchMode = a.count >= 6 ? Int(try nm(a[5]).rounded(.towardZero)) : 1
        // M7 lát 348: match_mode/search_mode ngoài miền → #VALUE! như
        // XMATCH (Excel: match_mode chỉ -1/0/1/2, search_mode chỉ
        // -2/-1/1/2; wildcard + tìm nhị phân → #VALUE!).
        guard [-1, 0, 1, 2].contains(matchMode), [-2, -1, 1, 2].contains(searchMode) else {
            throw fail(FormulaErrors.value)
        }
        if matchMode == 2 && (searchMode == 2 || searchMode == -2) { throw fail(FormulaErrors.value) }
        if searchMode < 0 { lvec.reverse(); rvecW.reverse() }
        // Khớp gần đúng của XLOOKUP không giả định thứ tự sắp xếp như MATCH cổ điển:
        // quét tuyến tính lấy giá trị nhỏ/lớn hơn gần nhất (khớp đúng thắng ngay, xuất hiện đầu tiên theo chiều tìm).
        let hit: Int?
        switch matchMode {
        case -1: hit = approxIndex(key, in: lvec, larger: false)
        case 1: hit = approxIndex(key, in: lvec, larger: true)
        default: hit = lookupIndex(key, in: lvec, mode: 0)
        }
        guard let hit = hit else {
            // M7 lát 348: if_not_found BỎ TRỐNG (đối số `.empty`) thì không
            // phải thay thế — trượt phải #N/A; chỉ ô/biểu thức rỗng thật
            // (vd. tham chiếu tới ô trống) mới trả 0 như trước.
            if a.count >= 4, a[3] != .empty {
                let v = try sc(a[3])
                return v == .empty ? .number(0) : v
            }
            throw fail(FormulaErrors.na)
        }
        let out = rvecW[hit]
        return out == .empty ? .number(0) : out
    }

    /// XMATCH(lookup_value, lookup_array, [match_mode], [search_mode]): vị trí 1-based.
    /// match_mode: 0 khớp đúng (mặc định), -1 đúng hoặc nhỏ hơn gần nhất, 1 đúng hoặc lớn hơn
    /// gần nhất, 2 ký tự đại diện. search_mode: 1 từ đầu (mặc định), -1 từ cuối, 2 nhị phân
    /// tăng dần, -2 nhị phân giảm dần. Không thấy → #N/A; match_mode/search_mode ngoài
    /// miền, lookup_array không phải vector, hoặc ký tự đại diện + tìm nhị phân → #VALUE!.
    private func xmatch(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...4)
        let key = try sc(a[0])
        let g = try grid(a[1])
        guard g.nRows == 1 || g.nCols == 1 else { throw fail(FormulaErrors.value) }
        let matchMode = a.count >= 3 ? Int(try nm(a[2]).rounded(.towardZero)) : 0
        let searchMode = a.count >= 4 ? Int(try nm(a[3]).rounded(.towardZero)) : 1
        guard [-1, 0, 1, 2].contains(matchMode), [-2, -1, 1, 2].contains(searchMode) else {
            throw fail(FormulaErrors.value)
        }
        if matchMode == 2 && (searchMode == 2 || searchMode == -2) { throw fail(FormulaErrors.value) }
        var vec = g.flat
        if searchMode == -1 { vec.reverse() }
        let hit: Int?
        switch searchMode {
        case 2: hit = binaryLookupIndex(key, in: vec, ascending: true, matchMode: matchMode)
        case -2: hit = binaryLookupIndex(key, in: vec, ascending: false, matchMode: matchMode)
        default:
            switch matchMode {
            case -1: hit = approxIndex(key, in: vec, larger: false)
            case 1: hit = approxIndex(key, in: vec, larger: true)
            default: hit = lookupIndex(key, in: vec, mode: 0)
            }
        }
        guard let hit = hit else { throw fail(FormulaErrors.na) }
        // M7 lát 236: tìm ngược đảo vector rồi mới khớp — chỉ số tìm được
        // là chỉ số trên vector đã đảo, phải ánh xạ ngược về vị trí gốc
        // (n - hit, 1-based) thay vì trả hit + 1 (điểm đầu của bản đảo).
        if searchMode == -1 { return .number(Double(vec.count - hit)) }
        return .number(Double(hit + 1))
    }

    /// So sánh toàn phần theo thứ tự Excel (số < chuỗi < logic < lỗi < rỗng) để tìm
    /// nhị phân; cmpSame chỉ so được cùng kiểu nên nil thì rơi về hạng.
    private static func cmpTotal(_ a: CellValue, _ b: CellValue) -> Int {
        if let c = cmpSame(a, b) { return c }
        func rank(_ v: CellValue) -> Int {
            switch v { case .number: return 0; case .string: return 1; case .bool: return 2; case .error: return 3; case .empty: return 4 }
        }
        let ra = rank(a), rb = rank(b)
        return ra == rb ? 0 : (ra < rb ? -1 : 1)
    }

    /// Tìm nhị phân trên mảng đã sắp (tăng dần nếu ascending, giảm dần nếu không).
    /// matchMode 0: khớp đúng (vị trí đầu tiên); -1: lớn nhất ≤ khóa; 1: nhỏ nhất ≥ khóa.
    private func binaryLookupIndex(_ key: CellValue, in vec: [CellValue], ascending: Bool, matchMode: Int) -> Int? {
        var lo = 0, hi = vec.count - 1
        var best: Int? = nil
        while lo <= hi {
            let mid = (lo + hi) / 2
            let c = Self.cmpTotal(vec[mid], key)
            if c == 0 {
                var i = mid
                while i > 0 && Self.cmpTotal(vec[i - 1], key) == 0 { i -= 1 }
                return i
            }
            switch matchMode {
            case -1:
                if c <= 0 {
                    best = mid
                    if ascending { lo = mid + 1 } else { hi = mid - 1 }
                } else if ascending { hi = mid - 1 } else { lo = mid + 1 }
            case 1:
                if c >= 0 {
                    best = mid
                    if ascending { hi = mid - 1 } else { lo = mid + 1 }
                } else if ascending { lo = mid + 1 } else { hi = mid - 1 }
            default:
                if ascending ? c < 0 : c > 0 { lo = mid + 1 } else { hi = mid - 1 }
            }
        }
        return best
    }

    /// Chỉ số cho XLOOKUP match_mode ±1: khớp đúng (đầu tiên) thắng ngay; không thì phần tử
    /// lớn nhất ≤ key (larger == false) hoặc nhỏ nhất ≥ key (larger == true), đầu tiên đạt cực trị đó.
    // Nội bộ module (không private) để xlookupArray ở FormulaEvaluator.swift
    // (M7 lát 110) dùng chung đường khớp với XLOOKUP vô hướng.
    func approxIndex(_ key: CellValue, in vec: [CellValue], larger: Bool) -> Int? {
        var best: Int? = nil
        for (i, v) in vec.enumerated() {
            guard let c = FormulaEvaluator.cmpSame(v, key) else { continue }
            if c == 0 { return i }
            guard larger ? c > 0 : c < 0 else { continue }
            if let b = best, let bc = FormulaEvaluator.cmpSame(v, vec[b]), larger ? bc >= 0 : bc <= 0 { continue }
            best = i
        }
        return best
    }

    private func vhlookup(_ a: [FormulaExpr], vertical: Bool) throws -> CellValue {
        try need(a, 3...4)
        let key = try sc(a[0])
        if case .ref(let sh, let r) = eval(a[1]) {
            // Vùng tham chiếu: chỉ đọc cột (hàng) khoá rồi đúng MỘT ô kết quả như Excel — dựng cả khối A:G buộc
            // tính mọi ô công thức trong khối nên báo vòng giả (issue #11, lan06) và chậm.
            let idx = try nm(a[2]).rounded(.towardZero)
            let approx = a.count == 4 ? try bl(a[3]) : true
            guard idx >= 1 else { throw fail(FormulaErrors.value) }
            let span = Int(min(idx, 2_000_000))
            let extentOK = span <= (vertical ? r.end.column - r.start.column : r.end.row - r.start.row) + 1
            guard extentOK else { throw fail(FormulaErrors.ref) }
            let keys = vertical
                ? CellRange(r.start, CellReference(column: r.start.column, row: r.end.row))
                : CellRange(r.start, CellReference(column: r.end.column, row: r.start.row))
            let column = FormulaExpr.range(sheet: sh, range: keys)
            let trim: LookupTrim = vertical ? .rows : .cols
            // Bảng tra không viết thẳng (OFFSET, INDIRECT, tên động) thì không dùng đệm.
            var literal = false
            if case .range = a[1] { literal = true }
            let vec = try (literal ? grid(column, trim: trim) : buildGrid(column, requireRange: false, trim: trim, maxRows: nil))
            guard let hit = approx
                ? lookupIndex(key, in: vec.flat, mode: 1)
                : exactMatchIndex(key, in: { vec.flat }, cacheKey: literal ? cacheKey(column, trim: trim, maxRows: nil) : nil) else { throw fail(FormulaErrors.na) }
            let ref = vertical
                ? CellReference(column: r.start.column + span - 1, row: r.start.row + hit)
                : CellReference(column: r.start.column + hit, row: r.start.row + span - 1)
            let out = try buildGrid(.range(sheet: sh, range: CellRange(ref, ref)), requireRange: false, trim: nil, maxRows: nil).flat[0]
            if case .empty = out { return .number(0) }
            return out
        }
        // M7 lát 230: cắt vùng tra cứu theo vùng dùng (dọc → cắt hàng, ngang → cắt cột).
        let g = try grid(a[1], trim: vertical ? .rows : .cols)
        let idx = try nm(a[2]).rounded(.towardZero)
        let approx = a.count == 4 ? try bl(a[3]) : true
        guard idx >= 1 else { throw fail(FormulaErrors.value) }
        let span = Int(idx)
        guard span <= (vertical ? g.nCols : g.nRows) else { throw fail(FormulaErrors.ref) }
        let vec = vertical ? g.rows.map { $0[0] } : g.rows[0]
        guard let hit = lookupIndex(key, in: vec, mode: approx ? 1 : 0) else { throw fail(FormulaErrors.na) }
        let out = vertical ? g.rows[hit][span - 1] : g.rows[span - 1][hit]
        if case .empty = out { return .number(0) }
        return out
    }

    private func match(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...3)
        let key = try sc(a[0])
        // M7 lát 230: cắt theo chiều dài hơn của vùng (cột → cắt hàng, hàng → cắt cột).
        let trim: LookupTrim?
        if case .ref(_, let r) = eval(a[1]) {
            trim = (r.end.row - r.start.row) >= (r.end.column - r.start.column) ? .rows : .cols
        } else { trim = nil }
        let g = try grid(a[1], trim: trim)
        let t = a.count == 3 ? try nm(a[2]) : 1
        guard g.nRows == 1 || g.nCols == 1 else { throw fail(FormulaErrors.na) }
        let mode = t > 0 ? 1 : (t < 0 ? -1 : 0)
        guard let i = mode == 0
            ? exactMatchIndex(key, in: { g.flat }, cacheKey: cacheKey(a[1], trim: trim, maxRows: nil))
            : lookupIndex(key, in: g.flat, mode: mode) else { throw fail(FormulaErrors.na) }
        return .number(Double(i + 1))
    }

    // MARK: M7 lát 75 — LOOKUP / ADDRESS / FORMULATEXT / COUNTBLANK / DOLLAR / FIXED

    /// LOOKUP cổ điển (không ký tự đại diện, luôn khớp gần đúng như VLOOKUP
    /// với range_lookup=TRUE): giá trị lớn nhất ≤ khóa trong vector/mảng đã sắp.
    /// - Dạng vector: LOOKUP(khóa, vector_tra, vector_kết_quả) — hai vector cùng
    ///   độ dài (khác độ dài → #N/A); vector_tra không phải vector → #VALUE!.
    /// - Dạng mảng: LOOKUP(khóa, mảng) — mảng rộng hơn cao thì tìm ở hàng đầu,
    ///   trả ở hàng cuối; ngược lại (kể cả vuông) tìm ở cột đầu, trả ở cột cuối.
    /// Không tìm được (khóa nhỏ hơn mọi giá trị) → #N/A; ô kết quả trống → 0.
    private func lookup(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...3)
        let key = try sc(a[0])
        // M7 lát 230: dạng 1 mảng cắt như MATCH; dạng 2 vector KHÔNG cắt
        // (hai vector phải cùng độ dài — cắt riêng theo từng sheet có thể
        // lệch nhau khi khác sheet/khác vùng dữ liệu, như Excel vẫn khớp
        // theo vị trí).
        let trim: LookupTrim?
        if a.count == 3 { trim = nil }
        else if case .ref(_, let r) = eval(a[1]) {
            trim = (r.end.row - r.start.row) >= (r.end.column - r.start.column) ? .rows : .cols
        } else { trim = nil }
        let g = try grid(a[1], trim: trim)
        if a.count == 3 {
            let rg = try grid(a[2])
            guard g.nRows == 1 || g.nCols == 1 else { throw fail(FormulaErrors.value) }
            guard rg.nRows == 1 || rg.nCols == 1 else { throw fail(FormulaErrors.value) }
            let lvec = g.flat, rvec = rg.flat
            guard rvec.count == lvec.count else { throw fail(FormulaErrors.na) }
            guard let hit = lookupIndex(key, in: lvec, mode: 1) else { throw fail(FormulaErrors.na) }
            let out = rvec[hit]
            if case .empty = out { return .number(0) }
            return out
        }
        let horizontal = g.nCols > g.nRows
        let vec = horizontal ? g.rows[0] : g.rows.map { $0[0] }
        guard let hit = lookupIndex(key, in: vec, mode: 1) else { throw fail(FormulaErrors.na) }
        let out = horizontal ? g.rows[g.nRows - 1][hit] : g.rows[hit][g.nCols - 1]
        if case .empty = out { return .number(0) }
        return out
    }

    /// ADDRESS(hàng, cột, [abs_num=1], [a1=TRUE], [tên_sheet]): địa chỉ ô dạng
    /// văn bản. abs_num 1=$A$1, 2=A$1, 3=$A1, 4=A1 (khác → #VALUE!); a1=FALSE
    /// → kiểu R1C1 (R1C1 / R1C[1] / R[1]C1 / R[1]C[1]); hàng/cột ngoài giới
    /// hạn (1...1048576 / 1...16384) → #VALUE!. Tên sheet chỉ trích dẫn '...'
    /// khi chứa ký tự đặc biệt, bắt đầu bằng chữ số, hoặc trông như tham chiếu.
    private func address(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...5)
        let row = Int(try nm(a[0]).rounded(.towardZero))
        let col = Int(try nm(a[1]).rounded(.towardZero))
        guard (1...CellReference.maxRow).contains(row),
              (1...CellReference.maxColumn).contains(col) else { throw fail(FormulaErrors.value) }
        // M7 lat 412: doi so bo trong (,,) lay mac dinh Excel
        // (abs_num = 1, a1 = TRUE) thay vi ep .empty thanh 0/false.
        let absNum = (a.count >= 3 && a[2] != .empty) ? Int(try nm(a[2]).rounded(.towardZero)) : 1
        guard (1...4).contains(absNum) else { throw fail(FormulaErrors.value) }
        let a1Style = (a.count >= 4 && a[3] != .empty) ? try bl(a[3]) : true
        let absRow = absNum == 1 || absNum == 2
        let absCol = absNum == 1 || absNum == 3
        let body: String
        if a1Style {
            body = (absCol ? "$" : "") + CellReference.columnName(col)
                 + (absRow ? "$" : "") + String(row)
        } else {
            body = "R" + (absRow ? String(row) : "[\(row)]")
                 + "C" + (absCol ? String(col) : "[\(col)]")
        }
        guard a.count >= 5 else { return .string(body) }
        let sheet = try tx(a[4])
        guard !sheet.isEmpty else { return .string(body) }
        return .string(quotedSheetName(sheet) + "!" + body)
    }

    /// Tên sheet trong kết quả ADDRESS: giữ nguyên khi chỉ gồm chữ/số/_/./$,
    /// không bắt đầu bằng chữ số, không trông như tham chiếu A1 hay R1C1;
    /// còn lại trích dẫn '...' và nhân đôi dấu ' trong tên.
    private func quotedSheetName(_ s: String) -> String {
        var plain = !s.isEmpty
        if plain, let first = s.unicodeScalars.first, first.value >= 48, first.value <= 57 { plain = false }
        if plain {
            for u in s.unicodeScalars {
                let v = u.value
                let ok = (v >= 65 && v <= 90) || (v >= 97 && v <= 122) || (v >= 48 && v <= 57)
                      || v == 95 || v == 46 || v == 36
                if !ok { plain = false; break }
            }
        }
        if plain, CellReference(s) != nil { plain = false }
        if plain {
            let up = s.uppercased()
            if up.hasPrefix("R"), let cIdx = up.firstIndex(of: "C") {
                let rPart = String(up[up.index(after: up.startIndex)..<cIdx])
                let cPart = String(up[up.index(after: cIdx)...])
                if !rPart.isEmpty, !cPart.isEmpty,
                   rPart.allSatisfy({ $0.isNumber }), cPart.allSatisfy({ $0.isNumber }) { plain = false }
            }
        }
        return plain ? s : "'" + s.replacingOccurrences(of: "'", with: "''") + "'"
    }

    /// FORMULATEXT(tham_chiếu): chuỗi công thức gốc của ô, kèm dấu "=".
    /// Ô không chứa công thức → #N/A; vùng nhiều ô / hằng mảng / giá trị
    /// không phải tham chiếu → #VALUE!; lỗi trong đối số lan truyền nguyên vẹn.
    private func formulaText(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        switch eval(a[0]) {
        case .scalar(let v):
            if case .error = v { throw Abort(value: v) }
            throw fail(FormulaErrors.value)
        case .lambda, .omitted: throw fail(FormulaErrors.value)
        case .array, .areas: throw fail(FormulaErrors.value)
        case .ref(let sh, let r):
            guard r.start == r.end else { throw fail(FormulaErrors.value) }
            guard let f = context.formulaText(sheet: sh, ref: r.start) else { throw fail(FormulaErrors.na) }
            // M7 lát 185: FORMULATEXT trả chuỗi công thức HIỂN THỊ như Excel —
            // lược tiền tố _xlfn. / _xlws. chỉ có trong tệp XLSX (vd.
            // _xlfn.SEQUENCE, _xlfn._xlws.FILTER → SEQUENCE, FILTER).
            return .string(f.replacingOccurrences(of: "_xlfn.", with: "", options: .caseInsensitive)
                .replacingOccurrences(of: "_xlws.", with: "", options: .caseInsensitive))
        }
    }

    /// COUNTBLANK(vùng): số ô trống trong vùng. Ô chứa công thức trả "" cũng
    /// tính là trống (như Excel); số/chuỗi/bool/lỗi đều không tính. Đối số
    /// trực tiếp: "" → 1, số/bool → 0; lỗi lan truyền nguyên vẹn.
    private func countBlank(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        func isBlank(_ v: CellValue) -> Bool {
            switch v {
            case .empty: return true
            case .string(let s): return s.isEmpty
            default: return false
            }
        }
        switch eval(a[0]) {
        case .scalar(let v):
            if case .error = v { throw Abort(value: v) }
            return .number(isBlank(v) ? 1 : 0)
        case .lambda, .omitted: throw fail(FormulaErrors.value)
        case .array(let rows), .areas(let rows, _):
            return .number(Double(rows.flatMap { $0 }.filter(isBlank).count))
        case .ref(let sh, let r):
            // M7 lat 427: grid() cat tham chieu cham canh sheet theo
            // vung dung + 1 — COUNTBLANK phai dem du o trong o duoi
            // phan cat (COUNTBLANK(B:B) = 1048576 - so o khong trong,
            // khoa lat 426): o khong trong nam tron trong luoi da
            // cat (vung dung + overlay tran), phan con lai toan trong.
            _ = sh
            let g = try grid(a[0])
            let total = Double(r.end.row - r.start.row + 1) * Double(r.end.column - r.start.column + 1)
            let nonBlank = g.flat.filter { !isBlank($0) }.count
            return .number(total - Double(nonBlank))
        }
    }

    /// DOLLAR(số, [số_thập_phân=2]): "$1,234.57"; số âm → "($1,234.57)".
    private func dollar(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...2)
        let x = try nm(a[0])
        let dec = a.count == 2 ? Int(try nm(a[1]).rounded(.towardZero)) : 2
        return .string(try moneyText(x, decimals: dec, currency: true))
    }

    /// FIXED(số, [số_thập_phân=2], [không_dấu_phẩy=FALSE]): "1,234.57" hoặc
    /// "1234.57"; số âm giữ dấu trừ ("-1,234.57").
    private func fixed(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...3)
        let x = try nm(a[0])
        let dec = a.count >= 2 ? Int(try nm(a[1]).rounded(.towardZero)) : 2
        let noCommas = a.count >= 3 ? try bl(a[2]) : false
        return .string(try moneyText(x, decimals: dec, currency: false, noCommas: noCommas))
    }

    /// Định dạng tiền/số cố định cho DOLLAR/FIXED: dùng chung FormulaTextFormat
    /// như TEXT. decimals >= 0: để bộ định dạng tự làm tròn và chọn section
    /// theo dấu của giá trị gốc (số âm làm tròn về 0 vẫn giữ "($0.00)" /
    /// "-0.00" như Excel); decimals < 0: làm tròn trước về bên trái dấu phẩy
    /// rồi tự gắn dấu (tránh -0.0 mất dấu khi qua bộ định dạng). Số thập phân
    /// hiển thị tối đa 30 (giới hạn của Excel).
    private func moneyText(_ x: Double, decimals dec: Int, currency: Bool, noCommas: Bool = false) throws -> String {
        let d = min(max(dec, -30), 30)
        let frac = d > 0 ? "." + String(repeating: "0", count: d) : ""
        let intPat = noCommas ? "0" : "#,##0"
        if d >= 0 {
            let fmt = currency
                ? "$" + intPat + frac + ";($" + intPat + frac + ")"
                : intPat + frac
            guard let out = FormulaTextFormat.format(x, fmt) else { throw fail(FormulaErrors.value) }
            return out
        }
        let v = FormulaEvaluator.round(x, digits: d)
        guard let bodyNum = FormulaTextFormat.format(abs(v), intPat) else { throw fail(FormulaErrors.value) }
        if currency { return x < 0 ? "($" + bodyNum + ")" : "$" + bodyNum }
        return x < 0 ? "-" + bodyNum : bodyNum
    }

    // MARK: Ngẫu nhiên / chuyển đổi cơ số / chuỗi lũy thừa (M7 lát 76, INBOX-MAC #17)

    /// RAND(): số thực ngẫu nhiên trong [0, 1). Không đối số; mỗi lần tính lại cho giá trị mới.
    private func randFn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 0...0)
        return .number(Double.random(in: 0..<1))
    }

    /// RANDBETWEEN(nhỏ_nhất, lớn_nhất): số nguyên ngẫu nhiên trong [nhỏ_nhất, lớn_nhất].
    /// Giới hạn cắt cụt về số nguyên; nhỏ_nhất > lớn_nhất → #NUM!.
    private func randBetween(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let lo = try nm(a[0]).rounded(.towardZero)
        let hi = try nm(a[1]).rounded(.towardZero)
        guard lo.isFinite, hi.isFinite, lo >= -9.0e18, hi <= 9.0e18 else { throw fail(FormulaErrors.num) }
        let l = Int(lo), h = Int(hi)
        guard l <= h else { throw fail(FormulaErrors.num) }
        return .number(Double(Int.random(in: l...h)))
    }

    /// EXACT(văn_bản1, văn_bản2): so sánh phân biệt hoa/thường. Số/logic ép thành văn bản
    /// ("1", "TRUE"); lỗi trong đối số lan truyền.
    private func exactFn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let x = try tx(a[0])
        let y = try tx(a[1])
        return .bool(x == y)
    }

    /// BASE(số, cơ_số, [độ_dài_tối_thiểu=0]): số → văn bản theo cơ số 2–36 (chữ hoa A–Z),
    /// đệm số 0 ở đầu tới độ_dài_tối_thiểu (không cắt khi dài hơn). Số âm, cơ số ngoài
    /// 2–36, độ dài ngoài 0–255 → #NUM!.
    private func baseFn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...3)
        let x = try nm(a[0]).rounded(.towardZero)
        let radix = Int(try nm(a[1]).rounded(.towardZero))
        let minLen = a.count == 3 ? Int(try nm(a[2]).rounded(.towardZero)) : 0
        guard x.isFinite, x >= 0, (2...36).contains(radix), (0...255).contains(minLen) else {
            throw fail(FormulaErrors.num)
        }
        let digits = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
        var n = x
        var out = ""
        if n == 0 {
            out = "0"
        } else {
            while n > 0 {
                let d = Int(n.truncatingRemainder(dividingBy: Double(radix)))
                out = String(digits[digits.index(digits.startIndex, offsetBy: d)]) + out
                n = (n / Double(radix)).rounded(.towardZero)
            }
        }
        if out.count < minLen { out = String(repeating: "0", count: minLen - out.count) + out }
        return .string(out)
    }

    /// DECIMAL(văn_bản, cơ_số): văn bản theo cơ số 2–36 → số. Cơ số ngoài 2–36, ký tự
    /// không hợp lệ với cơ số, văn bản dài hơn 255 ký tự → #NUM!; văn bản rỗng → #VALUE!.
    /// Chấp nhận dấu + / − ở đầu và khoảng trắng ở hai đầu.
    private func decimalFn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let radix = Int(try nm(a[1]).rounded(.towardZero))
        guard (2...36).contains(radix) else { throw fail(FormulaErrors.num) }
        var text = try tx(a[0]).trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, text.count <= 255 else {
            throw fail(text.isEmpty ? FormulaErrors.value : FormulaErrors.num)
        }
        var sign = 1.0
        if text.hasPrefix("-") { sign = -1; text.removeFirst() }
        else if text.hasPrefix("+") { text.removeFirst() }
        guard !text.isEmpty else { throw fail(FormulaErrors.value) }
        var value = 0.0
        for ch in text.uppercased() {
            let d: Int
            if let v = ch.asciiValue, v >= 48 && v <= 57 { d = Int(v - 48) }
            else if let v = ch.asciiValue, v >= 65 && v <= 90 { d = Int(v - 65) + 10 }
            else { throw fail(FormulaErrors.num) }
            guard d < radix else { throw fail(FormulaErrors.num) }
            value = value * Double(radix) + Double(d)
            guard value.isFinite else { throw fail(FormulaErrors.num) }
        }
        return .number(sign * value)
    }

    /// SERIESSUM(x, n, m, hệ_số): x^n·c1 + x^(n+m)·c2 + x^(n+2m)·c3 + … Hệ số lấy từ
    /// vùng/mảng/hằng: ô trống = 0; hệ số không phải số → #VALUE!; lũy thừa theo đúng
    /// ngữ nghĩa POWER của engine (0^0 → #NUM!, 0^âm → #DIV/0!); số hạng tràn → #NUM!.
    private func seriesSum(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...4)
        let x = try nm(a[0])
        let n = try nm(a[1]).rounded(.towardZero)
        let m = try nm(a[2]).rounded(.towardZero)
        let g = try grid(a[3])
        var sum = 0.0
        for (i, c) in g.flat.enumerated() {
            if case .error(let e) = c { throw Abort(value: .error(e)) }
            guard let cv = number(c) else { throw fail(FormulaErrors.value) }
            let exp = n + Double(i) * m
            if x == 0 && exp == 0 { throw fail(FormulaErrors.num) }
            if x == 0 && exp < 0 { throw fail(FormulaErrors.div0) }
            let term = pow(x, exp) * cv
            guard term.isFinite else { throw fail(FormulaErrors.num) }
            sum += term
            guard sum.isFinite else { throw fail(FormulaErrors.num) }
        }
        return .number(sum)
    }

    /// HYPERLINK(địa_chỉ_liên_kết, [tên_hiển_thị]): trả tên hiển thị (ép thành văn bản),
    /// kể cả tên hiển thị rỗng; không có tên hiển thị thì trả chính địa chỉ liên kết.
    /// Chỉ trả giá trị — engine không tạo liên kết thật trong ô.
    private func hyperlinkFn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...2)
        let link = try tx(a[0])
        if a.count == 2 { return .string(try tx(a[1])) }
        return .string(link)
    }

    // MARK: INDEX / CHOOSE (trả tham chiếu)

    private func index(_ a: [FormulaExpr]) throws -> EvalValue {
        try need(a, 2...4)
        let r = try nm(a[1]).rounded(.towardZero)
        let c = a.count >= 3 ? try nm(a[2]).rounded(.towardZero) : nil
        if r < 0 || (c ?? 0) < 0 { throw fail(FormulaErrors.value) }
        // M7 lát 396: dạng tham chiếu INDEX(reference,row,col,area_num)
        // (Excel) — chọn vùng thứ area_num của tham chiếu đa vùng
        // (hợp nhất, tham chiếu cấu trúc nhiều vùng rời, 3D theo
        // sheet); vùng không tồn tại → #REF!, area_num < 1 → #VALUE!;
        // đối số đầu không phải tham chiếu (mảng hằng/kết quả hàm) →
        // #VALUE!. Hàng/cột 0 trả cả hàng/cột của vùng đã chọn.
        if a.count == 4 {
            let area = try nm(a[3]).rounded(.towardZero)
            if area < 1 { throw fail(FormulaErrors.value) }
            func flatten(_ d: ReferenceDescriptor) -> [(sheet: String, range: CellRange)] {
                switch d {
                case .single(let s, let rg): return [(s, rg)]
                case .multi(let sheets, let rg): return sheets.map { ($0, rg) }
                case .union(let parts): return parts.flatMap(flatten)
                case .spill3D(let windows): return windows
                }
            }
            let areas: [(sheet: String, range: CellRange)]
            if let d = multiAreaDescriptor(of: a[0]) {
                areas = flatten(d)
            } else if case .union(let parts) = a[0] {
                // M7 lat 418: hop nhat co phan khong co mo ta vi vung
                // rong (tham chieu cau truc 0 hang du lieu) — mo ta toan
                // hop nhat nil nhung cac phan con lai van chon duoc theo
                // area_num (Excel: INDEX((T3[Gia],B2:B6),0,0,2) tra vung
                // 2). Phan rong giu mot suat vung (range nil); chon dung
                // suat rong -> #REF!. Phan khong phai tham chieu -> giu
                // #VALUE! nhu cu.
                var slots: [(sheet: String, range: CellRange?)] = []
                for p in parts {
                    if let d = multiAreaDescriptor(of: p) {
                        slots += flatten(d).map { (sheet: $0.sheet, range: Optional($0.range)) }
                    } else {
                        switch eval(p) {
                        case .areas(let rows, _):
                            guard rows.isEmpty else { throw fail(FormulaErrors.value) }
                            slots.append((sheet: context.currentSheet, range: nil))
                        case .scalar(let v):
                            if case .error = v { throw Abort(value: v) }
                            // Phan cau truc 0 hang du lieu danh gia ra
                            // o trong — giu mot suat vung rong nhu
                            // nhanh `.areas` o tren.
                            if case .empty = v, case .structuredRef = p {
                                slots.append((sheet: context.currentSheet, range: nil))
                            } else {
                                throw fail(FormulaErrors.value)
                            }
                        case .ref(let sh, let rg):
                            slots.append((sheet: sh, range: rg))
                        case .lambda, .omitted, .array:
                            throw fail(FormulaErrors.value)
                        }
                    }
                }
                guard Int(area) <= slots.count else { throw fail(FormulaErrors.ref) }
                let slot = slots[Int(area) - 1]
                guard let rg = slot.range else { throw fail(FormulaErrors.ref) }
                return try indexInRef(sheet: slot.sheet, range: rg, row: r, col: c)
            } else {
                switch eval(a[0]) {
                case .scalar(let v):
                    if case .error = v { throw Abort(value: v) }
                    throw fail(FormulaErrors.value)
                case .ref(let sh, let rg): areas = [(sh, rg)]
                case .lambda, .omitted, .array, .areas: throw fail(FormulaErrors.value)
                }
            }
            guard Int(area) <= areas.count else { throw fail(FormulaErrors.ref) }
            let picked = areas[Int(area) - 1]
            return try indexInRef(sheet: picked.sheet, range: picked.range, row: r, col: c)
        }
        // M7 lat 427: doi so mang cua INDEX la ngu canh ep mang —
        // INDEX(ISNUMBER(B2:B3),2) nang ISNUMBER tren vung thuong
        // nhu Excel (khoa lat 321 #VALUE! duoc sua co chung cu).
        let raw0 = evalForced(a[0])
        switch raw0 {
        case .scalar(let v):
            if case .error = v { throw Abort(value: v) }
            guard r <= 1, (c ?? 1) <= 1 else { throw fail(FormulaErrors.ref) }
            return .scalar(v)
        case .lambda, .omitted: throw fail(FormulaErrors.value)
        case .array(let rows), .areas(let rows, _):
            let nr = rows.count, nc = rows.first?.count ?? 0
            var row = Int(r), col = c.map { Int($0) }
            // M7 lat 419: INDEX tren vung tran (neo#) chon mot o tra THAM
            // CHIEU toi o tran do nhu Excel (INDEX la ham tra tham chieu
            // khi nguon la tham chieu — ROW(INDEX(U10#,3)) = hang cua o
            // tran thu 3); truoc day nhanh .array chi tra gia tri vo
            // huong nen ROW/COLUMN tren INDEX tran -> #VALUE!. Hang/cot
            // 0 giu mang gia tri nhu cu (ca cot/hang tran duoi dang
            // mang, khoa lat 91/413).
            if case .array = raw0, let sr = try? spillRange(a[0]) {
                var srow = row, scol = col
                if scol == nil {
                    if nr == 1 && nc > 1 { scol = srow; srow = 1 } else if nc == 1 { scol = 1 } else { scol = 0 }
                }
                if srow > 0, let sc = scol, sc > 0 {
                    guard srow <= nr, sc <= nc else { throw fail(FormulaErrors.ref) }
                    let cell = CellReference(column: sr.range.start.column + sc - 1, row: sr.range.start.row + srow - 1)
                    return .ref(sheet: sr.sheet, range: CellRange(cell, cell))
                }
            }
            if col == nil {
                if nr == 1 && nc > 1 { col = row; row = 1 } else if nc == 1 { col = 1 } else { col = 0 }
            }
            // M7 lat 413: INDEX khong area_num tren hop nhat tran (mo
            // ta `.union`) tra THAM CHIEU toi o da chon trong vung
            // chua hang xep chong do (INDEX la ham tra tham chieu
            // khi nguon la tham chieu — OFFSET(INDEX(hop nhat,3),1,0)
            // phai dich tu o that); truoc day chi tra gia tri vo
            // huong/mang nen OFFSET tren INDEX hop nhat -> #VALUE!.
            // Hang 0 (ca cot qua nhieu vung roi) va cot 0 (ca hang
            // xep chong, gom o dem trong vuot chieu rong vung chua
            // hang) giu mang gia tri luoi xep chong nhu cu — tra
            // .ref hang cua mot vung lam mat dem trong (CSE phat
            // song o don thay vi [gia tri, trong], COLUMNS hang
            // thanh 1 thay vi chieu rong luoi); o dem trong (cot
            // vuot chieu rong vung chua hang) tra trong vo huong
            // nhu luoi dem.
            if case .areas = raw0,
               let d = multiAreaDescriptor(of: a[0]),
               case .union = d {
                func flatAreas(_ d: ReferenceDescriptor) -> [(sheet: String, range: CellRange)] {
                    switch d {
                    case .single(let s, let rg): return [(s, rg)]
                    case .multi(let sheets, let rg): return sheets.map { ($0, rg) }
                    case .union(let parts): return parts.flatMap(flatAreas)
                    case .spill3D(let windows): return windows
                    }
                }
                let areas = flatAreas(d)
                guard row >= 0, row <= nr, let cc = col, cc >= 0, cc <= nc else {
                    throw fail(FormulaErrors.ref)
                }
                if row > 0, cc > 0 {
                    var rest = row
                    for area in areas {
                        let h = area.range.end.row - area.range.start.row + 1
                        let w = area.range.end.column - area.range.start.column + 1
                        if rest > h { rest -= h; continue }
                        let rr = area.range.start.row + rest - 1
                        if cc > w { return .scalar(.empty) }
                        let cell = CellReference(column: area.range.start.column + cc - 1, row: rr)
                        return .ref(sheet: area.sheet, range: CellRange(cell, cell))
                    }
                    throw fail(FormulaErrors.ref)
                }
            }
            // M7 lát 91: hàng/cột 0 trả cả cột/hàng dưới dạng mảng (như Excel);
            // cả hai đều 0 → toàn bộ mảng. Ô đơn lấy góc trên-trái (lát 90).
            guard row >= 0, row <= nr, let cc = col, cc >= 0, cc <= nc else { throw fail(FormulaErrors.ref) }
            if row == 0, cc == 0 { return .array(rows) }
            if row == 0 { return .array(rows.map { [$0[cc - 1]] }) }
            if cc == 0 { return .array([rows[row - 1]]) }
            return .scalar(rows[row - 1][cc - 1])
        case .ref(let sh, let range):
            return try indexInRef(sheet: sh, range: range, row: r, col: c)
        }
    }

    /// Chọn ô/hàng/cột trong một vùng tham chiếu theo chỉ số INDEX (M7 lát
    /// 119): tách từ nhánh `.ref` của `index` để dùng chung cho vùng thường
    /// và cho đầu mút `:` (`rangeEndpoint` chọn trên vùng tràn như trên
    /// vùng thường). Hàng/cột 0 trả cả cột/hàng dưới dạng tham chiếu; cả
    /// hai đều 0 → toàn bộ vùng. Chỉ số vượt phạm vi → #REF!; hàng/cột
    /// âm đã bị chặn trước đó.
    private func indexInRef(sheet: String, range: CellRange, row r: Double, col c: Double?) throws -> EvalValue {
        let nr = range.end.row - range.start.row + 1, nc = range.end.column - range.start.column + 1
        var row = Int(r), col = c.map { Int($0) }
        if col == nil {
            // Một chỉ số: vector → vị trí; mảng 2 chiều → cả hàng.
            if nr == 1 && nc > 1 { col = row; row = 1 } else if nc == 1 { col = 1 } else { col = 0 }
        }
        let cc = col!
        guard row <= nr, cc <= nc else { throw fail(FormulaErrors.ref) }
        let r0 = row == 0 ? range.start.row : range.start.row + row - 1
        let r1 = row == 0 ? range.end.row : r0
        let c0 = cc == 0 ? range.start.column : range.start.column + cc - 1
        let c1 = cc == 0 ? range.end.column : c0
        return .ref(sheet: sheet, range: CellRange(CellReference(column: c0, row: r0), CellReference(column: c1, row: r1)))
    }

    /// Vùng tràn (sheet + vùng + lưới giá trị) của một biểu thức neo tràn
    /// (M7 lát 119): `.spill` trực tiếp (D1#), biến LET/LAMBDA giữ tràn
    /// (lát 114), tên có công thức là `=D1#` (lát 115), `INDIRECT("D1#")`
    /// (lát 116), `CHOOSE(1,D1#)` (lát 118) — cùng các dạng đã theo cho
    /// OFFSET, nay dùng cho đầu mút `:` (`rangeEndpoint`) để
    /// `INDEX(D1#,2):INDEX(D1#,3)` lập được vùng. Lưới đi kèm vì ô tràn
    /// không lưu giá trị vào lưới ô nên `.ref` đọc ra rỗng — `:` phải trải
    /// giá trị từ lưới này.
    /// Trả nil khi biểu thức không phải neo tràn, để đường thường xử lý
    /// (mảng/vùng thường giữ nguyên hành vi cũ). Lỗi của neo ném ra để
    /// lan nguyên vẹn như khi tính trực tiếp `D1#`: neo bị chặn → #SPILL!,
    /// neo không tràn → #VALUE!.
    /// - Lồng nhau (CHOOSE trong CHOOSE, tên chuỗi tên...) tối đa 8.
    func spillRange(_ expr: FormulaExpr, depth: Int = 0) throws -> (sheet: String, range: CellRange, grid: [[CellValue]])? {
        let anchor: (sheet: String, ref: CellReference)?
        switch expr {
        case .spill(let inner):
            anchor = spillAnchorCell(inner, depth: depth)
        case .name(let n):
            let key = n.uppercased()
            if env[key] != nil {
                // M7 lát 203: biến LET/LAMBDA giữ cửa sổ OFFSET thì trả
                // vùng đã dịch + lưới mảng đã gán trong `env` (cửa sổ
                // không có neo tràn riêng nên không đi đường `anchor`
                // dưới); biến giữ tràn thì theo neo như cũ.
                if let w = spillWindows[key] {
                    guard case .array(let grid) = eval(.name(n)) else { return nil }
                    return (w.sheet, w.range, grid)
                }
                // Biến LET/LAMBDA che tên định nghĩa cùng tên (lát 115):
                // giữ tràn thì theo neo của biến, không thì nil (không rơi
                // xuống tên định nghĩa).
                anchor = spillAnchors[key].map { (sheet: $0.sheet, ref: $0.anchor) }
            } else if let inner = spillExpr(ofName: n) {
                return try spillRange(.spill(inner), depth: depth + 1)
            } else if depth < 8, let nf = nameOffsetFormula(n),
                      case .call(_, let fargs) = nf,
                      let ep = try offsetSpillEndpoint(fargs, depth: depth + 1) {
                // M7 lát 123: tên có công thức là OFFSET trên tràn — vùng đã
                // dịch + lưới đã dịch (giá trị ngoài lưới tràn đọc từ ô thật
                // như OFFSET, lát 113). Lỗi của OFFSET trong tên lan qua
                // offsetSpillEndpoint/eval; không phải tràn → nil để đường
                // thường xử lý (OFFSET trên vùng thường vẫn là `.ref`).
                let v = eval(.call("OFFSET", fargs))
                if case .scalar(let cv) = v, case .error = cv { throw Abort(value: cv) }
                guard case .array(let grid) = v else { return nil }
                return (ep.sheet, ep.range, grid)
            } else if depth < 8, let nf = nameSpillCallFormula(n),
                      case .call(let fname, _) = nf,
                      ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()),
                      let r = try spillRange(nf, depth: depth + 1) {
                // M7 lát 203: tên có công thức là nhánh IF/IFS/SWITCH/
                // CHOOSE (nhánh được chọn là tràn / OFFSET trên tràn) —
                // theo công thức tên như nhánh trực tiếp; tên OFFSET đã
                // theo ở nhánh trên, tên INDEX theo qua `rangeEndpoint`.
                return r
            } else if depth < 8, let nf = nameSpillCallFormula(n),
                      case .call(let fname, _) = nf, fname.uppercased() == "LET",
                      let r = try branchOffsetWindow(of: nf, depth: depth + 1) {
                // M7 lát 214: tên có công thức là LET trả cửa sổ OFFSET
                // trên tràn (hay tràn trực tiếp) — theo cửa sổ của công
                // thức tên như LET trực tiếp (`branchOffsetWindow` gán
                // biến rồi theo cửa sổ của thân); tên LET trả vùng thường
                // → nil để `rangeEndpoint` theo qua `letEndpoint`.
                return r
            } else if depth < 8, let nf = nameSpillCallFormula(n),
                      case .apply = nf,
                      let r = try branchOffsetWindow(of: nf, depth: depth + 1) {
                // M7 lát 214: tên có công thức là lời gọi LAMBDA trả cửa
                // sổ OFFSET trên tràn (hay tràn trực tiếp) — như tên LET
                // trên (`branchOffsetWindow` ràng buộc tham số rồi theo
                // cửa sổ của thân).
                return r
            } else if depth < 8, let nf = nameSpillCallFormula(n),
                      let f = lambdaCallForm(nf),
                      let r = try branchOffsetWindow(of: f, depth: depth + 1) {
                // M7 lát 293: tên có công thức là lời gọi LAMBDA qua tên
                // giữ lambda trả cửa sổ OFFSET trên tràn (Win =
                // LamRow(S1!A1#)) — chuẩn hoá về `.apply` rồi theo cửa
                // sổ của thân đã ràng buộc tham số (như `spillWindow`,
                // lát 277); `branchOffsetWindow` theo LET/.apply từ
                // lát 214.
                return r
            } else {
                return nil
            }
        case .qualifiedName(let sh, let n):
            guard let scope = context.resolveSheet(sh) else { return nil }
            if let inner = spillExpr(ofName: n, scopeSheet: scope) {
                return try spillRange(.spill(inner), depth: depth + 1)
            }
            if depth < 8, let nf = nameOffsetFormula(n, scopeSheet: scope),
               case .call(_, let fargs) = nf,
               let ep = try offsetSpillEndpoint(fargs, depth: depth + 1) {
                // M7 lát 123: tên có định rõ sheet mà công thức là OFFSET
                // trên tràn — như nhánh `.name` trên.
                let v = eval(.call("OFFSET", fargs))
                if case .scalar(let cv) = v, case .error = cv { throw Abort(value: cv) }
                guard case .array(let grid) = v else { return nil }
                return (ep.sheet, ep.range, grid)
            }
            if depth < 8, let nf = nameSpillCallFormula(n, scopeSheet: scope),
               case .call(let fname, _) = nf,
               ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()),
               let r = try spillRange(nf, depth: depth + 1) {
                // M7 lát 203: tên có định rõ sheet mà công thức là nhánh
                // IF/IFS/SWITCH/CHOOSE — như nhánh `.name` trên.
                return r
            }
            // M7 lát 214: tên có định rõ sheet mà công thức là LET hay
            // lời gọi LAMBDA trả cửa sổ OFFSET trên tràn (hay tràn trực
            // tiếp) — như nhánh `.name` trên.
            if depth < 8, let nf = nameSpillCallFormula(n, scopeSheet: scope),
               case .call(let fname, _) = nf, fname.uppercased() == "LET",
               let r = try branchOffsetWindow(of: nf, depth: depth + 1) {
                return r
            }
            if depth < 8, let nf = nameSpillCallFormula(n, scopeSheet: scope),
               case .apply = nf,
               let r = try branchOffsetWindow(of: nf, depth: depth + 1) {
                return r
            }
            // M7 lát 293: tên có định rõ sheet mà công thức là lời gọi
            // LAMBDA qua tên giữ lambda — như nhánh `.name` trên.
            if depth < 8, let nf = nameSpillCallFormula(n, scopeSheet: scope),
               let f = lambdaCallForm(nf),
               let r = try branchOffsetWindow(of: f, depth: depth + 1) {
                return r
            }
            return nil
        case .call(let fname, let fargs):
            if fname.uppercased() == "INDIRECT" {
                guard let inner = try indirectSpillInner(fargs) else { return nil }
                return try spillRange(.spill(inner), depth: depth + 1)
            }
            if fname.uppercased() == "CHOOSE", depth < 8 {
                if let inner = try chooseSpillInner(fargs) {
                    return try spillRange(.spill(inner), depth: depth + 1)
                }
                // M7 lát 211: nhánh CHOOSE được chọn là LET giữ tràn /
                // lời gọi LAMBDA trả tràn — `chooseSpillInner` chỉ theo
                // neo trực tiếp / tên / INDIRECT / CHOOSE lồng nhau nên
                // trả nil; `branchSpillAnchor` nay theo được LET/LAMBDA
                // (cùng lát) nên thử neo của nhánh được chọn trước khi
                // rơi xuống cửa sổ OFFSET — nhánh là OFFSET trên tràn
                // vẫn đi đường `branchOffsetWindow` dưới vì neo của nó
                // là nil; nhánh là INDEX trên tràn vẫn đi đường
                // `branchIndexEndpoint` của `rangeEndpoint` vì neo nil.
                if let b = branchSpillAnchor(of: expr) {
                    return try spillRange(.spill(.cell(sheet: b.sheet, ref: b.anchor)), depth: depth + 1)
                }
                // M7 lát 203: nhánh CHOOSE được chọn là OFFSET trên tràn
                // (chooseSpillInner chỉ theo neo tràn trực tiếp).
                return try branchOffsetWindow(of: expr, depth: depth + 1)
            }
            // M7 lát 202: nhánh IF/IFS/SWITCH chọn tràn — theo neo của
            // nhánh được chọn qua branchSpillAnchor (lát 200), như CHOOSE
            // qua chooseSpillInner ở trên. Điều kiện lỗi / không nhánh
            // nào khớp / nhánh chọn không tràn → nil để đường thường trả
            // lỗi đúng hợp đồng; neo bị chặn → spillRange của neo ném
            // #SPILL! như khi tính trực tiếp. Nhờ đó OFFSET(IF(...)) qua
            // tên (nameOffsetFormula → offsetSpillEndpoint → spillRange
            // của đối số đầu) và `:` qua nhánh IF đều thấy vùng tràn.
            // M7 lát 203: nhánh được chọn là OFFSET trên tràn thì theo
            // cửa sổ đã dịch qua branchOffsetWindow (như OFFSET trực
            // tiếp); lỗi của OFFSET trong nhánh lan nguyên vẹn.
            if ["IF", "IFS", "SWITCH"].contains(fname.uppercased()), depth < 8 {
                if let b = branchSpillAnchor(of: expr) {
                    return try spillRange(.spill(.cell(sheet: b.sheet, ref: b.anchor)), depth: depth + 1)
                }
                return try branchOffsetWindow(of: expr, depth: depth + 1)
            }
            // M7 lát 293: lời gọi LAMBDA qua tên giữ lambda trả cửa sổ
            // OFFSET trên tràn (`LamRow(S1!A1#)`) — chuẩn hoá về
            // `.apply` rồi theo cửa sổ của thân như nhánh `.name` trên;
            // không phải lời gọi LAMBDA thì nil để đường thường xử lý.
            if depth < 8, let f = lambdaCallForm(expr),
               let r = try branchOffsetWindow(of: f, depth: depth + 1) {
                return r
            }
            return nil
        default:
            return nil
        }
        guard let anchor else { return nil }
        // Lưới tràn của neo: tính lại công thức neo như `spillValue`
        // (lát 37); lỗi vô hướng lan nguyên vẹn (#SPILL!/#VALUE!).
        let v = eval(.spill(.cell(sheet: anchor.sheet, ref: anchor.ref)))
        if case .scalar(let cv) = v, case .error = cv { throw Abort(value: cv) }
        guard case .array(let rows) = v else { return nil }
        let nr = rows.count, nc = rows.first?.count ?? 0
        guard nr >= 1, nc >= 1 else { return nil }
        return (anchor.sheet, CellRange(anchor.ref, CellReference(column: anchor.ref.column + nc - 1, row: anchor.ref.row + nr - 1)), rows)
    }

    /// Ô neo của biểu thức trong `.spill(...)` (M7 lát 119): ô trực tiếp,
    /// tên vùng 1 ô, tên LET/LAMBDA giữ tràn (`spillAnchors`, lát 114),
    /// tên định nghĩa có công thức tràn (`spillExpr`, lát 115). Trả nil
    /// khi không phải neo tràn (tên hằng, tên lạ, ô không có công thức
    /// tràn — các trường hợp này để đường thường xử lý).
    private func spillAnchorCell(_ inner: FormulaExpr, depth: Int) -> (sheet: String, ref: CellReference)? {
        switch inner {
        case .cell:
            guard case .ref(let sh, let r) = eval(inner), r.start == r.end else { return nil }
            return (sh, r.start)
        case .name(let n):
            let key = n.uppercased()
            if env[key] != nil {
                guard let a = spillAnchors[key] else { return nil }
                return (sheet: a.sheet, ref: a.anchor)
            }
            guard depth < 8, let inner2 = spillExpr(ofName: n) else { return nil }
            return spillAnchorCell(inner2, depth: depth + 1)
        case .qualifiedName(let sh, let n):
            guard let scope = context.resolveSheet(sh), depth < 8,
                  let inner2 = spillExpr(ofName: n, scopeSheet: scope) else { return nil }
            return spillAnchorCell(inner2, depth: depth + 1)
        default:
            return nil
        }
    }

    /// Một đầu mút của toán tử vùng `:` (M7 lát 119): vùng đã chọn + vùng
    /// tràn đầy đủ và lưới tràn của nó (nếu vùng này từ tràn) để `:` trải
    /// giá trị — ô tràn không lưu giá trị vào lưới ô nên `.ref` đọc ra rỗng.
    private struct RangeEndpoint {
        let sheet: String
        let range: CellRange
        let spillRange: CellRange?
        let spillGrid: [[CellValue]]?
    }

    /// Tham chiếu của một đầu mút `:` (M7 lát 119).
    /// - Vùng tràn trực tiếp (D1#, tên =D1#, INDIRECT("D1#"),
    ///   CHOOSE(1,D1#)) → vùng tràn + lưới để trải giá trị.
    /// - `INDEX` → chọn trên vùng của đối số đầu (đệ quy: INDEX lồng nhau,
    ///   INDEX trên tràn, INDEX trên vùng thường đều qua đây).
    /// - `OFFSET` trên vùng tràn (M7 lát 120) → tham chiếu đã dịch + lưới
    ///   đã dịch qua `offsetSpillEndpoint`; OFFSET thường đi đường `eval`.
    /// - Số nguyên n → cả hàng n trên sheet hiện tại (như `A1:2`, `2:A1`).
    /// - Còn lại: tham chiếu thường qua `eval`; lỗi vô hướng lan nguyên
    ///   vẹn; không phải tham chiếu → nil để `:` trả #VALUE!.
    /// - M7 lát 202: `depth` chặn vòng tên khi theo tên có công thức là
    ///   INDEX trên tràn (tối đa 8 lớp); tên OFFSET đã theo qua
    ///   `spillRange` ở đầu hàm.
    private func rangeEndpoint(_ expr: FormulaExpr, depth: Int = 0) throws -> RangeEndpoint? {
        // Số nguyên viết thẳng làm đầu mút = cả hàng đó (như `A1:2`,
        // `2:A1` trong Excel). Chỉ nhận literal `.number` — giá trị số
        // tính ra (vd. `INDEX({1,2},1)` = 1) KHÔNG phải tham chiếu nên
        // `:` với nó vẫn #VALUE! như Excel (muốn dùng số tính ra phải qua
        // INDIRECT).
        if case .number(let n) = expr,
           n == n.rounded(.towardZero), n >= 1, n <= Double(CellReference.maxRow) {
            let row = Int(n)
            return RangeEndpoint(sheet: context.currentSheet,
                                 range: CellRange(CellReference(column: 1, row: row),
                                                  CellReference(column: CellReference.maxColumn, row: row)),
                                 spillRange: nil, spillGrid: nil)
        }
        if let (sh, srange, grid) = try spillRange(expr) {
            return RangeEndpoint(sheet: sh, range: srange, spillRange: srange, spillGrid: grid)
        }
        // M7 lát 309: đầu mút `:` là biến LET/LAMBDA giữ vùng thường
        // qua nhánh IF — `eval` trải `.ref` thành `.array` nên đường
        // `eval` cuối không thấy tham chiếu; nay lấy vùng đã ghi trong
        // `plainRefs` (như các neo tràn ở `spillRange` trên). Biến giữ
        // tràn/cửa sổ đã bắt ở `spillRange` nên chỉ vùng thường tới đây.
        if case .name(let n) = expr, let pr = plainRefs[n.uppercased()] {
            return RangeEndpoint(sheet: pr.sheet, range: pr.range, spillRange: nil, spillGrid: nil)
        }
        if case .call(let fname, let fargs) = expr, fname.uppercased() == "INDEX", fargs.count >= 2,
           let inner = try rangeEndpoint(fargs[0], depth: depth + 1) {
            let r = try nm(fargs[1]).rounded(.towardZero)
            let c = fargs.count >= 3 ? try nm(fargs[2]).rounded(.towardZero) : nil
            if r < 0 || (c ?? 0) < 0 { throw fail(FormulaErrors.value) }
            let sel = try indexInRef(sheet: inner.sheet, range: inner.range, row: r, col: c)
            guard case .ref(_, let range) = sel else { return nil }
            return RangeEndpoint(sheet: inner.sheet, range: range, spillRange: inner.spillRange, spillGrid: inner.spillGrid)
        }
        // M7 lát 120: OFFSET trên vùng tràn (D1#, biến LET/LAMBDA, tên
        // =D1#, INDIRECT("D1#"), CHOOSE(1,D1#)) — OFFSET trên tràn trả
        // mảng giá trị (lát 113) nên đường `eval` cuối không thấy tham
        // chiếu; `offsetSpillEndpoint` trả tham chiếu đã dịch, giữ lưới
        // neo để `:` trải giá trị tràn. M7 lát 121: OFFSET lồng nhau trên
        // tràn cũng qua `offsetSpillEndpoint` (gộp qua
        // `flattenNestedSpillOffset`). Không phải neo tràn → nil,
        // OFFSET thường đi đường `eval`.
        if case .call(let fname, let fargs) = expr, fname.uppercased() == "OFFSET", fargs.count >= 3,
           let ep = try offsetSpillEndpoint(fargs) {
            return ep
        }
        // M7 lát 220: đầu mút `:` là TRIMRANGE trên tràn/cửa sổ một
        // sheet — `TRIMRANGE(S1!A1#):S1!B3`, `S1!A1:TRIMRANGE(S1!A1#)`,
        // `TRIMRANGE(OFFSET(S1!A1#,1,0)):S1!B3` — `eval` của TRIMRANGE
        // trên tràn trả `.array` (giá trị tràn) chứ không phải `.ref`
        // nên đường `eval` cuối không thấy tham chiếu → #VALUE!;
        // `spillRange` cũng nil vì TRIMRANGE không phải tràn trực tiếp.
        // Nay theo đầu mút của vùng trong qua `rangeEndpoint` rồi cắt
        // rìa trống trên lưới đọc lại theo vùng trong (như hợp đồng
        // `trimRange`, lát 101: 0 = giữ, 1 = đầu, 2 = cuối, 3 = cả hai;
        // ngoài 0...3 → #VALUE!; vùng toàn trống → #REF!); lưới đọc
        // bằng `valueAt` nên cửa sổ OFFSET đã dịch cũng đọc đúng ô thật
        // ngoài lưới neo. Trả vùng đã cắt + lưới đã cắt làm
        // `spillRange`/`spillGrid` để `:` trải giá trị tràn. Đầu trong
        // không có lưới tràn (vùng thường) → nil để đường `eval` thường
        // xử lý (TRIMRANGE trên vùng thường vốn trả `.ref`).
        if case .call(let fname, let fargs) = expr, fname.uppercased() == "TRIMRANGE",
           (1...3).contains(fargs.count),
           let inner = try rangeEndpoint(fargs[0], depth: depth + 1),
           inner.spillGrid != nil {
            let trimRows = fargs.count > 1 ? try nm(fargs[1]).rounded(.towardZero) : 3
            let trimCols = fargs.count > 2 ? try nm(fargs[2]).rounded(.towardZero) : 3
            guard trimRows.isFinite, trimCols.isFinite,
                  (0...3).contains(trimRows), (0...3).contains(trimCols) else {
                throw fail(FormulaErrors.value)
            }
            var rows: [[CellValue]] = []
            for row in inner.range.start.row...inner.range.end.row {
                var line: [CellValue] = []
                for col in inner.range.start.column...inner.range.end.column {
                    line.append(valueAt(sheet: inner.sheet, ref: CellReference(column: col, row: row)))
                }
                rows.append(line)
            }
            let nRows = rows.count, nCols = rows.first?.count ?? 0
            guard nRows > 0, nCols > 0 else { throw fail(FormulaErrors.value) }
            func isBlank(_ v: CellValue) -> Bool { if case .empty = v { return true }; return false }
            func rowBlank(_ i: Int) -> Bool { rows[i].allSatisfy(isBlank) }
            func colBlank(_ j: Int) -> Bool { rows.allSatisfy { isBlank($0[j]) } }
            var r0 = 0, r1 = nRows - 1, c0 = 0, c1 = nCols - 1
            if trimRows == 1 || trimRows == 3 { while r0 <= r1 && rowBlank(r0) { r0 += 1 } }
            if trimRows == 2 || trimRows == 3 { while r1 >= r0 && rowBlank(r1) { r1 -= 1 } }
            if trimCols == 1 || trimCols == 3 { while c0 <= c1 && colBlank(c0) { c0 += 1 } }
            if trimCols == 2 || trimCols == 3 { while c1 >= c0 && colBlank(c1) { c1 -= 1 } }
            guard r0 <= r1, c0 <= c1 else { throw fail(FormulaErrors.ref) }
            let range = CellRange(
                CellReference(column: inner.range.start.column + c0, row: inner.range.start.row + r0),
                CellReference(column: inner.range.start.column + c1, row: inner.range.start.row + r1))
            let grid = Array(rows[r0...r1].map { Array($0[c0...c1]) })
            return RangeEndpoint(sheet: inner.sheet, range: range, spillRange: range, spillGrid: grid)
        }
        // M7 lát 207: đầu mút `:` là IF/IFS/SWITCH/CHOOSE mà nhánh được
        // chọn là INDEX trên tràn hay vùng thường — `ifScalarCond` (lát
        // 117, "IF-nhanh") trải `.ref` của INDEX thành `.array` nên
        // đường `eval` cuối không thấy tham chiếu → #VALUE!; `spillRange`
        // cũng nil vì `branchSpillAnchor` không theo INDEX. Nay theo đầu
        // mút INDEX của nhánh được chọn qua `branchIndexEndpoint` (lát
        // 205): nhánh lồng nhau, tên có công thức INDEX, INDEX chọn
        // ô/hàng/cột của tràn hay vùng thường đều qua `rangeEndpoint`;
        // lỗi của INDEX/nhánh lan nguyên vẹn (vượt lưới → #REF!, neo bị
        // chặn → #SPILL!); điều kiện/khóa lỗi → nil để đường thường trả
        // lỗi đúng hợp đồng (nhờ `selectedBranch`). Nhánh là tràn trực
        // tiếp / OFFSET trên tràn đã bắt ở `spillRange` trên nên nhánh
        // này chỉ chạy khi các đường đó nil.
        if case .call(let fname, _) = expr, ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()),
           let ep = try branchIndexEndpoint(of: expr, depth: depth + 1) {
            return ep
        }
        // M7 lát 208: đầu mút `:` là IF/IFS/SWITCH/CHOOSE mà nhánh được
        // chọn là OFFSET trên vùng thường — `ifScalarCond` (lát 117,
        // "IF-nhanh") trải `.ref` của OFFSET thành `.array` nên đường
        // `eval` cuối không thấy tham chiếu → #VALUE!; `spillRange`
        // cũng nil vì `branchOffsetWindow` chỉ theo OFFSET trên tràn.
        // Nay theo đầu mút OFFSET của nhánh được chọn qua
        // `branchOffsetEndpoint` (mới): OFFSET trên vùng thường đi
        // đường `eval` thường (trả `.ref`); OFFSET trên tràn đã bắt ở
        // `spillRange` trên nên nhánh này chỉ chạy khi đường đó nil;
        // nhánh là tên có công thức OFFSET / IF-OFFSET cũng theo qua
        // `nameSpillCallFormula`; lỗi của OFFSET/nhánh lan nguyên vẹn
        // (dịch ra khỏi bảng → #REF!, cao/rộng ≤ 0 → #VALUE!);
        // điều kiện/khóa lỗi → nil để đường thường trả lỗi đúng hợp
        // đồng (nhờ `selectedBranch`).
        if case .call(let fname, _) = expr, ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()),
           let ep = try branchOffsetEndpoint(of: expr, depth: depth + 1) {
            return ep
        }
        // M7 lát 209: đầu mút `:` là IF/IFS/SWITCH/CHOOSE mà nhánh được
        // chọn là vùng trực tiếp — `ifScalarCond` (lát 117, "IF-nhanh")
        // trải `.ref` của nhánh thành `.array` nên đường `eval` cuối
        // không thấy tham chiếu → #VALUE!; `spillRange` cũng nil vì
        // nhánh không phải tràn, `branchIndexEndpoint`/`branchOffset-
        // Endpoint` cũng nil vì nhánh không phải INDEX/OFFSET. Nay theo
        // đầu mút vùng của nhánh được chọn qua `branchRangeEndpoint`
        // (mới): vùng/ô viết thẳng đi đường `rangeEndpoint` (đường
        // `eval` cuối trả `.ref`); tên giữ vùng / biến LET giữ tham
        // chiếu cũng theo qua đó; lỗi của nhánh lan nguyên vẹn (điều
        // kiện/khóa lỗi → nil để đường thường trả lỗi đúng hợp đồng
        // nhờ `selectedBranch`).
        if case .call(let fname, _) = expr, ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()),
           let ep = try branchRangeEndpoint(of: expr, depth: depth + 1) {
            return ep
        }
        // M7 lát 223: đầu mút `:` là IF/IFS/SWITCH/CHOOSE mà nhánh được
        // chọn là TRIMRANGE trên tràn/cửa sổ một sheet — như các nhánh
        // INDEX/OFFSET/vùng trên (lát 207/208/209): `ifScalarCond` trải
        // `.array` của TRIMRANGE nên đường `eval` cuối không thấy tham
        // chiếu → #VALUE!; nay theo đầu mút TRIMRANGE của nhánh được
        // chọn qua `branchTrimRangeEndpoint` (mới); nhánh là 0/vô hướng
        // → nil để `:` trả #VALUE! như Excel.
        if case .call(let fname, _) = expr, ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()),
           let ep = try branchTrimRangeEndpoint(of: expr, depth: depth + 1) {
            return ep
        }
        // M7 lát 202: tên có công thức là INDEX trên tràn — đầu mút `:`
        // theo công thức tên (tên OFFSET đã theo qua `spillRange` ở đầu
        // hàm; tên là nhánh IF... theo qua `spillRange` nhờ lát 202).
        // `depth` chặn vòng tên tự tham chiếu (tên =INDEX(tên,...)) —
        // hết 8 lớp thì nil để `:` trả #VALUE!; lỗi của công thức tên
        // (vượt tràn → #REF!, neo bị chặn → #SPILL!) lan nguyên vẹn.
        if depth < 8 {
            switch expr {
            case .name(let n):
                if let nf = nameSpillCallFormula(n),
                   case .call(let fname, _) = nf, fname.uppercased() == "INDEX",
                   let ep = try rangeEndpoint(nf, depth: depth + 1) { return ep }
                // M7 lát 208: tên có công thức là IF/IFS/SWITCH/CHOOSE
                // mà nhánh được chọn là OFFSET trên vùng thường — như
                // nhánh IF trực tiếp trên (tên OFFSET trên tràn đã theo
                // qua `spillRange` ở đầu hàm; tên OFFSET trên vùng
                // thường đi đường `eval` thường).
                if let nf = nameSpillCallFormula(n),
                   case .call(let fname, _) = nf, ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()),
                   let ep = try branchOffsetEndpoint(of: nf, depth: depth + 1) { return ep }
                // M7 lát 209: tên có công thức là IF/IFS/SWITCH/CHOOSE
                // mà nhánh được chọn là vùng trực tiếp — như nhánh IF
                // trực tiếp trên (tên là vùng trần đã đi đường `eval`
                // thường; tên là INDEX/OFFSET đã có đường riêng trên).
                if let nf = nameSpillCallFormula(n),
                   case .call(let fname, _) = nf, ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()),
                   let ep = try branchRangeEndpoint(of: nf, depth: depth + 1) { return ep }
                // M7 lát 223: tên có công thức là IF/IFS/SWITCH/CHOOSE
                // mà nhánh được chọn là TRIMRANGE — như nhánh IF trực
                // tiếp trên (tên LAMBDA-IF-TRIMRANGE đã theo qua
                // `lambdaEndpoint` ở dưới; đây bắt tên IF trực tiếp).
                if let nf = nameSpillCallFormula(n),
                   case .call(let fname, _) = nf, ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()),
                   let ep = try branchTrimRangeEndpoint(of: nf, depth: depth + 1) { return ep }
                // M7 lát 214: tên có công thức là LET hay lời gọi LAMBDA
                // trả tham chiếu — như LET/gọi trực tiếp ở cuối hàm (tên
                // LET trả cửa sổ OFFSET trên tràn đã theo qua `spillRange`
                // ở đầu hàm; đây bắt tên LET trả vùng thường / tràn trực
                // tiếp qua `letEndpoint`/`lambdaEndpoint`, lỗi lan nguyên
                // vẹn như LET/gọi trực tiếp).
                if let nf = nameSpillCallFormula(n),
                   case .call(let fname, let fargs) = nf, fname.uppercased() == "LET",
                   let ep = try letEndpoint(fargs, depth: depth + 1) { return ep }
                if let nf = nameSpillCallFormula(n),
                   case .apply = nf,
                   let ep = try lambdaEndpoint(nf, depth: depth + 1) { return ep }
                // M7 lát 221: tên có công thức là TRIMRANGE trên tràn/cửa
                // sổ một sheet — như TRIMRANGE trực tiếp ở trên (nhánh
                // TRIMRANGE dùng `rangeEndpoint` + kiểm `spillGrid`);
                // TRIMRANGE trên vùng thường trả nil để đường `eval`
                // thường xử lý; tên TRIMRANGE tràn 3D đã theo qua
                // `threeDSpillRangeEndpoint` ở đầu hàm (lát 219).
                if let nf = nameSpillCallFormula(n),
                   case .call(let fname, _) = nf, fname.uppercased() == "TRIMRANGE",
                   let ep = try rangeEndpoint(nf, depth: depth + 1) { return ep }
            case .qualifiedName(let sh, let n):
                if let scope = context.resolveSheet(sh),
                   let nf = nameSpillCallFormula(n, scopeSheet: scope),
                   case .call(let fname, _) = nf, fname.uppercased() == "INDEX",
                   let ep = try rangeEndpoint(nf, depth: depth + 1) { return ep }
                // M7 lát 208: tên có định rõ sheet mà công thức là
                // IF/IFS/SWITCH/CHOOSE chọn OFFSET — như nhánh `.name` trên.
                if let scope = context.resolveSheet(sh),
                   let nf = nameSpillCallFormula(n, scopeSheet: scope),
                   case .call(let fname, _) = nf, ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()),
                   let ep = try branchOffsetEndpoint(of: nf, depth: depth + 1) { return ep }
                // M7 lát 209: tên có định rõ sheet mà công thức là
                // IF/IFS/SWITCH/CHOOSE chọn vùng trực tiếp — như nhánh
                // `.name` trên.
                if let scope = context.resolveSheet(sh),
                   let nf = nameSpillCallFormula(n, scopeSheet: scope),
                   case .call(let fname, _) = nf, ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()),
                   let ep = try branchRangeEndpoint(of: nf, depth: depth + 1) { return ep }
                // M7 lát 223: tên có định rõ sheet mà công thức là
                // IF/IFS/SWITCH/CHOOSE chọn TRIMRANGE — như nhánh `.name` trên.
                if let scope = context.resolveSheet(sh),
                   let nf = nameSpillCallFormula(n, scopeSheet: scope),
                   case .call(let fname, _) = nf, ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()),
                   let ep = try branchTrimRangeEndpoint(of: nf, depth: depth + 1) { return ep }
                // M7 lát 214: tên có định rõ sheet mà công thức là LET
                // hay lời gọi LAMBDA trả tham chiếu — như nhánh `.name` trên.
                if let scope = context.resolveSheet(sh),
                   let nf = nameSpillCallFormula(n, scopeSheet: scope),
                   case .call(let fname, let fargs) = nf, fname.uppercased() == "LET",
                   let ep = try letEndpoint(fargs, depth: depth + 1) { return ep }
                if let scope = context.resolveSheet(sh),
                   let nf = nameSpillCallFormula(n, scopeSheet: scope),
                   case .apply = nf,
                   let ep = try lambdaEndpoint(nf, depth: depth + 1) { return ep }
                // M7 lát 221: tên có định rõ sheet mà công thức là
                // TRIMRANGE trên tràn/cửa sổ một sheet — như nhánh
                // `.name` trên.
                if let scope = context.resolveSheet(sh),
                   let nf = nameSpillCallFormula(n, scopeSheet: scope),
                   case .call(let fname, _) = nf, fname.uppercased() == "TRIMRANGE",
                   let ep = try rangeEndpoint(nf, depth: depth + 1) { return ep }
            default:
                break
            }
        }
        // M7 lát 209: đầu mút `:` là LET mà thân trả tham chiếu —
        // `LET(v, OFFSET/vùng, IF-nhánh...)` ở ngoài `:`; `eval` của
        // LET trải `.ref` của thân qua `ifScalarCond` thành `.array`
        // nên đường `eval` cuối không thấy tham chiếu → #VALUE!;
        // `spillRange` cũng nil vì LET không phải tràn trực tiếp.
        // Nay gán các biến như `letCall` rồi theo đầu mút của thân
        // trong bộ đánh giá con qua `letEndpoint` (mới); lỗi của giá
        // trị gán / thân lan nguyên vẹn (gán lỗi → nil để đường thường
        // trả lỗi đúng hợp đồng).
        if case .call(let fname, let fargs) = expr, fname.uppercased() == "LET",
           let ep = try letEndpoint(fargs, depth: depth + 1) {
            return ep
        }
        // M7 lát 210: đầu mút `:` là lời gọi LAMBDA trả tham chiếu —
        // `LAMBDA(v,v)(AD1#)` ở ngoài `:`; `eval` của lời gọi trả
        // `.array` (giá trị tràn) nên đường `eval` cuối không thấy tham
        // chiếu → #VALUE!; `spillRange` cũng nil vì lời gọi không phải
        // tràn trực tiếp. Nay ràng buộc tham số như khi gọi lambda rồi
        // theo đầu mút của thân trong bộ đánh giá con qua
        // `lambdaEndpoint` (mới); lỗi của đối số / callee lan nguyên vẹn
        // (đối số lỗi → nil để đường thường trả lỗi đúng hợp đồng).
        if case .apply = expr,
           let ep = try lambdaEndpoint(expr, depth: depth + 1) {
            return ep
        }
        // M7 lát 227: đầu mút `:` là lời gọi LAMBDA qua tên giữ lambda
        // (`Lam(...)` → `.call`) — như lời gọi `.apply` trên, qua
        // `lambdaCallForm`/`lambdaEndpoint`.
        if let f = lambdaCallForm(expr),
           let ep = try lambdaEndpoint(f, depth: depth + 1) {
            return ep
        }
        let v = eval(expr)
        if case .scalar(let cv) = v, case .error = cv { throw Abort(value: cv) }
        guard case .ref(let sh, let range) = v else { return nil }
        return RangeEndpoint(sheet: sh, range: range, spillRange: nil, spillGrid: nil)
    }

    /// Đầu mút `:` là lời gọi LET mà thân trả tham chiếu (M7 lát 209):
    /// gán từng biến như `letCall` (giá trị đã tính vào `env` của bộ
    /// đánh giá con; chỉ cần `env` vì đầu mút vùng thường giữ `.ref`
    /// trực tiếp — tràn đã có `spillRange` ở đầu `rangeEndpoint`), rồi
    /// theo đầu mút của thân. Trả nil khi số đối số sai, tên gán không
    /// phải `.name`, hay giá trị gán lỗi (để đường thường trả lỗi đúng
    /// hợp đồng); thân không phải tham chiếu → nil để `:` trả #VALUE!.
    /// M7 lát 210: ghi neo tràn / cửa sổ song song với giá trị gán như
    /// `letCall` (lát 114/150/155/163/200/203) — một biến chỉ giữ một
    /// trong năm (cửa sổ tràn 3D, cửa sổ một sheet, neo tràn một sheet,
    /// neo tràn 3D, mã lỗi cửa sổ 3D), còn lại xóa — nếu không
    /// `spillRange` của biến giữ tràn trả nil (neo chưa từng ghi) và
    /// `eval` của biến trả `.array` chứ không phải `.ref` → #VALUE!;
    /// gán lại bằng giá trị không tràn thì xóa neo cũ để thân không
    /// dùng nhầm neo của lần gán trước. Nhờ đó `LET(v,AC1#,v):AD5`,
    /// `LET(v,AC1#,IF(TRUE,v,0)):AD5`, `LET(v,OFFSET(AC1#,1,0),v):AD5`
    /// và `LET(v,INDEX(AC1#,0,1),v):AD5` đều lập được vùng như tràn
    /// viết thẳng; các kiểm tra neo chỉ chạy SAU khi giá trị đã tính
    /// xong không lỗi nên lỗi của giá trị gán đã lan ở trên.
    private func letEndpoint(_ args: [FormulaExpr], depth: Int = 0) throws -> RangeEndpoint? {
        guard depth < 8, args.count >= 3, args.count % 2 == 1 else { return nil }
        var sub = self
        var i = 0
        while i < args.count - 1 {
            guard case .name(let n) = args[i] else { return nil }
            let v = sub.eval(args[i + 1])
            if case .scalar(let cv) = v, case .error = cv { return nil }
            let key = n.uppercased()
            // M7 lát 210: ghi neo/cửa sổ của giá trị gán như `letCall`.
            if let w = sub.threeDSpillWindows(of: args[i + 1]) {
                sub.spillWindows3D[key] = w
                sub.spillAnchors.removeValue(forKey: key)
                sub.spillAnchors3D.removeValue(forKey: key)
                sub.spillWindows.removeValue(forKey: key)
                sub.spillWindowErrors3D.removeValue(forKey: key)
            } else if let w = sub.spillWindow(of: args[i + 1]) {
                sub.spillWindows[key] = w
                sub.spillAnchors.removeValue(forKey: key)
                sub.spillAnchors3D.removeValue(forKey: key)
                sub.spillWindows3D.removeValue(forKey: key)
                sub.spillWindowErrors3D.removeValue(forKey: key)
            } else if let a = sub.branchSpillAnchor(of: args[i + 1]) {
                sub.spillAnchors[key] = a
                sub.spillAnchors3D.removeValue(forKey: key)
                sub.spillWindows3D.removeValue(forKey: key)
                sub.spillWindows.removeValue(forKey: key)
                sub.spillWindowErrors3D.removeValue(forKey: key)
            } else if let a3 = sub.threeDSpillAnchor(of: args[i + 1]) {
                sub.spillAnchors3D[key] = a3
                sub.spillAnchors.removeValue(forKey: key)
                sub.spillWindows3D.removeValue(forKey: key)
                sub.spillWindows.removeValue(forKey: key)
                sub.spillWindowErrors3D.removeValue(forKey: key)
            } else if let e = sub.threeDSpillWindowError(of: args[i + 1]) {
                sub.spillWindowErrors3D[key] = e
                sub.spillAnchors.removeValue(forKey: key)
                sub.spillAnchors3D.removeValue(forKey: key)
                sub.spillWindows3D.removeValue(forKey: key)
                sub.spillWindows.removeValue(forKey: key)
            } else {
                sub.spillAnchors.removeValue(forKey: key)
                sub.spillAnchors3D.removeValue(forKey: key)
                sub.spillWindows3D.removeValue(forKey: key)
                sub.spillWindows.removeValue(forKey: key)
                sub.spillWindowErrors3D.removeValue(forKey: key)
            }
            // M7 lát 309: vùng thường song song với năm neo trên (như
            // `letCall`) — chỉ ghi khi không neo nào được ghi; giá trị
            // không phải vùng → xóa vùng cũ.
            if sub.spillWindows3D[key] == nil, sub.spillWindows[key] == nil,
               sub.spillAnchors[key] == nil, sub.spillAnchors3D[key] == nil,
               sub.spillWindowErrors3D[key] == nil {
                if let pr = sub.plainRangeRef(of: args[i + 1]) {
                    sub.plainRefs[key] = pr
                } else {
                    sub.plainRefs.removeValue(forKey: key)
                }
            } else {
                sub.plainRefs.removeValue(forKey: key)
            }
            sub.env[key] = v
            i += 2
        }
        return try sub.rangeEndpoint(args[args.count - 1], depth: depth)
    }

    /// Lời gọi LAMBDA qua tên giữ lambda — `Lam(...)` mà `Lam` là tên
    /// định nghĩa / biến LET giữ giá trị lambda: tokenizer xếp thành
    /// `.call("LAM", ...)` (không phải `.apply` như `LAMBDA(...)(...)`
    /// hay `(expr)(...)`), nên mọi đường tham chiếu chỉ nhận `.apply`
    /// đều mù với dạng này — đường giá trị vẫn gọi được qua `call()` →
    /// `definedNameCall` (lát 28) nên SUM/ROWS/INDEX/CSE đã xanh mà
    /// OFFSET/`:`/LET vẫn #VALUE!. Chuẩn hoá về `.apply(.name, ...)`
    /// để dùng chung các nhánh `.apply` đã có. Chỉ nhận khi tên thật sự
    /// giữ lambda (tên định nghĩa có công thức là LAMBDA / biến đã gắn
    /// giá trị lambda); tên hàm có sẵn (SUM, IF, ...) không có tên giữ
    /// lambda nên không lọt. M7 lát 307: `plainRangeRef`
    /// (FormulaEvaluator) dùng chung để chuẩn hoá lời gọi LAMBDA có tên
    /// về `.apply` nên hàm này là internal (không còn private).
    func lambdaCallForm(_ expr: FormulaExpr) -> FormulaExpr? {
        guard case .call(let fname, let fargs) = expr else { return nil }
        guard context.definedNameExpr(fname) != nil || env[fname.uppercased()] != nil else { return nil }
        guard case .lambda = eval(.name(fname)) else { return nil }
        return .apply(.name(fname), fargs)
    }

    /// Đầu mút `:` là lời gọi LAMBDA trả tham chiếu (M7 lát 210):
    /// `AC1:LAMBDA(v,v)(AD1#)` — `eval` của lời gọi trả `.array` (giá
    /// trị tràn) chứ không phải `.ref` nên đường `eval` cuối không thấy
    /// tham chiếu → #VALUE!; `spillRange` cũng nil vì lời gọi không phải
    /// tràn trực tiếp. Nay tính callee thành giá trị lambda rồi ràng
    /// buộc tham số như `applyLambdaValue`/`applyLambdaValues` (giá trị
    /// đã tính vào `env` của bộ đánh giá con + neo/cửa sổ song song:
    /// tràn trực tiếp / nhánh tràn / cửa sổ OFFSET / tràn 3D), rồi theo
    /// đầu mút của thân trong bộ đánh giá con qua `rangeEndpoint`.
    /// Trả nil khi callee không phải lambda, thừa đối số, đối số lỗi,
    /// hay thân không phải tham chiếu (để đường thường trả lỗi đúng hợp
    /// đồng — thừa đối số → #VALUE!, đối số lỗi lan nguyên vẹn); đệ quy
    /// lambda lồng nhau chặn bởi `depth < 8` như các chuỗi khác.
    /// M7 lát 227: callee là tên giữ lambda (`Lam(...)` → `.call`)
    /// cũng nhận, qua `lambdaCallForm` ở trên.
    private func lambdaEndpoint(_ expr: FormulaExpr, depth: Int = 0) throws -> RangeEndpoint? {
        guard depth < 8 else { return nil }
        let applied: FormulaExpr
        if case .apply = expr {
            applied = expr
        } else if let f = lambdaCallForm(expr) {
            applied = f
        } else {
            return nil
        }
        guard case .apply(let callee, let argExprs) = applied else { return nil }
        guard case .lambda(let params, let body, let captured) = eval(callee) else { return nil }
        guard argExprs.count <= params.count else { return nil }
        var values: [EvalValue] = []
        values.reserveCapacity(argExprs.count)
        for a in argExprs {
            let v = eval(a)
            if case .scalar(let cv) = v, case .error = cv { return nil }
            values.append(v)
        }
        let anchors = argExprs.map { branchSpillAnchor(of: $0) }
        let anchors3D = argExprs.map { threeDSpillAnchor(of: $0) }
        let windows3D = argExprs.map { threeDSpillWindows(of: $0) }
        let windows = argExprs.map { spillWindow(of: $0) }
        let windowErrors3D = argExprs.map { threeDSpillWindowError(of: $0) }
        // M7 lát 309: vùng thường của đối số (nil khi không phải vùng
        // thường — qua nhánh IF/LET/lời gọi cũng theo như `plainRangeRef`).
        let plains = argExprs.map { plainRangeRef(of: $0) }
        var sub = self
        sub.lambdaDepth += 1
        sub.env = captured
        sub.lambdaParamNames.formUnion(params)
        let padded = values + Array(repeating: EvalValue.omitted, count: params.count - values.count)
        for (p, v) in zip(params, padded) { sub.env[p] = v }
        let paddedAnchors = anchors + Array(repeating: (sheet: String, anchor: CellReference)?.none, count: params.count - values.count)
        for (p, a) in zip(params, paddedAnchors) {
            if let a = a { sub.spillAnchors[p] = a } else { sub.spillAnchors.removeValue(forKey: p) }
        }
        sub.spillAnchors = sub.spillAnchors.filter { sub.env[$0.key] != nil }
        let paddedAnchors3D = anchors3D + Array(repeating: [(sheet: String, ref: CellReference)]?.none, count: params.count - values.count)
        for (p, a) in zip(params, paddedAnchors3D) {
            if let a = a { sub.spillAnchors3D[p] = a } else { sub.spillAnchors3D.removeValue(forKey: p) }
        }
        sub.spillAnchors3D = sub.spillAnchors3D.filter { sub.env[$0.key] != nil }
        let paddedWindows3D = windows3D + Array(repeating: [(sheet: String, range: CellRange)]?.none, count: params.count - values.count)
        for (p, w) in zip(params, paddedWindows3D) {
            if let w = w { sub.spillWindows3D[p] = w } else { sub.spillWindows3D.removeValue(forKey: p) }
        }
        sub.spillWindows3D = sub.spillWindows3D.filter { sub.env[$0.key] != nil }
        let paddedWindows = windows + Array(repeating: (sheet: String, range: CellRange)?.none, count: params.count - values.count)
        for (p, w) in zip(params, paddedWindows) {
            if let w = w { sub.spillWindows[p] = w } else { sub.spillWindows.removeValue(forKey: p) }
        }
        sub.spillWindows = sub.spillWindows.filter { sub.env[$0.key] != nil }
        let paddedWindowErrors3D = windowErrors3D + Array(repeating: String?.none, count: params.count - values.count)
        for (p, e) in zip(params, paddedWindowErrors3D) {
            if let e = e { sub.spillWindowErrors3D[p] = e } else { sub.spillWindowErrors3D.removeValue(forKey: p) }
        }
        sub.spillWindowErrors3D = sub.spillWindowErrors3D.filter { sub.env[$0.key] != nil }
        // M7 lát 309: vùng thường song song — tham số giữ vùng thì ghi,
        // không thì xóa vùng cũ; cắt theo `env` như các neo trên.
        let paddedPlains = plains + Array(repeating: (sheet: String, range: CellRange)?.none, count: params.count - values.count)
        for (p, r) in zip(params, paddedPlains) {
            if let r = r { sub.plainRefs[p] = r } else { sub.plainRefs.removeValue(forKey: p) }
        }
        sub.plainRefs = sub.plainRefs.filter { sub.env[$0.key] != nil }
        return try sub.rangeEndpoint(body, depth: depth)
    }

    /// Một đầu mút `:` là `OFFSET` trên vùng tràn (M7 lát 120): OFFSET
    /// trên tràn trả mảng giá trị (lát 113) nên đường `eval` thường không
    /// thấy tham chiếu; nay theo neo tràn của đối số đầu qua `spillRange`
    /// (cùng các dạng OFFSET đã nhận: D1# trực tiếp, biến LET/LAMBDA giữ
    /// tràn, tên có công thức `=D1#`, `INDIRECT("D1#")`, `CHOOSE(1,D1#)`,
    /// OFFSET lồng nhau trên tràn — M7 lát 121, gộp qua
    /// `flattenNestedSpillOffset`)
    /// rồi dịch/kích thước như `offsetSpillAnchor`. Trả tham chiếu đã
    /// dịch làm `range` (hộp bao của `:`), nhưng giữ NGUYÊN vùng tràn
    /// của neo + lưới neo làm `spillRange`/`spillGrid` — như nhánh INDEX
    /// (lát 119): ô tràn giữ giá trị tràn của nó dù nằm ngoài vùng đã
    /// dịch (vd. `OFFSET(D1#,0,0,2,1):D5` vẫn đọc D3=3), ô ngoài vùng
    /// tràn đọc từ lưới ô. Trả nil khi đối số đầu không phải neo tràn,
    /// để OFFSET thường (vùng thật) đi đường `eval` như cũ. Lỗi của neo
    /// lan nguyên vẹn (#SPILL! khi bị chặn, #VALUE! khi neo không tràn);
    /// dịch ra khỏi bảng → #REF!; cao/rộng ≤ 0 → #VALUE!;
    /// vượt 4M ô → #CALC!.
    private func offsetSpillEndpoint(_ a: [FormulaExpr], depth: Int = 0) throws -> RangeEndpoint? {
        // M7 lát 121: OFFSET lồng nhau trên tràn — gộp thành một OFFSET trên
        // neo (lưới neo qua `spillRange(.spill(neo))`), dùng chung phép dịch
        // dưới; không phải tràn → nil như cũ để OFFSET thường đi đường `eval`.
        // M7 lát 123: `depth` chặn vòng tên OFFSET qua nhau (spillRange của
        // tên OFFSET lại gọi offsetSpillEndpoint) — hết 8 lớp thì nil.
        // M7 lát 205: đối số đầu là INDEX trên tràn (trực tiếp, qua nhánh
        // được chọn, qua tên) — cửa sổ dịch là vùng INDEX đã chọn, còn
        // vùng tràn + lưới neo giữ nguyên để `:` trải giá trị tràn (như
        // nhánh INDEX, lát 119): `spill` dưới là cửa sổ đã chọn + lưới
        // đã cắt, `neoRange`/`neoGrid` là vùng tràn + lưới neo.
        let spill: (sheet: String, range: CellRange, grid: [[CellValue]])
        let neoRange: CellRange
        let neoGrid: [[CellValue]]
        let args: [FormulaExpr]
        if let flat = try flattenNestedSpillOffset(a, nameDepth: depth) {
            guard let s = try spillRange(.spill(flat.anchor), depth: depth + 1) else { return nil }
            spill = s
            neoRange = s.range
            neoGrid = s.grid
            args = flat.args
        } else if let s = try spillRange(a[0], depth: depth + 1) {
            spill = s
            neoRange = s.range
            neoGrid = s.grid
            args = a
        } else if let ep = try branchIndexEndpoint(of: a[0], depth: depth + 1),
                  let sr = ep.spillRange, let sg = ep.spillGrid,
                  let g = indexSpillWindowGrid(ep) {
            spill = (ep.sheet, ep.range, g)
            neoRange = sr
            neoGrid = sg
            args = a
        } else {
            return nil
        }
        let (sh, srange, grid) = spill
        let anchor = srange.start
        let gridH = grid.count, gridW = grid.first?.count ?? 0
        let dRows = try nm(args[1]).rounded(.towardZero)
        let dCols = try nm(args[2]).rounded(.towardZero)
        guard dRows.isFinite, dCols.isFinite,
              abs(dRows) <= Double(CellReference.maxRow),
              abs(dCols) <= Double(CellReference.maxColumn) else { throw fail(FormulaErrors.ref) }
        let dH = args.count > 3 ? try nm(args[3]).rounded(.towardZero) : Double(gridH)
        let dW = args.count > 4 ? try nm(args[4]).rounded(.towardZero) : Double(gridW)
        guard dH.isFinite, dW.isFinite else { throw fail(FormulaErrors.value) }
        guard dH >= 1, dW >= 1 else { throw fail(FormulaErrors.value) }
        guard dH <= Double(CellReference.maxRow),
              dW <= Double(CellReference.maxColumn) else { throw fail(FormulaErrors.ref) }
        guard dH * dW <= Double(maxGridCells) else { throw fail(FormulaErrors.calc) }
        let r0 = anchor.row + Int(dRows), c0 = anchor.column + Int(dCols)
        let r1 = r0 + Int(dH) - 1, c1 = c0 + Int(dW) - 1
        guard r0 >= 1, c0 >= 1,
              r1 <= CellReference.maxRow, c1 <= CellReference.maxColumn else { throw fail(FormulaErrors.ref) }
        let range = CellRange(CellReference(column: c0, row: r0), CellReference(column: c1, row: r1))
        return RangeEndpoint(sheet: sh, range: range, spillRange: neoRange, spillGrid: neoGrid)
    }

    /// Đầu mút `:` là ô/vùng viết thẳng không (`.cell`/`.range`, kể cả có
    /// định rõ sheet)? M7 lát 122: chỉ dạng này mới được nối thành tham
    /// chiếu 3D khi hai sheet khác nhau; đầu mút là biểu thức (INDEX,
    /// OFFSET, tên, INDIRECT...) thì khác sheet vẫn #VALUE! (lát 119).
    private func isPlainRefEndpoint(_ e: FormulaExpr) -> Bool {
        switch e {
        case .cell, .range: return true
        default: return false
        }
    }

    /// Tên sheet đầu của tham chiếu tràn 3D qua `:` (M7 lát 142): ô trái
    /// mang tên sheet — dạng ngắn `S1:S3!...` nhét tên vào `.cell` không
    /// định rõ sheet (lát 134/139: `aRef.a1` = tên sheet), dạng dài
    /// `'My Sheet:S3'!...` mang tên trong trường `sheet` của ô trái
    /// (parser không nhét được tên dài vào CellReference). Ô của ô trái
    /// bị bỏ qua ở cả hai dạng — hệ quả: `S1!A1:S3!A1#` (như Excel
    /// `Sheet1!A1:Sheet3!A1#`) nay cũng là tràn 3D, trước lát này → #VALUE!.
    private func threeDFirstSheetName(_ a: FormulaExpr) -> String? {
        guard case .cell(let aSheet, let aRef) = a else { return nil }
        return aSheet ?? aRef.a1
    }

    /// Neo tràn 3D riêng từng sheet của một biểu thức (M7 lát 151) — bản
    /// theo từng sheet của `threeDSpillRef`: `S1:S3!A1#` (`.rangeOp` +
    /// `.spill` ô), `S1:S3!Tong#` (neo là tên, mỗi sheet một ô qua
    /// `threeDSpillNameAnchor`, lát 139), `'S1:S3'!A1#`
    /// (`.spill(.range3D)`), tên giữ tràn 3D (biến đã ràng buộc / tên định
    /// nghĩa `=S1:S3!A1#`), INDIRECT/CHOOSE tới tràn 3D (đệ quy theo
    /// chuỗi/nhánh được chọn). M7 lát 153: IF/IFS/SWITCH với điều
    /// kiện/khóa vô hướng trả tràn 3D cũng theo neo nhánh được chọn (như
    /// CHOOSE). Khác `threeDSpillRef`, hàm này KHÔNG đòi mọi sheet cùng
    /// một ô neo — OFFSET (lát 151) và đầu mút `:` (lát 150) dịch/gộp
    /// theo neo riêng từng sheet. OFFSET/INDEX không theo ở đây: OFFSET
    /// là cửa sổ đã dịch (không phải neo tràn), INDEX chọn một ô (không
    /// phải neo). Trả nil khi không phải tràn 3D — vd. `SEQUENCE(3)` trả
    /// mảng nhưng không có neo ô nên biến đó làm đầu mút `:` vẫn #VALUE!
    /// như Excel (toán tử `:` đòi tham chiếu).
    func threeDSpillAnchors(of expr: FormulaExpr, depth: Int = 0) -> [(sheet: String, ref: CellReference)]? {
        // M7 lát 228: lời gọi LAMBDA qua tên giữ lambda (`Lam(...)` →
        // `.call`) — chuẩn hoá về `.apply` để các nhánh `.apply` dưới
        // theo được neo của thân đã ràng buộc tham số (như `spillWindow`
        // / `lambdaEndpoint` từ lát 227).
        if case .call = expr, let f = lambdaCallForm(expr) {
            return threeDSpillAnchors(of: f, depth: depth + 1)
        }
        switch expr {
        case .rangeOp(let a, let b):
            guard let firstName = threeDFirstSheetName(a),
                  case .spill(let inner) = b,
                  let first = context.resolveSheet(firstName) else { return nil }
            if case .qualifiedName(let bSheet, let name) = inner,
               let last = context.resolveSheet(bSheet),
               let sheets = threeDSheets(first: first, last: last) {
                var anchors: [(sheet: String, ref: CellReference)] = []
                for sh in sheets {
                    guard let an = threeDSpillNameAnchor(sheet: sh, name: name) else { return nil }
                    anchors.append(an)
                }
                return anchors
            }
            guard case .cell(let bSheet, let bRef) = inner,
                  let bSheetName = bSheet,
                  let last = context.resolveSheet(bSheetName),
                  let sheets = threeDSheets(first: first, last: last) else { return nil }
            return sheets.map { ($0, bRef) }
        case .spill(let inner):
            guard case .range3D(let first, let last, let r) = inner, r.start == r.end,
                  let f = context.resolveSheet(first), let l = context.resolveSheet(last),
                  let sheets = threeDSheets(first: f, last: l) else { return nil }
            return sheets.map { ($0, r.start) }
        case .name(let n):
            let key = n.uppercased()
            if env[key] != nil { return spillAnchors3D[key] }
            guard depth < 8, let ex = context.definedNameExpr(n) else { return nil }
            return threeDSpillAnchors(of: ex, depth: depth + 1)
        case .qualifiedName(let sh, let n):
            guard depth < 8, let scope = context.resolveSheet(sh),
                  let ex = context.definedNameExpr(scopeSheet: scope, name: n) else { return nil }
            return threeDSpillAnchors(of: ex, depth: depth + 1)
        case .call(let fname, let fargs) where fname.uppercased() == "INDIRECT" && depth < 8:
            guard fargs.count >= 1, fargs.count <= 2 else { return nil }
            guard let refText = try? tx(fargs[0]) else { return nil }
            if fargs.count > 1, (try? bl(fargs[1])) == false { return nil }
            guard let parsed = try? FormulaParser.parse(refText) else { return nil }
            return threeDSpillAnchors(of: parsed, depth: depth + 1)
        case .call(let fname, let fargs) where fname.uppercased() == "CHOOSE" && depth < 8:
            guard fargs.count >= 2 else { return nil }
            guard let i = try? nm(fargs[0]).rounded(.towardZero), i >= 1, Int(i) < fargs.count else { return nil }
            return threeDSpillAnchors(of: fargs[Int(i)], depth: depth + 1)
        // M7 lát 153: IF/IFS/SWITCH với điều kiện/khóa vô hướng trả tràn
        // 3D — chọn nhánh như `threeDSpillRangeEndpoint` (lát 146–148)
        // rồi đệ quy vào neo của nhánh đó; neo là neo tràn THẬT của nhánh
        // được chọn nên mọi đường dùng neo (OFFSET, đầu mút `:`, LET)
        // đều đúng. Điều kiện/khóa lỗi, mảng/vùng, không có nhánh khớp →
        // nil (giá trị đã tính xong trước khi ghi neo nên đường thường
        // đã trả lỗi đúng hợp đồng — như INDIRECT/CHOOSE ở trên).
        case .call(let fname, let fargs) where fname.uppercased() == "IF" && depth < 8:
            guard (2...3).contains(fargs.count) else { return nil }
            let cond = eval(fargs[0])
            if isMultiValue(cond) { return nil }
            let c = scalar(cond)
            if case .error = c { return nil }
            guard let b = bool(c) else { return nil }
            guard let branch = b ? fargs[1] : (fargs.count == 3 ? fargs[2] : nil) else { return nil }
            return threeDSpillAnchors(of: branch, depth: depth + 1)
        case .call(let fname, let fargs) where fname.uppercased() == "IFS" && depth < 8:
            guard fargs.count >= 2, fargs.count % 2 == 0 else { return nil }
            var i = 0
            while i < fargs.count {
                let cond = eval(fargs[i])
                if isMultiValue(cond) { return nil }
                let c = scalar(cond)
                if case .error = c { return nil }
                guard let b = bool(c) else { return nil }
                if b { return threeDSpillAnchors(of: fargs[i + 1], depth: depth + 1) }
                i += 2
            }
            return nil
        case .call(let fname, let fargs) where fname.uppercased() == "SWITCH" && depth < 8:
            guard fargs.count >= 3 else { return nil }
            let keyRaw = eval(fargs[0])
            if isMultiValue(keyRaw) { return nil }
            let key = scalar(keyRaw)
            if case .error = key { return nil }
            var i = 1
            while i + 1 < fargs.count {
                let candRaw = eval(fargs[i])
                if isMultiValue(candRaw) { return nil }
                let cand = scalar(candRaw)
                if case .error = cand { return nil }
                if FormulaEvaluator.compare(key, cand) == 0, FormulaEvaluator.sameKind(key, cand) {
                    return threeDSpillAnchors(of: fargs[i + 1], depth: depth + 1)
                }
                i += 2
            }
            if i < fargs.count { return threeDSpillAnchors(of: fargs[i], depth: depth + 1) }
            return nil
        case .call(let fname, let fargs) where fname.uppercased() == "LET" && depth < 8:
            // M7 lát 216: LET mà biến giữ neo tràn 3D trực tiếp —
            // `OFFSET(LET(vung,S1:S3!A1#,vung),1,0)` hay LET lồng nhau
            // `LET(vung,LET(inner,S1:S3!A1#,inner),vung)`. Neo của LET là
            // neo của thân trong môi trường đã gán: gán các biến như
            // `letCall`/`letEndpoint` (ghi neo/cửa sổ song song với giá
            // trị gán — cửa sổ 3D, cửa sổ một sheet, neo một sheet, neo
            // 3D, mã lỗi cửa sổ 3D — một biến chỉ giữ một trong năm, còn
            // lại xóa), rồi theo neo của thân trong bộ đánh giá con. Nhờ
            // đó cả OFFSET trên LET giữ neo trực tiếp lẫn `letCall`/
            // `letEndpoint` ghi neo cho biến gán bằng LET lồng nhau
            // (`threeDSpillAnchor` gọi chính hàm này) đều thấy neo. Giá
            // trị gán là LET lồng nhau / lời gọi LAMBDA giữ neo thì theo
            // qua đệ quy (chính hàm này nay theo LET/.apply); giá trị
            // gán lỗi → nil để đường thường trả lỗi đúng hợp đồng; số
            // đối số sai / tên gán không phải `.name` → nil; thân không
            // phải neo → nil. Đệ quy LET/LAMBDA lồng nhau chặn bởi
            // `depth < 8` như các chuỗi khác.
            guard fargs.count >= 3, fargs.count % 2 == 1 else { return nil }
            var sub = self
            var i = 0
            while i < fargs.count - 1 {
                guard case .name(let n) = fargs[i] else { return nil }
                let v = sub.eval(fargs[i + 1])
                if case .scalar(let cv) = v, case .error = cv { return nil }
                let key = n.uppercased()
                if let w = sub.threeDSpillWindows(of: fargs[i + 1]) {
                    sub.spillWindows3D[key] = w
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let w = sub.spillWindow(of: fargs[i + 1]) {
                    sub.spillWindows[key] = w
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let a = sub.branchSpillAnchor(of: fargs[i + 1], depth: depth + 1) {
                    sub.spillAnchors[key] = a
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let a3 = sub.threeDSpillAnchor(of: fargs[i + 1]) {
                    sub.spillAnchors3D[key] = a3
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let e = sub.threeDSpillWindowError(of: fargs[i + 1]) {
                    sub.spillWindowErrors3D[key] = e
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                } else {
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                }
                sub.env[key] = v
                i += 2
            }
            return sub.threeDSpillAnchors(of: fargs[fargs.count - 1], depth: depth + 1)
        case .apply(let callee, let argExprs) where depth < 8:
            // M7 lát 216: lời gọi LAMBDA giữ neo tràn 3D trực tiếp —
            // `OFFSET(LAMBDA(vung,vung)(S1:S3!A1#),1,0)` hay
            // `LAMBDA(vung,vung)(LET(inner,S1:S3!A1#,inner))`. Neo của
            // lời gọi là neo của thân trong môi trường đã ràng buộc tham
            // số: tính callee thành giá trị lambda rồi ràng buộc như
            // `lambdaEndpoint` (giá trị đã tính vào `env` của bộ đánh
            // giá con + neo/cửa sổ song song), rồi theo neo của thân.
            // Callee không phải lambda / thừa đối số / đối số lỗi → nil
            // để đường thường trả lỗi đúng hợp đồng; thân không phải neo
            // → nil.
            guard case .lambda(let params, let body, let captured) = eval(callee) else { return nil }
            guard argExprs.count <= params.count else { return nil }
            var values: [EvalValue] = []
            values.reserveCapacity(argExprs.count)
            for a in argExprs {
                let v = eval(a)
                if case .scalar(let cv) = v, case .error = cv { return nil }
                values.append(v)
            }
            let anchors = argExprs.map { branchSpillAnchor(of: $0, depth: depth + 1) }
            let anchors3D = argExprs.map { threeDSpillAnchor(of: $0) }
            let windows3D = argExprs.map { threeDSpillWindows(of: $0) }
            let windows = argExprs.map { spillWindow(of: $0) }
            let windowErrors3D = argExprs.map { threeDSpillWindowError(of: $0) }
            var sub = self
            sub.lambdaDepth += 1
            sub.env = captured
            sub.lambdaParamNames.formUnion(params)
            let padded = values + Array(repeating: EvalValue.omitted, count: params.count - values.count)
            for (p, v) in zip(params, padded) { sub.env[p] = v }
            let paddedAnchors = anchors + Array(repeating: (sheet: String, anchor: CellReference)?.none, count: params.count - values.count)
            for (p, a) in zip(params, paddedAnchors) {
                if let a = a { sub.spillAnchors[p] = a } else { sub.spillAnchors.removeValue(forKey: p) }
            }
            sub.spillAnchors = sub.spillAnchors.filter { sub.env[$0.key] != nil }
            let paddedAnchors3D = anchors3D + Array(repeating: [(sheet: String, ref: CellReference)]?.none, count: params.count - values.count)
            for (p, a) in zip(params, paddedAnchors3D) {
                if let a = a { sub.spillAnchors3D[p] = a } else { sub.spillAnchors3D.removeValue(forKey: p) }
            }
            sub.spillAnchors3D = sub.spillAnchors3D.filter { sub.env[$0.key] != nil }
            let paddedWindows3D = windows3D + Array(repeating: [(sheet: String, range: CellRange)]?.none, count: params.count - values.count)
            for (p, w) in zip(params, paddedWindows3D) {
                if let w = w { sub.spillWindows3D[p] = w } else { sub.spillWindows3D.removeValue(forKey: p) }
            }
            sub.spillWindows3D = sub.spillWindows3D.filter { sub.env[$0.key] != nil }
            let paddedWindows = windows + Array(repeating: (sheet: String, range: CellRange)?.none, count: params.count - values.count)
            for (p, w) in zip(params, paddedWindows) {
                if let w = w { sub.spillWindows[p] = w } else { sub.spillWindows.removeValue(forKey: p) }
            }
            sub.spillWindows = sub.spillWindows.filter { sub.env[$0.key] != nil }
            let paddedWindowErrors3D = windowErrors3D + Array(repeating: String?.none, count: params.count - values.count)
            for (p, e) in zip(params, paddedWindowErrors3D) {
                if let e = e { sub.spillWindowErrors3D[p] = e } else { sub.spillWindowErrors3D.removeValue(forKey: p) }
            }
            sub.spillWindowErrors3D = sub.spillWindowErrors3D.filter { sub.env[$0.key] != nil }
            return sub.threeDSpillAnchors(of: body, depth: depth + 1)
        default:
            return nil
        }
    }

    /// Neo tràn 3D (neo riêng từng sheet) của một biểu thức gán cho biến
    /// LET / tham số LAMBDA (M7 lát 150) — nay là `threeDSpillAnchors`
    /// (lát 151: INDIRECT/CHOOSE tới tràn 3D cũng gộp được neo khác ô).
    /// Chỉ gọi SAU khi giá trị đã tính xong không lỗi (letCall /
    /// applyLambdaValue) nên lỗi trong INDIRECT/CHOOSE không lan ở đây —
    /// đường thường đã trả lỗi đúng hợp đồng khi tính giá trị.
    func threeDSpillAnchor(of expr: FormulaExpr, depth: Int = 0) -> [(sheet: String, ref: CellReference)]? {
        return threeDSpillAnchors(of: expr, depth: depth)
    }

    /// Nhánh được chọn của IF/IFS/SWITCH/CHOOSE (M7 lát 203): đánh giá
    /// điều kiện/khóa/chỉ số như `branchSpillAnchor` (lát 200) nhưng trả
    /// chính biểu thức nhánh thay vì neo tràn của nó — để `spillRange`
    /// / `spillWindow` theo được nhánh là OFFSET trên tràn. Điều kiện
    /// lỗi / đa trị / không nhánh nào khớp / chỉ số ngoài phạm vi →
    /// nil để đường thường trả lỗi đúng hợp đồng. Chỉ nhánh được chọn
    /// mới được chạm (nhánh kia không đánh giá, như IF lười).
    func selectedBranch(of expr: FormulaExpr) -> FormulaExpr? {
        switch expr {
        case .call(let fname, let fargs) where fname.uppercased() == "IF":
            guard (2...3).contains(fargs.count) else { return nil }
            let cond = eval(fargs[0])
            if isMultiValue(cond) { return nil }
            let c = scalar(cond)
            if case .error = c { return nil }
            guard let b = bool(c) else { return nil }
            return b ? fargs[1] : (fargs.count == 3 ? fargs[2] : nil)
        case .call(let fname, let fargs) where fname.uppercased() == "IFS":
            guard fargs.count >= 2, fargs.count % 2 == 0 else { return nil }
            var i = 0
            while i < fargs.count {
                let cond = eval(fargs[i])
                if isMultiValue(cond) { return nil }
                let c = scalar(cond)
                if case .error = c { return nil }
                guard let b = bool(c) else { return nil }
                if b { return fargs[i + 1] }
                i += 2
            }
            return nil
        case .call(let fname, let fargs) where fname.uppercased() == "SWITCH":
            guard fargs.count >= 3 else { return nil }
            let keyRaw = eval(fargs[0])
            if isMultiValue(keyRaw) { return nil }
            let key = scalar(keyRaw)
            if case .error = key { return nil }
            var i = 1
            while i + 1 < fargs.count {
                let candRaw = eval(fargs[i])
                if isMultiValue(candRaw) { return nil }
                let cand = scalar(candRaw)
                if case .error = cand { return nil }
                if FormulaEvaluator.compare(key, cand) == 0, FormulaEvaluator.sameKind(key, cand) {
                    return fargs[i + 1]
                }
                i += 2
            }
            if i < fargs.count { return fargs[i] }
            return nil
        case .call(let fname, let fargs) where fname.uppercased() == "CHOOSE":
            guard fargs.count >= 2 else { return nil }
            guard let i = try? nm(fargs[0]).rounded(.towardZero), i >= 1, Int(i) < fargs.count else { return nil }
            return fargs[Int(i)]
        default:
            return nil
        }
    }

    /// Neo tràn một sheet của một biểu thức gán cho biến LET / tham số
    /// LAMBDA qua IF/IFS/SWITCH/CHOOSE chọn nhánh tràn (M7 lát 200) —
    /// nhánh được chọn là tràn trực tiếp, INDIRECT("D1#"), tên giữ tràn,
    /// hay lồng IF/CHOOSE... thì biến/tham số giữ neo như gán trực tiếp
    /// (lát 114/198/199). Chọn nhánh đúng mẫu `threeDSpillAnchors`
    /// (lát 153) nhưng cho tràn một sheet: điều kiện/khóa phải vô hướng,
    /// không lỗi; nhánh không khớp / không tràn → nil. Chỉ gọi SAU khi
    /// giá trị đã tính xong không lỗi (letCall / applyLambdaValue) nên
    /// lỗi trong nhánh không lan ở đây — đường thường đã trả lỗi đúng
    /// hợp đồng khi tính giá trị. Chỉ dùng trong letCall và
    /// applyLambdaValue — không đổi `spillAnchor(of:)` để không chạm
    /// OFFSET/ROW/SHEET/... (mỗi họ có đường INDIRECT riêng, lát 112/116).
    /// M7 lát 203: việc chọn nhánh nay tập trung ở `selectedBranch` để
    /// `spillRange`/`spillWindow` dùng chung; nhánh là OFFSET trên tràn
    /// (cửa sổ đã dịch, không phải neo) vẫn nil ở đây — xem `spillWindow`.
    func branchSpillAnchor(of expr: FormulaExpr, depth: Int = 0) -> (sheet: String, anchor: CellReference)? {
        guard depth < 8 else { return nil }
        // M7 lát 228: lời gọi LAMBDA qua tên giữ lambda (`Lam(...)` →
        // `.call`) — chuẩn hoá về `.apply` để nhánh `.apply` dưới theo
        // được neo của thân đã ràng buộc tham số (như `spillWindow` /
        // `lambdaEndpoint` từ lát 227).
        if case .call = expr, let f = lambdaCallForm(expr) {
            return branchSpillAnchor(of: f, depth: depth + 1)
        }
        switch expr {
        case .call(let fname, _) where ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()):
            guard let branch = selectedBranch(of: expr) else { return nil }
            return branchSpillAnchor(of: branch, depth: depth + 1)
        case .name(let n):
            // M7 lát 211: tên có công thức là tràn trực tiếp (SpNm
            // =AC1#) gán cho biến LET — `spillAnchor` chỉ đọc
            // `spillAnchors` (biến LET/LAMBDA) nên nil; theo chuỗi tên
            // qua `spillExpr` như `spillRange` rồi lấy ô neo qua
            // `spillAnchorCell` (tên trần / INDIRECT / CHOOSE trong
            // chuỗi). Biến LET/LAMBDA che tên định nghĩa cùng tên (lát
            // 115): biến giữ tràn thì theo neo của biến, không thì nil
            // (không rơi xuống tên định nghĩa).
            let key = n.uppercased()
            if env[key] != nil {
                return spillAnchor(of: expr) ?? indirectSpillAnchor(of: expr)
            }
            guard let inner = spillExpr(ofName: n) else { return nil }
            return spillAnchorCell(inner, depth: depth + 1).map { (sheet: $0.sheet, anchor: $0.ref) }
        case .call(let fname, let fargs) where fname.uppercased() == "LET":
            // M7 lát 211: nhánh được chọn là LET mà biến giữ tràn —
            // `IF(TRUE,LET(v,AC1#,v),0)` trả chính tham chiếu tràn của
            // biến nên `:` lập được vùng như tràn viết thẳng. Neo của
            // LET là neo của thân trong môi trường đã gán: gán các biến
            // như `letCall`/`letEndpoint` (ghi neo/cửa sổ song song với
            // giá trị gán — tràn một sheet, cửa sổ, tràn 3D — một biến
            // chỉ giữ một trong năm, còn lại xóa), rồi theo neo của
            // thân trong bộ đánh giá con. Nhờ đó cả nhánh IF chọn LET
            // giữ tràn lẫn LET gán bằng LET lồng nhau giữ tràn
            // (`letCall`/`letEndpoint` cũng theo neo qua hàm này) đều
            // thấy neo. Giá trị gán lỗi → nil để đường thường trả lỗi
            // đúng hợp đồng (giá trị đã tính xong trước khi ghi neo);
            // số đối số sai / tên gán không phải `.name` → nil để
            // đường thường cho #VALUE!; thân không tràn → nil.
            guard fargs.count >= 3, fargs.count % 2 == 1 else { return nil }
            var sub = self
            var i = 0
            while i < fargs.count - 1 {
                guard case .name(let n) = fargs[i] else { return nil }
                let v = sub.eval(fargs[i + 1])
                if case .scalar(let cv) = v, case .error = cv { return nil }
                let key = n.uppercased()
                if let w = sub.threeDSpillWindows(of: fargs[i + 1]) {
                    sub.spillWindows3D[key] = w
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let w = sub.spillWindow(of: fargs[i + 1]) {
                    sub.spillWindows[key] = w
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let a = sub.branchSpillAnchor(of: fargs[i + 1], depth: depth + 1) {
                    sub.spillAnchors[key] = a
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let a3 = sub.threeDSpillAnchor(of: fargs[i + 1]) {
                    sub.spillAnchors3D[key] = a3
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let e = sub.threeDSpillWindowError(of: fargs[i + 1]) {
                    sub.spillWindowErrors3D[key] = e
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                } else {
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                }
                sub.env[key] = v
                i += 2
            }
            return sub.branchSpillAnchor(of: fargs[fargs.count - 1], depth: depth + 1)
        case .apply(let callee, let argExprs):
            // M7 lát 211: nhánh được chọn là lời gọi LAMBDA trả tràn —
            // `IF(TRUE,LAMBDA(v,v)(AC1#),0)` trả chính tham chiếu tràn
            // của tham số nên `:` lập được vùng như tràn viết thẳng.
            // Neo của lời gọi là neo của thân trong môi trường đã ràng
            // buộc tham số: tính callee thành giá trị lambda rồi ràng
            // buộc như `lambdaEndpoint`/`applyLambdaValue` (giá trị đã
            // tính vào `env` của bộ đánh giá con + neo/cửa sổ song
            // song: tràn trực tiếp / nhánh tràn / cửa sổ OFFSET / tràn
            // 3D), rồi theo neo của thân. Nhờ đó cả nhánh IF chọn lời
            // gọi LAMBDA lẫn LET gán bằng lời gọi LAMBDA trả tràn
            // (`letCall`/`letEndpoint` cũng theo neo qua hàm này) đều
            // thấy neo. Callee không phải lambda / thừa đối số / đối số
            // lỗi → nil để đường thường trả lỗi đúng hợp đồng; thân
            // không tràn → nil. Đệ quy LET/LAMBDA lồng nhau chặn bởi
            // `depth < 8` như các chuỗi khác.
            guard case .lambda(let params, let body, let captured) = eval(callee) else { return nil }
            guard argExprs.count <= params.count else { return nil }
            var values: [EvalValue] = []
            values.reserveCapacity(argExprs.count)
            for a in argExprs {
                let v = eval(a)
                if case .scalar(let cv) = v, case .error = cv { return nil }
                values.append(v)
            }
            let anchors = argExprs.map { branchSpillAnchor(of: $0, depth: depth + 1) }
            let anchors3D = argExprs.map { threeDSpillAnchor(of: $0) }
            let windows3D = argExprs.map { threeDSpillWindows(of: $0) }
            let windows = argExprs.map { spillWindow(of: $0) }
            let windowErrors3D = argExprs.map { threeDSpillWindowError(of: $0) }
            var sub = self
            sub.lambdaDepth += 1
            sub.env = captured
            sub.lambdaParamNames.formUnion(params)
            let padded = values + Array(repeating: EvalValue.omitted, count: params.count - values.count)
            for (p, v) in zip(params, padded) { sub.env[p] = v }
            let paddedAnchors = anchors + Array(repeating: (sheet: String, anchor: CellReference)?.none, count: params.count - values.count)
            for (p, a) in zip(params, paddedAnchors) {
                if let a = a { sub.spillAnchors[p] = a } else { sub.spillAnchors.removeValue(forKey: p) }
            }
            sub.spillAnchors = sub.spillAnchors.filter { sub.env[$0.key] != nil }
            let paddedAnchors3D = anchors3D + Array(repeating: [(sheet: String, ref: CellReference)]?.none, count: params.count - values.count)
            for (p, a) in zip(params, paddedAnchors3D) {
                if let a = a { sub.spillAnchors3D[p] = a } else { sub.spillAnchors3D.removeValue(forKey: p) }
            }
            sub.spillAnchors3D = sub.spillAnchors3D.filter { sub.env[$0.key] != nil }
            let paddedWindows3D = windows3D + Array(repeating: [(sheet: String, range: CellRange)]?.none, count: params.count - values.count)
            for (p, w) in zip(params, paddedWindows3D) {
                if let w = w { sub.spillWindows3D[p] = w } else { sub.spillWindows3D.removeValue(forKey: p) }
            }
            sub.spillWindows3D = sub.spillWindows3D.filter { sub.env[$0.key] != nil }
            let paddedWindows = windows + Array(repeating: (sheet: String, range: CellRange)?.none, count: params.count - values.count)
            for (p, w) in zip(params, paddedWindows) {
                if let w = w { sub.spillWindows[p] = w } else { sub.spillWindows.removeValue(forKey: p) }
            }
            sub.spillWindows = sub.spillWindows.filter { sub.env[$0.key] != nil }
            let paddedWindowErrors3D = windowErrors3D + Array(repeating: String?.none, count: params.count - values.count)
            for (p, e) in zip(params, paddedWindowErrors3D) {
                if let e = e { sub.spillWindowErrors3D[p] = e } else { sub.spillWindowErrors3D.removeValue(forKey: p) }
            }
            sub.spillWindowErrors3D = sub.spillWindowErrors3D.filter { sub.env[$0.key] != nil }
            return sub.branchSpillAnchor(of: body, depth: depth + 1)
        default:
            return spillAnchor(of: expr) ?? indirectSpillAnchor(of: expr)
        }
    }

    /// Cửa sổ đã dịch của nhánh được chọn khi nhánh đó là OFFSET trên
    /// tràn (M7 lát 203): `IF(TRUE,OFFSET(D1#,1,0),0)` là vùng đã dịch
    /// của lưới tràn (như `OFFSET(D1#,1,0)` trực tiếp) nên `spillRange`
    /// trả vùng + lưới cửa sổ thay vì nil. Nhánh là tên giữ cửa sổ /
    /// nhánh IF lồng / CHOOSE... thì theo `spillRange` đệ quy (tên
    /// OFFSET lát 123, biến LET giữ cửa sổ lát 203, nhánh lồng qua
    /// chính hàm này). Trả nil khi nhánh được chọn không phải OFFSET
    /// trên tràn (đường thường xử lý); lỗi của OFFSET trong nhánh
    /// (neo bị chặn → #SPILL!, vượt biên → #REF!, neo không tràn →
    /// #VALUE! như OFFSET trực tiếp) lan nguyên vẹn qua
    /// `offsetSpillEndpoint`/`eval`. Tối đa 8 lớp như các chuỗi khác.
    /// Cửa sổ đã dịch của nhánh được chọn khi nhánh đó là OFFSET trên
    /// tràn (M7 lát 203): `IF(TRUE,OFFSET(D1#,1,0),0)` là vùng đã dịch
    /// của lưới tràn (như `OFFSET(D1#,1,0)` trực tiếp) nên `spillRange`
    /// trả vùng + lưới cửa sổ thay vì nil. Nhánh là tên giữ cửa sổ /
    /// nhánh IF lồng / CHOOSE... thì theo `spillRange` đệ quy (tên
    /// OFFSET lát 123, biến LET giữ cửa sổ lát 203, nhánh lồng qua
    /// chính hàm này). Trả nil khi nhánh được chọn không phải OFFSET
    /// trên tràn (đường thường xử lý); lỗi của OFFSET trong nhánh
    /// (neo bị chặn → #SPILL!, vượt biên → #REF!, neo không tràn →
    /// #VALUE! như OFFSET trực tiếp) lan nguyên vẹn qua
    /// `offsetSpillEndpoint`/`eval`. Tối đa 8 lớp như các chuỗi khác.
    /// M7 lát 212: nhánh được chọn là LET mà biến giữ cửa sổ OFFSET
    /// trên tràn / lời gọi LAMBDA trả cửa sổ OFFSET trên tràn — cửa sổ
    /// không có neo đơn nên `branchSpillAnchor` không theo được và
    /// `spillRange` của LET/LAMBDA cũng nil; nay gán biến / ràng buộc
    /// tham số như `branchSpillAnchor`/`branchRangeEndpoint` (lát 211)
    /// rồi theo cửa sổ của thân trong bộ đánh giá con — thân là biến /
    /// IF-nhánh chọn biến / LET lồng nhau / OFFSET trên biến đã ràng
    /// buộc đều qua đệ quy; giá trị gán là LET lồng nhau / lời gọi
    /// LAMBDA / nhánh chọn LET/LAMBDA trả cửa sổ thì theo cửa sổ qua
    /// chính hàm này (đường thứ sáu sau năm ngăn của `letCall` —
    /// `spillWindow` không theo LET/.apply). Giá trị gán lỗi / callee
    /// không phải lambda / thừa đối số / đối số lỗi → nil để đường
    /// thường trả lỗi đúng hợp đồng; thân không phải cửa sổ → nil.
    private func branchOffsetWindow(of expr: FormulaExpr, depth: Int = 0) throws -> (sheet: String, range: CellRange, grid: [[CellValue]])? {
        guard depth < 8 else { return nil }
        // M7 lát 228: lời gọi LAMBDA qua tên giữ lambda (`Lam(...)` →
        // `.call`) — chuẩn hoá về `.apply` để nhánh `.apply` dưới theo
        // được cửa sổ của thân đã ràng buộc tham số (như `spillWindow`
        // / `lambdaEndpoint` từ lát 227).
        if case .call = expr, let f = lambdaCallForm(expr) {
            return try branchOffsetWindow(of: f, depth: depth + 1)
        }
        switch expr {
        case .call(let fname, _) where ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()):
            guard let branch = selectedBranch(of: expr) else { return nil }
            if case .call(let bfname, let bfargs) = branch, bfname.uppercased() == "OFFSET", bfargs.count >= 3,
               let ep = try offsetSpillEndpoint(bfargs, depth: depth + 1) {
                let v = eval(.call("OFFSET", bfargs))
                if case .scalar(let cv) = v, case .error = cv { throw Abort(value: cv) }
                guard case .array(let grid) = v else { return nil }
                return (ep.sheet, ep.range, grid)
            }
            return try branchOffsetWindow(of: branch, depth: depth + 1)
        case .call(let fname, let fargs) where fname.uppercased() == "LET":
            // M7 lát 212: nhánh được chọn là LET mà biến giữ cửa sổ
            // OFFSET trên tràn — `IF(TRUE,LET(v,OFFSET(AC1#,1,0),v),0)`
            // trả chính vùng đã dịch của biến nên `:` lập được vùng như
            // OFFSET viết thẳng. Cửa sổ của LET là cửa sổ của thân trong
            // môi trường đã gán: gán các biến như `letCall`/`letEndpoint`
            // (ghi neo/cửa sổ song song với giá trị gán — tràn một sheet,
            // cửa sổ, tràn 3D — một biến chỉ giữ một trong năm ngăn, còn
            // lại xóa), rồi theo cửa sổ của thân trong bộ đánh giá con. Nhờ
            // đó cả nhánh IF chọn LET giữ cửa sổ lẫn LET gán bằng LET
            // lồng nhau / lời gọi LAMBDA trả cửa sổ (`letEndpoint` cũng
            // theo cửa sổ qua hàm này khi gán) đều thấy cửa sổ. Giá trị
            // gán lỗi → nil để đường thường trả lỗi đúng hợp đồng (giá
            // trị đã tính xong trước khi ghi cửa sổ); số đối số sai /
            // tên gán không phải `.name` → nil để đường thường cho
            // #VALUE!; thân không phải cửa sổ → nil.
            guard fargs.count >= 3, fargs.count % 2 == 1 else { return nil }
            var sub = self
            var i = 0
            while i < fargs.count - 1 {
                guard case .name(let n) = fargs[i] else { return nil }
                let v = sub.eval(fargs[i + 1])
                if case .scalar(let cv) = v, case .error = cv { return nil }
                let key = n.uppercased()
                if let w = sub.threeDSpillWindows(of: fargs[i + 1]) {
                    sub.spillWindows3D[key] = w
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let w = sub.spillWindow(of: fargs[i + 1]) {
                    sub.spillWindows[key] = w
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let a = sub.branchSpillAnchor(of: fargs[i + 1], depth: depth + 1) {
                    sub.spillAnchors[key] = a
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let a3 = sub.threeDSpillAnchor(of: fargs[i + 1]) {
                    sub.spillAnchors3D[key] = a3
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let e = sub.threeDSpillWindowError(of: fargs[i + 1]) {
                    sub.spillWindowErrors3D[key] = e
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                } else if let w = try? sub.branchOffsetWindow(of: fargs[i + 1], depth: depth + 1) {
                    // M7 lát 212: giá trị gán là LET lồng nhau / lời gọi
                    // LAMBDA / nhánh IF chọn LET/LAMBDA trả cửa sổ OFFSET
                    // trên tràn — năm đường trên đều nil vì `spillWindow`
                    // không theo LET/.apply và cửa sổ không có neo; theo
                    // cửa sổ qua chính hàm này rồi ghi vào `spillWindows`
                    // (cùng ngăn với `spillWindow`). Giá trị đã tính xong
                    // không lỗi nên `try?` nuốt lỗi ở đây là an toàn —
                    // đường thường đã trả lỗi đúng hợp đồng khi tính giá trị.
                    sub.spillWindows[key] = (w.sheet, w.range)
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else {
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                }
                sub.env[key] = v
                i += 2
            }
            return try sub.branchOffsetWindow(of: fargs[fargs.count - 1], depth: depth + 1)
        case .apply(let callee, let argExprs):
            // M7 lát 212: nhánh được chọn là lời gọi LAMBDA trả cửa sổ
            // OFFSET trên tràn — `IF(TRUE,LAMBDA(v,v)(OFFSET(AC1#,1,0)),0)`
            // trả chính vùng đã dịch của tham số nên `:` lập được vùng như
            // OFFSET viết thẳng. Cửa sổ của lời gọi là cửa sổ của thân
            // trong môi trường đã ràng buộc tham số: tính callee thành giá
            // trị lambda rồi ràng buộc như `lambdaEndpoint`/
            // `branchSpillAnchor` (giá trị đã tính vào `env` của bộ đánh
            // giá con + neo/cửa sổ song song — cửa sổ của đối số là LET
            // lồng nhau / lời gọi LAMBDA / nhánh chọn LET/LAMBDA trả cửa
            // sổ thì theo qua chính hàm này, sau `spillWindow` và chỉ khi
            // đối số không giữ neo tràn), rồi theo cửa sổ của thân. Nhờ
            // đó cả nhánh IF chọn lời gọi LAMBDA lẫn LET gán bằng lời gọi
            // LAMBDA trả cửa sổ (qua đường thứ sáu ở nhánh LET trên) đều
            // thấy cửa sổ. Callee không phải lambda / thừa đối số / đối
            // số lỗi → nil để đường thường trả lỗi đúng hợp đồng; thân
            // không phải cửa sổ → nil. Đệ quy LET/LAMBDA lồng nhau chặn
            // bởi `depth < 8` như các chuỗi khác.
            guard case .lambda(let params, let body, let captured) = eval(callee) else { return nil }
            guard argExprs.count <= params.count else { return nil }
            var values: [EvalValue] = []
            values.reserveCapacity(argExprs.count)
            for a in argExprs {
                let v = eval(a)
                if case .scalar(let cv) = v, case .error = cv { return nil }
                values.append(v)
            }
            let anchors = argExprs.map { branchSpillAnchor(of: $0, depth: depth + 1) }
            let anchors3D = argExprs.map { threeDSpillAnchor(of: $0) }
            let windows3D = argExprs.map { threeDSpillWindows(of: $0) }
            let windows = argExprs.enumerated().map { (idx, a) -> (sheet: String, range: CellRange)? in
                if let w = spillWindow(of: a) { return w }
                if anchors[idx] != nil { return nil }
                return (try? branchOffsetWindow(of: a, depth: depth + 1)).map { ($0.sheet, $0.range) }
            }
            let windowErrors3D = argExprs.map { threeDSpillWindowError(of: $0) }
            var sub = self
            sub.lambdaDepth += 1
            sub.env = captured
            sub.lambdaParamNames.formUnion(params)
            let padded = values + Array(repeating: EvalValue.omitted, count: params.count - values.count)
            for (p, v) in zip(params, padded) { sub.env[p] = v }
            let paddedAnchors = anchors + Array(repeating: (sheet: String, anchor: CellReference)?.none, count: params.count - values.count)
            for (p, a) in zip(params, paddedAnchors) {
                if let a = a { sub.spillAnchors[p] = a } else { sub.spillAnchors.removeValue(forKey: p) }
            }
            sub.spillAnchors = sub.spillAnchors.filter { sub.env[$0.key] != nil }
            let paddedAnchors3D = anchors3D + Array(repeating: [(sheet: String, ref: CellReference)]?.none, count: params.count - values.count)
            for (p, a) in zip(params, paddedAnchors3D) {
                if let a = a { sub.spillAnchors3D[p] = a } else { sub.spillAnchors3D.removeValue(forKey: p) }
            }
            sub.spillAnchors3D = sub.spillAnchors3D.filter { sub.env[$0.key] != nil }
            let paddedWindows3D = windows3D + Array(repeating: [(sheet: String, range: CellRange)]?.none, count: params.count - values.count)
            for (p, w) in zip(params, paddedWindows3D) {
                if let w = w { sub.spillWindows3D[p] = w } else { sub.spillWindows3D.removeValue(forKey: p) }
            }
            sub.spillWindows3D = sub.spillWindows3D.filter { sub.env[$0.key] != nil }
            let paddedWindows = windows + Array(repeating: (sheet: String, range: CellRange)?.none, count: params.count - values.count)
            for (p, w) in zip(params, paddedWindows) {
                if let w = w { sub.spillWindows[p] = w } else { sub.spillWindows.removeValue(forKey: p) }
            }
            sub.spillWindows = sub.spillWindows.filter { sub.env[$0.key] != nil }
            let paddedWindowErrors3D = windowErrors3D + Array(repeating: String?.none, count: params.count - values.count)
            for (p, e) in zip(params, paddedWindowErrors3D) {
                if let e = e { sub.spillWindowErrors3D[p] = e } else { sub.spillWindowErrors3D.removeValue(forKey: p) }
            }
            sub.spillWindowErrors3D = sub.spillWindowErrors3D.filter { sub.env[$0.key] != nil }
            return try sub.branchOffsetWindow(of: body, depth: depth + 1)
        case .call(let fname, let fargs) where fname.uppercased() == "OFFSET" && fargs.count >= 3:
            // M7 lát 212: thân LET/LAMBDA (hay nhánh được chọn) là OFFSET
            // trên tràn/biến giữ tràn — `LET(v,AC1#,OFFSET(v,1,0))` hay
            // `LAMBDA(v,OFFSET(v,1,0))(AC1#)` trả vùng đã dịch của biến
            // nên `:` lập được vùng như OFFSET viết thẳng; `eval` của
            // thân trong bộ đánh giá con trả `.array` nên đường `eval`
            // cuối không thấy tham chiếu. OFFSET trên vùng thường trả nil
            // ở đây (`offsetSpillEndpoint` nil) để đường thường xử lý
            // `.ref`; lỗi lan nguyên vẹn như OFFSET trực tiếp.
            guard let ep = try offsetSpillEndpoint(fargs, depth: depth + 1) else { return nil }
            let v = eval(.call("OFFSET", fargs))
            if case .scalar(let cv) = v, case .error = cv { throw Abort(value: cv) }
            guard case .array(let grid) = v else { return nil }
            return (ep.sheet, ep.range, grid)
        case .call(let fname, _) where fname.uppercased() == "TRIMRANGE":
            // M7 lát 228: thân LET/LAMBDA (hay nhánh được chọn) là
            // TRIMRANGE trên tràn/cửa sổ — `LAMBDA(v,TRIMRANGE(v))(
            // TRIMRANGE(S1!A1#))` hay qua tên `Lam(...)` (đã chuẩn hoá
            // về `.apply` ở đầu hàm) trả chính vùng đã cắt của tham số
            // nên `:` lập được vùng như TRIMRANGE viết thẳng; `eval`
            // của thân trả `.array` nên đường `eval` cuối không thấy
            // tham chiếu. Cửa sổ lấy qua `spillWindow` (đã theo
            // TRIMRANGE từ lát 220), lưới lấy qua `eval`. TRIMRANGE
            // trên vùng thường / mảng → nil để đường thường xử lý
            // (TRIMRANGE trên vùng thường vốn trả `.ref`); lỗi lan
            // nguyên vẹn như TRIMRANGE trực tiếp.
            guard let w = spillWindow(of: expr) else { return nil }
            let v = eval(expr)
            if case .scalar(let cv) = v, case .error = cv { throw Abort(value: cv) }
            guard case .array(let grid) = v else { return nil }
            return (w.sheet, w.range, grid)
        default:
            return try spillRange(expr, depth: depth + 1)
        }
    }

    /// Đầu mút INDEX đã chọn trên tràn (M7 lát 205): `INDEX(tràn,0,1)`
    /// là tham chiếu cả cột/hàng của lưới tràn (lát 202 khóa làm đối số
    /// hồi quy qua `rangeEndpoint`) nên OFFSET nhận nó như tham chiếu —
    /// trực tiếp, qua nhánh IF/IFS/SWITCH/CHOOSE được chọn (kể cả lồng
    /// nhau), hay qua tên có công thức là INDEX/nhánh INDEX (theo chuỗi
    /// bí danh qua `nameSpillCallFormula`, tối đa 8 lớp). Trả nil khi
    /// không phải INDEX trên tràn (INDEX trên vùng thường → đường `eval`
    /// thường xử lý `.ref`; INDEX trên mảng trực tiếp → nil để đường
    /// thường cho #VALUE! như Excel). Lỗi của INDEX/nhánh lan nguyên vẹn
    /// qua `rangeEndpoint` (vượt lưới → #REF!, neo bị chặn → #SPILL!,
    /// neo không tràn → #VALUE!); điều kiện/khóa lỗi → nil để đường
    /// thường trả lỗi đúng hợp đồng (nhờ `selectedBranch`).
    private func branchIndexEndpoint(of expr: FormulaExpr, depth: Int = 0) throws -> RangeEndpoint? {
        guard depth < 8 else { return nil }
        switch expr {
        case .call(let fname, _) where fname.uppercased() == "INDEX":
            return try rangeEndpoint(expr, depth: depth)
        case .call(let fname, _) where ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()):
            guard let branch = selectedBranch(of: expr) else { return nil }
            return try branchIndexEndpoint(of: branch, depth: depth + 1)
        case .name(let n):
            guard let nf = nameSpillCallFormula(n) else { return nil }
            return try branchIndexEndpoint(of: nf, depth: depth + 1)
        case .qualifiedName(let sh, let n):
            guard let scope = context.resolveSheet(sh),
                  let nf = nameSpillCallFormula(n, scopeSheet: scope) else { return nil }
            return try branchIndexEndpoint(of: nf, depth: depth + 1)
        default:
            return nil
        }
    }

    /// Đầu mút OFFSET đã chọn trên vùng thường (M7 lát 208): `OFFSET`
    /// trên vùng thường trả `.ref` nên `rangeEndpoint` của chính nó
    /// cho tham chiếu đã dịch (đường `eval` cuối); OFFSET trên tràn
    /// cũng qua `rangeEndpoint` (đường `offsetSpillEndpoint`, lát 120).
    /// Theo nhánh được chọn của IF/IFS/SWITCH/CHOOSE (kể cả lồng nhau),
    /// hay qua tên có công thức là OFFSET/nhánh OFFSET (theo chuỗi bí
    /// danh qua `nameSpillCallFormula`, tối đa 8 lớp). Trả nil khi
    /// nhánh được chọn không phải OFFSET (INDEX đã có
    /// `branchIndexEndpoint`, lát 207; tràn trực tiếp đã có
    /// `spillRange`); lỗi của OFFSET/nhánh lan nguyên vẹn qua
    /// `rangeEndpoint` (dịch ra khỏi bảng → #REF!, cao/rộng ≤ 0 →
    /// #VALUE!, neo bị chặn → #SPILL!); điều kiện/khóa lỗi → nil để
    /// đường thường trả lỗi đúng hợp đồng (nhờ `selectedBranch`).
    private func branchOffsetEndpoint(of expr: FormulaExpr, depth: Int = 0) throws -> RangeEndpoint? {
        guard depth < 8 else { return nil }
        switch expr {
        case .call(let fname, _) where fname.uppercased() == "OFFSET":
            return try rangeEndpoint(expr, depth: depth)
        case .call(let fname, _) where ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()):
            guard let branch = selectedBranch(of: expr) else { return nil }
            return try branchOffsetEndpoint(of: branch, depth: depth + 1)
        case .name(let n):
            guard let nf = nameSpillCallFormula(n) else { return nil }
            return try branchOffsetEndpoint(of: nf, depth: depth + 1)
        case .qualifiedName(let sh, let n):
            guard let scope = context.resolveSheet(sh),
                  let nf = nameSpillCallFormula(n, scopeSheet: scope) else { return nil }
            return try branchOffsetEndpoint(of: nf, depth: depth + 1)
        default:
            return nil
        }
    }

    /// Đầu mút vùng-trực-tiếp đã chọn (M7 lát 209): `IF/IFS/SWITCH/
    /// CHOOSE` mà nhánh được chọn là một vùng viết thẳng (`A2:A6`),
    /// một ô (`A2`), hay một tên/biến giữ tham chiếu — `ifScalarCond`
    /// (lát 117, "IF-nhanh") trải `.ref` của nhánh thành `.array` nên
    /// đường `eval` cuối không thấy tham chiếu → #VALUE!; `spillRange`
    /// cũng nil vì nhánh không phải tràn, `branchIndexEndpoint`/
    /// `branchOffsetEndpoint` cũng nil vì nhánh không phải INDEX/OFFSET.
    /// Nay theo đầu mút vùng của nhánh được chọn qua hàm này: vùng/ô
    /// viết thẳng đi đường `rangeEndpoint` (đường `eval` cuối trả
    /// `.ref`); tên có công thức là vùng trần theo qua
    /// `context.definedNameExpr` (tên là IF-nhánh-vùng thì đệ quy qua
    /// chính hàm này; tên là INDEX/OFFSET thì nil để đường riêng xử
    /// lý); biến LET/LAMBDA giữ tham chiếu theo qua `env` (giá trị đã
    /// tính là `.ref`, đọc thẳng không tính lại); tên có định rõ sheet
    /// theo phạm vi sheet đó. Trả nil khi nhánh được chọn không phải
    /// vùng/tham chiếu; lỗi của nhánh lan nguyên vẹn qua `rangeEndpoint`
    /// (điều kiện/khóa lỗi → nil để đường thường trả lỗi đúng hợp đồng
    /// nhờ `selectedBranch`).
    private func branchRangeEndpoint(of expr: FormulaExpr, depth: Int = 0) throws -> RangeEndpoint? {
        guard depth < 8 else { return nil }
        switch expr {
        case .range, .cell:
            return try rangeEndpoint(expr, depth: depth)
        case .call(let fname, _) where ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()):
            guard let branch = selectedBranch(of: expr) else { return nil }
            return try branchRangeEndpoint(of: branch, depth: depth + 1)
        case .call(let fname, let fargs) where fname.uppercased() == "LET":
            // M7 lát 211: nhánh được chọn là LET mà biến giữ vùng thường
            // — `IF(TRUE,LET(v,A2:A6,v),0)` trả chính tham chiếu của biến
            // nên `:` lập được vùng như vùng viết thẳng. Đầu mút vùng của
            // LET là đầu mút của thân trong môi trường đã gán: gán các
            // biến như `letEndpoint` (giá trị đã tính vào `env` + neo/cửa
            // sổ song song — để thân là LET/LAMBDA lồng nhau hay nhánh
            // chọn biến giữ tràn vẫn theo được qua đường tràn), rồi theo
            // đầu mút của thân trong bộ đánh giá con. Biến giữ tràn thì
            // thân trả `.array` nên `.name` dưới trả nil — đường tràn
            // (`spillRange`/`branchSpillAnchor`, cùng lát) đã bắt trước.
            // Giá trị gán lỗi → nil để đường thường trả lỗi đúng hợp
            // đồng; số đối số sai / tên gán không phải `.name` → nil.
            guard fargs.count >= 3, fargs.count % 2 == 1 else { return nil }
            var subLet = self
            var i = 0
            while i < fargs.count - 1 {
                guard case .name(let n) = fargs[i] else { return nil }
                let v = subLet.eval(fargs[i + 1])
                if case .scalar(let cv) = v, case .error = cv { return nil }
                let key = n.uppercased()
                if let w = subLet.threeDSpillWindows(of: fargs[i + 1]) {
                    subLet.spillWindows3D[key] = w
                    subLet.spillAnchors.removeValue(forKey: key)
                    subLet.spillAnchors3D.removeValue(forKey: key)
                    subLet.spillWindows.removeValue(forKey: key)
                    subLet.spillWindowErrors3D.removeValue(forKey: key)
                } else if let w = subLet.spillWindow(of: fargs[i + 1]) {
                    subLet.spillWindows[key] = w
                    subLet.spillAnchors.removeValue(forKey: key)
                    subLet.spillAnchors3D.removeValue(forKey: key)
                    subLet.spillWindows3D.removeValue(forKey: key)
                    subLet.spillWindowErrors3D.removeValue(forKey: key)
                } else if let a = subLet.branchSpillAnchor(of: fargs[i + 1], depth: depth + 1) {
                    subLet.spillAnchors[key] = a
                    subLet.spillAnchors3D.removeValue(forKey: key)
                    subLet.spillWindows3D.removeValue(forKey: key)
                    subLet.spillWindows.removeValue(forKey: key)
                    subLet.spillWindowErrors3D.removeValue(forKey: key)
                } else if let a3 = subLet.threeDSpillAnchor(of: fargs[i + 1]) {
                    subLet.spillAnchors3D[key] = a3
                    subLet.spillAnchors.removeValue(forKey: key)
                    subLet.spillWindows3D.removeValue(forKey: key)
                    subLet.spillWindows.removeValue(forKey: key)
                    subLet.spillWindowErrors3D.removeValue(forKey: key)
                } else if let e = subLet.threeDSpillWindowError(of: fargs[i + 1]) {
                    subLet.spillWindowErrors3D[key] = e
                    subLet.spillAnchors.removeValue(forKey: key)
                    subLet.spillAnchors3D.removeValue(forKey: key)
                    subLet.spillWindows3D.removeValue(forKey: key)
                    subLet.spillWindows.removeValue(forKey: key)
                } else {
                    subLet.spillAnchors.removeValue(forKey: key)
                    subLet.spillAnchors3D.removeValue(forKey: key)
                    subLet.spillWindows3D.removeValue(forKey: key)
                    subLet.spillWindows.removeValue(forKey: key)
                    subLet.spillWindowErrors3D.removeValue(forKey: key)
                }
                subLet.env[key] = v
                i += 2
            }
            return try subLet.branchRangeEndpoint(of: fargs[fargs.count - 1], depth: depth + 1)
        case .apply(let callee, let argExprs):
            // M7 lát 211: nhánh được chọn là lời gọi LAMBDA trả vùng
            // thường — `IF(TRUE,LAMBDA(v,v)(A2:A6),0)` trả chính tham
            // chiếu của tham số nên `:` lập được vùng như vùng viết
            // thẳng. Đầu mút vùng của lời gọi là đầu mút của thân trong
            // môi trường đã ràng buộc tham số như `lambdaEndpoint` (giá
            // trị đã tính vào `env` của bộ đánh giá con + neo/cửa sổ
            // song song). Tham số giữ tràn thì thân trả `.array` nên
            // `.name` dưới trả nil — đường tràn đã bắt trước. Callee
            // không phải lambda / thừa đối số / đối số lỗi → nil để
            // đường thường trả lỗi đúng hợp đồng.
            guard case .lambda(let params, let body, let captured) = eval(callee) else { return nil }
            guard argExprs.count <= params.count else { return nil }
            var values: [EvalValue] = []
            values.reserveCapacity(argExprs.count)
            for a in argExprs {
                let v = eval(a)
                if case .scalar(let cv) = v, case .error = cv { return nil }
                values.append(v)
            }
            let anchors = argExprs.map { branchSpillAnchor(of: $0, depth: depth + 1) }
            let anchors3D = argExprs.map { threeDSpillAnchor(of: $0) }
            let windows3D = argExprs.map { threeDSpillWindows(of: $0) }
            let windows = argExprs.map { spillWindow(of: $0) }
            let windowErrors3D = argExprs.map { threeDSpillWindowError(of: $0) }
            var subLam = self
            subLam.lambdaDepth += 1
            subLam.env = captured
            subLam.lambdaParamNames.formUnion(params)
            let padded = values + Array(repeating: EvalValue.omitted, count: params.count - values.count)
            for (p, v) in zip(params, padded) { subLam.env[p] = v }
            let paddedAnchors = anchors + Array(repeating: (sheet: String, anchor: CellReference)?.none, count: params.count - values.count)
            for (p, a) in zip(params, paddedAnchors) {
                if let a = a { subLam.spillAnchors[p] = a } else { subLam.spillAnchors.removeValue(forKey: p) }
            }
            subLam.spillAnchors = subLam.spillAnchors.filter { subLam.env[$0.key] != nil }
            let paddedAnchors3D = anchors3D + Array(repeating: [(sheet: String, ref: CellReference)]?.none, count: params.count - values.count)
            for (p, a) in zip(params, paddedAnchors3D) {
                if let a = a { subLam.spillAnchors3D[p] = a } else { subLam.spillAnchors3D.removeValue(forKey: p) }
            }
            subLam.spillAnchors3D = subLam.spillAnchors3D.filter { subLam.env[$0.key] != nil }
            let paddedWindows3D = windows3D + Array(repeating: [(sheet: String, range: CellRange)]?.none, count: params.count - values.count)
            for (p, w) in zip(params, paddedWindows3D) {
                if let w = w { subLam.spillWindows3D[p] = w } else { subLam.spillWindows3D.removeValue(forKey: p) }
            }
            subLam.spillWindows3D = subLam.spillWindows3D.filter { subLam.env[$0.key] != nil }
            let paddedWindows = windows + Array(repeating: (sheet: String, range: CellRange)?.none, count: params.count - values.count)
            for (p, w) in zip(params, paddedWindows) {
                if let w = w { subLam.spillWindows[p] = w } else { subLam.spillWindows.removeValue(forKey: p) }
            }
            subLam.spillWindows = subLam.spillWindows.filter { subLam.env[$0.key] != nil }
            let paddedWindowErrors3D = windowErrors3D + Array(repeating: String?.none, count: params.count - values.count)
            for (p, e) in zip(params, paddedWindowErrors3D) {
                if let e = e { subLam.spillWindowErrors3D[p] = e } else { subLam.spillWindowErrors3D.removeValue(forKey: p) }
            }
            subLam.spillWindowErrors3D = subLam.spillWindowErrors3D.filter { subLam.env[$0.key] != nil }
            return try subLam.branchRangeEndpoint(of: body, depth: depth + 1)
        case .name(let n):
            // Biến LET/LAMBDA giữ tham chiếu — `env` giữ giá trị đã
            // tính (`.ref` khi gán OFFSET/vùng trên vùng thường).
            if let v = env[n.uppercased()], case .ref(let sh, let range) = v {
                return RangeEndpoint(sheet: sh, range: range, spillRange: nil, spillGrid: nil)
            }
            // Tên có công thức là vùng trần / IF-nhánh-vùng / bí danh tên.
            if let e = context.definedNameExpr(n.uppercased()) {
                return try branchRangeEndpoint(of: e, depth: depth + 1)
            }
            return nil
        case .qualifiedName(let sh, let n):
            guard let scope = context.resolveSheet(sh),
                  let e = context.definedNameExpr(scopeSheet: scope, name: n.uppercased()) else { return nil }
            return try branchRangeEndpoint(of: e, depth: depth + 1)
        default:
            return nil
        }
    }

    /// Đầu mút TRIMRANGE đã chọn (M7 lát 223): `IF/IFS/SWITCH/CHOOSE`
    /// mà nhánh được chọn là TRIMRANGE trên tràn/cửa sổ một sheet —
    /// `ifScalarCond` (lát 117, "IF-nhánh") trải `.array` của TRIMRANGE
    /// thành giá trị nên đường `eval` cuối không thấy tham chiếu →
    /// #VALUE!; `spillRange` cũng nil vì TRIMRANGE không phải tràn trực
    /// tiếp. Nay theo đầu mút TRIMRANGE của nhánh được chọn qua hàm này:
    /// TRIMRANGE trực tiếp đi đường `rangeEndpoint` (nhánh TRIMRANGE,
    /// lát 220 — cắt rìa trên lưới đọc lại); nhánh lồng nhau theo qua
    /// `selectedBranch`; tên có công thức là TRIMRANGE/nhánh-TRIMRANGE
    /// theo qua `nameSpillCallFormula`; LET giữ TRIMRANGE / lời gọi
    /// LAMBDA trả TRIMRANGE theo qua `letEndpoint`/`lambdaEndpoint`
    /// như các đường `:` đã có (lát 209/210/214). Trả nil khi nhánh
    /// được chọn không phải TRIMRANGE (nhánh là 0/vô hướng → `:` trả
    /// #VALUE! như Excel); lỗi của TRIMRANGE/nhánh lan nguyên vẹn qua
    /// `rangeEndpoint` (neo bị chặn → #SPILL!, neo không tràn →
    /// #VALUE!); điều kiện/khóa lỗi → nil để đường thường trả lỗi đúng
    /// hợp đồng (nhờ `selectedBranch`).
    private func branchTrimRangeEndpoint(of expr: FormulaExpr, depth: Int = 0) throws -> RangeEndpoint? {
        guard depth < 8 else { return nil }
        switch expr {
        case .call(let fname, _) where fname.uppercased() == "TRIMRANGE":
            return try rangeEndpoint(expr, depth: depth)
        case .call(let fname, _) where ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()):
            guard let branch = selectedBranch(of: expr) else { return nil }
            return try branchTrimRangeEndpoint(of: branch, depth: depth + 1)
        case .call(let fname, let fargs) where fname.uppercased() == "LET":
            guard fargs.count >= 3, fargs.count % 2 == 1 else { return nil }
            return try letEndpoint(fargs, depth: depth + 1)
        case .call where lambdaCallForm(expr) != nil:
            // M7 lát 228: đầu mút `:` là lời gọi LAMBDA qua tên giữ
            // lambda (`Lam(...)` → `.call`) — `lambdaEndpoint` đã nhận
            // `.call` qua `lambdaCallForm` từ lát 227 nên theo thẳng
            // qua đó; tên hàm có sẵn không lọt vì `lambdaCallForm` chỉ
            // nhận tên thật sự giữ lambda.
            return try lambdaEndpoint(expr, depth: depth + 1)
        case .apply:
            return try lambdaEndpoint(expr, depth: depth + 1)
        case .name(let n):
            guard let nf = nameSpillCallFormula(n) else { return nil }
            return try branchTrimRangeEndpoint(of: nf, depth: depth + 1)
        case .qualifiedName(let sh, let n):
            guard let scope = context.resolveSheet(sh),
                  let nf = nameSpillCallFormula(n, scopeSheet: scope) else { return nil }
            return try branchTrimRangeEndpoint(of: nf, depth: depth + 1)
        default:
            return nil
        }
    }

    /// Lưới của vùng INDEX đã chọn trên tràn (M7 lát 205): cắt từ lưới
    /// tràn của neo theo vùng đã chọn — `rangeEndpoint` giữ nguyên vùng
    /// tràn + lưới neo để `:` trải giá trị (lát 119), còn lưới của vùng
    /// đã chọn phải cắt theo vị trí tương đối với neo (vd. INDEX chọn
    /// hàng 2 của tràn 5 hàng thì lưới chỉ có hàng đó); ô đã chọn nằm
    /// ngoài vùng tràn (vd. INDEX trên cửa sổ OFFSET tràn ra ngoài lưới
    /// neo) đọc từ ô thật qua `spillOverlay` như `offsetWindowValue`.
    /// Trả nil khi INDEX không trên tràn (`spillGrid == nil` — vùng
    /// thường đi đường `eval`, mảng trực tiếp → #VALUE! như Excel).
    private func indexSpillWindowGrid(_ ep: RangeEndpoint) -> [[CellValue]]? {
        guard let spillRange = ep.spillRange, let spillGrid = ep.spillGrid else { return nil }
        let overlay = spillOverlay(sheet: ep.sheet, range: ep.range)
        var out: [[CellValue]] = []
        out.reserveCapacity(ep.range.end.row - ep.range.start.row + 1)
        for row in ep.range.start.row...ep.range.end.row {
            var line: [CellValue] = []
            line.reserveCapacity(ep.range.end.column - ep.range.start.column + 1)
            for col in ep.range.start.column...ep.range.end.column {
                let gr = row - spillRange.start.row, gc = col - spillRange.start.column
                if gr >= 0, gr < spillGrid.count, gc >= 0, gc < (spillGrid.first?.count ?? 0) {
                    line.append(spillGrid[gr][gc])
                } else {
                    let ref = CellReference(column: col, row: row)
                    line.append(overlay[ref] ?? context.cellValue(sheet: ep.sheet, ref: ref))
                }
            }
            out.append(line)
        }
        return out
    }

    /// Cửa sổ + lưới của một lời gọi OFFSET trên tràn (M7 lát 206) —
    /// OFFSET(INDEX(tràn,...),...) hay OFFSET(tên OFFSET(INDEX),...)
    /// — `offsetSpillEndpoint` cho vùng đã dịch (lát 120/205 đã theo
    /// được INDEX làm neo), `eval` cho lưới đã dịch (đường `offset`
    /// đã tính được OFFSET(INDEX) từ lát 205). Trả nil khi không phải
    /// OFFSET trên tràn (OFFSET trên vùng thường → `.ref`, đường thường
    /// xử lý); lỗi của OFFSET trong lan nguyên vẹn qua
    /// `offsetSpillEndpoint` / `eval` (vượt lưới → #REF!, neo bị chặn
    /// → #SPILL!, cao/rộng ≤ 0 → #VALUE!). Dùng để OFFSET ngoài dịch
    /// tiếp cửa sổ đã dịch khi `flattenNestedSpillOffset` không gộp
    /// được vì neo trong là INDEX (lát 121 chỉ gộp được neo tràn
    /// trực tiếp / tên OFFSET neo tràn).
    /// Công thức tên cho cửa sổ TRIMRANGE một sheet (M7 lát 221):
    /// TRIMRANGE trực tiếp, hay LET mà giá trị gán / thân (đệ quy) là
    /// TRIMRANGE — dùng để phân biệt với tên OFFSET/INDEX/IF (đã có
    /// đường riêng trong `offset()`) khi dịch qua `offsetWindowValue`.
    /// M7 lát 222: lời gọi LAMBDA trả TRIMRANGE cũng tính —
    /// `LAMBDA(v,TRIMRANGE(v))(TRIMRANGE(S1!A1#))` hay
    /// `LAMBDA(v,TRIMRANGE(OFFSET(v,1,0)))(...)` — thân lambda là
    /// TRIMRANGE / LET-giữ-TRIMRANGE thì tên là cửa sổ TRIMRANGE một
    /// sheet (đệ quy qua thân; callee là tên giữ LAMBDA cũng theo được
    /// qua `eval`). Thân IF-nhánh-TRIMRANGE chưa nhận như helper gốc.
    /// M7 lát 223: thân là IF/IFS/SWITCH/CHOOSE mà nhánh được chọn là
    /// TRIMRANGE cũng tính — chỉ nhánh được chọn mới tính (nhánh kia là
    /// 0/vô hướng → không phải cửa sổ); điều kiện/khóa lỗi → false để
    /// đường thường trả lỗi đúng hợp đồng (nhờ `selectedBranch`, như
    /// `spillWindow` đã theo nhánh được chọn).
    /// M7 lát 224: lời gọi LAMBDA / LET phải RÀNG BUỘC tham số/biến trước
    /// khi theo thân — trước lát này `.apply` chỉ nhìn thân lambda mà
    /// không gán đối số nên điều kiện nhánh phụ thuộc tham số (vd.
    /// `IF(v>0,TRIMRANGE(...),0)` với `v` là tham số) đánh giá lỗi →
    /// tên không được nhận là cửa sổ TRIMRANGE → OFFSET #VALUE! sai;
    /// `LET(k,v>0,IF(k,TRIMRANGE(...),0))` cũng vậy vì `k` chưa gán.
    /// Nay ràng buộc như `spillWindow` (giá trị đã tính vào `env` của bộ
    /// đánh giá con + neo/cửa sổ song song) rồi mới theo thân; callee
    /// không phải lambda / thừa đối số / đối số lỗi → false. Kiểm giá trị
    /// gán là cửa sổ vẫn giữ như cũ (thân trả lại chính biến đó, vd.
    /// `LET(w,TRIMRANGE(v),w)`), và kiểm đó chạy trước khi gán để lỗi
    /// của giá trị gán không che cửa sổ đã nhận. Điều kiện là mảng/vùng
    /// (vd. `v>0` với `v` là vùng tràn) → `selectedBranch` nil → false,
    /// như Excel: IF mảng trả mảng, không phải tham chiếu nên OFFSET
    /// #VALUE! qua đường thường.
    private func isTrimRangeWindowFormula(_ expr: FormulaExpr) -> Bool {
        switch expr {
        case .call(let fname, _) where fname.uppercased() == "TRIMRANGE":
            return true
        case .call(let fname, let fargs) where fname.uppercased() == "LET":
            guard fargs.count >= 3, fargs.count % 2 == 1 else { return false }
            var sub = self
            var i = 1
            while i < fargs.count - 1 {
                if sub.isTrimRangeWindowFormula(fargs[i]) { return true }
                guard case .name(let n) = fargs[i - 1] else { return false }
                let v = sub.eval(fargs[i])
                if case .scalar(let cv) = v, case .error = cv { return false }
                let key = n.uppercased()
                if let w = sub.threeDSpillWindows(of: fargs[i]) {
                    sub.spillWindows3D[key] = w
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let w = sub.spillWindow(of: fargs[i]) {
                    sub.spillWindows[key] = w
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let a = sub.branchSpillAnchor(of: fargs[i]) {
                    sub.spillAnchors[key] = a
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let a3 = sub.threeDSpillAnchor(of: fargs[i]) {
                    sub.spillAnchors3D[key] = a3
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let e = sub.threeDSpillWindowError(of: fargs[i]) {
                    sub.spillWindowErrors3D[key] = e
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                } else {
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                }
                sub.env[key] = v
                i += 2
            }
            return sub.isTrimRangeWindowFormula(fargs[fargs.count - 1])
        case .call(let fname, _) where ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()):
            guard let branch = selectedBranch(of: expr) else { return false }
            return isTrimRangeWindowFormula(branch)
        case .apply(let callee, let argExprs):
            guard case .lambda(let params, let body, let captured) = eval(callee) else { return false }
            guard argExprs.count <= params.count else { return false }
            var values: [EvalValue] = []
            values.reserveCapacity(argExprs.count)
            for a in argExprs {
                let v = eval(a)
                if case .scalar(let cv) = v, case .error = cv { return false }
                values.append(v)
            }
            let anchors = argExprs.map { branchSpillAnchor(of: $0) }
            let anchors3D = argExprs.map { threeDSpillAnchor(of: $0) }
            let windows3D = argExprs.map { threeDSpillWindows(of: $0) }
            let windows = argExprs.map { spillWindow(of: $0) }
            let windowErrors3D = argExprs.map { threeDSpillWindowError(of: $0) }
            var sub = self
            sub.lambdaDepth += 1
            sub.env = captured
            sub.lambdaParamNames.formUnion(params)
            let padded = values + Array(repeating: EvalValue.omitted, count: params.count - values.count)
            for (p, v) in zip(params, padded) { sub.env[p] = v }
            let paddedAnchors = anchors + Array(repeating: (sheet: String, anchor: CellReference)?.none, count: params.count - values.count)
            for (p, a) in zip(params, paddedAnchors) {
                if let a = a { sub.spillAnchors[p] = a } else { sub.spillAnchors.removeValue(forKey: p) }
            }
            sub.spillAnchors = sub.spillAnchors.filter { sub.env[$0.key] != nil }
            let paddedAnchors3D = anchors3D + Array(repeating: [(sheet: String, ref: CellReference)]?.none, count: params.count - values.count)
            for (p, a) in zip(params, paddedAnchors3D) {
                if let a = a { sub.spillAnchors3D[p] = a } else { sub.spillAnchors3D.removeValue(forKey: p) }
            }
            sub.spillAnchors3D = sub.spillAnchors3D.filter { sub.env[$0.key] != nil }
            let paddedWindows3D = windows3D + Array(repeating: [(sheet: String, range: CellRange)]?.none, count: params.count - values.count)
            for (p, w) in zip(params, paddedWindows3D) {
                if let w = w { sub.spillWindows3D[p] = w } else { sub.spillWindows3D.removeValue(forKey: p) }
            }
            sub.spillWindows3D = sub.spillWindows3D.filter { sub.env[$0.key] != nil }
            let paddedWindows = windows + Array(repeating: (sheet: String, range: CellRange)?.none, count: params.count - values.count)
            for (p, w) in zip(params, paddedWindows) {
                if let w = w { sub.spillWindows[p] = w } else { sub.spillWindows.removeValue(forKey: p) }
            }
            sub.spillWindows = sub.spillWindows.filter { sub.env[$0.key] != nil }
            let paddedWindowErrors3D = windowErrors3D + Array(repeating: String?.none, count: params.count - values.count)
            for (p, e) in zip(params, paddedWindowErrors3D) {
                if let e = e { sub.spillWindowErrors3D[p] = e } else { sub.spillWindowErrors3D.removeValue(forKey: p) }
            }
            sub.spillWindowErrors3D = sub.spillWindowErrors3D.filter { sub.env[$0.key] != nil }
            return sub.isTrimRangeWindowFormula(body)
        default:
            return false
        }
    }

    private func offsetCallWindow(of expr: FormulaExpr, depth: Int = 0) throws -> (sheet: String, range: CellRange, grid: [[CellValue]])? {
        guard case .call(let fname, let fargs) = expr, fname.uppercased() == "OFFSET", fargs.count >= 3 else { return nil }
        guard let ep = try offsetSpillEndpoint(fargs, depth: depth) else { return nil }
        let v = eval(.call("OFFSET", fargs))
        if case .scalar(let cv) = v, case .error = cv { throw Abort(value: cv) }
        guard case .array(let grid) = v else { return nil }
        return (ep.sheet, ep.range, grid)
    }

    /// Cửa sổ một sheet của một biểu thức gán cho biến LET / tham số
    /// LAMBDA (M7 lát 203) — OFFSET trên tràn (trực tiếp, qua nhánh
    /// IF/IFS/SWITCH/CHOOSE được chọn, qua tên có công thức OFFSET/
    /// IF-nhánh-OFFSET), INDEX trên tràn (M7 lát 205 — trực tiếp, qua
    /// nhánh được chọn, qua tên có công thức INDEX/IF-nhánh-INDEX),
    /// hoặc biến đã giữ cửa sổ. Trả nil khi không phải
    /// cửa sổ: tràn trực tiếp đi đường neo `spillAnchors` (lát 114),
    /// mảng/kết quả hàm đi đường thường. Chỉ gọi SAU khi giá trị đã
    /// tính xong không lỗi (letCall / applyLambdaValue) nên lỗi trong
    /// OFFSET/INDEX/nhánh không lan ở đây (`try?` nuốt lỗi của
    /// `offsetSpillEndpoint`/`rangeEndpoint` — đường thường đã trả lỗi
    /// đúng hợp đồng khi tính giá trị).
    func spillWindow(of expr: FormulaExpr, depth: Int = 0) -> (sheet: String, range: CellRange)? {
        guard depth < 8 else { return nil }
        // M7 lát 227: lời gọi LAMBDA qua tên (`Lam(...)` → `.call`) —
        // chuẩn hoá về `.apply` để nhánh `.apply` dưới theo được cửa sổ
        // của thân đã ràng buộc tham số (vd. LET gán bằng `Lam(...)`).
        if case .call = expr, let f = lambdaCallForm(expr) {
            return spillWindow(of: f, depth: depth + 1)
        }
        switch expr {
        case .name(let n):
            let key = n.uppercased()
            if env[key] != nil { return spillWindows[key] }
            if let nf = nameOffsetFormula(n), case .call(_, let fargs) = nf,
               let ep = try? offsetSpillEndpoint(fargs, depth: depth + 1) {
                return (ep.sheet, ep.range)
            }
            // M7 lát 214: tên có công thức là LET hay lời gọi LAMBDA trả
            // cửa sổ OFFSET trên tràn — theo công thức tên như LET/gọi
            // trực tiếp (đệ quy vào chính hàm này, chặn bởi `depth < 8`
            // như các chuỗi tên khác); tên IF/INDEX đã theo từ trước.
            // M7 lát 221: tên có công thức là TRIMRANGE trên tràn/cửa sổ
            // một sheet cũng theo như vậy (nhánh TRIMRANGE dưới dùng
            // `rangeEndpoint` + kiểm `spillGrid`).
            if let nf = nameSpillCallFormula(n) {
                if case .call(let fname, _) = nf, ["IF", "IFS", "SWITCH", "CHOOSE", "INDEX", "LET", "TRIMRANGE"].contains(fname.uppercased()) {
                    return spillWindow(of: nf, depth: depth + 1)
                }
                if case .apply = nf {
                    return spillWindow(of: nf, depth: depth + 1)
                }
                // M7 lát 277: tên có công thức là lời gọi LAMBDA qua tên
                // giữ lambda (Win = LamRow(S1!A1#)) — chuẩn hoá về
                // `.apply` như đầu hàm rồi theo cửa sổ của thân đã ràng
                // buộc tham số (như lời gọi trực tiếp, lát 227).
                if let f = lambdaCallForm(nf) {
                    return spillWindow(of: f, depth: depth + 1)
                }
            }
            return nil
        case .qualifiedName(let sh, let n):
            guard let scope = context.resolveSheet(sh) else { return nil }
            if let nf = nameOffsetFormula(n, scopeSheet: scope), case .call(_, let fargs) = nf,
               let ep = try? offsetSpillEndpoint(fargs, depth: depth + 1) {
                return (ep.sheet, ep.range)
            }
            // M7 lát 214: tên có định rõ sheet mà công thức là LET hay
            // lời gọi LAMBDA trả cửa sổ — như nhánh `.name` trên.
            // M7 lát 221: thêm TRIMRANGE như nhánh `.name`.
            // M7 lát 277: thêm lời gọi LAMBDA qua tên như nhánh `.name`.
            if let nf = nameSpillCallFormula(n, scopeSheet: scope) {
                if case .call(let fname, _) = nf, ["IF", "IFS", "SWITCH", "CHOOSE", "INDEX", "LET", "TRIMRANGE"].contains(fname.uppercased()) {
                    return spillWindow(of: nf, depth: depth + 1)
                }
                if case .apply = nf {
                    return spillWindow(of: nf, depth: depth + 1)
                }
                if let f = lambdaCallForm(nf) {
                    return spillWindow(of: f, depth: depth + 1)
                }
            }
            return nil
        case .call(let fname, let fargs) where fname.uppercased() == "OFFSET" && fargs.count >= 3:
            guard let ep = try? offsetSpillEndpoint(fargs, depth: depth + 1) else { return nil }
            return (ep.sheet, ep.range)
        case .call(let fname, _) where fname.uppercased() == "INDEX":
            // M7 lát 205: biến LET/LAMBDA giữ INDEX trên tràn —
            // INDEX(...,0,...) là tham chiếu cả cột/hàng của lưới tràn
            // (lát 202) nên biến giữ vùng đã chọn như giữ cửa sổ OFFSET
            // (lát 203); INDEX trên vùng thường / mảng → nil (giá trị đã
            // tính là .ref/.array, đường thường xử lý).
            guard let ep = try? rangeEndpoint(expr, depth: depth), ep.spillGrid != nil else { return nil }
            return (ep.sheet, ep.range)
        case .call(let fname, _) where fname.uppercased() == "TRIMRANGE":
            // M7 lát 220: biến LET/LAMBDA giữ TRIMRANGE trên tràn/cửa sổ
            // một sheet — `LET(vung,TRIMRANGE(S1!A1#),vung)` giữ chính
            // vùng đã cắt của biến nên `letEndpoint` ghi được cửa sổ qua
            // hàm này (như nhánh INDEX trên); TRIMRANGE trên vùng thường
            // / mảng → `rangeEndpoint` trả đầu mút không có `spillGrid`
            // nên nil để đường `eval` thường xử lý (TRIMRANGE trên vùng
            // thường vốn trả `.ref`).
            guard let ep = try? rangeEndpoint(expr, depth: depth), ep.spillGrid != nil else { return nil }
            return (ep.sheet, ep.range)
        case .call(let fname, _) where ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()):
            guard let branch = selectedBranch(of: expr) else { return nil }
            return spillWindow(of: branch, depth: depth + 1)
        case .call(let fname, let fargs) where fname.uppercased() == "LET":
            // M7 lát 213: LET mà biến giữ cửa sổ OFFSET trên tràn —
            // `LET(v,LAMBDA(w,w)(OFFSET(AC1#,1,0)),v)` hay
            // `LET(v,LET(w,OFFSET(AC1#,1,0),w),v)` giữ chính vùng đã
            // dịch của biến nên `letEndpoint` (đầu mút `:` là LET trực
            // tiếp, không qua IF) ghi được cửa sổ qua hàm này. Cửa sổ
            // của LET là cửa sổ của thân trong môi trường đã gán: gán
            // các biến như `letCall`/`letEndpoint` (ghi neo/cửa sổ song
            // song với giá trị gán — tràn một sheet, cửa sổ, tràn 3D —
            // một biến chỉ giữ một trong năm, còn lại xóa), rồi theo cửa
            // sổ của thân trong bộ đánh giá con. Giá trị gán là LET lồng
            // nhau / lời gọi LAMBDA trả cửa sổ thì theo qua đệ quy
            // (chính hàm này nay theo LET/.apply); giá trị gán lỗi → nil
            // để đường thường trả lỗi đúng hợp đồng; số đối số sai /
            // tên gán không phải `.name` → nil; thân không phải cửa sổ
            // → nil. Đệ quy LET/LAMBDA lồng nhau chặn bởi `depth < 8`
            // như các chuỗi khác.
            guard fargs.count >= 3, fargs.count % 2 == 1 else { return nil }
            var sub = self
            var i = 0
            while i < fargs.count - 1 {
                guard case .name(let n) = fargs[i] else { return nil }
                let v = sub.eval(fargs[i + 1])
                if case .scalar(let cv) = v, case .error = cv { return nil }
                let key = n.uppercased()
                if let w = sub.threeDSpillWindows(of: fargs[i + 1]) {
                    sub.spillWindows3D[key] = w
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let w = sub.spillWindow(of: fargs[i + 1], depth: depth + 1) {
                    sub.spillWindows[key] = w
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let a = sub.branchSpillAnchor(of: fargs[i + 1], depth: depth + 1) {
                    sub.spillAnchors[key] = a
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let a3 = sub.threeDSpillAnchor(of: fargs[i + 1]) {
                    sub.spillAnchors3D[key] = a3
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let e = sub.threeDSpillWindowError(of: fargs[i + 1]) {
                    sub.spillWindowErrors3D[key] = e
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                } else {
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                }
                sub.env[key] = v
                i += 2
            }
            return sub.spillWindow(of: fargs[fargs.count - 1], depth: depth + 1)
        case .apply(let callee, let argExprs):
            // M7 lát 213: lời gọi LAMBDA trả cửa sổ OFFSET trên tràn —
            // `LAMBDA(w,w)(OFFSET(AC1#,1,0))` hay
            // `LAMBDA(w,OFFSET(w,1,0))(AC1#)` trả chính vùng đã dịch của
            // tham số/thân nên `letEndpoint` ghi được cửa sổ qua hàm này
            // khi LET gán bằng lời gọi. Cửa sổ của lời gọi là cửa sổ của
            // thân trong môi trường đã ràng buộc tham số: tính callee
            // thành giá trị lambda rồi ràng buộc như `lambdaEndpoint`/
            // `branchSpillAnchor` (giá trị đã tính vào `env` của bộ
            // đánh giá con + neo/cửa sổ song song), rồi theo cửa sổ của
            // thân. Callee không phải lambda / thừa đối số / đối số lỗi
            // → nil để đường thường trả lỗi đúng hợp đồng; thân không
            // phải cửa sổ → nil.
            guard case .lambda(let params, let body, let captured) = eval(callee) else { return nil }
            guard argExprs.count <= params.count else { return nil }
            var values: [EvalValue] = []
            values.reserveCapacity(argExprs.count)
            for a in argExprs {
                let v = eval(a)
                if case .scalar(let cv) = v, case .error = cv { return nil }
                values.append(v)
            }
            let anchors = argExprs.map { branchSpillAnchor(of: $0, depth: depth + 1) }
            let anchors3D = argExprs.map { threeDSpillAnchor(of: $0) }
            let windows3D = argExprs.map { threeDSpillWindows(of: $0) }
            let windows = argExprs.map { spillWindow(of: $0) }
            let windowErrors3D = argExprs.map { threeDSpillWindowError(of: $0) }
            var sub = self
            sub.lambdaDepth += 1
            sub.env = captured
            sub.lambdaParamNames.formUnion(params)
            let padded = values + Array(repeating: EvalValue.omitted, count: params.count - values.count)
            for (p, v) in zip(params, padded) { sub.env[p] = v }
            let paddedAnchors = anchors + Array(repeating: (sheet: String, anchor: CellReference)?.none, count: params.count - values.count)
            for (p, a) in zip(params, paddedAnchors) {
                if let a = a { sub.spillAnchors[p] = a } else { sub.spillAnchors.removeValue(forKey: p) }
            }
            sub.spillAnchors = sub.spillAnchors.filter { sub.env[$0.key] != nil }
            let paddedAnchors3D = anchors3D + Array(repeating: [(sheet: String, ref: CellReference)]?.none, count: params.count - values.count)
            for (p, a) in zip(params, paddedAnchors3D) {
                if let a = a { sub.spillAnchors3D[p] = a } else { sub.spillAnchors3D.removeValue(forKey: p) }
            }
            sub.spillAnchors3D = sub.spillAnchors3D.filter { sub.env[$0.key] != nil }
            let paddedWindows3D = windows3D + Array(repeating: [(sheet: String, range: CellRange)]?.none, count: params.count - values.count)
            for (p, w) in zip(params, paddedWindows3D) {
                if let w = w { sub.spillWindows3D[p] = w } else { sub.spillWindows3D.removeValue(forKey: p) }
            }
            sub.spillWindows3D = sub.spillWindows3D.filter { sub.env[$0.key] != nil }
            let paddedWindows = windows + Array(repeating: (sheet: String, range: CellRange)?.none, count: params.count - values.count)
            for (p, w) in zip(params, paddedWindows) {
                if let w = w { sub.spillWindows[p] = w } else { sub.spillWindows.removeValue(forKey: p) }
            }
            sub.spillWindows = sub.spillWindows.filter { sub.env[$0.key] != nil }
            let paddedWindowErrors3D = windowErrors3D + Array(repeating: String?.none, count: params.count - values.count)
            for (p, e) in zip(params, paddedWindowErrors3D) {
                if let e = e { sub.spillWindowErrors3D[p] = e } else { sub.spillWindowErrors3D.removeValue(forKey: p) }
            }
            sub.spillWindowErrors3D = sub.spillWindowErrors3D.filter { sub.env[$0.key] != nil }
            return sub.spillWindow(of: body, depth: depth + 1)
        default:
            return nil
        }
    }

    /// Một đối số hồi quy có phải tham chiếu vùng không (M7 lát 201):
    /// mở rộng isSpillRefExpr (tràn trực tiếp / tên LET giữ neo /
    /// INDIRECT("D1#"), lát 191/197) thêm nhánh IF/IFS/SWITCH/CHOOSE
    /// chọn tràn (branchSpillAnchor, lát 200) và OFFSET trên tràn
    /// (offsetSpillEndpoint, lát 120/121 — kể cả OFFSET trên nhánh
    /// IF/IFS/SWITCH/CHOOSE chọn tràn, mà spillRange chưa theo nhánh
    /// IF nên kiểm riêng qua branchSpillAnchor của đối số đầu). Các
    /// dạng này trả về tham chiếu/cửa sổ của lưới tràn nên ô chữ/logic/
    /// rỗng trong lưới bị bỏ cùng cặp như vùng thường ở pairedNumbers /
    /// regressionData thay vì #VALUE!. Chỉ dùng ở hai nơi đọc dữ liệu
    /// hồi quy; không đổi spillAnchor(of:) để không chạm OFFSET/ROW/
    /// SHEET/... Dùng try? vì lỗi của neo đã lan qua grid()/eval()
    /// trước khi tới đây (đường thường đã trả lỗi đúng hợp đồng).
    /// Biểu thức có gốc là tham chiếu cấu trúc của bảng không (M7
    /// lát 401): trực tiếp, qua tên định nghĩa có công thức là tham
    /// chiếu cấu trúc, qua nhánh IF/IFS/SWITCH/CHOOSE được chọn,
    /// qua biến LET/tham số LAMBDA giữ tham chiếu cấu trúc
    /// (`structuredRefs` khi ràng buộc thật; `vars` khi theo biểu
    /// thức LET/lời gọi chưa chạy). Tham chiếu cấu trúc là tham
    /// chiếu vùng thật theo Excel nên họ hồi quy bỏ cặp/quan sát
    /// chữ/logic/rỗng như vùng thường — trước đây da vùng cấu trúc
    /// (`.areas`, sheet nil) bị ép như mảng (chữ → #VALUE!, rỗng
    /// → 0) nên CORREL/SLOPE/LINEST trên `Tbl[[Ten],[Diem]]` sai.
    func isStructuredRefExpr(_ expr: FormulaExpr, depth: Int = 0, vars: [String: Bool] = [:]) -> Bool {
        guard depth < 8 else { return false }
        if case .call = expr, let f = lambdaCallForm(expr) {
            return isStructuredRefExpr(f, depth: depth + 1, vars: vars)
        }
        switch expr {
        case .structuredRef:
            return true
        case .name(let n):
            let key = n.uppercased()
            if let b = vars[key] { return b }
            if structuredRefs.contains(key) { return true }
            if env[key] == nil, let ex = context.definedNameExpr(n) {
                return isStructuredRefExpr(ex, depth: depth + 1, vars: vars)
            }
            return false
        case .qualifiedName(let sh, let n):
            guard let s = context.resolveSheet(sh),
                  let ex = context.definedNameExpr(scopeSheet: s, name: n) else { return false }
            return isStructuredRefExpr(ex, depth: depth + 1, vars: vars)
        case .call(let fname, _) where ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()):
            guard let b = selectedBranch(of: expr) else { return false }
            return isStructuredRefExpr(b, depth: depth + 1, vars: vars)
        case .call(let fname, let fargs) where fname.uppercased() == "LET":
            guard fargs.count >= 3, fargs.count % 2 == 1 else { return false }
            var v = vars
            var i = 0
            while i < fargs.count - 1 {
                guard case .name(let n) = fargs[i] else { return false }
                v[n.uppercased()] = isStructuredRefExpr(fargs[i + 1], depth: depth + 1, vars: v)
                i += 2
            }
            return isStructuredRefExpr(fargs[fargs.count - 1], depth: depth + 1, vars: v)
        case .apply(let callee, let argExprs):
            guard case .lambda(let params, let body, _) = eval(callee),
                  argExprs.count <= params.count else { return false }
            var v = vars
            for (p, a) in zip(params, argExprs) {
                v[p] = isStructuredRefExpr(a, depth: depth + 1, vars: vars)
            }
            return isStructuredRefExpr(body, depth: depth + 1, vars: v)
        default:
            return false
        }
    }

    /// Biểu thức có gốc là giao khoảng trắng của các tham chiếu không
    /// (M7 lát 408): trực tiếp, qua tên định nghĩa có công thức là
    /// giao, qua nhánh IF/IFS/SWITCH/CHOOSE được chọn, qua biến
    /// LET/tham số LAMBDA giữ giao, qua OFFSET/INDEX trên giao.
    /// Giao là tham chiếu vùng thật theo Excel (lát 342) nên họ hồi
    /// quy bỏ cặp/quan sát chữ/logic/rỗng như vùng thường — trước
    /// đây chỉ giao trực tiếp được nhận, giao da vùng chứa cột chữ
    /// qua LET/CHOOSE/IF/LAMBDA bị ép #VALUE! (giá trị `.areas`,
    /// sheet nil) thay vì bỏ cặp như giao trực tiếp và như tham
    /// chiếu cấu trúc qua cùng các đường đó (lát 401).
    func isIntersectRefExpr(_ expr: FormulaExpr, depth: Int = 0, vars: [String: Bool] = [:]) -> Bool {
        guard depth < 8 else { return false }
        if case .call = expr, let f = lambdaCallForm(expr) {
            return isIntersectRefExpr(f, depth: depth + 1, vars: vars)
        }
        switch expr {
        case .spaceIntersect:
            return multiAreaDescriptor(of: expr) != nil
        case .union(let parts):
            return !parts.isEmpty && parts.allSatisfy({
                isIntersectRefExpr($0, depth: depth + 1, vars: vars)
                    || isStructuredRefExpr($0, depth: depth + 1, vars: vars)
            })
        case .name(let n):
            let key = n.uppercased()
            if let b = vars[key] { return b }
            if intersectRefs.contains(key) { return true }
            if env[key] == nil, let ex = context.definedNameExpr(n) {
                return isIntersectRefExpr(ex, depth: depth + 1, vars: vars)
            }
            return false
        case .qualifiedName(let sh, let n):
            guard let s = context.resolveSheet(sh),
                  let ex = context.definedNameExpr(scopeSheet: s, name: n) else { return false }
            return isIntersectRefExpr(ex, depth: depth + 1, vars: vars)
        case .call(let fname, _) where ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname.uppercased()):
            guard let b = selectedBranch(of: expr) else { return false }
            return isIntersectRefExpr(b, depth: depth + 1, vars: vars)
        case .call(let fname, let fargs) where fname.uppercased() == "LET":
            guard fargs.count >= 3, fargs.count % 2 == 1 else { return false }
            var v = vars
            var i = 0
            while i < fargs.count - 1 {
                guard case .name(let n) = fargs[i] else { return false }
                v[n.uppercased()] = isIntersectRefExpr(fargs[i + 1], depth: depth + 1, vars: v)
                i += 2
            }
            return isIntersectRefExpr(fargs[fargs.count - 1], depth: depth + 1, vars: v)
        case .call(let fname, let fargs) where ["OFFSET", "INDEX"].contains(fname.uppercased()):
            guard let base = fargs.first else { return false }
            return isIntersectRefExpr(base, depth: depth + 1, vars: vars)
        case .apply(let callee, let argExprs):
            guard case .lambda(let params, let body, _) = eval(callee),
                  argExprs.count <= params.count else { return false }
            var v = vars
            for (p, a) in zip(params, argExprs) {
                v[p] = isIntersectRefExpr(a, depth: depth + 1, vars: vars)
            }
            return isIntersectRefExpr(body, depth: depth + 1, vars: v)
        default:
            return false
        }
    }

    /// Mo ta tham chieu co cham canh sheet khong (toan cot/hang,
    /// M7 lat 429): single/multi cham hang/cot cuoi; union moi phan
    /// deu cham; spill3D bat ky cua so nao cham.
    func descriptorTouchesSheetEdge(_ d: ReferenceDescriptor) -> Bool {
        switch d {
        case .single(_, let r), .multi(_, let r):
            return r.end.row >= CellReference.maxRow || r.end.column >= CellReference.maxColumn
        case .union(let parts):
            return !parts.isEmpty && parts.allSatisfy { descriptorTouchesSheetEdge($0) }
        case .spill3D(let windows):
            return windows.contains { $0.range.end.row >= CellReference.maxRow || $0.range.end.column >= CellReference.maxColumn }
        }
    }

    func isRegressionRefExpr(_ expr: FormulaExpr) -> Bool {
        // M7 lat 429: tham chieu viet thang (o/vung/3D/ten vung) va
        // nhanh IF/CHOOSE duoc chon la tham chieu nhu vay deu la tham
        // chieu vung — truoc day hop nhat toan cot (W:W,AJ:AJ) khong
        // duoc nhan (phan la vung thuong) nen cap trong bi ep (0,0),
        // CORREL hop nhat ra 0.990476 thay vi 0.952153; IF(TRUE,AZ:AZ,..)
        // chua chu bi ep #VALUE! thay vi bo cap nhu Excel.
        // Thu hep: chi tham chieu cham canh sheet (toan cot/hang) moi
        // doi duong — vung thuong don le da co grid().sheet, hop nhat
        // vung thuong giu nguyen khoa lat 376-389 (khong phai tham
        // chieu hoi quy, o trong dem 0/chu #VALUE!).
        if let d = referenceDescriptor(of: expr), descriptorTouchesSheetEdge(d) { return true }
        if case .call(let fname, let fargs) = expr {
            switch fname.uppercased() {
            case "IF" where fargs.count >= 2:
                if case .scalar(let c) = eval(fargs[0]) {
                    if case .bool(let b) = c { return isRegressionRefExpr(b ? fargs[1] : (fargs.count >= 3 ? fargs[2] : fargs[1])) }
                    if case .number(let n) = c { return isRegressionRefExpr(n != 0 ? fargs[1] : (fargs.count >= 3 ? fargs[2] : fargs[1])) }
                }
            case "CHOOSE" where fargs.count >= 2:
                if case .scalar(let c) = eval(fargs[0]), case .number(let n) = c {
                    let idx = Int(n)
                    if idx >= 1, idx < fargs.count { return isRegressionRefExpr(fargs[idx]) }
                }
            default: break
            }
        }
        // M7 lát 401: tham chiếu cấu trúc của bảng là tham chiếu
        // vùng thật — cặp/quan sát chữ/logic/rỗng bị bỏ như vùng
        // thường (kể cả da vùng `.areas` xếp chồng).
        if isStructuredRefExpr(expr) { return true }
        if isSpillRefExpr(expr) { return true }
        if branchSpillAnchor(of: expr) != nil { return true }
        if case .call(let fname, let fargs) = expr, fname.uppercased() == "OFFSET", fargs.count >= 3 {
            if (try? offsetSpillEndpoint(fargs)) != nil { return true }
            if branchSpillAnchor(of: fargs[0]) != nil { return true }
        }
        // M7 lát 203: nhánh IF/IFS/SWITCH/CHOOSE có nhánh được chọn là
        // OFFSET trên tràn, tên có công thức là nhánh như vậy, và biến
        // LET/LAMBDA giữ cửa sổ — `spillRange` nay theo được cả ba nên
        // cũng là tham chiếu vùng (ô chữ/rỗng bỏ cùng cặp như vùng
        // thường). Lỗi của neo đã lan qua grid()/eval() trước khi tới
        // đây nên `try?` nuốt lỗi ở đây là an toàn, như các kiểm tra trên.
        if (try? spillRange(expr)) != nil { return true }
        // M7 lát 202: INDEX(...,0,...) trên tràn (trực tiếp, qua nhánh
        // IF/IFS/SWITCH/CHOOSE, qua biến LET) trả tham chiếu cả cột/hàng
        // của lưới tràn (rangeEndpoint + indexInRef) nên cũng là vùng;
        // INDEX trên vùng thường cũng vậy (đúng như Excel — INDEX vùng
        // trả tham chiếu). INDEX trên mảng trực tiếp → rangeEndpoint nil
        // nên vẫn đường mảng (chữ → #VALUE!, như lát 201 đã khóa).
        if case .call(let fname, _) = expr, fname.uppercased() == "INDEX",
           (try? rangeEndpoint(expr)) != nil { return true }
        // M7 lát 202: tên định nghĩa có công thức là OFFSET/INDEX/nhánh
        // trên tràn (xem nameIsRegressionRef).
        if case .name = expr, nameIsRegressionRef(expr) { return true }
        if case .qualifiedName = expr, nameIsRegressionRef(expr) { return true }
        // M7 lát 238: cửa sổ qua tên LAMBDA (một sheet lẫn tràn 3D) cũng
        // là tham chiếu vùng — ô chữ/rỗng trong cửa sổ bị bỏ cùng cặp như
        // vùng thường (như `grid()` đã nhận từ lát 236 qua cùng kiểm tra
        // `spillWindow`/`threeDSpillWindows`); trước đây ô rỗng bị ép
        // thành 0 nên SLOPE/COVAR/... tính sai (cặp (0,0) lọt vào).
        if spillWindow(of: expr) != nil || threeDSpillWindows(of: expr) != nil { return true }
        // M7 lát 342: giao nhau bằng khoảng trắng của các tham chiếu (kể cả
        // giao tràn 3D) cũng là tham chiếu theo Excel nên họ hồi quy cặp
        // (SLOPE/INTERCEPT/RSQ/CORREL/STEYX/COVAR/FORECAST qua
        // pairedNumbers) và hồi quy (TREND/GROWTH/LINEST qua
        // regressionData) nhận — như grid() đã nhận giao từ lát 334 qua
        // multiAreaDescriptor; trước đây ô rỗng trong lưới giao bị ép
        // thành 0 nên SLOPE/... tính sai (cặp (0,0) lọt vào) và lưới
        // giao 2D bị từ chối #VALUE! thay vì dẹt theo hàng thành một
        // cột như cửa sổ tràn (lát 238). Hợp nhất "(A,B)" của các tham
        // chiếu cũng vậy.
        // M7 lát 408: giao qua tên/nhánh IF/IFS/SWITCH/CHOOSE/biến
        // LET/tham số LAMBDA/OFFSET/INDEX cũng là tham chiếu (xem
        // isIntersectRefExpr) — giao da vùng chứa cột chữ qua các
        // đường đó trước đây bị ép #VALUE! thay vì bỏ cặp.
        if isIntersectRefExpr(expr) { return true }
        if case .union(let parts) = expr, !parts.isEmpty,
           parts.allSatisfy({ isRegressionRefExpr($0) }) { return true }
        return false
    }

    /// Tên định nghĩa có phải đối số hồi quy dạng vùng không (M7 lát 202):
    /// công thức tên là OFFSET trên tràn (`spillRange` của tên, lát 123 —
    /// kể cả OFFSET trên nhánh IF, nhờ `spillRange` theo nhánh, lát 202),
    /// tên là tràn trực tiếp (`=D1#`, lát 115), INDEX trên tràn
    /// (`rangeEndpoint` của công thức tên), hay nhánh IF/IFS/SWITCH/
    /// CHOOSE chọn tràn (`branchSpillAnchor` của công thức tên, lát 200).
    /// Theo chuỗi bí danh qua `nameSpillCallFormula` (tối đa 8 lớp); tên
    /// không phải công thức gọi hàm → false. Chỉ dùng ở isRegressionRefExpr.
    private func nameIsRegressionRef(_ expr: FormulaExpr) -> Bool {
        if (try? spillRange(expr)) != nil { return true }
        let nf: FormulaExpr?
        switch expr {
        case .name(let n):
            nf = nameSpillCallFormula(n)
        case .qualifiedName(let sh, let n):
            nf = context.resolveSheet(sh).flatMap { nameSpillCallFormula(n, scopeSheet: $0) }
        default:
            return false
        }
        guard let formula = nf else { return false }
        if case .call(let fname, _) = formula, fname.uppercased() == "INDEX",
           (try? rangeEndpoint(formula)) != nil { return true }
        if branchSpillAnchor(of: formula) != nil { return true }
        return false
    }

    /// Cửa sổ tràn 3D của một biểu thức gán cho biến LET / tham số LAMBDA
    /// (M7 lát 155) — vùng đã dịch/chọn trên từng sheet của OFFSET/INDEX
    /// trên tràn 3D (trực tiếp, qua tên có công thức OFFSET/INDEX, hoặc
    /// qua biến đã giữ cửa sổ). Chỉ gọi SAU khi giá trị đã tính xong
    /// không lỗi (letCall / applyLambdaValue) nên lỗi trong OFFSET/INDEX
    /// không lan ở đây — đường thường đã trả lỗi đúng hợp đồng khi tính
    /// giá trị. Chỉ OFFSET/INDEX ở đầu (sau khi theo tên): tràn trực tiếp
    /// và IF/IFS/SWITCH/CHOOSE/INDIRECT vẫn đi đường neo `spillAnchors3D`
    /// (lát 150/153).
    /// M7 lát 156: IF/IFS/SWITCH/CHOOSE mà nhánh được chọn là OFFSET/
    /// INDEX trên tràn 3D cũng giữ cửa sổ — chọn nhánh như
    /// `threeDSpillAnchors` (lát 153) rồi đệ quy vào cửa sổ của nhánh
    /// đó (kể cả qua tên có công thức là IF/IFS/SWITCH/CHOOSE trên
    /// OFFSET/INDEX); chỉ nhánh được chọn mới đánh giá nên lỗi nhánh
    /// kia không lan.
    func threeDSpillWindows(of expr: FormulaExpr, depth: Int = 0) -> [(sheet: String, range: CellRange)]? {
        // M7 lát 228: lời gọi LAMBDA qua tên giữ lambda (`Lam(...)` →
        // `.call`) — chuẩn hoá về `.apply` để nhánh `.apply` dưới theo
        // được cửa sổ của thân đã ràng buộc tham số (như `spillWindow`
        // / `lambdaEndpoint` từ lát 227).
        if case .call = expr, let f = lambdaCallForm(expr) {
            return threeDSpillWindows(of: f, depth: depth + 1)
        }
        switch expr {
        // M7 lát 220: TRIMRANGE trên tràn/cửa sổ tràn 3D cũng là cửa sổ
        // theo từng sheet — `LET(vung,TRIMRANGE(S1:S3!A1#),vung)`,
        // `LAMBDA(vung,vung)(TRIMRANGE(...))` hay tên có công thức
        // TRIMRANGE giữ cửa sổ đã cắt; `threeDSpillRangeEndpoint` (lát
        // 219) đã cắt rìa trống rồi ánh xạ lại thành cửa sổ theo từng
        // sheet nên dùng chung đường OFFSET/INDEX ở đây. TRIMRANGE trên
        // vùng thường / mảng / tràn một sheet → đầu mút nil để
        // `spillWindow` xử lý như cũ; lỗi của TRIMRANGE trong (neo bị
        // chặn → #SPILL!, vùng toàn trống → #REF!) lan nguyên vẹn qua
        // `eval` của giá trị gán ở nơi gọi.
        case .call(let fname, _) where fname.uppercased() == "OFFSET" || fname.uppercased() == "INDEX" || fname.uppercased() == "TRIMRANGE":
            guard let ep = try? threeDSpillRangeEndpoint(expr) else { return nil }
            return zip(ep.sheets, ep.perSheet).map { ($0, $1.range) }
        case .call(let fname, let fargs) where fname.uppercased() == "IF" && depth < 8:
            guard (2...3).contains(fargs.count) else { return nil }
            let cond = eval(fargs[0])
            if isMultiValue(cond) { return nil }
            let c = scalar(cond)
            if case .error = c { return nil }
            guard let b = bool(c) else { return nil }
            guard let branch = b ? fargs[1] : (fargs.count == 3 ? fargs[2] : nil) else { return nil }
            return threeDSpillWindows(of: branch, depth: depth + 1)
        case .call(let fname, let fargs) where fname.uppercased() == "IFS" && depth < 8:
            guard fargs.count >= 2, fargs.count % 2 == 0 else { return nil }
            var i = 0
            while i < fargs.count {
                let cond = eval(fargs[i])
                if isMultiValue(cond) { return nil }
                let c = scalar(cond)
                if case .error = c { return nil }
                guard let b = bool(c) else { return nil }
                if b { return threeDSpillWindows(of: fargs[i + 1], depth: depth + 1) }
                i += 2
            }
            return nil
        case .call(let fname, let fargs) where fname.uppercased() == "SWITCH" && depth < 8:
            guard fargs.count >= 3 else { return nil }
            let keyRaw = eval(fargs[0])
            if isMultiValue(keyRaw) { return nil }
            let key = scalar(keyRaw)
            if case .error = key { return nil }
            var i = 1
            while i + 1 < fargs.count {
                let candRaw = eval(fargs[i])
                if isMultiValue(candRaw) { return nil }
                let cand = scalar(candRaw)
                if case .error = cand { return nil }
                if FormulaEvaluator.compare(key, cand) == 0, FormulaEvaluator.sameKind(key, cand) {
                    return threeDSpillWindows(of: fargs[i + 1], depth: depth + 1)
                }
                i += 2
            }
            if i < fargs.count { return threeDSpillWindows(of: fargs[i], depth: depth + 1) }
            return nil
        case .call(let fname, let fargs) where fname.uppercased() == "CHOOSE" && depth < 8:
            guard fargs.count >= 2 else { return nil }
            guard let i = try? nm(fargs[0]).rounded(.towardZero), i >= 1, Int(i) < fargs.count else { return nil }
            return threeDSpillWindows(of: fargs[Int(i)], depth: depth + 1)
        case .call(let fname, let fargs) where fname.uppercased() == "LET" && depth < 8:
            // M7 lát 215: LET mà biến giữ cửa sổ OFFSET/INDEX trên tràn
            // 3D — `LET(vung,LET(inner,OFFSET(S1:S3!A1#,1,0),inner),vung)`
            // hay `LET(vung,LAMBDA(w,w)(OFFSET(...)),vung)` giữ chính vùng
            // đã dịch của biến nên `letCall`/`letEndpoint` ghi được cửa sổ
            // qua hàm này. Cửa sổ của LET là cửa sổ của thân trong môi
            // trường đã gán: gán các biến như `letCall` (ghi neo/cửa sổ
            // song song với giá trị gán — cửa sổ 3D, cửa sổ một sheet, neo
            // một sheet, neo 3D, mã lỗi cửa sổ 3D — một biến chỉ giữ một
            // trong năm, còn lại xóa), rồi theo cửa sổ của thân trong bộ
            // đánh giá con. Giá trị gán là LET lồng nhau / lời gọi LAMBDA
            // trả cửa sổ thì theo qua đệ quy (chính hàm này nay theo
            // LET/.apply); giá trị gán lỗi → nil để đường thường trả lỗi
            // đúng hợp đồng; số đối số sai / tên gán không phải `.name`
            // → nil; thân không phải cửa sổ → nil. Đệ quy LET/LAMBDA
            // lồng nhau chặn bởi `depth < 8` như các chuỗi khác.
            guard fargs.count >= 3, fargs.count % 2 == 1 else { return nil }
            var sub = self
            var i = 0
            while i < fargs.count - 1 {
                guard case .name(let n) = fargs[i] else { return nil }
                let v = sub.eval(fargs[i + 1])
                if case .scalar(let cv) = v, case .error = cv { return nil }
                let key = n.uppercased()
                if let w = sub.threeDSpillWindows(of: fargs[i + 1]) {
                    sub.spillWindows3D[key] = w
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let w = sub.spillWindow(of: fargs[i + 1], depth: depth + 1) {
                    sub.spillWindows[key] = w
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let a = sub.branchSpillAnchor(of: fargs[i + 1], depth: depth + 1) {
                    sub.spillAnchors[key] = a
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let a3 = sub.threeDSpillAnchor(of: fargs[i + 1]) {
                    sub.spillAnchors3D[key] = a3
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let e = sub.threeDSpillWindowError(of: fargs[i + 1]) {
                    sub.spillWindowErrors3D[key] = e
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                } else {
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                }
                sub.env[key] = v
                i += 2
            }
            return sub.threeDSpillWindows(of: fargs[fargs.count - 1], depth: depth + 1)
        case .apply(let callee, let argExprs) where depth < 8:
            // M7 lát 215: lời gọi LAMBDA trả cửa sổ OFFSET/INDEX trên tràn
            // 3D — `LAMBDA(w,w)(OFFSET(S1:S3!A1#,1,0))` hay
            // `LAMBDA(w,OFFSET(w,1,0))(S1:S3!A1#)` trả chính vùng đã dịch
            // của tham số/thân nên `letCall`/`applyLambdaValue` ghi được
            // cửa sổ qua hàm này khi LET gán bằng lời gọi hay LAMBDA nhận
            // lời gọi làm đối số. Cửa sổ của lời gọi là cửa sổ của thân
            // trong môi trường đã ràng buộc tham số: tính callee thành giá
            // trị lambda rồi ràng buộc như `lambdaEndpoint` (giá trị đã
            // tính vào `env` của bộ đánh giá con + neo/cửa sổ song song),
            // rồi theo cửa sổ của thân. Callee không phải lambda / thừa
            // đối số / đối số lỗi → nil để đường thường trả lỗi đúng hợp
            // đồng; thân không phải cửa sổ → nil.
            guard case .lambda(let params, let body, let captured) = eval(callee) else { return nil }
            guard argExprs.count <= params.count else { return nil }
            var values: [EvalValue] = []
            values.reserveCapacity(argExprs.count)
            for a in argExprs {
                let v = eval(a)
                if case .scalar(let cv) = v, case .error = cv { return nil }
                values.append(v)
            }
            let anchors = argExprs.map { branchSpillAnchor(of: $0, depth: depth + 1) }
            let anchors3D = argExprs.map { threeDSpillAnchor(of: $0) }
            let windows3D = argExprs.map { threeDSpillWindows(of: $0) }
            let windows = argExprs.map { spillWindow(of: $0) }
            let windowErrors3D = argExprs.map { threeDSpillWindowError(of: $0) }
            var sub = self
            sub.lambdaDepth += 1
            sub.env = captured
            sub.lambdaParamNames.formUnion(params)
            let padded = values + Array(repeating: EvalValue.omitted, count: params.count - values.count)
            for (p, v) in zip(params, padded) { sub.env[p] = v }
            let paddedAnchors = anchors + Array(repeating: (sheet: String, anchor: CellReference)?.none, count: params.count - values.count)
            for (p, a) in zip(params, paddedAnchors) {
                if let a = a { sub.spillAnchors[p] = a } else { sub.spillAnchors.removeValue(forKey: p) }
            }
            sub.spillAnchors = sub.spillAnchors.filter { sub.env[$0.key] != nil }
            let paddedAnchors3D = anchors3D + Array(repeating: [(sheet: String, ref: CellReference)]?.none, count: params.count - values.count)
            for (p, a) in zip(params, paddedAnchors3D) {
                if let a = a { sub.spillAnchors3D[p] = a } else { sub.spillAnchors3D.removeValue(forKey: p) }
            }
            sub.spillAnchors3D = sub.spillAnchors3D.filter { sub.env[$0.key] != nil }
            let paddedWindows3D = windows3D + Array(repeating: [(sheet: String, range: CellRange)]?.none, count: params.count - values.count)
            for (p, w) in zip(params, paddedWindows3D) {
                if let w = w { sub.spillWindows3D[p] = w } else { sub.spillWindows3D.removeValue(forKey: p) }
            }
            sub.spillWindows3D = sub.spillWindows3D.filter { sub.env[$0.key] != nil }
            let paddedWindows = windows + Array(repeating: (sheet: String, range: CellRange)?.none, count: params.count - values.count)
            for (p, w) in zip(params, paddedWindows) {
                if let w = w { sub.spillWindows[p] = w } else { sub.spillWindows.removeValue(forKey: p) }
            }
            sub.spillWindows = sub.spillWindows.filter { sub.env[$0.key] != nil }
            let paddedWindowErrors3D = windowErrors3D + Array(repeating: String?.none, count: params.count - values.count)
            for (p, e) in zip(params, paddedWindowErrors3D) {
                if let e = e { sub.spillWindowErrors3D[p] = e } else { sub.spillWindowErrors3D.removeValue(forKey: p) }
            }
            sub.spillWindowErrors3D = sub.spillWindowErrors3D.filter { sub.env[$0.key] != nil }
            return sub.threeDSpillWindows(of: body, depth: depth + 1)
        case .name(let n):
            let key = n.uppercased()
            // Biến che tên định nghĩa cùng tên (lát 17): biến giữ cửa sổ
            // thì lấy cửa sổ của biến, không theo công thức của tên.
            if env[key] != nil { return spillWindows3D[key] }
            // M7 lát 215: tên có công thức là LET hay lời gọi LAMBDA trả
            // cửa sổ OFFSET/INDEX trên tràn 3D — theo công thức tên như
            // LET/gọi trực tiếp (đệ quy vào chính hàm này, chặn bởi
            // `depth < 8` như các chuỗi tên khác); tên IF/INDEX đã theo
            // từ trước.
            guard depth < 8, let nf = nameSpillCallFormula(n) else { return nil }
            if case .call(let fn2, _) = nf, ["OFFSET", "INDEX", "IF", "IFS", "SWITCH", "CHOOSE", "LET"].contains(fn2.uppercased()) {
                return threeDSpillWindows(of: nf, depth: depth + 1)
            }
            if case .apply = nf {
                return threeDSpillWindows(of: nf, depth: depth + 1)
            }
            // M7 lát 277: tên có công thức là lời gọi LAMBDA qua tên giữ
            // lambda trả cửa sổ 3D (Win3D = LamRow(S1:S3!A1#)) — chuẩn hoá
            // về `.apply` như đầu hàm rồi theo cửa sổ của thân.
            if let f = lambdaCallForm(nf) {
                return threeDSpillWindows(of: f, depth: depth + 1)
            }
            return nil
        case .qualifiedName(let sh, let n):
            guard depth < 8, let scope = context.resolveSheet(sh) else { return nil }
            // M7 lát 215: tên có định rõ sheet mà công thức là LET hay
            // lời gọi LAMBDA trả cửa sổ — như nhánh `.name` trên.
            // M7 lát 277: thêm lời gọi LAMBDA qua tên như nhánh `.name`.
            guard let nf = nameSpillCallFormula(n, scopeSheet: scope) else { return nil }
            if case .call(let fn2, _) = nf, ["OFFSET", "INDEX", "IF", "IFS", "SWITCH", "CHOOSE", "LET"].contains(fn2.uppercased()) {
                return threeDSpillWindows(of: nf, depth: depth + 1)
            }
            if case .apply = nf {
                return threeDSpillWindows(of: nf, depth: depth + 1)
            }
            if let f = lambdaCallForm(nf) {
                return threeDSpillWindows(of: f, depth: depth + 1)
            }
            return nil
        default:
            return nil
        }
    }

    /// Cửa sổ tràn 3D của một biểu thức, theo từng sheet (M7 lát 319) —
    /// dùng cho giao nhau bằng khoảng trắng: tràn 3D là một tham chiếu
    /// vùng với một cửa sổ riêng trên mỗi sheet (kích thước tràn có thể
    /// khác nhau từng sheet) nên không vừa `.multi` (một hộp chung).
    /// (1) Cửa sổ OFFSET/INDEX/TRIMRANGE/nhánh/LET/LAMBDA trên tràn 3D
    /// đã có sẵn qua `threeDSpillWindows` — dùng thẳng. (2) Tràn 3D
    /// trực tiếp / qua tên / INDIRECT / CHOOSE / nhánh chọn tràn / biến
    /// LET giữ tràn: neo từng sheet qua `threeDSpillAnchors`, rồi tính
    /// lưới tràn của từng neo để lấy kích thước cửa sổ (neo = ô neo,
    /// cửa sổ = neo + (số hàng, số cột) của lưới). Neo không tràn / bị
    /// chặn / lỗi neo → nil để đường eval lan lỗi đúng hợp đồng
    /// (#VALUE!/#SPILL!...) — như `spillRange` ở lát 315. Chỉ gọi khi
    /// giá trị đã tính xong (đường nhanh gọi trước eval nên neo lỗi
    /// cũng trả nil ở đây rồi đường eval lan lỗi sau).
    func threeDSpillWindowList(of expr: FormulaExpr, depth: Int = 0) -> [(sheet: String, range: CellRange)]? {
        if let w = threeDSpillWindows(of: expr, depth: depth) { return w }
        guard let anchors = threeDSpillAnchors(of: expr, depth: depth) else { return nil }
        var out: [(sheet: String, range: CellRange)] = []
        for an in anchors {
            let v = eval(.spill(.cell(sheet: an.sheet, ref: an.ref)))
            if case .scalar(let cv) = v, case .error = cv { return nil }
            guard case .array(let rows) = v, !rows.isEmpty else { return nil }
            let range = CellRange(an.ref, CellReference(
                column: an.ref.column + (rows.first?.count ?? 1) - 1,
                row: an.ref.row + rows.count - 1))
            out.append((an.sheet, range))
        }
        return out
    }

    /// Mã lỗi đầu mút của cửa sổ tràn 3D (M7 lát 163) — song song với
    /// `threeDSpillWindows`, chỉ khác ở nhánh OFFSET/INDEX: đầu mút ném
    /// lỗi thì trả mã lỗi đó thay vì nil. Vd. `INDEX(S1:S3!A1#,3,1)` vượt
    /// lưới S2/S3 (2 hàng) nên `threeDSpillRangeEndpoint` ném #REF!,
    /// trong khi giá trị vô hướng của INDEX trên lưới xếp chồng (= 3)
    /// vẫn tính được nên gán biến LET/LAMBDA không lỗi mà chỉ mất cửa
    /// sổ — biến khi đó chỉ giữ vô hướng và `vung:vung` cho #VALUE! thay
    /// vì #REF! như tên trực tiếp. Trả nil khi biểu thức không phải cửa
    /// sổ OFFSET/INDEX trên tràn 3D, hoặc đầu mút không lỗi (kể cả khi
    /// `threeDSpillRangeEndpoint` trả nil — không phải đầu mút tràn 3D
    /// thì đường thường xử lý). Chỉ gọi SAU khi giá trị đã tính xong
    /// không lỗi (letCall / applyLambdaValue) như `threeDSpillWindows`.
    /// Nhánh IF/IFS/SWITCH/CHOOSE chỉ đánh giá nhánh được chọn (như
    /// `threeDSpillWindows`); biến che tên thì kế thừa lỗi đã ghi của
    /// biến đó (LET lồng nhau).
    func threeDSpillWindowError(of expr: FormulaExpr, depth: Int = 0) -> String? {
        // M7 lát 228: lời gọi LAMBDA qua tên giữ lambda (`Lam(...)` →
        // `.call`) — chuẩn hoá về `.apply` để nhánh `.apply` dưới theo
        // được mã lỗi đầu mút của thân đã ràng buộc tham số (như
        // `spillWindow` / `lambdaEndpoint` từ lát 227).
        if case .call = expr, let f = lambdaCallForm(expr) {
            return threeDSpillWindowError(of: f, depth: depth + 1)
        }
        switch expr {
        case .call(let fname, _) where fname.uppercased() == "OFFSET" || fname.uppercased() == "INDEX":
            do {
                _ = try threeDSpillRangeEndpoint(expr)
                return nil
            } catch let a as Abort {
                if case .error(let code) = a.value { return code }
                return nil
            } catch {
                return nil
            }
        case .call(let fname, let fargs) where fname.uppercased() == "IF" && depth < 8:
            guard (2...3).contains(fargs.count) else { return nil }
            let cond = eval(fargs[0])
            if isMultiValue(cond) { return nil }
            let c = scalar(cond)
            if case .error = c { return nil }
            guard let b = bool(c) else { return nil }
            guard let branch = b ? fargs[1] : (fargs.count == 3 ? fargs[2] : nil) else { return nil }
            return threeDSpillWindowError(of: branch, depth: depth + 1)
        case .call(let fname, let fargs) where fname.uppercased() == "IFS" && depth < 8:
            guard fargs.count >= 2, fargs.count % 2 == 0 else { return nil }
            var i = 0
            while i < fargs.count {
                let cond = eval(fargs[i])
                if isMultiValue(cond) { return nil }
                let c = scalar(cond)
                if case .error = c { return nil }
                guard let b = bool(c) else { return nil }
                if b { return threeDSpillWindowError(of: fargs[i + 1], depth: depth + 1) }
                i += 2
            }
            return nil
        case .call(let fname, let fargs) where fname.uppercased() == "SWITCH" && depth < 8:
            guard fargs.count >= 3 else { return nil }
            let keyRaw = eval(fargs[0])
            if isMultiValue(keyRaw) { return nil }
            let key = scalar(keyRaw)
            if case .error = key { return nil }
            var i = 1
            while i + 1 < fargs.count {
                let candRaw = eval(fargs[i])
                if isMultiValue(candRaw) { return nil }
                let cand = scalar(candRaw)
                if case .error = cand { return nil }
                if FormulaEvaluator.compare(key, cand) == 0, FormulaEvaluator.sameKind(key, cand) {
                    return threeDSpillWindowError(of: fargs[i + 1], depth: depth + 1)
                }
                i += 2
            }
            if i < fargs.count { return threeDSpillWindowError(of: fargs[i], depth: depth + 1) }
            return nil
        case .call(let fname, let fargs) where fname.uppercased() == "CHOOSE" && depth < 8:
            guard fargs.count >= 2 else { return nil }
            guard let i = try? nm(fargs[0]).rounded(.towardZero), i >= 1, Int(i) < fargs.count else { return nil }
            return threeDSpillWindowError(of: fargs[Int(i)], depth: depth + 1)
        case .call(let fname, let fargs) where fname.uppercased() == "LET" && depth < 8:
            // M7 lát 215: LET mà biến giữ lỗi đầu mút của cửa sổ
            // OFFSET/INDEX trên tràn 3D — `LET(vung,LET(inner,
            // INDEX(S1:S3!A1#,3,1),inner),...)` hay `LET(vung,
            // LAMBDA(w,INDEX(w,3,1))(S1:S3!A1#),...)` giữ mã lỗi đã ghi
            // của biến nên `letCall`/`letEndpoint` ghi được lỗi qua hàm
            // này để `:` trả #REF! thay vì #VALUE!. Lỗi của LET là lỗi
            // của thân trong môi trường đã gán: gán các biến như
            // `letCall` (ghi neo/cửa sổ song song với giá trị gán — một
            // biến chỉ giữ một trong năm, còn lại xóa), rồi theo lỗi của
            // thân trong bộ đánh giá con. Giá trị gán là LET lồng nhau /
            // lời gọi LAMBDA có đầu mút lỗi thì theo qua đệ quy (chính
            // hàm này nay theo LET/.apply); giá trị gán lỗi → nil để
            // đường thường trả lỗi đúng hợp đồng.
            guard fargs.count >= 3, fargs.count % 2 == 1 else { return nil }
            var sub = self
            var i = 0
            while i < fargs.count - 1 {
                guard case .name(let n) = fargs[i] else { return nil }
                let v = sub.eval(fargs[i + 1])
                if case .scalar(let cv) = v, case .error = cv { return nil }
                let key = n.uppercased()
                if let w = sub.threeDSpillWindows(of: fargs[i + 1]) {
                    sub.spillWindows3D[key] = w
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let w = sub.spillWindow(of: fargs[i + 1], depth: depth + 1) {
                    sub.spillWindows[key] = w
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let a = sub.branchSpillAnchor(of: fargs[i + 1], depth: depth + 1) {
                    sub.spillAnchors[key] = a
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let a3 = sub.threeDSpillAnchor(of: fargs[i + 1]) {
                    sub.spillAnchors3D[key] = a3
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let e = sub.threeDSpillWindowError(of: fargs[i + 1]) {
                    sub.spillWindowErrors3D[key] = e
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                } else {
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                }
                sub.env[key] = v
                i += 2
            }
            return sub.threeDSpillWindowError(of: fargs[fargs.count - 1], depth: depth + 1)
        case .apply(let callee, let argExprs) where depth < 8:
            // M7 lát 215: lời gọi LAMBDA có đầu mút là cửa sổ OFFSET/
            // INDEX lỗi trên tràn 3D — `LAMBDA(w,INDEX(w,3,1))
            // (S1:S3!A1#)` giữ mã lỗi của thân nên `letCall`/
            // `applyLambdaValue` ghi được lỗi qua hàm này khi LET gán
            // bằng lời gọi hay LAMBDA nhận lời gọi làm đối số. Lỗi của
            // lời gọi là lỗi của thân trong môi trường đã ràng buộc tham
            // số: tính callee thành giá trị lambda rồi ràng buộc như
            // `lambdaEndpoint` (giá trị đã tính vào `env` của bộ đánh giá
            // con + neo/cửa sổ song song), rồi theo lỗi của thân.
            // Callee không phải lambda / thừa đối số / đối số lỗi → nil
            // để đường thường trả lỗi đúng hợp đồng.
            guard case .lambda(let params, let body, let captured) = eval(callee) else { return nil }
            guard argExprs.count <= params.count else { return nil }
            var values: [EvalValue] = []
            values.reserveCapacity(argExprs.count)
            for a in argExprs {
                let v = eval(a)
                if case .scalar(let cv) = v, case .error = cv { return nil }
                values.append(v)
            }
            let anchors = argExprs.map { branchSpillAnchor(of: $0, depth: depth + 1) }
            let anchors3D = argExprs.map { threeDSpillAnchor(of: $0) }
            let windows3D = argExprs.map { threeDSpillWindows(of: $0) }
            let windows = argExprs.map { spillWindow(of: $0) }
            let windowErrors3D = argExprs.map { threeDSpillWindowError(of: $0) }
            var sub = self
            sub.lambdaDepth += 1
            sub.env = captured
            sub.lambdaParamNames.formUnion(params)
            let padded = values + Array(repeating: EvalValue.omitted, count: params.count - values.count)
            for (p, v) in zip(params, padded) { sub.env[p] = v }
            let paddedAnchors = anchors + Array(repeating: (sheet: String, anchor: CellReference)?.none, count: params.count - values.count)
            for (p, a) in zip(params, paddedAnchors) {
                if let a = a { sub.spillAnchors[p] = a } else { sub.spillAnchors.removeValue(forKey: p) }
            }
            sub.spillAnchors = sub.spillAnchors.filter { sub.env[$0.key] != nil }
            let paddedAnchors3D = anchors3D + Array(repeating: [(sheet: String, ref: CellReference)]?.none, count: params.count - values.count)
            for (p, a) in zip(params, paddedAnchors3D) {
                if let a = a { sub.spillAnchors3D[p] = a } else { sub.spillAnchors3D.removeValue(forKey: p) }
            }
            sub.spillAnchors3D = sub.spillAnchors3D.filter { sub.env[$0.key] != nil }
            let paddedWindows3D = windows3D + Array(repeating: [(sheet: String, range: CellRange)]?.none, count: params.count - values.count)
            for (p, w) in zip(params, paddedWindows3D) {
                if let w = w { sub.spillWindows3D[p] = w } else { sub.spillWindows3D.removeValue(forKey: p) }
            }
            sub.spillWindows3D = sub.spillWindows3D.filter { sub.env[$0.key] != nil }
            let paddedWindows = windows + Array(repeating: (sheet: String, range: CellRange)?.none, count: params.count - values.count)
            for (p, w) in zip(params, paddedWindows) {
                if let w = w { sub.spillWindows[p] = w } else { sub.spillWindows.removeValue(forKey: p) }
            }
            sub.spillWindows = sub.spillWindows.filter { sub.env[$0.key] != nil }
            let paddedWindowErrors3D = windowErrors3D + Array(repeating: String?.none, count: params.count - values.count)
            for (p, e) in zip(params, paddedWindowErrors3D) {
                if let e = e { sub.spillWindowErrors3D[p] = e } else { sub.spillWindowErrors3D.removeValue(forKey: p) }
            }
            sub.spillWindowErrors3D = sub.spillWindowErrors3D.filter { sub.env[$0.key] != nil }
            return sub.threeDSpillWindowError(of: body, depth: depth + 1)
        case .name(let n):
            let key = n.uppercased()
            // Biến che tên định nghĩa cùng tên (lát 17): biến giữ lỗi đầu
            // mút thì kế thừa lỗi đó, không theo công thức của tên.
            if env[key] != nil { return spillWindowErrors3D[key] }
            // M7 lát 215: tên có công thức là LET hay lời gọi LAMBDA có
            // đầu mút lỗi trên tràn 3D — theo công thức tên như LET/gọi
            // trực tiếp (đệ quy vào chính hàm này, chặn bởi `depth < 8`
            // như các chuỗi tên khác).
            guard depth < 8, let nf = nameSpillCallFormula(n) else { return nil }
            if case .call(let fn2, _) = nf, ["OFFSET", "INDEX", "IF", "IFS", "SWITCH", "CHOOSE", "LET"].contains(fn2.uppercased()) {
                return threeDSpillWindowError(of: nf, depth: depth + 1)
            }
            if case .apply = nf {
                return threeDSpillWindowError(of: nf, depth: depth + 1)
            }
            return nil
        case .qualifiedName(let sh, let n):
            guard depth < 8, let scope = context.resolveSheet(sh) else { return nil }
            // M7 lát 215: tên có định rõ sheet mà công thức là LET hay
            // lời gọi LAMBDA có đầu mút lỗi — như nhánh `.name` trên.
            guard let nf = nameSpillCallFormula(n, scopeSheet: scope) else { return nil }
            if case .call(let fn2, _) = nf, ["OFFSET", "INDEX", "IF", "IFS", "SWITCH", "CHOOSE", "LET"].contains(fn2.uppercased()) {
                return threeDSpillWindowError(of: nf, depth: depth + 1)
            }
            if case .apply = nf {
                return threeDSpillWindowError(of: nf, depth: depth + 1)
            }
            return nil
        default:
            return nil
        }
    }

    /// Tham chiếu tràn 3D dưới dạng biểu thức (M7 lát 138): `S1:S3!A1#`
    /// (parser giữ `.rangeOp(.cell(S1), .spill(S3!A1))`, lát 134) hoặc
    /// `'S1:S3'!A1#` (`.spill(.range3D(...))`, dạng nháy Excel tự sinh).
    /// Trả (sheets theo thứ tự workbook, ô neo) để OFFSET dịch neo trên
    /// từng sheet; nil khi không phải tràn 3D — kể cả đảo thứ tự sheet
    /// (đường thường cho #REF! qua `threeDSpillValue`).
    /// M7 lát 140: theo INDIRECT/CHOOSE/tên giữ tràn 3D tới biểu thức tràn
    /// 3D (như `spillRange` làm với tràn một sheet, lát 116/118/123):
    /// `INDIRECT("S1:S3!A1#")`, `CHOOSE(1,S1:S3!A1#)`, tên workbook
    /// `Sp3D = S1:S3!A1#` — đệ quy tối đa 8 lớp như các chuỗi tên khác;
    /// chuỗi không phải tràn 3D → nil để đường thường cho INDIRECT/CHOOSE
    /// tự trả lỗi đúng hợp đồng (#REF!/#VALUE!...).
    /// M7 lát 150: biến LET/LAMBDA ràng buộc tràn 3D (`spillAnchors3D`)
    /// cũng trả (sheets, ô neo) — chỉ khi mọi sheet cùng một ô neo (như
    /// tên neo ở lát 139). M7 lát 151: neo khác ô trên từng sheet nay
    /// OFFSET và đầu mút `:` đều gộp được qua `threeDSpillAnchors`;
    /// `threeDSpillRef` giữ hợp đồng một neo cho các đường khác dùng nó.
    private func threeDSpillRef(_ expr: FormulaExpr, depth: Int = 0) throws -> (sheets: [String], anchor: CellReference)? {
        switch expr {
        case .name(let n):
            let key = n.uppercased()
            if env[key] != nil {
                guard let anchors = spillAnchors3D[key],
                      let first = anchors.first?.ref,
                      anchors.allSatisfy({ $0.ref == first }) else { return nil }
                return (anchors.map { $0.sheet }, first)
            }
            guard depth < 8, let ex = context.definedNameExpr(n) else { return nil }
            return try threeDSpillRef(ex, depth: depth + 1)
        case .qualifiedName(let sh, let n):
            guard depth < 8, let scope = context.resolveSheet(sh),
                  let ex = context.definedNameExpr(scopeSheet: scope, name: n) else { return nil }
            return try threeDSpillRef(ex, depth: depth + 1)
        case .call(let fname, let fargs) where fname.uppercased() == "INDIRECT" && depth < 8:
            guard fargs.count >= 1, fargs.count <= 2 else { return nil }
            let refText = try tx(fargs[0])
            if fargs.count > 1, try !bl(fargs[1]) { return nil }
            let parsed: FormulaExpr
            do { parsed = try FormulaParser.parse(refText) } catch { return nil }
            return try threeDSpillRef(parsed, depth: depth + 1)
        case .call(let fname, let fargs) where fname.uppercased() == "CHOOSE" && depth < 8:
            guard fargs.count >= 2 else { return nil }
            let i = try nm(fargs[0]).rounded(.towardZero)
            guard i >= 1, Int(i) < fargs.count else { return nil }
            return try threeDSpillRef(fargs[Int(i)], depth: depth + 1)
        case .rangeOp(let a, let b):
            guard let firstName = threeDFirstSheetName(a),
                  case .spill(let inner) = b else { return nil }
            // M7 lát 139: tên làm neo tràn 3D `S1:S3!Tong#` — nhánh này
            // chỉ nhận khi mọi sheet cùng một ô neo (hợp đồng một neo
            // của `threeDSpillRef`); M7 lát 151: OFFSET và đầu mút `:`
            // nay dùng `threeDSpillAnchors` nên nhận cả neo khác ô.
            if case .qualifiedName(let bSheet, let name) = inner,
               let first = context.resolveSheet(firstName),
               let last = context.resolveSheet(bSheet),
               let sheets = threeDSheets(first: first, last: last) {
                var anchor: CellReference?
                for sh in sheets {
                    guard let an = threeDSpillNameAnchor(sheet: sh, name: name) else { return nil }
                    if let prev = anchor, prev != an.ref { return nil }
                    anchor = an.ref
                }
                guard let anchor else { return nil }
                return (sheets, anchor)
            }
            guard case .cell(let bSheet, let bRef) = inner,
                  let bSheetName = bSheet,
                  let first = context.resolveSheet(firstName),
                  let last = context.resolveSheet(bSheetName),
                  let sheets = threeDSheets(first: first, last: last) else { return nil }
            return (sheets, bRef)
        case .spill(let inner):
            guard case .range3D(let first, let last, let r) = inner, r.start == r.end,
                  let f = context.resolveSheet(first), let l = context.resolveSheet(last),
                  let sheets = threeDSheets(first: f, last: l) else { return nil }
            return (sheets, r.start)
        default:
            return nil
        }
    }

    /// Ô neo tràn của một tên trên một sheet (M7 lát 139): tên có công thức là
    /// tràn (`=A1#`, chuỗi tên `=Tong#`...) — theo chuỗi tên qua `spillExpr`
    /// (tối đa 8 bước như `spillExpr`); ô không định rõ sheet = ô trên sheet
    /// của tên. Trả nil khi tên không phải tràn (để đường thường xử lý).
    private func threeDSpillNameAnchor(sheet: String, name: String, depth: Int = 0) -> (sheet: String, ref: CellReference)? {
        guard depth < 8, let inner = spillExpr(ofName: name, scopeSheet: sheet) else { return nil }
        switch inner {
        case .cell(let sh, let ref):
            if let sh {
                guard let s = context.resolveSheet(sh) else { return nil }
                return (s, ref)
            }
            guard let s = context.resolveSheet(sheet) else { return nil }
            return (s, ref)
        case .name(let n):
            return threeDSpillNameAnchor(sheet: sheet, name: n, depth: depth + 1)
        case .qualifiedName(let sh, let n):
            guard let scope = context.resolveSheet(sh) else { return nil }
            return threeDSpillNameAnchor(sheet: scope, name: n, depth: depth + 1)
        default:
            return nil
        }
    }

    /// Tham chiếu tràn 3D qua toán tử `:` (M7 lát 134): `S1:S3!A1#` — parser giữ
    /// dạng `.rangeOp(.cell(S1), .spill(S3!A1))` vì parser không biết tên sheet
    /// (lát 124). Ở đây, khi ô trái (không định rõ sheet) trùng tên một sheet thật
    /// và đầu phải là tràn của một ô duy nhất thì đây là tham chiếu tràn 3D
    /// (Excel): tràn của A1 trên mọi sheet từ S1 tới S3, xếp chồng dọc qua
    /// `stackedSpillGrids`. Trả nil khi không khớp mẫu để đường `:` thường xử lý
    /// (vd. `D5:Data!D1#`, lát 124); đảo thứ tự sheet → #REF! như 3D thường
    /// (lát 106); lỗi của neo lan nguyên vẹn (#SPILL! khi bị chặn, #VALUE! khi
    /// neo không tràn). M7 lát 139: tên làm neo (`S1:S3!Tong#`) — tên Tong
    /// (cục bộ từng sheet, hoặc workbook) có công thức là tràn; neo có thể
    /// khác ô trên mỗi sheet, xếp chồng qua `stackedSpillGrids(anchors:)`.
    /// Tên không phân giải được trên một sheet → nil (đường thường cho
    /// #VALUE! như khi tên không tồn tại).
    private func threeDSpillValue(_ a: FormulaExpr, _ b: FormulaExpr) -> EvalValue? {
        guard let firstName = threeDFirstSheetName(a),
              case .spill(let inner) = b else { return nil }
        // M7 lát 139: tên làm neo tràn 3D.
        if case .qualifiedName(let bSheet, let name) = inner {
            guard let first = context.resolveSheet(firstName),
                  let last = context.resolveSheet(bSheet) else { return nil }
            guard let sheets = threeDSheets(first: first, last: last) else {
                return .scalar(.error(FormulaErrors.ref))
            }
            var anchors: [(sheet: String, ref: CellReference)] = []
            for sh in sheets {
                guard let an = threeDSpillNameAnchor(sheet: sh, name: name) else { return nil }
                anchors.append(an)
            }
            return stackedSpillGrids(anchors: anchors)
        }
        guard case .cell(let bSheet, let bRef) = inner,
              let bSheetName = bSheet,
              let first = context.resolveSheet(firstName),
              let last = context.resolveSheet(bSheetName) else { return nil }
        guard let sheets = threeDSheets(first: first, last: last) else {
            return .scalar(.error(FormulaErrors.ref))
        }
        return stackedSpillGrids(sheets: sheets, anchor: bRef)
    }

    /// Một đầu mút `:` là tham chiếu tràn 3D (M7 lát 141): danh sách sheet
    /// (theo thứ tự workbook) + (vùng, lưới giá trị) trên từng sheet.
    /// Khác `RangeEndpoint` một sheet ở chỗ mỗi sheet có vùng/lưới riêng
    /// (kích thước tràn có thể khác nhau giữa các sheet).
    private struct ThreeDSpillEndpoint {
        let sheets: [String]
        /// (vùng, lưới) trên từng sheet, theo thứ tự `sheets`.
        let perSheet: [(range: CellRange, grid: [[CellValue]])]
    }

    /// Lưới của cửa sổ tràn 3D đã ghi (M7 lát 155): mỗi ô trong vùng đã
    /// ghi đọc qua `valueAt` (kể cả ô tràn — ô tràn không lưu giá trị vào
    /// lưới ô nên phải tra tràn; ô neo giữ giá trị đã tính). Dùng cho đầu
    /// mút `:` và OFFSET qua biến giữ cửa sổ.
    private func threeDSpillWindowGrids(windows: [(sheet: String, range: CellRange)]) -> [(range: CellRange, grid: [[CellValue]])] {
        windows.map { w in
            var grid: [[CellValue]] = []
            for row in w.range.start.row...w.range.end.row {
                var line: [CellValue] = []
                for col in w.range.start.column...w.range.end.column {
                    line.append(valueAt(sheet: w.sheet, ref: CellReference(column: col, row: row)))
                }
                grid.append(line)
            }
            return (w.range, grid)
        }
    }

    /// Xếp chồng dọc các lưới theo từng sheet (M7 lát 155): đệm tới chiều
    /// rộng lớn nhất như hợp nhất (lát 84/134). Dùng cho OFFSET qua biến
    /// giữ cửa sổ.
    private func stackThreeDSpillWindows(_ perSheet: [(range: CellRange, grid: [[CellValue]])]) -> EvalValue {
        var stacked: [[CellValue]] = []
        var maxCols = 0
        for p in perSheet {
            stacked.append(contentsOf: p.grid)
            maxCols = max(maxCols, p.grid.first?.count ?? 0)
        }
        for i in stacked.indices where stacked[i].count < maxCols {
            while stacked[i].count < maxCols { stacked[i].append(.empty) }
        }
        return .array(stacked)
    }

    /// Lưới tràn của một neo trên từng sheet (M7 lát 141): như
    /// `stackedSpillGrids` nhưng trả từng lưới riêng (kèm vùng tràn của
    /// nó) để `:` ghép hộp bao theo từng sheet; không xếp chồng ở đây.
    /// Lỗi của một neo ném ra để lan nguyên vẹn (#SPILL! khi bị chặn,
    /// #VALUE! khi neo không tràn — như `offsetThreeDSpillAnchor`).
    private func threeDSpillGridsPerSheet(sheets: [String], anchor: CellReference) throws -> [(range: CellRange, grid: [[CellValue]])] {
        var out: [(range: CellRange, grid: [[CellValue]])] = []
        for sh in sheets {
            let v = eval(.spill(.cell(sheet: sh, ref: anchor)))
            if case .scalar(let cv) = v, case .error = cv { throw Abort(value: cv) }
            guard case .array(let grid) = v, !grid.isEmpty else { throw fail(FormulaErrors.value) }
            let h = grid.count, w = grid.first?.count ?? 0
            out.append((CellRange(anchor, CellReference(column: anchor.column + w - 1, row: anchor.row + h - 1)), grid))
        }
        return out
    }

    /// Như bản trên nhưng mỗi sheet dùng neo riêng của nó (M7 lát 139:
    /// tên cục bộ `S1:S3!Tong#` có thể trỏ ô khác nhau trên từng sheet).
    private func threeDSpillGridsPerSheet(anchors: [(sheet: String, ref: CellReference)]) throws -> [(range: CellRange, grid: [[CellValue]])] {
        var out: [(range: CellRange, grid: [[CellValue]])] = []
        for an in anchors {
            let v = eval(.spill(.cell(sheet: an.sheet, ref: an.ref)))
            if case .scalar(let cv) = v, case .error = cv { throw Abort(value: cv) }
            guard case .array(let grid) = v, !grid.isEmpty else { throw fail(FormulaErrors.value) }
            let h = grid.count, w = grid.first?.count ?? 0
            out.append((CellRange(an.ref, CellReference(column: an.ref.column + w - 1, row: an.ref.row + h - 1)), grid))
        }
        return out
    }

    /// Cửa sổ đã dịch của OFFSET trên tràn 3D, theo từng sheet (M7 lát
    /// 141): cùng phép dịch/kích thước và cùng hợp đồng lỗi với
    /// `offsetThreeDSpillAnchors` (lát 138/140/151) nhưng trả (vùng, lưới)
    /// riêng từng sheet để `:` ghép hộp bao; không xếp chồng ở đây.
    /// Ngoài lưới tràn của sheet đọc ô thật trên sheet đó (như
    /// `offsetSpillAnchor`, lát 113). M7 lát 151: mỗi sheet dịch từ ô
    /// neo của chính nó.
    private func threeDSpillOffsetWindows(anchors: [(sheet: String, ref: CellReference)], _ a: [FormulaExpr]) throws -> [(range: CellRange, grid: [[CellValue]])] {
        let dRows = try nm(a[1]).rounded(.towardZero)
        let dCols = try nm(a[2]).rounded(.towardZero)
        guard dRows.isFinite, dCols.isFinite,
              abs(dRows) <= Double(CellReference.maxRow),
              abs(dCols) <= Double(CellReference.maxColumn) else { throw fail(FormulaErrors.ref) }
        let dH = a.count > 3 ? try nm(a[3]).rounded(.towardZero) : nil
        let dW = a.count > 4 ? try nm(a[4]).rounded(.towardZero) : nil
        if let dH {
            guard dH.isFinite else { throw fail(FormulaErrors.value) }
            guard dH >= 1 else { throw fail(FormulaErrors.value) }
            guard dH <= Double(CellReference.maxRow) else { throw fail(FormulaErrors.ref) }
        }
        if let dW {
            guard dW.isFinite else { throw fail(FormulaErrors.value) }
            guard dW >= 1 else { throw fail(FormulaErrors.value) }
            guard dW <= Double(CellReference.maxColumn) else { throw fail(FormulaErrors.ref) }
        }
        var out: [(range: CellRange, grid: [[CellValue]])] = []
        var total = 0
        for (sh, anchor) in anchors {
            let v = eval(.spill(.cell(sheet: sh, ref: anchor)))
            if case .scalar(let cv) = v, case .error = cv { throw Abort(value: cv) }
            guard case .array(let grid) = v, !grid.isEmpty else { throw fail(FormulaErrors.value) }
            let gridH = grid.count, gridW = grid.first?.count ?? 0
            let h = dH.map { Int($0) } ?? gridH
            let w = dW.map { Int($0) } ?? gridW
            let r0 = anchor.row + Int(dRows), c0 = anchor.column + Int(dCols)
            let r1 = r0 + h - 1, c1 = c0 + w - 1
            guard r0 >= 1, c0 >= 1,
                  r1 <= CellReference.maxRow, c1 <= CellReference.maxColumn else { throw fail(FormulaErrors.ref) }
            total += h * w
            guard total <= maxGridCells else { throw fail(FormulaErrors.calc) }
            let destRange = CellRange(CellReference(column: c0, row: r0), CellReference(column: c1, row: r1))
            let destOverlay = spillOverlay(sheet: sh, range: destRange)
            var window: [[CellValue]] = []
            window.reserveCapacity(h)
            for row in r0...r1 {
                var line: [CellValue] = []
                line.reserveCapacity(w)
                for col in c0...c1 {
                    let gr = row - anchor.row, gc = col - anchor.column
                    if gr >= 0, gr < gridH, gc >= 0, gc < gridW {
                        line.append(grid[gr][gc])
                    } else {
                        let ref = CellReference(column: col, row: row)
                        line.append(destOverlay[ref] ?? context.cellValue(sheet: sh, ref: ref))
                    }
                }
                window.append(line)
            }
            out.append((destRange, window))
        }
        return out
    }

    /// Cửa sổ đã dịch của OFFSET trên tràn 3D với một ô neo chung mọi
    /// sheet — nay là `threeDSpillOffsetWindows(anchors:)` (lát 151).
    private func threeDSpillOffsetWindows(sheets: [String], anchor: CellReference, _ a: [FormulaExpr]) throws -> [(range: CellRange, grid: [[CellValue]])] {
        return try threeDSpillOffsetWindows(anchors: sheets.map { ($0, anchor) }, a)
    }

    /// Cửa sổ đã dịch của OFFSET trên đầu mút INDEX của tràn 3D, theo từng
    /// sheet (M7 lát 154): như `threeDSpillOffsetWindows` nhưng nguồn lưới
    /// là lưới của đầu mút trong (ô/hàng/cột INDEX đã chọn) thay vì lưới
    /// tràn của neo — cửa sổ dịch ra ngoài vùng đã chọn vẫn đọc đúng nhờ
    /// `spillOverlay`/ô thật (như `threeDSpillOffsetWindows`). Cao/rộng
    /// mặc định = kích thước vùng đã chọn (INDEX 1 ô → 1×1; hàng/cột 0 →
    /// cả hàng/cột). Cùng hợp đồng lỗi: dịch ra khỏi bảng → #REF!;
    /// cao/rộng ≤ 0 → #VALUE!; vượt giới hạn lưới → #CALC!.
    private func threeDSpillOffsetIndexWindows(inner: ThreeDSpillEndpoint, _ a: [FormulaExpr]) throws -> [(range: CellRange, grid: [[CellValue]])] {
        let dRows = try nm(a[1]).rounded(.towardZero)
        let dCols = try nm(a[2]).rounded(.towardZero)
        guard dRows.isFinite, dCols.isFinite,
              abs(dRows) <= Double(CellReference.maxRow),
              abs(dCols) <= Double(CellReference.maxColumn) else { throw fail(FormulaErrors.ref) }
        let dH = a.count > 3 ? try nm(a[3]).rounded(.towardZero) : nil
        let dW = a.count > 4 ? try nm(a[4]).rounded(.towardZero) : nil
        if let dH {
            guard dH.isFinite else { throw fail(FormulaErrors.value) }
            guard dH >= 1 else { throw fail(FormulaErrors.value) }
            guard dH <= Double(CellReference.maxRow) else { throw fail(FormulaErrors.ref) }
        }
        if let dW {
            guard dW.isFinite else { throw fail(FormulaErrors.value) }
            guard dW >= 1 else { throw fail(FormulaErrors.value) }
            guard dW <= Double(CellReference.maxColumn) else { throw fail(FormulaErrors.ref) }
        }
        var out: [(range: CellRange, grid: [[CellValue]])] = []
        var total = 0
        for (sh, p) in zip(inner.sheets, inner.perSheet) {
            let gridH = p.grid.count, gridW = p.grid.first?.count ?? 0
            let h = dH.map { Int($0) } ?? gridH
            let w = dW.map { Int($0) } ?? gridW
            let r0 = p.range.start.row + Int(dRows), c0 = p.range.start.column + Int(dCols)
            let r1 = r0 + h - 1, c1 = c0 + w - 1
            guard r0 >= 1, c0 >= 1,
                  r1 <= CellReference.maxRow, c1 <= CellReference.maxColumn else { throw fail(FormulaErrors.ref) }
            total += h * w
            guard total <= maxGridCells else { throw fail(FormulaErrors.calc) }
            let destRange = CellRange(CellReference(column: c0, row: r0), CellReference(column: c1, row: r1))
            let destOverlay = spillOverlay(sheet: sh, range: destRange)
            var window: [[CellValue]] = []
            window.reserveCapacity(h)
            for row in r0...r1 {
                var line: [CellValue] = []
                line.reserveCapacity(w)
                for col in c0...c1 {
                    let gr = row - p.range.start.row, gc = col - p.range.start.column
                    if gr >= 0, gr < gridH, gc >= 0, gc < gridW {
                        line.append(p.grid[gr][gc])
                    } else {
                        let ref = CellReference(column: col, row: row)
                        line.append(destOverlay[ref] ?? context.cellValue(sheet: sh, ref: ref))
                    }
                }
                window.append(line)
            }
            out.append((destRange, window))
        }
        return out
    }

    /// Một đầu mút `:` là tham chiếu tràn 3D (M7 lát 141): OFFSET trên
    /// tràn 3D (trực tiếp / qua INDIRECT / CHOOSE / tên giữ tràn 3D —
    /// `threeDSpillRef`, lát 140) hoặc tràn 3D trực tiếp (`S1:S3!A1#`,
    /// `S1:S3!Tong#` — dạng `.rangeOp`, lát 134/139; qua INDIRECT /
    /// CHOOSE / tên — `threeDSpillRef`, lát 140). Trả nil khi biểu thức
    /// không phải đầu mút tràn 3D, để đường `:` thường xử lý.
    /// Lỗi của neo ném ra để lan nguyên vẹn như khi tính trực tiếp.
    /// M7 lát 144: OFFSET lồng nhau trên tràn 3D
    /// (`OFFSET(OFFSET(S1:S3!A1#,...),...)`) nay gộp như lát 121 (một
    /// sheet) qua `flattenNestedThreeDSpillOffset`, cả trực tiếp lẫn làm
    /// đầu mút `:`.
    /// M7 lát 145: INDEX trên tràn 3D làm đầu mút `:` — chọn trong vùng
    /// của đầu trong như `rangeEndpoint` (lát 119) trên một sheet; chỉ số
    /// là theo từng sheet, KHÔNG phải chỉ số xếp chồng như INDEX lấy giá
    /// trị (lát 134: `INDEX(S1:S3!A1#,4,1)` = 10 là hàng 4 của lưới xếp
    /// chồng 7×2) — đầu mút chọn ô (r,c) trong lưới riêng của mỗi sheet.
    /// M7 lát 146: IF với điều kiện vô hướng trả tràn 3D làm đầu mút `:`
    /// — chọn nhánh theo điều kiện rồi đệ quy vào đầu mút của nhánh đó
    /// (IF lồng nhau, IF trên OFFSET/INDEX/CHOOSE/INDIRECT/tên giữ tràn
    /// 3D); điều kiện mảng/vùng → không phải tham chiếu.
    /// M7 lát 147: IFS với điều kiện vô hướng trả tràn 3D làm đầu mút `:`
    /// — quét từng cặp (điều kiện, giá trị), lấy cặp đầu tiên có điều
    /// kiện TRUE rồi đệ quy vào đầu mút của giá trị đó (IFS lồng nhau,
    /// IFS trên OFFSET/INDEX/CHOOSE/IF/INDIRECT/tên giữ tràn 3D); không
    /// có điều kiện nào TRUE → không phải tham chiếu (#N/A theo đường thường).
    /// M7 lát 150: biến LET/LAMBDA ràng buộc tràn 3D làm đầu mút `:` —
    /// neo đã ghi trong `spillAnchors3D` khi gán LET / truyền tham số
    /// LAMBDA; mỗi sheet dùng neo riêng của nó nên cả tên neo khác ô trên
    /// từng sheet cũng gộp được.
    /// M7 lát 151: OFFSET qua tên neo khác ô cũng làm đầu mút `:` được
    /// (dịch neo riêng từng sheet qua `threeDSpillAnchors`).
    /// M7 lát 152: tên có công thức là OFFSET trên tràn 3D làm đầu mút
    /// `:` được (theo công thức OFFSET của tên rồi gộp như lát 123).
    /// M7 lát 153: tên có công thức là IF/IFS/SWITCH/CHOOSE trả tràn 3D
    /// làm đầu mút `:` được (theo neo nhánh được chọn qua
    /// `threeDSpillAnchors` ở cuối hàm); tên có công thức là INDEX trên
    /// tràn 3D cũng làm đầu mút `:` được (theo công thức INDEX của tên,
    /// `nameDepth` chặn vòng tên); biến LET/LAMBDA ràng buộc các công
    /// thức IF/IFS/SWITCH/CHOOSE đó (trực tiếp hoặc qua tên) cũng giữ
    /// neo để làm đầu mút `:` và qua OFFSET.
    /// M7 lát 154: OFFSET trên INDEX của tràn 3D làm đầu mút `:` được
    /// (dịch cửa sổ INDEX đã chọn trên từng sheet, nguồn lưới là lưới
    /// của đầu mút INDEX — `threeDSpillOffsetIndexWindows`); INDEX lồng
    /// nhau / INDEX trên OFFSET/IF/tên cũng theo được qua đệ quy.
    /// GIỚI HẠN ĐÃ BIẾT: biến LET/LAMBDA ràng buộc giá trị của tên
    /// OFFSET-tràn 3D nay giữ cửa sổ để làm đầu mút `:` (lát 155 — ghi
    /// vùng đã dịch/chọn lúc gán, lưới đọc lại theo vùng; lát 156 —
    /// IF/IFS/SWITCH/CHOOSE mà nhánh được chọn là OFFSET/INDEX trên tràn
    /// 3D cũng giữ cửa sổ, kể cả qua tên có công thức là nhánh đó; lát
    /// 157 — OFFSET trên tên-nhánh đó làm đầu mút `:` cũng giữ cửa sổ
    /// (đệ quy qua đầu mút của tên, chỉ khi công thức tên không phải
    /// OFFSET — tên OFFSET có đường flatten riêng, vòng tên OFFSET qua
    /// nhau vẫn chặn bằng `nameDepth`); lát 158 — OFFSET lồng nhau trên
    /// tên-nhánh (OFFSET(OFFSET(ChonOff,1,0),1,0)) cũng giữ cửa sổ
    /// (đệ quy qua đầu mút của OFFSET trong rồi dịch tiếp — như nhánh
    /// INDEX/IF — vì `flattenNestedThreeDSpillOffset` không theo được
    /// tên IF); biến ràng buộc tên INDEX-tràn giữ giá trị vô hướng của INDEX (lưới xếp
    /// chồng) nên `x:x` vẫn #VALUE! như đường thường khi INDEX vượt lưới
    /// một sheet; chỉ mục tràn chỉ xây ở cuối `recalculate()` (từ
    /// lát 127); ô tràn tổng hợp chưa kế thừa định dạng của neo
    /// (`style: 0`, từ lát 128).
    private func threeDSpillRangeEndpoint(_ expr: FormulaExpr, nameDepth: Int = 0) throws -> ThreeDSpillEndpoint? {
        // OFFSET trên tràn 3D — dịch neo trên từng sheet rồi lấy cửa sổ.
        if case .call(let fname, let fargs) = expr, fname.uppercased() == "OFFSET", fargs.count >= 3 {
            // M7 lát 144: OFFSET lồng nhau trên tràn 3D làm đầu mút `:` —
            // gộp như `offset` rồi lấy cửa sổ đã gộp.
            if let flat = try flattenNestedThreeDSpillOffset(fargs) {
                return ThreeDSpillEndpoint(sheets: flat.anchors.map { $0.sheet },
                                           perSheet: try threeDSpillOffsetWindows(anchors: flat.anchors, flat.args))
            }
            // M7 lát 154: OFFSET trên INDEX của tràn 3D — INDEX đã chọn
            // ô/hàng/cột trên từng sheet (lát 145, đệ quy qua
            // `threeDSpillRangeEndpoint` nên INDEX lồng nhau / INDEX trên
            // OFFSET/IF/tên cũng theo được); dịch cửa sổ đã chọn như
            // OFFSET trên neo nhưng nguồn lưới là lưới của đầu mút INDEX.
            // `threeDSpillAnchors` không có nhánh INDEX (INDEX chọn một ô,
            // không phải neo — lát 153) nên đường neo dưới không bắt được
            // trường hợp này.
            if case .call(let fname0, _) = fargs[0], fname0.uppercased() == "INDEX",
               let inner = try threeDSpillRangeEndpoint(fargs[0], nameDepth: nameDepth) {
                return ThreeDSpillEndpoint(sheets: inner.sheets,
                                           perSheet: try threeDSpillOffsetIndexWindows(inner: inner, fargs))
            }
            // M7 lát 155: OFFSET trên biến LET/LAMBDA giữ cửa sổ tràn 3D —
            // dịch cửa sổ đã ghi như OFFSET trên đầu mút INDEX (nguồn lưới
            // là lưới của cửa sổ; ngoài vùng đã chọn đọc qua `spillOverlay`/
            // ô thật nhờ `threeDSpillOffsetIndexWindows`).
            // M7 lát 163: biến giữ lỗi đầu mút (INDEX/OFFSET vượt lưới một
            // sheet) thì ném lại mã đã ghi, như OFFSET trên tên trực tiếp.
            if case .name(let n) = fargs[0], env[n.uppercased()] != nil,
               let code = spillWindowErrors3D[n.uppercased()] {
                throw Abort(value: .error(code))
            }
            if case .name(let n) = fargs[0], env[n.uppercased()] != nil,
               let windows = spillWindows3D[n.uppercased()] {
                let inner = ThreeDSpillEndpoint(sheets: windows.map { $0.sheet },
                                                perSheet: threeDSpillWindowGrids(windows: windows))
                return ThreeDSpillEndpoint(sheets: inner.sheets,
                                           perSheet: try threeDSpillOffsetIndexWindows(inner: inner, fargs))
            }
            // M7 lát 156: OFFSET trên IF/IFS/SWITCH/CHOOSE mà nhánh được
            // chọn là OFFSET/INDEX trên tràn 3D — đệ quy qua
            // `threeDSpillRangeEndpoint` của nhánh được chọn (như nhánh
            // INDEX trên) rồi dịch cửa sổ đã chọn; nhánh là tràn 3D trực
            // tiếp đã bắt ở `threeDSpillAnchors` dưới nên nhánh này chỉ
            // chạy khi neo không bắt được (OFFSET/INDEX/cửa sổ).
            if case .call(let fname0, _) = fargs[0], ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname0.uppercased()),
               let inner = try threeDSpillRangeEndpoint(fargs[0], nameDepth: nameDepth) {
                return ThreeDSpillEndpoint(sheets: inner.sheets,
                                           perSheet: try threeDSpillOffsetIndexWindows(inner: inner, fargs))
            }
            // M7 lát 158: OFFSET lồng nhau trên OFFSET qua tên-nhánh /
            // INDEX / IF / biến giữ cửa sổ tràn 3D — `flatten` trên
            // không theo được tên IF (lát 157) nên gộp thất bại; nay đệ
            // quy qua `threeDSpillRangeEndpoint` của OFFSET trong rồi
            // dịch cửa sổ đã chọn (như nhánh INDEX/IF trên). OFFSET
            // lồng nhau trên tràn trực tiếp đã bắt ở `flatten` nên nhánh
            // này chỉ chạy khi gộp thất bại. `nameDepth` chuyền tiếp
            // (không reset) nên vòng tên qua nhau dừng ở 8 lớp rồi rơi
            // về đường thường cho #REF!; lỗi của OFFSET trong lan
            // nguyên vẹn qua `flatten` (đánh giá trước) và qua đầu mút
            // trong (ném #SPILL!/#VALUE!/#REF!).
            if case .call(let fname0, _) = fargs[0], fname0.uppercased() == "OFFSET",
               let inner = try threeDSpillRangeEndpoint(fargs[0], nameDepth: nameDepth) {
                return ThreeDSpillEndpoint(sheets: inner.sheets,
                                           perSheet: try threeDSpillOffsetIndexWindows(inner: inner, fargs))
            }
            if let anchors = threeDSpillAnchors(of: fargs[0]) {
                return ThreeDSpillEndpoint(sheets: anchors.map { $0.sheet },
                                           perSheet: try threeDSpillOffsetWindows(anchors: anchors, fargs))
            }
            // M7 lát 157: OFFSET trên tên có công thức là IF/IFS/SWITCH/
            // CHOOSE/INDEX trên OFFSET/INDEX tràn 3D — đệ quy qua
            // `threeDSpillRangeEndpoint` của tên rồi dịch cửa sổ đã
            // chọn (như nhánh IF trực tiếp trên). Đặt SAU đường neo để
            // không đổi hành vi các tên neo bắt được (tràn trực tiếp,
            // INDIRECT/CHOOSE tới tràn). Chỉ vào khi công thức tên
            // KHÔNG phải OFFSET: tên OFFSET đã có đường flatten riêng
            // (lát 144/152) — vào lại qua đầu mút sẽ reset `nameDepth`
            // và vòng tên OFFSET qua nhau đệ quy vô hạn tới tràn stack
            // (như lát 156 trong `offset()`). `nameDepth` được chuyền
            // tiếp (không reset) nên vòng tên IF-trên-OFFSET qua nhau
            // cũng dừng ở 8 lớp rồi rơi về đường thường cho #REF!.
            // Biến LET/LAMBDA che tên cùng tên thì không theo công thức
            // tên (lát 17) — biến giữ cửa sổ đã bắt ở nhánh trên.
            if case .name(let n) = fargs[0], env[n.uppercased()] == nil,
               nameOffsetFormula(n) == nil,
               let inner = try threeDSpillRangeEndpoint(fargs[0], nameDepth: nameDepth) {
                return ThreeDSpillEndpoint(sheets: inner.sheets,
                                           perSheet: try threeDSpillOffsetIndexWindows(inner: inner, fargs))
            }
            if case .qualifiedName(let sh, let n) = fargs[0], let scope = context.resolveSheet(sh),
               nameOffsetFormula(n, scopeSheet: scope) == nil,
               let inner = try threeDSpillRangeEndpoint(fargs[0], nameDepth: nameDepth) {
                return ThreeDSpillEndpoint(sheets: inner.sheets,
                                           perSheet: try threeDSpillOffsetIndexWindows(inner: inner, fargs))
            }
            return nil
        }
        // M7 lát 145: INDEX trên tràn 3D làm đầu mút `:` — chọn trong vùng
        // của đầu trong như `rangeEndpoint` (lát 119) trên một sheet: đệ
        // quy vào `threeDSpillRangeEndpoint(fargs[0])` (INDEX lồng nhau,
        // INDEX trên OFFSET 3D / tràn 3D trực tiếp), rồi `indexInRef` trên
        // từng sheet — hàng/cột 0 trả cả cột/hàng, một chỉ số trên lưới 2
        // chiều trả cả hàng; vượt lưới một sheet → #REF!. Lưới đi kèm cắt
        // theo vùng đã chọn (lưới đầu trong phủ đúng vùng của nó nên luôn
        // trong biên).
        if case .call(let fname, let fargs) = expr, fname.uppercased() == "INDEX", fargs.count >= 2,
           let inner = try threeDSpillRangeEndpoint(fargs[0], nameDepth: nameDepth) {
            let r = try nm(fargs[1]).rounded(.towardZero)
            let c = fargs.count >= 3 ? try nm(fargs[2]).rounded(.towardZero) : nil
            if r < 0 || (c ?? 0) < 0 { throw fail(FormulaErrors.value) }
            var perSheet: [(range: CellRange, grid: [[CellValue]])] = []
            for (sh, p) in zip(inner.sheets, inner.perSheet) {
                let sel = try indexInRef(sheet: sh, range: p.range, row: r, col: c)
                guard case .ref(_, let range) = sel else { return nil }
                var grid: [[CellValue]] = []
                for row in range.start.row...range.end.row {
                    var line: [CellValue] = []
                    for col in range.start.column...range.end.column {
                        line.append(p.grid[row - p.range.start.row][col - p.range.start.column])
                    }
                    grid.append(line)
                }
                perSheet.append((range, grid))
            }
            return ThreeDSpillEndpoint(sheets: inner.sheets, perSheet: perSheet)
        }
        // M7 lát 146: IF với điều kiện vô hướng trả tràn 3D làm đầu mút
        // `:` — chọn nhánh theo điều kiện (như `ifScalarCond`, lát 117)
        // rồi đệ quy vào `threeDSpillRangeEndpoint` của nhánh đó (IF lồng
        // nhau, IF trên OFFSET/INDEX/CHOOSE/INDIRECT/tên giữ tràn 3D).
        // Điều kiện là mảng/vùng nhiều ô → nil để đường thường xử lý (IF
        // mảng không phải tham chiếu); không có nhánh else + FALSE → nil
        // (FALSE vô hướng, `:` thường cho #VALUE!); chỉ nhánh được chọn
        // mới đánh giá nên lỗi nhánh kia không lan (lười như Excel).
        if case .call(let fname, let fargs) = expr, fname.uppercased() == "IF", (2...3).contains(fargs.count) {
            let cond = eval(fargs[0])
            if isMultiValue(cond) { return nil }
            let c = scalar(cond)
            if case .error = c { throw Abort(value: c) }
            guard let b = bool(c) else { throw fail(FormulaErrors.value) }
            guard let branch = b ? fargs[1] : (fargs.count == 3 ? fargs[2] : nil) else { return nil }
            return try threeDSpillRangeEndpoint(branch, nameDepth: nameDepth)
        }
        // M7 lát 147: IFS với điều kiện vô hướng trả tràn 3D làm đầu mút
        // `:` — quét từng cặp (điều kiện, giá trị) theo thứ tự (như `ifs`)
        // rồi đệ quy vào `threeDSpillRangeEndpoint` của giá trị ở cặp đầu
        // tiên có điều kiện TRUE (IFS lồng nhau, IFS trên OFFSET/INDEX/
        // CHOOSE/IF/INDIRECT/tên giữ tràn 3D). Số đối số lẻ → nil để
        // đường thường cho #VALUE!; không có điều kiện nào TRUE → nil để
        // đường thường cho #N/A (IFS tự trả #N/A); điều kiện là mảng/vùng
        // nhiều ô → nil; chỉ cặp được chọn mới đánh giá giá trị nên lỗi
        // ở cặp sau không lan (lười như Excel).
        if case .call(let fname, let fargs) = expr, fname.uppercased() == "IFS",
           fargs.count >= 2, fargs.count % 2 == 0 {
            var i = 0
            while i < fargs.count {
                let cond = eval(fargs[i])
                if isMultiValue(cond) { return nil }
                let c = scalar(cond)
                if case .error = c { throw Abort(value: c) }
                guard let b = bool(c) else { throw fail(FormulaErrors.value) }
                if b { return try threeDSpillRangeEndpoint(fargs[i + 1], nameDepth: nameDepth) }
                i += 2
            }
            return nil
        }
        // M7 lát 148: SWITCH với biểu thức vô hướng trả tràn 3D làm đầu mút
        // `:` — quét từng cặp (giá trị, kết quả) theo thứ tự (như
        // `switchFn`), lấy kết quả ở cặp đầu tiên khớp khóa (cùng giá trị
        // + cùng loại qua `compare`/`sameKind`) rồi đệ quy vào
        // `threeDSpillRangeEndpoint` của kết quả đó (SWITCH lồng nhau,
        // SWITCH trên OFFSET/INDEX/CHOOSE/IF/IFS/INDIRECT/tên giữ tràn
        // 3D); không cặp nào khớp → đệ quy vào đối số mặc định (số đối
        // số lẻ) hoặc nil để đường thường cho #N/A (số đối số chẵn);
        // <3 đối số → nil để đường thường cho #VALUE!; khóa/ứng viên là
        // mảng/vùng nhiều ô → nil; chỉ cặp được quét tới khi khớp mới
        // đánh giá nên lỗi ở cặp sau không lan (lười như Excel).
        if case .call(let fname, let fargs) = expr, fname.uppercased() == "SWITCH", fargs.count >= 3 {
            let keyRaw = eval(fargs[0])
            if isMultiValue(keyRaw) { return nil }
            let key = scalar(keyRaw)
            if case .error = key { throw Abort(value: key) }
            var i = 1
            while i + 1 < fargs.count {
                let candRaw = eval(fargs[i])
                if isMultiValue(candRaw) { return nil }
                let cand = scalar(candRaw)
                if case .error = cand { throw Abort(value: cand) }
                if FormulaEvaluator.compare(key, cand) == 0, FormulaEvaluator.sameKind(key, cand) {
                    return try threeDSpillRangeEndpoint(fargs[i + 1], nameDepth: nameDepth)
                }
                i += 2
            }
            if i < fargs.count { return try threeDSpillRangeEndpoint(fargs[i], nameDepth: nameDepth) }
            return nil
        }
        // M7 lát 149: CHOOSE với chỉ số vô hướng trả tràn 3D làm đầu mút
        // `:` — chọn nhánh theo chỉ số (cắt về nguyên hướng 0 như
        // `choose`) rồi đệ quy vào `threeDSpillRangeEndpoint` của nhánh
        // đó (CHOOSE lồng nhau, CHOOSE trên OFFSET/INDEX/IF/IFS/SWITCH/
        // INDIRECT/tên giữ tràn 3D; CHOOSE trực tiếp trên tràn 3D đã đi
        // qua `threeDSpillRef` ở cuối hàm). Chỉ số ngoài [1, số nhánh]
        // → nil để đường thường cho #VALUE! (như `choose`); <2 đối số
        // → nil; chỉ số lỗi/không phải số lan nguyên vẹn qua `nm` (như
        // `choose`); chỉ nhánh được chọn mới đánh giá nên lỗi nhánh kia
        // không lan (lười như Excel).
        if case .call(let fname, let fargs) = expr, fname.uppercased() == "CHOOSE", fargs.count >= 2 {
            let i = try nm(fargs[0]).rounded(.towardZero)
            guard i >= 1, i < Double(fargs.count) else { return nil }
            return try threeDSpillRangeEndpoint(fargs[Int(i)], nameDepth: nameDepth)
        }
        // M7 lát 215: đầu mút `:` là LET mà thân trả cửa sổ OFFSET/INDEX
        // trên tràn 3D — `LET(vung,OFFSET(S1:S3!A1#,1,0),vung)` ở ngoài
        // `:`; `eval` của LET trải `.array` của thân nên đường `eval`
        // cuối không thấy tham chiếu → #VALUE!; `spillRange` cũng nil vì
        // LET không phải tràn trực tiếp. Nay gán các biến như `letCall`/
        // `letEndpoint` (giá trị đã tính vào `env` của bộ đánh giá con +
        // neo/cửa sổ song song — cửa sổ 3D, cửa sổ một sheet, neo một
        // sheet, neo 3D, mã lỗi cửa sổ 3D), rồi theo đầu mút của thân
        // trong bộ đánh giá con qua đệ quy vào chính hàm này. Giá trị gán
        // là LET lồng nhau / lời gọi LAMBDA trả cửa sổ thì theo qua
        // `threeDSpillWindows` (nay theo LET/.apply); giá trị gán lỗi →
        // nil để đường thường trả lỗi đúng hợp đồng; thân không phải đầu
        // mút 3D → nil để `:` thường xử lý (LET trả vùng thường / tràn
        // một sheet vẫn đi `rangeEndpoint` → `letEndpoint`).
        if case .call(let fname, let fargs) = expr, fname.uppercased() == "LET",
           fargs.count >= 3, fargs.count % 2 == 1 {
            var sub = self
            var i = 0
            while i < fargs.count - 1 {
                guard case .name(let n) = fargs[i] else { return nil }
                let v = sub.eval(fargs[i + 1])
                if case .scalar(let cv) = v, case .error = cv { return nil }
                let key = n.uppercased()
                if let w = sub.threeDSpillWindows(of: fargs[i + 1]) {
                    sub.spillWindows3D[key] = w
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let w = sub.spillWindow(of: fargs[i + 1]) {
                    sub.spillWindows[key] = w
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let a = sub.branchSpillAnchor(of: fargs[i + 1]) {
                    sub.spillAnchors[key] = a
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let a3 = sub.threeDSpillAnchor(of: fargs[i + 1]) {
                    sub.spillAnchors3D[key] = a3
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                } else if let e = sub.threeDSpillWindowError(of: fargs[i + 1]) {
                    sub.spillWindowErrors3D[key] = e
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                } else {
                    sub.spillAnchors.removeValue(forKey: key)
                    sub.spillAnchors3D.removeValue(forKey: key)
                    sub.spillWindows3D.removeValue(forKey: key)
                    sub.spillWindows.removeValue(forKey: key)
                    sub.spillWindowErrors3D.removeValue(forKey: key)
                }
                sub.env[key] = v
                i += 2
            }
            return try sub.threeDSpillRangeEndpoint(fargs[fargs.count - 1], nameDepth: nameDepth)
        }
        // M7 lát 228: đầu mút `:` là lời gọi LAMBDA qua tên giữ lambda
        // (`Lam(...)` → `.call`) trả cửa sổ OFFSET/INDEX/TRIMRANGE trên
        // tràn 3D — chuẩn hoá về `.apply` rồi theo nhánh `.apply` dưới
        // (như `lambdaEndpoint` từ lát 227); tên hàm có sẵn không lọt
        // vì `lambdaCallForm` chỉ nhận tên thật sự giữ lambda.
        if case .call = expr, let f = lambdaCallForm(expr) {
            return try threeDSpillRangeEndpoint(f, nameDepth: nameDepth)
        }
        // M7 lát 215: đầu mút `:` là lời gọi LAMBDA trả cửa sổ OFFSET/
        // INDEX trên tràn 3D — `LAMBDA(vung,vung)(OFFSET(S1:S3!A1#,1,0))`
        // ở ngoài `:`; `eval` của lời gọi trả `.array` (giá trị tràn) nên
        // đường `eval` cuối không thấy tham chiếu → #VALUE!; `spillRange`
        // cũng nil vì lời gọi không phải tràn trực tiếp. Nay tính callee
        // thành giá trị lambda rồi ràng buộc tham số như `lambdaEndpoint`
        // (giá trị đã tính vào `env` của bộ đánh giá con + neo/cửa sổ
        // song song), rồi theo đầu mút của thân trong bộ đánh giá con qua
        // đệ quy vào chính hàm này. Callee không phải lambda / thừa đối
        // số / đối số lỗi → nil để đường thường trả lỗi đúng hợp đồng.
        if case .apply(let callee, let argExprs) = expr {
            guard case .lambda(let params, let body, let captured) = eval(callee) else { return nil }
            guard argExprs.count <= params.count else { return nil }
            var values: [EvalValue] = []
            values.reserveCapacity(argExprs.count)
            for a in argExprs {
                let v = eval(a)
                if case .scalar(let cv) = v, case .error = cv { return nil }
                values.append(v)
            }
            let anchors = argExprs.map { branchSpillAnchor(of: $0) }
            let anchors3D = argExprs.map { threeDSpillAnchor(of: $0) }
            let windows3D = argExprs.map { threeDSpillWindows(of: $0) }
            let windows = argExprs.map { spillWindow(of: $0) }
            let windowErrors3D = argExprs.map { threeDSpillWindowError(of: $0) }
            var sub = self
            sub.lambdaDepth += 1
            sub.env = captured
            sub.lambdaParamNames.formUnion(params)
            let padded = values + Array(repeating: EvalValue.omitted, count: params.count - values.count)
            for (p, v) in zip(params, padded) { sub.env[p] = v }
            let paddedAnchors = anchors + Array(repeating: (sheet: String, anchor: CellReference)?.none, count: params.count - values.count)
            for (p, a) in zip(params, paddedAnchors) {
                if let a = a { sub.spillAnchors[p] = a } else { sub.spillAnchors.removeValue(forKey: p) }
            }
            sub.spillAnchors = sub.spillAnchors.filter { sub.env[$0.key] != nil }
            let paddedAnchors3D = anchors3D + Array(repeating: [(sheet: String, ref: CellReference)]?.none, count: params.count - values.count)
            for (p, a) in zip(params, paddedAnchors3D) {
                if let a = a { sub.spillAnchors3D[p] = a } else { sub.spillAnchors3D.removeValue(forKey: p) }
            }
            sub.spillAnchors3D = sub.spillAnchors3D.filter { sub.env[$0.key] != nil }
            let paddedWindows3D = windows3D + Array(repeating: [(sheet: String, range: CellRange)]?.none, count: params.count - values.count)
            for (p, w) in zip(params, paddedWindows3D) {
                if let w = w { sub.spillWindows3D[p] = w } else { sub.spillWindows3D.removeValue(forKey: p) }
            }
            sub.spillWindows3D = sub.spillWindows3D.filter { sub.env[$0.key] != nil }
            let paddedWindows = windows + Array(repeating: (sheet: String, range: CellRange)?.none, count: params.count - values.count)
            for (p, w) in zip(params, paddedWindows) {
                if let w = w { sub.spillWindows[p] = w } else { sub.spillWindows.removeValue(forKey: p) }
            }
            sub.spillWindows = sub.spillWindows.filter { sub.env[$0.key] != nil }
            let paddedWindowErrors3D = windowErrors3D + Array(repeating: String?.none, count: params.count - values.count)
            for (p, e) in zip(params, paddedWindowErrors3D) {
                if let e = e { sub.spillWindowErrors3D[p] = e } else { sub.spillWindowErrors3D.removeValue(forKey: p) }
            }
            sub.spillWindowErrors3D = sub.spillWindowErrors3D.filter { sub.env[$0.key] != nil }
            return try sub.threeDSpillRangeEndpoint(body, nameDepth: nameDepth)
        }
        // Tràn 3D trực tiếp `S1:S3!A1#` / `S1:S3!Tong#` (dạng `.rangeOp`).
        if case .rangeOp(let a, let b) = expr,
           let firstName = threeDFirstSheetName(a),
           case .spill(let inner) = b {
            if case .qualifiedName(let bSheet, let name) = inner,
               let first = context.resolveSheet(firstName),
               let last = context.resolveSheet(bSheet),
               let sheets = threeDSheets(first: first, last: last) {
                var anchors: [(sheet: String, ref: CellReference)] = []
                for sh in sheets {
                    guard let an = threeDSpillNameAnchor(sheet: sh, name: name) else { return nil }
                    anchors.append(an)
                }
                return ThreeDSpillEndpoint(sheets: sheets,
                                           perSheet: try threeDSpillGridsPerSheet(anchors: anchors))
            }
            guard case .cell(let bSheet, let bRef) = inner,
                  let bSheetName = bSheet,
                  let first = context.resolveSheet(firstName),
                  let last = context.resolveSheet(bSheetName),
                  let sheets = threeDSheets(first: first, last: last) else { return nil }
            return ThreeDSpillEndpoint(sheets: sheets,
                                       perSheet: try threeDSpillGridsPerSheet(sheets: sheets, anchor: bRef))
        }
        // M7 lát 155: biến LET/LAMBDA ràng buộc giá trị OFFSET/INDEX trên
        // tràn 3D làm đầu mút `:` — cửa sổ đã ghi khi gán / truyền tham số;
        // lưới đọc lại theo vùng đã ghi. Biến không giữ cửa sổ (mảng /
        // vô hướng / tràn một sheet / tràn 3D trực tiếp) → nil để đường
        // neo `spillAnchors3D` / đường thường xử lý.
        // M7 lát 163: biến giữ lỗi đầu mút (INDEX/OFFSET vượt lưới một
        // sheet) thì ném lại mã đã ghi, như tên trực tiếp làm đầu mút.
        if case .name(let n) = expr, env[n.uppercased()] != nil,
           let code = spillWindowErrors3D[n.uppercased()] {
            throw Abort(value: .error(code))
        }
        if case .name(let n) = expr, env[n.uppercased()] != nil,
           let windows = spillWindows3D[n.uppercased()] {
            return ThreeDSpillEndpoint(sheets: windows.map { $0.sheet },
                                       perSheet: threeDSpillWindowGrids(windows: windows))
        }
        // M7 lát 150: biến LET/LAMBDA ràng buộc tràn 3D làm đầu mút `:` —
        // neo đã ghi trong `spillAnchors3D` khi gán LET / truyền tham số
        // LAMBDA; mỗi sheet dùng neo riêng của nó nên cả tên neo khác ô
        // trên từng sheet cũng gộp được. Biến không giữ tràn 3D (mảng /
        // vô hướng / tràn một sheet) → nil để đường thường xử lý.
        if case .name(let n) = expr, env[n.uppercased()] != nil,
           let anchors = spillAnchors3D[n.uppercased()] {
            return ThreeDSpillEndpoint(sheets: anchors.map { $0.sheet },
                                       perSheet: try threeDSpillGridsPerSheet(anchors: anchors))
        }
        // M7 lát 152: tên có công thức là OFFSET trên tràn 3D làm đầu mút
        // `:` — theo công thức OFFSET của tên rồi đệ quy vào đầu mút của
        // nó (như lát 123 một sheet); `nameOffsetFormula` theo cả chuỗi
        // tên (DichB = Dich3D) và chặn vòng tên (tối đa 8 lớp). Đặt trước
        // đường `threeDSpillAnchors` dưới vì tên OFFSET-tràn không có neo
        // tràn trực tiếp để theo.
        // M7 lát 153: tên có công thức là INDEX trên tràn 3D cũng làm
        // đầu mút `:` được (theo công thức INDEX của tên rồi đệ quy);
        // tên IF/IFS/SWITCH/CHOOSE đã theo được qua `threeDSpillAnchors`
        // ở cuối hàm nên không cần ở đây. `nameDepth` chặn vòng tên
        // INDEX qua nhau (tối đa 8 lớp) — hết thì rơi xuống đường
        // thường, eval trả #REF! qua nameStack như vòng OFFSET.
        // M7 lát 156: tên có công thức là IF/IFS/SWITCH/CHOOSE trên
        // OFFSET/INDEX cũng theo được ở đây — tên OFFSET/INDEX-tràn
        // không có neo trực tiếp, tên nhánh trên OFFSET/INDEX cũng vậy
        // (nhánh OFFSET/INDEX không phải neo); đệ quy vào công thức
        // tên rồi nhánh IF/... chọn nhánh OFFSET/INDEX ở trên.
        // M7 lát 215: tên có công thức là LET hay lời gọi LAMBDA trả
        // cửa sổ OFFSET/INDEX trên tràn 3D cũng theo được ở đây — đệ quy
        // vào công thức tên rồi nhánh LET/.apply mới ở trên.
        // M7 lát 219: tên có công thức là TRIMRANGE trên tràn/cửa sổ
        // tràn 3D cũng theo được ở đây — đệ quy vào công thức tên rồi
        // nhánh TRIMRANGE mới ở trên.
        if case .name(let n) = expr, nameDepth < 8, let nf = nameSpillCallFormula(n),
           case .call(let fn2, _) = nf, ["OFFSET", "INDEX", "IF", "IFS", "SWITCH", "CHOOSE", "LET", "TRIMRANGE"].contains(fn2.uppercased()) {
            return try threeDSpillRangeEndpoint(nf, nameDepth: nameDepth + 1)
        }
        if case .name(let n) = expr, nameDepth < 8, let nf = nameSpillCallFormula(n),
           case .apply = nf {
            return try threeDSpillRangeEndpoint(nf, nameDepth: nameDepth + 1)
        }
        if case .qualifiedName(let sh, let n) = expr, nameDepth < 8,
           let scope = context.resolveSheet(sh), let nf = nameSpillCallFormula(n, scopeSheet: scope),
           case .call(let fn2, _) = nf, ["OFFSET", "INDEX", "IF", "IFS", "SWITCH", "CHOOSE", "LET", "TRIMRANGE"].contains(fn2.uppercased()) {
            return try threeDSpillRangeEndpoint(nf, nameDepth: nameDepth + 1)
        }
        if case .qualifiedName(let sh, let n) = expr, nameDepth < 8,
           let scope = context.resolveSheet(sh), let nf = nameSpillCallFormula(n, scopeSheet: scope),
           case .apply = nf {
            return try threeDSpillRangeEndpoint(nf, nameDepth: nameDepth + 1)
        }
        // M7 lát 219: TRIMRANGE trên tràn/cửa sổ tràn 3D —
        // `TRIMRANGE(S1:S3!A1#)`, `TRIMRANGE(OFFSET(S1:S3!A1#,1,0))`,
        // `TRIMRANGE(IF(TRUE,LAMBDA(vung,vung)(...),0))` — cắt rìa
        // trống trên lưới xếp chồng rồi ánh xạ lại thành cửa sổ theo
        // từng sheet để OFFSET dịch cửa sổ đã cắt như trên cửa sổ
        // thường (lát 138/154/156): TRIMRANGE không cắt gì thì cửa sổ
        // giữ nguyên nên OFFSET sau nó bằng OFFSET trực tiếp; dịch
        // cửa sổ đã cắt đọc ô thật ngoài cửa sổ trên từng sheet qua
        // `threeDSpillOffsetIndexWindows`. Cắt theo đúng hợp đồng
        // của `trimRange` (lát 101): trim_rows/trim_cols 0 = giữ
        // nguyên, 1 = đầu, 2 = cuối, 3 = cả hai đầu; ngoài 0...3 →
        // #VALUE!; vùng toàn trống → #REF!. Đầu trong không phải
        // tràn 3D → nil để đường thường xử lý (TRIMRANGE trên vùng
        // thường / mảng vẫn đi `trimRange` rồi OFFSET thường).
        if case .call(let fname, let fargs) = expr, fname.uppercased() == "TRIMRANGE",
           (1...3).contains(fargs.count),
           let inner = try threeDSpillRangeEndpoint(fargs[0], nameDepth: nameDepth) {
            let trimRows = fargs.count > 1 ? try nm(fargs[1]).rounded(.towardZero) : 3
            let trimCols = fargs.count > 2 ? try nm(fargs[2]).rounded(.towardZero) : 3
            guard trimRows.isFinite, trimCols.isFinite,
                  (0...3).contains(trimRows), (0...3).contains(trimCols) else {
                throw fail(FormulaErrors.value)
            }
            var stacked: [[CellValue]] = []
            var maxCols = 0
            for p in inner.perSheet {
                stacked.append(contentsOf: p.grid)
                maxCols = max(maxCols, p.grid.first?.count ?? 0)
            }
            for i in stacked.indices where stacked[i].count < maxCols {
                while stacked[i].count < maxCols { stacked[i].append(.empty) }
            }
            let nRows = stacked.count, nCols = maxCols
            guard nRows > 0, nCols > 0 else { throw fail(FormulaErrors.value) }
            func isBlank(_ v: CellValue) -> Bool { if case .empty = v { return true }; return false }
            func rowBlank(_ i: Int) -> Bool { stacked[i].allSatisfy(isBlank) }
            func colBlank(_ j: Int) -> Bool { stacked.allSatisfy { isBlank($0[j]) } }
            var r0 = 0, r1 = nRows - 1, c0 = 0, c1 = nCols - 1
            if trimRows == 1 || trimRows == 3 { while r0 <= r1 && rowBlank(r0) { r0 += 1 } }
            if trimRows == 2 || trimRows == 3 { while r1 >= r0 && rowBlank(r1) { r1 -= 1 } }
            if trimCols == 1 || trimCols == 3 { while c0 <= c1 && colBlank(c0) { c0 += 1 } }
            if trimCols == 2 || trimCols == 3 { while c1 >= c0 && colBlank(c1) { c1 -= 1 } }
            guard r0 <= r1, c0 <= c1 else { throw fail(FormulaErrors.ref) }
            var sheets: [String] = []
            var out: [(range: CellRange, grid: [[CellValue]])] = []
            var rowBase = 0
            for (sh, p) in zip(inner.sheets, inner.perSheet) {
                let h = p.grid.count
                let lo = max(r0 - rowBase, 0), hi = min(r1 - rowBase, h - 1)
                let base = rowBase
                rowBase += h
                guard lo <= hi else { continue }
                let range = CellRange(
                    CellReference(column: p.range.start.column + c0, row: p.range.start.row + lo),
                    CellReference(column: p.range.start.column + c1, row: p.range.start.row + hi))
                var grid: [[CellValue]] = []
                for ri in lo...hi {
                    grid.append(Array(stacked[base + ri][c0...c1]))
                }
                sheets.append(sh)
                out.append((range, grid))
            }
            guard !out.isEmpty else { throw fail(FormulaErrors.ref) }
            return ThreeDSpillEndpoint(sheets: sheets, perSheet: out)
        }
        // M7 lát 229: đầu mút `:` là vùng 3D thường — `S1:S3!B5`
        // (`.range3D`) — ghép với đầu tràn 3D bên kia (`S1:S3!A1#`,
        // INDEX/OFFSET/LET/nhánh trên tràn 3D, hay lời gọi LAMBDA qua
        // tên giữ lambda trả TRIMRANGE 3D như lát 227/228): mỗi sheet
        // trong khoảng lấy cùng vùng đó, lưới đọc qua `valueAt` (thấy
        // cả giá trị tràn trong vùng, như `threeDSpillWindowGrids`).
        // Trước lát này `threeDSpillRangeEndpoint` không có nhánh
        // `.range3D` nên mọi `:` dạng này đều rơi về đường thường rồi
        // #VALUE! — kể cả đối chứng trực tiếp không qua tên. Chỉ nhận
        // khi cờ `allowPlain3DRangeEndpoint` bật (đường `:` 3D):
        // OFFSET/INDEX/... qua cùng hàm vẫn nil với vùng thường để
        // `OFFSET(CHOOSE(2,tran,vung-3D),1,0)` giữ #VALUE! như test
        // đã khóa. Khoảng sheet đảo / sheet không tồn tại → nil để
        // đường thường trả #REF! như lát 106; vùng vượt `maxGridCells`
        // → #CALC! như hộp bao vượt ngưỡng ở `threeDSpillRangeOp`.
        if allowPlain3DRangeEndpoint,
           case .range3D(let first, let last, let r) = expr,
           let sheets = threeDSheets(first: first, last: last) {
            let nCells = (r.end.row - r.start.row + 1) * (r.end.column - r.start.column + 1)
            guard nCells <= maxGridCells else { throw fail(FormulaErrors.calc) }
            return ThreeDSpillEndpoint(sheets: sheets,
                                       perSheet: threeDSpillWindowGrids(windows: sheets.map { ($0, r) }))
        }
        // Tràn 3D qua INDIRECT / CHOOSE / tên (lát 140) — M7 lát 151:
        // neo khác ô trên từng sheet cũng gộp được qua
        // `threeDSpillAnchors`.
        if let anchors = threeDSpillAnchors(of: expr) {
            return ThreeDSpillEndpoint(sheets: anchors.map { $0.sheet },
                                       perSheet: try threeDSpillGridsPerSheet(anchors: anchors))
        }
        return nil
    }

    /// Toán tử `:` giữa hai đầu mút tràn 3D (M7 lát 141):
    /// `OFFSET(S1:S3!A1#,r,c):OFFSET(S1:S3!A1#,r2,c2)`,
    /// `S1:S3!A1#:OFFSET(S1:S3!A1#,r,c)`... — hộp bao trên từng sheet
    /// (chuẩn hóa), giá trị lấy từ lưới hai đầu mút trước, rồi lưới tràn
    /// khác trong hộp (`spillOverlay`, lát 125), rồi ô thật; xếp chồng
    /// dọc như `offsetThreeDSpillAnchor` (đệm tới chiều rộng lớn nhất).
    /// Trả nil khi không phải cả hai đầu đều là tràn 3D (để đường `:`
    /// thường xử lý — một đầu tràn 3D + một đầu vùng thường vẫn #VALUE!
    /// như lát 119/122). Hai dãy sheet khác nhau → #VALUE!; tổng hộp bao
    /// vượt `maxGridCells` → #CALC!.
    private func threeDSpillRangeOp(_ a: FormulaExpr, _ b: FormulaExpr) throws -> EvalValue? {
        // M7 lát 141: `S1:S3!A1#:OFFSET(...)` — parser gắn `:` phải chặt
        // hơn `:` trái (lát 124, `finishRef`): cây là
        // `.rangeOp(.cell(S1), .rangeOp(.spill(S3!A1), rest))`, đầu trái
        // thật là tràn 3D `S1:S3!A1#`, đầu phải thật là `rest`. Dựng lại
        // đầu trái đúng dạng rồi đi đường chung dưới. Không phải tràn 3D
        // (vd. `D5:D1#:OFFSET(...)` — "D5" không phải tên sheet) thì
        // `threeDSpillRangeEndpoint` trả nil như cũ, đường `:` thường xử lý.
        // M7 lát 142: ô trái có định rõ sheet (`'My Sheet:S3'!...`) cũng
        // dựng lại như thường — điểm kiểm vẫn là `threeDSpillRangeEndpoint`.
        if case .cell = a,
           case .rangeOp(let bLeft, let bRight) = b,
           case .spill = bLeft {
            return try threeDSpillRangeOp(.rangeOp(a, bLeft), bRight)
        }
        // M7 lát 229: hai đầu mút `:` 3D mới nhận cả vùng 3D thường
        // (`.range3D`) — bật cờ `allowPlain3DRangeEndpoint` trên bản
        // sao riêng để đệ quy trong hàm này thấy, còn `offset()` và
        // các đường khác qua cùng hàm vẫn giữ #VALUE! với vùng thường.
        var ep = self
        ep.allowPlain3DRangeEndpoint = true
        guard let l = try ep.threeDSpillRangeEndpoint(a),
              let r = try ep.threeDSpillRangeEndpoint(b) else { return nil }
        guard l.sheets == r.sheets else { return .scalar(.error(FormulaErrors.value)) }
        var total = 0
        var boxes: [CellRange] = []
        for i in l.sheets.indices {
            let lr = l.perSheet[i].range, rr = r.perSheet[i].range
            let box = CellRange(
                CellReference(column: min(lr.start.column, rr.start.column), row: min(lr.start.row, rr.start.row)),
                CellReference(column: max(lr.end.column, rr.end.column), row: max(lr.end.row, rr.end.row)))
            boxes.append(box)
            total += (box.end.row - box.start.row + 1) * (box.end.column - box.start.column + 1)
            guard total <= maxGridCells else { return .scalar(.error(FormulaErrors.calc)) }
        }
        var maxCols = 0
        for box in boxes { maxCols = max(maxCols, box.end.column - box.start.column + 1) }
        var stacked: [[CellValue]] = []
        for i in l.sheets.indices {
            let sh = l.sheets[i], box = boxes[i]
            let lp = l.perSheet[i], rp = r.perSheet[i]
            let boxOverlay = spillOverlay(sheet: sh, range: box)
            for row in box.start.row...box.end.row {
                var line: [CellValue] = []
                line.reserveCapacity(box.end.column - box.start.column + 1)
                for col in box.start.column...box.end.column {
                    let ref = CellReference(column: col, row: row)
                    if lp.range.contains(ref) {
                        line.append(lp.grid[row - lp.range.start.row][col - lp.range.start.column])
                    } else if rp.range.contains(ref) {
                        line.append(rp.grid[row - rp.range.start.row][col - rp.range.start.column])
                    } else if let sp = boxOverlay[ref] {
                        line.append(sp)
                    } else {
                        line.append(context.cellValue(sheet: sh, ref: ref))
                    }
                }
                while line.count < maxCols { line.append(.empty) }
                stacked.append(line)
            }
        }
        return .array(stacked)
    }

    /// Toán tử vùng `:` (M7 lát 119): `INDEX(...):INDEX(...)` — hai đầu
    /// phải là tham chiếu cùng sheet; kết quả là hộp bao cả hai đầu mút
    /// (chuẩn hóa), như Excel ("one reference to all the cells between
    /// two references") — oracle LO 24.2.7.2 khớp: `INDEX(A1:A10,0):
    /// INDEX(A1:A10,3)` = cả cột A1:A10 (202.75, không phải A1:A3),
    /// `B2:C3:A1` = A1:C3 (135596.5, không phải A1:B2).
    /// - Không dính tràn → trả `.ref` (đọc từ lưới ô như mọi vùng).
    /// - Có đầu mút tràn → trải thành `.array`: ô tràn lấy giá trị từ lưới
    ///   tràn (ô tràn không lưu giá trị vào lưới ô nên `.ref` đọc ra rỗng),
    ///   ô ngoài vùng tràn đọc từ lưới ô; vượt `maxGridCells` → #CALC!.
    /// - Không phải tham chiếu → #VALUE!; hai sheet khác nhau → #VALUE!,
    ///   TRỪ hai đầu mút là ô/vùng viết thẳng có định rõ sheet khác nhau
    ///   thì là tham chiếu 3D (M7 lát 122, Excel `Sheet1!A1:Sheet2!B2` =
    ///   vùng đó trên mọi sheet từ Sheet1 tới Sheet2, thứ tự theo workbook;
    ///   đảo thứ tự sheet → #REF! như lát 106); lỗi vô hướng lan nguyên vẹn.
    /// Giới hạn đã biết: 3D qua `:` trải lưới (tối đa 1M ô như tham chiếu 3D
    /// trần ở ngữ cảnh vô hướng); riêng hàm tổng hợp (SUM/COUNT/...) trải
    /// thưa qua `flatten` nên cột/hàng nguyên 3D vẫn tính được. M7 lát 120:
    /// `OFFSET(D1#,...):...` nay giữ tham chiếu đã dịch qua
    /// `offsetSpillEndpoint`. Nội bộ module (không private)
    /// để `eval` (FormulaEvaluator) gọi.
    func rangeOpValue(_ a: FormulaExpr, _ b: FormulaExpr) -> EvalValue {
        do {
            // M7 lát 134: `S1:S3!A1#` — tham chiếu tràn 3D qua `:` (xem
            // `threeDSpillValue`); không khớp mẫu thì rơi xuống đường thường.
            if let v = threeDSpillValue(a, b) { return v }
            // M7 lát 141: `:` giữa hai đầu mút tràn 3D — OFFSET trên tràn
            // 3D hoặc tràn 3D trực tiếp (xem `threeDSpillRangeOp`).
            if let v = try threeDSpillRangeOp(a, b) { return v }
            guard let l = try rangeEndpoint(a) else { return .scalar(.error(FormulaErrors.value)) }
            guard let r = try rangeEndpoint(b) else { return .scalar(.error(FormulaErrors.value)) }
            if l.sheet.caseInsensitiveCompare(r.sheet) != .orderedSame {
                // M7 lát 122: hai đầu mút là ô/vùng viết thẳng (`.cell`/`.range`)
                // có định rõ sheet khác nhau → tham chiếu 3D. Đầu mút là biểu
                // thức (INDEX/OFFSET/...) hoặc có tràn vẫn #VALUE! như lát 119.
                guard isPlainRefEndpoint(a), isPlainRefEndpoint(b) else {
                    return .scalar(.error(FormulaErrors.value))
                }
                guard let sheets = threeDSheets(first: l.sheet, last: r.sheet) else {
                    return .scalar(.error(FormulaErrors.ref))
                }
                let r0 = min(l.range.start.row, r.range.start.row)
                let c0 = min(l.range.start.column, r.range.start.column)
                let r1 = max(l.range.end.row, r.range.end.row)
                let c1 = max(l.range.end.column, r.range.end.column)
                let box = CellRange(CellReference(column: c0, row: r0),
                                    CellReference(column: c1, row: r1))
                // Đi qua `.range3D` để dùng chung đường `unionValue` (lát 106).
                return eval(.range3D(firstSheet: l.sheet, lastSheet: r.sheet, range: box))
            }
            let r0 = min(l.range.start.row, r.range.start.row)
            let c0 = min(l.range.start.column, r.range.start.column)
            let r1 = max(l.range.end.row, r.range.end.row)
            let c1 = max(l.range.end.column, r.range.end.column)
            let range = CellRange(CellReference(column: c0, row: r0), CellReference(column: c1, row: r1))
            guard l.spillGrid != nil || r.spillGrid != nil else {
                return .ref(sheet: l.sheet, range: range)
            }
            guard (r1 - r0 + 1) * (c1 - c0 + 1) <= maxGridCells else {
                return .scalar(.error(FormulaErrors.calc))
            }
            var out: [[CellValue]] = []
            out.reserveCapacity(r1 - r0 + 1)
            // M7 lát 125: hộp bao `:` còn có thể chứa neo tràn khác ngoài hai
            // đầu mút — phủ lưới tràn của neo trong hộp lên trên giá trị đã lưu.
            let boxOverlay = spillOverlay(sheet: l.sheet, range: range)
            for row in r0...r1 {
                var line: [CellValue] = []
                line.reserveCapacity(c1 - c0 + 1)
                for col in c0...c1 {
                    let ref = CellReference(column: col, row: row)
                    if let g = l.spillGrid, let sr = l.spillRange, sr.contains(ref) {
                        line.append(g[row - sr.start.row][col - sr.start.column])
                    } else if let g = r.spillGrid, let sr = r.spillRange, sr.contains(ref) {
                        line.append(g[row - sr.start.row][col - sr.start.column])
                    } else if let sp = boxOverlay[ref] {
                        line.append(sp)
                    } else {
                        line.append(context.cellValue(sheet: l.sheet, ref: ref))
                    }
                }
                out.append(line)
            }
            return .array(out)
        } catch let abort as Abort {
            return .scalar(abort.value)
        } catch {
            return .scalar(.error(FormulaErrors.value))
        }
    }

    private func choose(_ a: [FormulaExpr]) throws -> EvalValue {
        try need(a, 2...Int.max)
        let i = try nm(a[0]).rounded(.towardZero)
        guard i >= 1, Int(i) < a.count else { throw fail(FormulaErrors.value) }
        return eval(a[Int(i)])
    }

    // MARK: OFFSET / ROW / COLUMN / ROWS / COLUMNS (M7 lát 45, INBOX-MAC #17)

    /// OFFSET(tham_chiếu, hàng, cột, [chiều_cao], [chiều_rộng]): dịch tham chiếu
    /// đi (hàng, cột) rồi đổi kích thước; chiều cao/rộng mặc định giữ nguyên kích
    /// thước tham chiếu. Trả `.ref` nên dùng được làm đối số vùng của SUM/AVERAGE/...
    /// - Tham chiếu phải là ô/vùng/tên vùng (kể cả cột/hàng nguyên); số, chuỗi,
    ///   hằng mảng, lambda trần → #VALUE!; lỗi trong đối số lan truyền nguyên vẹn.
    /// - Hàng/cột cắt về nguyên (hướng 0); chiều cao/rộng ≤ 0 → #VALUE!.
    /// - Vùng kết quả ra ngoài bảng (hàng < 1, cột < 1, vượt hàng/cột tối đa)
    ///   → #REF! (kể cả dịch cả cột A:A xuống 1).
    /// Chưa mô phỏng tính volatile của Excel (engine tính lại toàn bộ công thức
    /// mỗi lần recalculate nên không ảnh hưởng kết quả).
    /// Biểu thức neo tràn của một đối số OFFSET (M7 lát 121): `.spill`
    /// trực tiếp, biến LET/LAMBDA giữ tràn, tên có công thức tràn, tên có
    /// định rõ sheet, `INDIRECT("D1#")`, `CHOOSE(1,D1#)` — đúng các dạng
    /// `offset` đã nhận (lát 113–118) — hoặc OFFSET lồng nhau trên neo tràn
    /// (đệ quy, tối đa 8). Trả nil khi không phải neo tràn, để đường thường
    /// xử lý (vùng thường vẫn là tham chiếu cho OFFSET, còn lại #VALUE!).
    private func spillOffsetAnchorExpr(_ expr: FormulaExpr, depth: Int = 0) throws -> FormulaExpr? {
        switch expr {
        case .spill(let inner):
            return inner
        case .name(let n):
            let key = n.uppercased()
            if env[key] != nil {
                if let anchor = spillAnchors[key] {
                    return .cell(sheet: anchor.sheet, ref: anchor.anchor)
                }
                return nil
            }
            if let inner = spillExpr(ofName: n) { return inner }
            // M7 lát 123: tên có công thức là OFFSET trên tràn — neo là ô
            // neo của OFFSET trong tên (Off = OFFSET(D1#,1,0) → neo D1).
            if let nf = nameOffsetFormula(n), case .call(_, let fargs) = nf, depth < 8 {
                return try spillOffsetAnchorExpr(fargs[0], depth: depth + 1)
            }
            return nil
        case .qualifiedName(let sh, let n):
            guard let scope = context.resolveSheet(sh) else { return nil }
            return spillExpr(ofName: n, scopeSheet: scope)
        case .call(let fname, let fargs):
            if fname.uppercased() == "INDIRECT" {
                return try indirectSpillInner(fargs)
            }
            if fname.uppercased() == "CHOOSE" {
                return try chooseSpillInner(fargs)
            }
            if fname.uppercased() == "OFFSET", fargs.count >= 3, depth < 8 {
                return try spillOffsetAnchorExpr(fargs[0], depth: depth + 1)
            }
            return nil
        default:
            return nil
        }
    }

    /// Dịch/kích thước đã gộp của một OFFSET trên neo tràn (M7 lát 121),
    /// tính từ neo: (tổng hàng, tổng cột, cao, rộng) — cao/rộng nil nghĩa
    /// là mặc định kích thước tràn. Đệ quy khi OFFSET lồng nhiều lớp (tối
    /// đa 8); trả nil khi đối số đầu không phải neo tràn. Chỉ gộp số học;
    /// việc kiểm lỗi từng lớp do `flattenNestedSpillOffset` đánh giá OFFSET
    /// trong trước.
    private func nestedSpillOffsetShift(_ expr: FormulaExpr, depth: Int = 0) throws -> (dRows: Double, dCols: Double, height: Double?, width: Double?)? {
        guard case .call(let fname, let fargs) = expr, fname.uppercased() == "OFFSET",
              fargs.count >= 3, depth < 8 else { return nil }
        let inner: (dRows: Double, dCols: Double, height: Double?, width: Double?)
        if case .call(let fname2, _) = fargs[0], fname2.uppercased() == "OFFSET" {
            guard let s = try nestedSpillOffsetShift(fargs[0], depth: depth + 1) else { return nil }
            inner = s
        } else if case .name(let n) = fargs[0], let nf = nameOffsetFormula(n),
                  let s = try nestedSpillOffsetShift(nf, depth: depth + 1) {
            // M7 lát 123: đối số đầu là tên có công thức OFFSET trên tràn —
            // dịch trong tên gộp vào như OFFSET lồng trực tiếp (OffC =
            // OFFSET(Off,1,0) thì OFFSET(OffC,1,0) ≡ OFFSET(D1#,2,0)).
            inner = s
        } else if case .qualifiedName(let sh, let n) = fargs[0],
                  let scope = context.resolveSheet(sh),
                  let nf = nameOffsetFormula(n, scopeSheet: scope),
                  let s = try nestedSpillOffsetShift(nf, depth: depth + 1) {
            inner = s
        } else {
            guard try spillOffsetAnchorExpr(fargs[0]) != nil else { return nil }
            inner = (0, 0, nil, nil)
        }
        let dRows = inner.dRows + (try nm(fargs[1]).rounded(.towardZero))
        let dCols = inner.dCols + (try nm(fargs[2]).rounded(.towardZero))
        let height = fargs.count > 3 ? try nm(fargs[3]).rounded(.towardZero) : inner.height
        let width = fargs.count > 4 ? try nm(fargs[4]).rounded(.towardZero) : inner.width
        return (dRows, dCols, height, width)
    }

    /// Công thức OFFSET của một tên định nghĩa (M7 lát 123): tên có công thức
    /// là `OFFSET(<dạng tràn>,...)` — theo chuỗi tên trần như `spillExpr`
    /// (tối đa 8 bước, vòng tên → nil); trả biểu thức OFFSET đó. Không phải
    /// OFFSET (vd. =SEQUENCE(3), =D1#) → nil để đường thường xử lý.
    /// Dùng để OFFSET/`:` trên tên OFFSET-tràn dịch trên lưới tràn như
    /// OFFSET trực tiếp (lát 113) thay vì chỉ thấy `.array` → #VALUE!.
    private func nameOffsetFormula(_ name: String, scopeSheet: String? = nil) -> FormulaExpr? {
        var seen: Set<String> = []
        var current = name.uppercased()
        let scope = scopeSheet
        for _ in 0..<8 {
            guard seen.insert(current).inserted else { return nil }
            let ex: FormulaExpr?
            if let s = scope { ex = context.definedNameExpr(scopeSheet: s, name: current) }
            else { ex = context.definedNameExpr(current) }
            guard let e = ex else { return nil }
            switch e {
            case .name(let n):
                current = n.uppercased()
                continue
            case .call(let fname, _) where fname.uppercased() == "OFFSET":
                return e
            default: return nil
            }
        }
        return nil
    }

    /// Công thức gọi hàm của một tên (M7 lát 153) — như
    /// `nameOffsetFormula` nhưng trả công thức khi đích là BẤT KỲ lời
    /// gọi hàm nào (không chỉ OFFSET): theo chuỗi bí danh `.name`, chặn
    /// vòng tên (tối đa 8 lớp); tên là tràn trực tiếp / hằng / vùng →
    /// nil để đường khác xử lý. Dùng cho đầu mút `:` qua tên có công
    /// thức INDEX (OFFSET đã có `nameOffsetFormula` riêng).
    /// M7 lát 214: lời gọi LAMBDA (`LAMBDA(...)(...)`, `.apply`) cũng
    /// là lời gọi hàm nên trả luôn — các điểm dùng cũ chỉ khớp
    /// `case .call` nên `.apply` qua đó vẫn nil như trước; chỉ
    /// `spillWindow`/`rangeEndpoint`/`spillRange` (lát 214) theo thêm.
    private func nameSpillCallFormula(_ name: String, scopeSheet: String? = nil) -> FormulaExpr? {
        var seen: Set<String> = []
        var current = name.uppercased()
        let scope = scopeSheet
        for _ in 0..<8 {
            guard seen.insert(current).inserted else { return nil }
            let ex: FormulaExpr?
            if let s = scope { ex = context.definedNameExpr(scopeSheet: s, name: current) }
            else { ex = context.definedNameExpr(current) }
            guard let e = ex else { return nil }
            switch e {
            case .name(let n):
                current = n.uppercased()
                continue
            case .call:
                return e
            case .apply:
                return e
            default: return nil
            }
        }
        return nil
    }

    /// Gộp OFFSET lồng nhau trên neo tràn thành một OFFSET duy nhất trên neo
    /// (M7 lát 121): `OFFSET(OFFSET(D1#,r1,c1,h1,w1),r2,c2,h2,w2)` ≡
    /// `OFFSET(D1#,r1+r2,c1+c2,h2 ?? h1,w2 ?? w1)` — như Excel, OFFSET trong
    /// trả tham chiếu nên OFFSET ngoài dịch tiếp trên cùng lưới tràn. Trả
    /// (biểu thức neo, mảng đối số đã gộp) để `offset`/`offsetSpillEndpoint`
    /// dùng chung; nil khi đối số đầu không phải OFFSET trên neo tràn.
    /// - Đánh giá OFFSET trong trước: lỗi của nó lan nguyên vẹn (kể cả khi
    ///   gộp lại thì hợp lệ — vd. trong vượt biên nhưng ngoài dịch về);
    ///   trả `.ref` (vùng thường) → nil để đường thường xử lý.
    /// - M7 lát 123: `nameDepth` chặn vòng tên OFFSET qua nhau (OffA =
    ///   OFFSET(OffB,...), OffB = OFFSET(OffA,...)) — hết 8 lớp thì nil để
    ///   đường thường cho eval trả #REF! qua nameStack.
    private func flattenNestedSpillOffset(_ a: [FormulaExpr], nameDepth: Int = 0) throws -> (anchor: FormulaExpr, args: [FormulaExpr])? {
        guard case .call(let fname, let fargs) = a[0], fname.uppercased() == "OFFSET", fargs.count >= 3 else { return nil }
        let innerVal = try offset(fargs, nameDepth: nameDepth)
        guard case .array = innerVal else { return nil }
        guard let anchor = try spillOffsetAnchorExpr(fargs[0]),
              let inner = try nestedSpillOffsetShift(a[0]) else { return nil }
        let dRows = inner.dRows + (try nm(a[1]).rounded(.towardZero))
        let dCols = inner.dCols + (try nm(a[2]).rounded(.towardZero))
        var args: [FormulaExpr] = [anchor, .number(dRows), .number(dCols)]
        if a.count > 3 {
            args.append(a[3])
        } else if let h = inner.height {
            args.append(.number(h))
        }
        if a.count > 4 {
            args.append(a[4])
        } else if let w = inner.width {
            args.append(.number(w))
        }
        return (anchor, args)
    }

    /// Dịch/kích thước đã gộp của một OFFSET lồng nhau trên neo tràn 3D
    /// (M7 lát 144): `OFFSET(OFFSET(S1:S3!A1#,r1,c1,h1,w1),r2,c2,h2,w2)`
    /// ≡ `OFFSET(S1:S3!A1#,r1+r2,c1+c2,h2 ?? h1,w2 ?? w1)` — như
    /// `nestedSpillOffsetShift` (lát 121) nhưng neo là tràn 3D qua
    /// `threeDSpillAnchors` (trực tiếp / INDIRECT / CHOOSE / tên giữ tràn
    /// 3D — neo riêng từng sheet, lát 151). Đệ quy tối đa 8 lớp như các
    /// chuỗi khác; trả nil khi biểu thức không phải OFFSET trên tràn 3D.
    private func nestedThreeDSpillOffsetShift(_ expr: FormulaExpr, depth: Int = 0) throws -> (anchors: [(sheet: String, ref: CellReference)], dRows: Double, dCols: Double, height: Double?, width: Double?)? {
        guard case .call(let fname, let fargs) = expr, fname.uppercased() == "OFFSET",
              fargs.count >= 3, depth < 8 else {
            // M7 lát 152: tên có công thức là OFFSET trên tràn 3D — theo
            // công thức OFFSET của tên rồi gộp tiếp (như lát 123 một
            // sheet); `nameOffsetFormula` chặn vòng tên (tối đa 8 lớp).
            if case .name(let n) = expr, depth < 8, let nf = nameOffsetFormula(n) {
                return try nestedThreeDSpillOffsetShift(nf, depth: depth + 1)
            }
            if case .qualifiedName(let sh, let n) = expr, depth < 8,
               let scope = context.resolveSheet(sh), let nf = nameOffsetFormula(n, scopeSheet: scope) {
                return try nestedThreeDSpillOffsetShift(nf, depth: depth + 1)
            }
            guard let anchors = threeDSpillAnchors(of: expr) else { return nil }
            return (anchors, 0, 0, nil, nil)
        }
        guard let inner = try nestedThreeDSpillOffsetShift(fargs[0], depth: depth + 1) else { return nil }
        let dRows = inner.dRows + (try nm(fargs[1]).rounded(.towardZero))
        let dCols = inner.dCols + (try nm(fargs[2]).rounded(.towardZero))
        let height = fargs.count > 3 ? try nm(fargs[3]).rounded(.towardZero) : inner.height
        let width = fargs.count > 4 ? try nm(fargs[4]).rounded(.towardZero) : inner.width
        return (inner.anchors, dRows, dCols, height, width)
    }

    /// Gộp OFFSET lồng nhau trên neo tràn 3D thành một OFFSET duy nhất trên
    /// neo (M7 lát 144) — như `flattenNestedSpillOffset` (lát 121) nhưng
    /// cho tràn 3D: trả (neo riêng từng sheet, mảng đối số đã gộp) để
    /// `offset` / `threeDSpillRangeEndpoint` dùng chung; nil khi đối số
    /// đầu không phải OFFSET trên tràn 3D. Ô neo trong đối số đã gộp chỉ
    /// là chỗ giữ (lát 151: `offsetThreeDSpillAnchors` không đọc `a[0]`).
    /// - Đánh giá OFFSET trong trước: lỗi của nó lan nguyên vẹn (kể cả khi
    ///   gộp lại thì hợp lệ — vd. trong vượt biên nhưng ngoài dịch về);
    ///   trả `.ref` (vùng thường) → nil để đường thường xử lý.
    /// - M7 lát 152: `nameDepth` chặn vòng tên OFFSET qua nhau (DichA =
    ///   OFFSET(DichB,...), DichB = OFFSET(DichA,...)) — hết 8 lớp thì
    ///   nil để đường thường cho eval trả #REF! qua nameStack (như lát
    ///   123 một sheet).
    private func flattenNestedThreeDSpillOffset(_ a: [FormulaExpr], nameDepth: Int = 0) throws -> (anchors: [(sheet: String, ref: CellReference)], args: [FormulaExpr])? {
        // M7 lát 152: đối số đầu là tên có công thức OFFSET trên tràn 3D
        // — theo công thức OFFSET của tên rồi gộp như OFFSET lồng nhau.
        if case .name(let n) = a[0], nameDepth < 8, let nf = nameOffsetFormula(n) {
            return try flattenNestedThreeDSpillOffset([nf] + Array(a.dropFirst()), nameDepth: nameDepth + 1)
        }
        if case .qualifiedName(let sh, let n) = a[0], nameDepth < 8,
           let scope = context.resolveSheet(sh), let nf = nameOffsetFormula(n, scopeSheet: scope) {
            return try flattenNestedThreeDSpillOffset([nf] + Array(a.dropFirst()), nameDepth: nameDepth + 1)
        }
        guard case .call(let fname, let fargs) = a[0], fname.uppercased() == "OFFSET", fargs.count >= 3 else { return nil }
        let innerVal = try offset(fargs)
        guard case .array = innerVal else { return nil }
        guard let base = try nestedThreeDSpillOffsetShift(a[0]),
              let firstAnchor = base.anchors.first else { return nil }
        let dRows = base.dRows + (try nm(a[1]).rounded(.towardZero))
        let dCols = base.dCols + (try nm(a[2]).rounded(.towardZero))
        var args: [FormulaExpr] = [.cell(sheet: nil, ref: firstAnchor.ref), .number(dRows), .number(dCols)]
        if a.count > 3 {
            args.append(a[3])
        } else if let h = base.height {
            args.append(.number(h))
        }
        if a.count > 4 {
            args.append(a[4])
        } else if let w = base.width {
            args.append(.number(w))
        }
        return (base.anchors, args)
    }

    private func offset(_ a: [FormulaExpr], nameDepth: Int = 0) throws -> EvalValue {
        try need(a, 3...5)
        // M7 lát 138: OFFSET trên tràn 3D `S1:S3!A1#` / `'S1:S3'!A1#` —
        // dịch neo trên từng sheet rồi xếp chồng (xem
        // `offsetThreeDSpillAnchors`); M7 lát 151: neo riêng từng sheet
        // (`S1:S3!Tong#` với Tong khác ô) cũng dịch được qua
        // `threeDSpillAnchors`. Không phải tràn 3D thì các nhánh dưới xử
        // lý như cũ (kể cả đảo thứ tự sheet → đường thường cho #REF! qua
        // `threeDSpillValue`).
        if let anchors = threeDSpillAnchors(of: a[0]) {
            return try offsetThreeDSpillAnchors(anchors: anchors, a)
        }
        // M7 lát 144: OFFSET lồng nhau trên tràn 3D — OFFSET(OFFSET(S1:S3!A1#,...),...)
        // OFFSET trong trả mảng xếp chồng nên OFFSET ngoài chỉ thấy mảng → #VALUE!;
        // nay gộp thành một lần dịch trên lưới neo qua `flattenNestedThreeDSpillOffset`.
        // Không phải tràn 3D → nil, rơi xuống đường thường (lát 121 xử lý tràn một sheet).
        if case .call(let fname, _) = a[0], fname.uppercased() == "OFFSET",
           let flat = try flattenNestedThreeDSpillOffset(a) {
            return try offsetThreeDSpillAnchors(anchors: flat.anchors, flat.args)
        }
        // M7 lát 158: OFFSET lồng nhau trên OFFSET qua tên-nhánh / INDEX /
        // IF / biến giữ cửa sổ tràn 3D — `flattenNestedThreeDSpillOffset`
        // không theo được tên IF (lát 157) nên gộp thất bại; nay đệ quy
        // qua `threeDSpillRangeEndpoint` của OFFSET trong rồi dịch cửa sổ
        // đã chọn như OFFSET trên INDEX (lát 154). OFFSET lồng nhau trên
        // tràn trực tiếp đã bắt ở `flatten` trên nên nhánh này chỉ chạy
        // khi gộp thất bại. Lỗi của OFFSET trong lan nguyên vẹn qua
        // `flatten` (đánh giá trước).
        if case .call(let fname0, _) = a[0], fname0.uppercased() == "OFFSET",
           let inner = try threeDSpillRangeEndpoint(a[0]) {
            let windows = try threeDSpillOffsetIndexWindows(inner: inner, a)
            return stackThreeDSpillWindows(windows)
        }
        // M7 lát 154: OFFSET trên INDEX của tràn 3D — dịch cửa sổ INDEX đã
        // chọn trên từng sheet rồi xếp chồng như OFFSET trên tràn 3D (lát
        // 138); đệ quy qua `threeDSpillRangeEndpoint` nên INDEX lồng nhau /
        // INDEX trên OFFSET/IF/tên cũng theo được.
        if case .call(let fname0, _) = a[0], fname0.uppercased() == "INDEX",
           let inner = try threeDSpillRangeEndpoint(a[0]) {
            let windows = try threeDSpillOffsetIndexWindows(inner: inner, a)
            var stacked: [[CellValue]] = []
            var maxCols = 0
            for p in windows {
                stacked.append(contentsOf: p.grid)
                maxCols = max(maxCols, p.grid.first?.count ?? 0)
            }
            for i in stacked.indices where stacked[i].count < maxCols {
                while stacked[i].count < maxCols { stacked[i].append(.empty) }
            }
            return .array(stacked)
        }
        // M7 lát 156: OFFSET trên IF/IFS/SWITCH/CHOOSE mà nhánh được chọn
        // là OFFSET/INDEX trên tràn 3D — dịch cửa sổ của nhánh được chọn
        // như OFFSET trên INDEX (lát 154); đệ quy qua
        // `threeDSpillRangeEndpoint` nên IF lồng nhau / IF trên tên giữ
        // cửa sổ cũng theo được. Nhánh là tràn 3D trực tiếp đã bắt ở
        // `threeDSpillAnchors` trên nên nhánh này chỉ chạy khi neo không
        // bắt được (OFFSET/INDEX/cửa sổ).
        if case .call(let fname0, _) = a[0], ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname0.uppercased()),
           let inner = try threeDSpillRangeEndpoint(a[0]) {
            let windows = try threeDSpillOffsetIndexWindows(inner: inner, a)
            return stackThreeDSpillWindows(windows)
        }
        // M7 lát 215: OFFSET trên LET / lời gọi LAMBDA trả cửa sổ
        // OFFSET/INDEX trên tràn 3D — dịch cửa sổ đã chọn như OFFSET trên
        // IF (lát 156); đệ quy qua `threeDSpillRangeEndpoint` nên LET
        // lồng nhau / LET trên tên giữ cửa sổ cũng theo được. Đối số đầu
        // là tràn 3D trực tiếp đã bắt ở `threeDSpillAnchors` trên nên
        // nhánh này chỉ chạy khi neo không bắt được (cửa sổ).
        if case .call(let fname0, _) = a[0], fname0.uppercased() == "LET",
           let inner = try threeDSpillRangeEndpoint(a[0]) {
            let windows = try threeDSpillOffsetIndexWindows(inner: inner, a)
            return stackThreeDSpillWindows(windows)
        }
        if case .apply = a[0],
           let inner = try threeDSpillRangeEndpoint(a[0]) {
            let windows = try threeDSpillOffsetIndexWindows(inner: inner, a)
            return stackThreeDSpillWindows(windows)
        }
        // M7 lát 228: OFFSET trên lời gọi LAMBDA qua tên giữ lambda trả
        // cửa sổ TRIMRANGE trên tràn 3D — `OFFSET(Lam(TRIMRANGE(
        // S1:S3!A1#)),1,0)` với Lam là tên giữ lambda (`.call`, qua
        // `lambdaCallForm`) — dịch cửa sổ đã chọn như OFFSET trên lời
        // gọi `.apply` (lát 215); nhánh này chỉ chạy khi đầu mút là
        // tràn 3D (một sheet đã có nhánh `lambdaEndpoint` dưới).
        if case .call = a[0], let f = lambdaCallForm(a[0]),
           let inner = try threeDSpillRangeEndpoint(f) {
            let windows = try threeDSpillOffsetIndexWindows(inner: inner, a)
            return stackThreeDSpillWindows(windows)
        }
        // M7 lát 293: OFFSET trên tên giữ lời gọi LAMBDA trả cửa sổ 3D
        // (Win3D = LamRow(S1:S3!A1#)) — giải tên ra công thức rồi chuẩn
        // hoá về `.apply` như nhánh lát 228 cho lời gọi trực tiếp; tên
        // có định rõ sheet cũng theo như vậy.
        if case .name(let n) = a[0],
           let nf = nameSpillCallFormula(n),
           let f = lambdaCallForm(nf),
           let inner = try threeDSpillRangeEndpoint(f) {
            let windows = try threeDSpillOffsetIndexWindows(inner: inner, a)
            return stackThreeDSpillWindows(windows)
        }
        if case .qualifiedName(let sh, let n) = a[0],
           let scope = context.resolveSheet(sh),
           let nf = nameSpillCallFormula(n, scopeSheet: scope),
           let f = lambdaCallForm(nf),
           let inner = try threeDSpillRangeEndpoint(f) {
            let windows = try threeDSpillOffsetIndexWindows(inner: inner, a)
            return stackThreeDSpillWindows(windows)
        }
        // M7 lát 219: OFFSET trên TRIMRANGE của tràn/cửa sổ tràn 3D —
        // `OFFSET(TRIMRANGE(S1:S3!A1#),...)`,
        // `OFFSET(TRIMRANGE(IF(TRUE,LAMBDA(vung,vung)(OFFSET(...)),0)),...)`
        // — TRIMRANGE trả `.array` nên đường thường cho #VALUE!; nay
        // dịch cửa sổ đã cắt qua `threeDSpillRangeEndpoint` (lát 219)
        // như OFFSET trên INDEX (lát 154). TRIMRANGE trên vùng thường /
        // mảng / tràn một sheet vẫn đi đường thường (đầu mút nil → rơi
        // xuống dưới); lỗi của TRIMRANGE trong lan nguyên vẹn qua đầu mút.
        if case .call(let fname0, _) = a[0], fname0.uppercased() == "TRIMRANGE",
           let inner = try threeDSpillRangeEndpoint(a[0]) {
            let windows = try threeDSpillOffsetIndexWindows(inner: inner, a)
            return stackThreeDSpillWindows(windows)
        }
        // M7 lát 227: OFFSET trên lời gọi LAMBDA trả TRIMRANGE/cửa sổ một
        // sheet — `OFFSET(LAMBDA(v,TRIMRANGE(v))(TRIMRANGE(S1!A1#)),1,0)`
        // hay `OFFSET(Lam(TRIMRANGE(S1!A1#)),1,0)` với Lam là tên giữ
        // lambda (`.call`, qua `lambdaCallForm`). Lời gọi trả `.array`
        // nên đường thường cho #VALUE!; nay theo đầu mút của thân đã
        // ràng buộc tham số qua `lambdaEndpoint` rồi dịch cửa sổ như
        // OFFSET trên cửa sổ LET (`offsetWindowValue`, lát 203). Chỉ khi
        // đầu mút có lưới tràn (`spillGrid != nil`); thân trả vùng thường
        // → nil để đường thường xử lý (OFFSET trên vùng thường vốn là
        // `.ref`). Tràn 3D đã bắt ở nhánh `.apply` 3D trên nên nhánh này
        // chỉ chạy khi đầu mút một sheet.
        // M7 lát 231: thân là OFFSET/INDEX trên tràn thì `range` của đầu
        // mút đã dịch (vd. OFFSET(v,1,0) → A2:A3) nhưng `spillGrid` vẫn
        // là lưới NEO chưa dịch (A1:A3) — `:` cần lưới neo để trải giá
        // trị ngoài cửa sổ (lát 120), còn `offsetWindowValue` căn lưới
        // theo đầu cửa sổ nên đọc lệch hàng (OFFSET(LamOff(S1!A1#),1,0)
        // trả 5 thay vì 3). Nay cắt lưới theo đúng `range` qua
        // `indexSpillWindowGrid` (lát 205) trước khi dịch; thân
        // TRIMRANGE có `range` = `spillRange` nên cắt là đồng nhất,
        // hành vi cũ giữ nguyên.
        if let ep = try lambdaEndpoint(a[0]), ep.spillGrid != nil,
           let grid = indexSpillWindowGrid(ep) {
            return try offsetWindowValue(window: (ep.sheet, ep.range), grid: grid, a)
        }
        // M7 lát 113: OFFSET trên vùng tràn D1# — tham chiếu tràn là tham chiếu
        // hợp lệ trong Excel nên OFFSET nhận như mọi tham chiếu khác.
        if case .spill(let inner) = a[0] {
            return try offsetSpillAnchor(inner, a)
        }
        // M7 lát 114: OFFSET trên biến LET/LAMBDA giữ vùng tràn — biến vẫn
        // trỏ neo tràn đã ghi trong `spillAnchors` (FormulaEvaluator) nên
        // dịch trên lưới tràn như OFFSET(D1#,...) qua `offsetSpillAnchor`
        // (lát 113). Chỉ khi tên thật sự là biến trong phạm vi: neo của tên
        // ngoài phạm vi từ vựng đã bị cắt ở applyLambdaValues nên không lọt.
        // Biến LET/LAMBDA che tên định nghĩa cùng tên (lát 17): biến không
        // giữ tràn thì rơi xuống eval thường (mảng/vô hướng → #VALUE!),
        // không được dùng nhầm neo của tên định nghĩa (lát 115).
        if case .name(let n) = a[0] {
            let key = n.uppercased()
            if env[key] != nil {
                // M7 lát 163: biến giữ lỗi đầu mút (INDEX/OFFSET vượt lưới
                // một sheet) thì ném lại mã đã ghi, như OFFSET trên tên
                // trực tiếp — thay vì rơi về vô hướng rồi #VALUE!.
                if let code = spillWindowErrors3D[key] {
                    throw Abort(value: .error(code))
                }
                // M7 lát 155: OFFSET trên biến LET/LAMBDA giữ cửa sổ tràn
                // 3D — dịch cửa sổ đã ghi rồi xếp chồng như OFFSET trên
                // INDEX của tràn 3D (lát 154).
                if let windows = spillWindows3D[key] {
                    let inner = ThreeDSpillEndpoint(sheets: windows.map { $0.sheet },
                                                    perSheet: threeDSpillWindowGrids(windows: windows))
                    let shifted = try threeDSpillOffsetIndexWindows(inner: inner, a)
                    return stackThreeDSpillWindows(shifted)
                }
                // M7 lát 203: OFFSET trên biến LET/LAMBDA giữ cửa sổ một
                // sheet — dịch cửa sổ đã ghi (lưới là giá trị mảng đã
                // gán) như OFFSET trên cửa sổ tràn 3D ở trên; biến giữ
                // tràn trực tiếp vẫn đi nhánh `spillAnchors` dưới.
                if let w = spillWindows[key], case .array(let grid) = eval(.name(n)) {
                    return try offsetWindowValue(window: w, grid: grid, a)
                }
                if let anchor = spillAnchors[key] {
                    return try offsetSpillAnchor(.cell(sheet: anchor.sheet, ref: anchor.anchor), a)
                }
            } else if let inner = spillExpr(ofName: n) {
                // M7 lát 115: OFFSET qua tên có công thức là `=D1#` — tên
                // giữ tham chiếu tràn nên dịch trên lưới tràn như
                // OFFSET(D1#,...); tên có công thức khác (vd. =SEQUENCE(3))
                // chỉ trả mảng nên vẫn #VALUE! như Excel.
                return try offsetSpillAnchor(inner, a)
            } else if nameDepth < 8, let nf = nameOffsetFormula(n),
                      let flat = try flattenNestedSpillOffset([nf] + Array(a.dropFirst()), nameDepth: nameDepth + 1) {
                // M7 lát 123: OFFSET qua tên có công thức là OFFSET trên tràn
                // (Off = OFFSET(D1#,1,0)) — gộp dịch ngoài vào dịch trong tên
                // như OFFSET lồng nhau (lát 121); lỗi của OFFSET trong lan
                // nguyên vẹn qua `flattenNestedSpillOffset`.
                return try offsetSpillAnchor(flat.anchor, flat.args)
            } else if nameDepth < 8, let nf = nameOffsetFormula(n),
                      let flat = try flattenNestedThreeDSpillOffset([nf] + Array(a.dropFirst()), nameDepth: nameDepth + 1) {
                // M7 lát 152: OFFSET qua tên có công thức là OFFSET trên tràn
                // 3D (Dich3D = OFFSET(S1:S3!A1#,1,0)) — gộp dịch ngoài vào
                // dịch trong tên như OFFSET lồng nhau (lát 144); lỗi của
                // OFFSET trong lan nguyên vẹn qua
                // `flattenNestedThreeDSpillOffset`.
                return try offsetThreeDSpillAnchors(anchors: flat.anchors, flat.args)
            } else if nameDepth < 8, let nf = nameOffsetFormula(n),
                      let w = try offsetCallWindow(of: nf, depth: nameDepth + 1) {
                // M7 lát 206: OFFSET qua tên có công thức là
                // OFFSET(INDEX(...)) trên tràn (OffIdx =
                // OFFSET(INDEX(AC1#,0,1),0,0)) — flatten (lát 121/123)
                // không gộp được vì neo trong là INDEX
                // (`spillOffsetAnchorExpr` không theo INDEX); nay dịch
                // cửa sổ đã dịch của tên qua `offsetWindowValue` như
                // OFFSET trên nhánh INDEX (lát 205). OFFSET trên tên
                // OFFSET neo tràn trực tiếp đã bắt ở `flatten` trên nên
                // nhánh này chỉ chạy khi gộp thất bại; lỗi của OFFSET
                // trong tên lan nguyên vẹn qua `offsetCallWindow`.
                return try offsetWindowValue(window: (w.sheet, w.range), grid: w.grid, a)
            } else if nameOffsetFormula(n) == nil, let inner = try threeDSpillRangeEndpoint(.name(n)) {
                // M7 lát 156: OFFSET qua tên có công thức là IF/IFS/SWITCH/
                // CHOOSE/INDEX trên OFFSET/INDEX tràn 3D — dịch cửa sổ của
                // nhánh được chọn như OFFSET trên INDEX (lát 154). Tên giữ
                // tràn trực tiếp đã bắt ở `threeDSpillAnchors` trên nên
                // nhánh này chỉ chạy khi neo không bắt được. Chỉ vào khi
                // công thức tên KHÔNG phải OFFSET: tên OFFSET đã có đường
                // flatten riêng (lát 123/144/152) — vào lại qua đầu mút
                // sẽ reset `nameDepth` và vòng tên OFFSET qua nhau
                // (DichA↔DichB2) đệ quy vô hạn tới tràn stack.
                let windows = try threeDSpillOffsetIndexWindows(inner: inner, a)
                return stackThreeDSpillWindows(windows)
            } else if nameDepth < 8, let nf = nameSpillCallFormula(n),
                      isTrimRangeWindowFormula(nf),
                      let w = spillWindow(of: nf, depth: nameDepth + 1),
                      case .array(let grid) = eval(.name(n)) {
                // M7 lát 221: OFFSET qua tên có công thức là TRIMRANGE
                // trên tràn/cửa sổ một sheet (TrimS1 = TRIMRANGE(S1!A1#))
                // hay LET giữ TRIMRANGE đó — dịch cửa sổ đã cắt qua
                // `offsetWindowValue` như OFFSET trên biến giữ cửa sổ
                // (lát 203). Tên TRIMRANGE tràn 3D đã bắt ở nhánh 3D
                // trên; tên TRIMRANGE trên vùng thường trả `.ref` nên
                // rơi xuống đường thường ở dưới. Lỗi của TRIMRANGE trong
                // lan nguyên vẹn qua đầu mút (`spillWindow`/`eval`).
                return try offsetWindowValue(window: w, grid: grid, a)
            } else if nameDepth < 8, let nf = nameSpillCallFormula(n),
                      let f = lambdaCallForm(nf),
                      let w = spillWindow(of: f, depth: nameDepth + 1),
                      case .array(let grid) = eval(.name(n)) {
                // M7 lát 277: OFFSET qua tên có công thức là lời gọi
                // LAMBDA qua tên giữ lambda trả cửa sổ (Win =
                // LamRow(S1!A1#)) — dịch cửa sổ của lời gọi qua
                // `offsetWindowValue` như tên TRIMRANGE (lát 221).
                // Tên giữ cửa sổ 3D đã bắt ở nhánh 3D trên; tên giữ
                // vùng thường trả `.ref` nên rơi xuống đường thường ở
                // dưới. Lỗi của lời gọi trong lan nguyên vẹn qua
                // `spillWindow`/`eval` (neo không tràn → #VALUE!,
                // bị chặn → #SPILL!).
                return try offsetWindowValue(window: w, grid: grid, a)
            }
        }
        // M7 lát 115: tên có định rõ sheet, vd. Data!Alias với Alias = D1#.
        if case .qualifiedName(let sh, let n) = a[0],
           let scope = context.resolveSheet(sh),
           let inner = spillExpr(ofName: n, scopeSheet: scope) {
            return try offsetSpillAnchor(inner, a)
        }
        // M7 lát 123: tên có định rõ sheet mà công thức là OFFSET trên tràn.
        if case .qualifiedName(let sh, let n) = a[0],
           let scope = context.resolveSheet(sh),
           nameDepth < 8, let nf = nameOffsetFormula(n, scopeSheet: scope),
           let flat = try flattenNestedSpillOffset([nf] + Array(a.dropFirst()), nameDepth: nameDepth + 1) {
            return try offsetSpillAnchor(flat.anchor, flat.args)
        }
        // M7 lát 152: tên có định rõ sheet mà công thức là OFFSET trên tràn 3D.
        if case .qualifiedName(let sh, let n) = a[0],
           let scope = context.resolveSheet(sh),
           nameDepth < 8, let nf = nameOffsetFormula(n, scopeSheet: scope),
           let flat = try flattenNestedThreeDSpillOffset([nf] + Array(a.dropFirst()), nameDepth: nameDepth + 1) {
            return try offsetThreeDSpillAnchors(anchors: flat.anchors, flat.args)
        }
        // M7 lát 206: tên có định rõ sheet mà công thức là
        // OFFSET(INDEX(...)) trên tràn — như nhánh `.name` trên.
        if case .qualifiedName(let sh, let n) = a[0],
           let scope = context.resolveSheet(sh),
           nameDepth < 8, let nf = nameOffsetFormula(n, scopeSheet: scope),
           let w = try offsetCallWindow(of: nf, depth: nameDepth + 1) {
            return try offsetWindowValue(window: (w.sheet, w.range), grid: w.grid, a)
        }
        // M7 lát 222: tên có định rõ sheet mà công thức là IF/IFS/SWITCH/
        // CHOOSE/INDEX/TRIMRANGE trên tràn 3D — như nhánh `.name` (lát
        // 156): dịch cửa sổ của nhánh được chọn như OFFSET trên INDEX
        // (lát 154). Chỉ vào khi công thức tên KHÔNG phải OFFSET: tên
        // OFFSET đã có đường flatten riêng (lát 123/152) — vào lại qua
        // đầu mút sẽ reset `nameDepth` và vòng tên OFFSET qua nhau đệ quy
        // vô hạn tới tràn stack.
        if case .qualifiedName(let sh, let n) = a[0],
           let scope = context.resolveSheet(sh),
           nameOffsetFormula(n, scopeSheet: scope) == nil,
           let inner = try threeDSpillRangeEndpoint(a[0]) {
            let windows = try threeDSpillOffsetIndexWindows(inner: inner, a)
            return stackThreeDSpillWindows(windows)
        }
        // M7 lát 222: tên có định rõ sheet mà công thức là TRIMRANGE trên
        // tràn/cửa sổ một sheet — như nhánh `.name` (lát 221): dịch cửa
        // sổ đã cắt qua `offsetWindowValue`. Tên TRIMRANGE tràn 3D đã bắt
        // ở nhánh 3D trên; tên TRIMRANGE trên vùng thường trả `.ref` nên
        // rơi xuống đường thường ở dưới. Lỗi của TRIMRANGE trong lan
        // nguyên vẹn qua đầu mút (`spillWindow`/`eval`).
        if case .qualifiedName(let sh, let n) = a[0],
           let scope = context.resolveSheet(sh),
           nameDepth < 8, let nf = nameSpillCallFormula(n, scopeSheet: scope),
           isTrimRangeWindowFormula(nf),
           let w = spillWindow(of: nf, depth: nameDepth + 1),
           case .array(let grid) = eval(.qualifiedName(sheet: sh, name: n)) {
            return try offsetWindowValue(window: w, grid: grid, a)
        }
        // M7 lát 277: tên có định rõ sheet mà công thức là lời gọi LAMBDA
        // qua tên giữ lambda trả cửa sổ — như nhánh `.name` (lát 277).
        if case .qualifiedName(let sh, let n) = a[0],
           let scope = context.resolveSheet(sh),
           nameDepth < 8, let nf = nameSpillCallFormula(n, scopeSheet: scope),
           let f = lambdaCallForm(nf),
           let w = spillWindow(of: f, depth: nameDepth + 1),
           case .array(let grid) = eval(.qualifiedName(sheet: sh, name: n)) {
            return try offsetWindowValue(window: w, grid: grid, a)
        }
        // M7 lát 116: OFFSET(INDIRECT("D1#"),...) — INDIRECT trả `.array`
        // nên OFFSET chỉ thấy mảng → #VALUE!; nay nhận dạng chuỗi tràn của
        // INDIRECT qua `indirectSpillInner` rồi dịch trên lưới tràn như
        // OFFSET(D1#,...) trực tiếp (lát 113). Chuỗi không phải tràn (hoặc
        // neo không tràn/bị chặn) → nil, đường thường cho INDIRECT tự trả
        // lỗi đúng hợp đồng (#REF!/#SPILL!).
        if case .call(let fname, let fargs) = a[0], fname.uppercased() == "INDIRECT",
           let inner = try indirectSpillInner(fargs) {
            return try offsetSpillAnchor(inner, a)
        }
        // M7 lát 118: OFFSET(CHOOSE(1,D1#),...) — CHOOSE trả `.array`
        // nên OFFSET chỉ thấy mảng → #VALUE!; nay theo CHOOSE tới neo tràn
        // qua `chooseSpillInner` rồi dịch trên lưới tràn như OFFSET(D1#,...)
        // trực tiếp (lát 113). Chỉ số ngoài phạm vi / nhánh không tràn →
        // nil, đường thường cho CHOOSE tự trả lỗi đúng hợp đồng.
        if case .call(let fname, let fargs) = a[0], fname.uppercased() == "CHOOSE",
           let inner = try chooseSpillInner(fargs) {
            return try offsetSpillAnchor(inner, a)
        }
        // M7 lát 201: OFFSET(IF/IFS/SWITCH chọn tràn,...) — như
        // OFFSET(CHOOSE(1,D1#),...) (lát 118): theo nhánh được chọn tới
        // neo tràn qua branchSpillAnchor (lát 200) rồi dịch trên lưới
        // tràn như OFFSET(D1#,...) trực tiếp (lát 113). Điều kiện/khóa
        // lỗi, mảng/vùng, không nhánh nào khớp → nil, đường thường cho
        // IF/IFS/SWITCH tự trả lỗi đúng hợp đồng.
        if case .call(let fname, _) = a[0], ["IF", "IFS", "SWITCH"].contains(fname.uppercased()),
           let b = branchSpillAnchor(of: a[0]) {
            return try offsetSpillAnchor(.cell(sheet: b.sheet, ref: b.anchor), a)
        }
        // M7 lát 204: OFFSET NGOÀI bọc nhánh IF/IFS/SWITCH/CHOOSE mà
        // nhánh được chọn là OFFSET trên tràn — OFFSET ngoài chỉ thấy
        // mảng của nhánh nên rơi đường thường → #VALUE!; nay gộp dịch
        // ngoài vào cửa sổ đã dịch của nhánh qua `branchOffsetWindow`
        // (lát 203) rồi dịch như OFFSET trên cửa sổ LET (`offsetWindowValue`,
        // lát 203). Nhánh được chọn là tràn trực tiếp đã bắt ở
        // `branchSpillAnchor` trên (lát 201); nhánh không phải OFFSET
        // trên tràn (kể cả nhánh là INDEX — xem lát 205) → nil,
        // đường thường cho lỗi đúng hợp đồng; lỗi của OFFSET trong
        // nhánh lan nguyên vẹn qua `branchOffsetWindow`.
        if case .call(let fname0, _) = a[0], ["IF", "IFS", "SWITCH", "CHOOSE"].contains(fname0.uppercased()),
           let w = try branchOffsetWindow(of: a[0]) {
            return try offsetWindowValue(window: (w.sheet, w.range), grid: w.grid, a)
        }
        // M7 lát 205: OFFSET trên INDEX của tràn (trực tiếp, qua nhánh
        // IF/IFS/SWITCH/CHOOSE được chọn, qua tên có công thức INDEX/
        // nhánh INDEX) — INDEX(...,0,...) trên tràn là tham chiếu cả
        // cột/hàng của lưới tràn (lát 202) nên OFFSET nhận như mọi tham
        // chiếu khác: dịch cửa sổ INDEX đã chọn qua `branchIndexEndpoint`
        // rồi đọc lưới như OFFSET trên cửa sổ (`offsetWindowValue`, lát
        // 203). INDEX trên vùng thường đã đi đường `eval` thường (.ref)
        // nên nhánh này chỉ chạy khi có lưới tràn (`spillGrid != nil`);
        // INDEX trên mảng trực tiếp → nil, đường thường cho #VALUE! như
        // Excel; lỗi của INDEX/nhánh lan nguyên vẹn qua `rangeEndpoint`.
        if let ep = try branchIndexEndpoint(of: a[0]),
           let grid = indexSpillWindowGrid(ep) {
            return try offsetWindowValue(window: (ep.sheet, ep.range), grid: grid, a)
        }
        // M7 lát 121: OFFSET lồng nhau trên vùng tràn — OFFSET(OFFSET(D1#,...),...)
        // OFFSET trong trả mảng giá trị (lát 113) nên OFFSET ngoài chỉ thấy
        // mảng → #VALUE!; nay gộp thành một lần dịch trên lưới neo qua
        // `flattenNestedSpillOffset`. Không phải tràn → nil, rơi xuống đường
        // thường (OFFSET trên vùng thường vẫn dịch như cũ).
        if case .call(let fname, _) = a[0], fname.uppercased() == "OFFSET",
           let flat = try flattenNestedSpillOffset(a, nameDepth: nameDepth) {
            return try offsetSpillAnchor(flat.anchor, flat.args)
        }
        // M7 lát 206: OFFSET lồng nhau trên OFFSET(INDEX(...)) —
        // OFFSET(OFFSET(INDEX(AC1#,0,1),0,0),1,0) — flatten (lát 121)
        // không gộp được vì neo trong là INDEX; nay dịch cửa sổ đã
        // dịch của OFFSET trong qua `offsetWindowValue` như OFFSET trên
        // tên OFFSET(INDEX) ở trên. OFFSET trong trên neo tràn trực
        // tiếp đã bắt ở `flatten` trên nên nhánh này chỉ chạy khi gộp
        // thất bại; lỗi của OFFSET trong lan nguyên vẹn qua
        // `offsetCallWindow` (dịch ra rồi dịch về vẫn đọc đúng ô tràn
        // gốc nhờ `offsetWindowValue` đọc ô thật ngoài lưới).
        if case .call(let fname, _) = a[0], fname.uppercased() == "OFFSET",
           let w = try offsetCallWindow(of: a[0], depth: nameDepth) {
            return try offsetWindowValue(window: (w.sheet, w.range), grid: w.grid, a)
        }
        let (sh, r): (String, CellRange)
        switch eval(a[0]) {
        case .scalar(let v):
            if case .error = v { throw Abort(value: v) }
            throw fail(FormulaErrors.value)
        case .lambda, .omitted: throw fail(FormulaErrors.value)
        case .array:
            // M7 lát 309: OFFSET trên vùng thường qua nhánh IF / ràng
            // buộc LAMBDA/LET — `eval` trải `.ref` thành `.array`
            // (ifScalarCond, lát 117) nên đường thường cho #VALUE!;
            // nay theo vùng tĩnh qua `plainRangeRef` (vùng của biến đã
            // ghi trong `plainRefs`, hoặc theo biểu thức như các lift
            // lát 305–308) rồi dịch như OFFSET trên vùng thường trực
            // tiếp. Cửa sổ tràn đã bắt ở các nhánh trên nên chỉ vùng
            // thường tới đây; mảng hằng/kết quả hàm → nil → #VALUE!.
            guard let pr = plainRangeRef(of: a[0]) else { throw fail(FormulaErrors.value) }
            (sh, r) = pr
        case .areas: throw fail(FormulaErrors.value)
        case .ref(let s, let rg): (sh, r) = (s, rg)
        }
        let dRows = try nm(a[1]).rounded(.towardZero)
        let dCols = try nm(a[2]).rounded(.towardZero)
        guard dRows.isFinite, dCols.isFinite,
              abs(dRows) <= Double(CellReference.maxRow),
              abs(dCols) <= Double(CellReference.maxColumn) else { throw fail(FormulaErrors.ref) }
        let refH = r.end.row - r.start.row + 1, refW = r.end.column - r.start.column + 1
        let dH = a.count > 3 ? try nm(a[3]).rounded(.towardZero) : Double(refH)
        let dW = a.count > 4 ? try nm(a[4]).rounded(.towardZero) : Double(refW)
        guard dH.isFinite, dW.isFinite else { throw fail(FormulaErrors.value) }
        guard dH >= 1, dW >= 1 else { throw fail(FormulaErrors.value) }
        guard dH <= Double(CellReference.maxRow),
              dW <= Double(CellReference.maxColumn) else { throw fail(FormulaErrors.ref) }
        let r0 = r.start.row + Int(dRows), c0 = r.start.column + Int(dCols)
        let r1 = r0 + Int(dH) - 1, c1 = c0 + Int(dW) - 1
        guard r0 >= 1, c0 >= 1,
              r1 <= CellReference.maxRow, c1 <= CellReference.maxColumn else { throw fail(FormulaErrors.ref) }
        return .ref(sheet: sh, range: CellRange(CellReference(column: c0, row: r0),
                                                CellReference(column: c1, row: r1)))
    }

    /// OFFSET trên tràn 3D (M7 lát 138): `OFFSET(S1:S3!A1#, hàng, cột,
    /// [cao, rộng])` — OFFSET nhận tràn 3D như một tham chiếu (Excel):
    /// dịch neo trên từng sheet rồi xếp chồng dọc như `stackedSpillGrids`
    /// (lát 134). Cao/rộng mặc định = kích thước tràn của từng sheet
    /// (mỗi sheet một cỡ); cao/rộng cho tường minh áp cho mọi sheet.
    /// Ngoài lưới tràn của sheet đọc ô thật trên sheet đó (như
    /// `offsetSpillAnchor`, lát 113). Neo bị chặn → #SPILL!, neo không
    /// tràn → #VALUE! (lan qua `eval(.spill(...))` từng sheet, như
    /// `stackedSpillGrids`); dịch ra khỏi bảng → #REF!; cao/rộng < 1 →
    /// #VALUE!; tổng lưới xếp chồng vượt `maxGridCells` → #CALC!.
    /// M7 lát 151: neo riêng từng sheet (`S1:S3!Tong#` với Tong khác ô)
    /// nay dịch được — mỗi sheet dịch từ ô neo của chính nó.
    /// OFFSET qua INDIRECT/CHOOSE giữ tràn 3D
    /// (`OFFSET(INDIRECT("S1:S3!A1#"),...)`,
    /// `OFFSET(CHOOSE(1,S1:S3!A1#),...)`, tên workbook `Sp3D = S1:S3!A1#`)
    /// dịch được qua `threeDSpillAnchors` (lát 140/151); tên có công thức
    /// là OFFSET trên tràn 3D (`Dich3D = OFFSET(S1:S3!A1#,1,0)`) dịch
    /// được qua `flattenNestedThreeDSpillOffset` (lát 152).
    /// tính lại toàn bộ nên cả ba dạng đều theo khi đổi neo giữa. Phát
    /// hiện vòng qua neo giữa cho dạng INDIRECT chưa kiểm (INDIRECT là
    /// động, không có cạnh phụ thuộc tĩnh — như tràn một sheet, lát 116).
    /// OFFSET trên tràn 3D làm đầu mút `:` nay qua `threeDSpillRangeOp`
    /// (lát 141); `offsetSpillEndpoint` vẫn chỉ nhận tràn một sheet.
    private func offsetThreeDSpillAnchors(anchors: [(sheet: String, ref: CellReference)], _ a: [FormulaExpr]) throws -> EvalValue {
        let dRows = try nm(a[1]).rounded(.towardZero)
        let dCols = try nm(a[2]).rounded(.towardZero)
        guard dRows.isFinite, dCols.isFinite,
              abs(dRows) <= Double(CellReference.maxRow),
              abs(dCols) <= Double(CellReference.maxColumn) else { throw fail(FormulaErrors.ref) }
        let dH = a.count > 3 ? try nm(a[3]).rounded(.towardZero) : nil
        let dW = a.count > 4 ? try nm(a[4]).rounded(.towardZero) : nil
        if let dH {
            guard dH.isFinite else { throw fail(FormulaErrors.value) }
            guard dH >= 1 else { throw fail(FormulaErrors.value) }
            guard dH <= Double(CellReference.maxRow) else { throw fail(FormulaErrors.ref) }
        }
        if let dW {
            guard dW.isFinite else { throw fail(FormulaErrors.value) }
            guard dW >= 1 else { throw fail(FormulaErrors.value) }
            guard dW <= Double(CellReference.maxColumn) else { throw fail(FormulaErrors.ref) }
        }
        var stacked: [[CellValue]] = []
        var maxCols = 0
        var total = 0
        for (sh, anchor) in anchors {
            // Lưới tràn của neo trên sheet này (lỗi lan nguyên vẹn như
            // `stackedSpillGrids`: bị chặn → #SPILL!, không tràn → #VALUE!).
            let v = eval(.spill(.cell(sheet: sh, ref: anchor)))
            if case .scalar(let cv) = v, case .error = cv { throw Abort(value: cv) }
            guard case .array(let grid) = v, !grid.isEmpty else { throw fail(FormulaErrors.value) }
            let gridH = grid.count, gridW = grid.first?.count ?? 0
            let h = dH.map { Int($0) } ?? gridH
            let w = dW.map { Int($0) } ?? gridW
            let r0 = anchor.row + Int(dRows), c0 = anchor.column + Int(dCols)
            let r1 = r0 + h - 1, c1 = c0 + w - 1
            guard r0 >= 1, c0 >= 1,
                  r1 <= CellReference.maxRow, c1 <= CellReference.maxColumn else { throw fail(FormulaErrors.ref) }
            total += h * w
            guard total <= maxGridCells else { throw fail(FormulaErrors.calc) }
            // Cửa sổ đã dịch trên sheet này: trong lưới tràn lấy từ lưới
            // neo, ngoài lưới đọc ô thật (như `offsetSpillAnchor`).
            let destRange = CellRange(CellReference(column: c0, row: r0), CellReference(column: c1, row: r1))
            let destOverlay = spillOverlay(sheet: sh, range: destRange)
            for row in r0...r1 {
                var line: [CellValue] = []
                line.reserveCapacity(w)
                for col in c0...c1 {
                    let gr = row - anchor.row, gc = col - anchor.column
                    if gr >= 0, gr < gridH, gc >= 0, gc < gridW {
                        line.append(grid[gr][gc])
                    } else {
                        let ref = CellReference(column: col, row: row)
                        line.append(destOverlay[ref] ?? context.cellValue(sheet: sh, ref: ref))
                    }
                }
                stacked.append(line)
            }
            maxCols = max(maxCols, w)
        }
        // Đệm tới chiều rộng lớn nhất như hợp nhất (lát 84/134).
        for i in stacked.indices where stacked[i].count < maxCols {
            while stacked[i].count < maxCols { stacked[i].append(.empty) }
        }
        return .array(stacked)
    }

    /// OFFSET trên tràn 3D với một ô neo chung mọi sheet — nay là
    /// `offsetThreeDSpillAnchors` (lát 151).
    private func offsetThreeDSpillAnchor(sheets: [String], anchor: CellReference, _ a: [FormulaExpr]) throws -> EvalValue {
        return try offsetThreeDSpillAnchors(anchors: sheets.map { ($0, anchor) }, a)
    }

    /// OFFSET trên vùng tràn `D1#` (M7 lát 113): neo là một ô duy nhất chứa
    /// công thức tràn; dịch/kích thước áp lên lưới tràn của neo (tính lại
    /// công thức neo như `spillValue`, lát 37/111). Engine chưa lưu giá trị
    /// tràn vào ô kề (lát 90/112) nên trả `.array` thay vì `.ref` — giá trị
    /// đúng: trong lưới tràn lấy từ lưới neo, ngoài lưới lấy giá trị ô thật
    /// (kể cả hằng trên/dưới neo); vượt lưới thì đệm ô trống như Excel.
    /// Neo không tràn (hằng, công thức vô hướng/lỗi, ô trống, CSE) →
    /// #VALUE! (như chính toán tử "#"); neo bị chặn → #SPILL! lan qua.
    /// Cao/rộng mặc định = kích thước tràn; cao/rộng ≤ 0 → #VALUE!; dịch
    /// ra khỏi bảng → #REF!; kết quả vượt giới hạn lưới (4M ô) → #CALC!.
    /// GIỚI HẠN ĐÃ BIẾT (ĐÃ XONG ở lát 116): OFFSET(INDIRECT("D1#"),...)
    /// nay dịch trên lưới tràn qua `indirectSpillInner`; OFFSET trên hằng
    /// mảng vẫn #VALUE! như Excel (OFFSET đòi tham chiếu).
    private func offsetSpillAnchor(_ inner: FormulaExpr, _ a: [FormulaExpr]) throws -> EvalValue {
        let anchor = eval(inner)
        if case .scalar(let v) = anchor, case .error = v { throw Abort(value: v) }
        guard case .ref(let sh, let r) = anchor, r.start == r.end,
              let expr = context.formulaExpr(sheet: sh, ref: r.start),
              spillDepth < Self.maxSpillDepth else {
            throw fail(FormulaErrors.value)
        }
        // M7 lát 125 (sửa treo): như `spillValue` — neo đang được tính tràn
        // trong chuỗi này thì bỏ qua (tránh vòng spillCellValue ↔ spill neo).
        let anchorAddr = CellAddress(sheet: sh, ref: r.start)
        guard !spillInProgress.contains(anchorAddr) else {
            throw fail(FormulaErrors.value)
        }
        // Tính lại công thức neo trong phạm vi riêng: "@" bên trong lấy neo làm
        // vị trí ô công thức; biến LET/LAMBDA ngoài không lọt vào.
        // M7 lát 125 (sửa treo): đánh giá công thức neo trên SHEET CỦA NEO
        // (xem `spillValue`) — không giữ sheet hiện tại của công thức ngoài.
        var sub = FormulaEvaluator(context: context.rebased(to: sh))
        sub.intersectAnchor = r.start
        sub.spillDepth = spillDepth + 1
        sub.spillInProgress = spillInProgress
        sub.spillProbe = spillProbe
        sub.spillInProgress.insert(anchorAddr)
        let grid: [[CellValue]]
        switch sub.eval(expr) {
        case .scalar(.error(let e)) where e == FormulaErrors.calc:
            // M7 lat 421: neo la ham dong tra mang rong (#CALC!) thi
            // OFFSET tren tham chieu tran lan #CALC! nhu Excel (cung
            // quy tac lat 419 o spillValue); truoc day roi xuong
            // default thanh #VALUE!. Loi vo huong khac cua neo van
            // #VALUE! vi neo khong tran.
            throw fail(e)
        case .array(let rows):
            // M7 lát 111: neo bị chặn tràn → #SPILL! lan qua toán tử "#".
            if rows.count > 1 || (rows.first?.count ?? 0) > 1,
               context.isSpillBlocked(sheet: sh, anchor: r.start, rows: rows.count, cols: rows.first?.count ?? 0) {
                throw fail(FormulaErrors.spill)
            }
            grid = rows
        case .ref(let sh2, let r2) where r2.start != r2.end:
            // M7 lát 125: OFFSET trên vùng thường bao neo tràn đọc cả giá trị tràn.
            let overlay = spillOverlay(sheet: sh2, range: r2)
            var g: [[CellValue]] = []
            for row in r2.start.row...r2.end.row {
                var line: [CellValue] = []
                for col in r2.start.column...r2.end.column {
                    let ref = CellReference(column: col, row: row)
                    line.append(overlay[ref] ?? context.cellValue(sheet: sh2, ref: ref))
                }
                g.append(line)
            }
            grid = g
        default:
            throw fail(FormulaErrors.value)
        }
        let dRows = try nm(a[1]).rounded(.towardZero)
        let dCols = try nm(a[2]).rounded(.towardZero)
        guard dRows.isFinite, dCols.isFinite,
              abs(dRows) <= Double(CellReference.maxRow),
              abs(dCols) <= Double(CellReference.maxColumn) else { throw fail(FormulaErrors.ref) }
        let gridH = grid.count, gridW = grid.first?.count ?? 0
        let dH = a.count > 3 ? try nm(a[3]).rounded(.towardZero) : Double(gridH)
        let dW = a.count > 4 ? try nm(a[4]).rounded(.towardZero) : Double(gridW)
        guard dH.isFinite, dW.isFinite else { throw fail(FormulaErrors.value) }
        guard dH >= 1, dW >= 1 else { throw fail(FormulaErrors.value) }
        guard dH <= Double(CellReference.maxRow),
              dW <= Double(CellReference.maxColumn) else { throw fail(FormulaErrors.ref) }
        guard dH * dW <= Double(maxGridCells) else { throw fail(FormulaErrors.calc) }
        let r0 = r.start.row + Int(dRows), c0 = r.start.column + Int(dCols)
        let r1 = r0 + Int(dH) - 1, c1 = c0 + Int(dW) - 1
        guard r0 >= 1, c0 >= 1,
              r1 <= CellReference.maxRow, c1 <= CellReference.maxColumn else { throw fail(FormulaErrors.ref) }
        var out: [[CellValue]] = []
        out.reserveCapacity(Int(dH))
        // M7 lát 125: vùng đích sau khi dịch có thể chứa neo tràn — phủ lưới
        // tràn của neo trong vùng đích lên trên giá trị đã lưu.
        let destRange = CellRange(CellReference(column: c0, row: r0), CellReference(column: c1, row: r1))
        let destOverlay = spillOverlay(sheet: sh, range: destRange)
        for row in r0...r1 {
            var line: [CellValue] = []
            line.reserveCapacity(Int(dW))
            for col in c0...c1 {
                let gr = row - r.start.row, gc = col - r.start.column
                if gr >= 0, gr < gridH, gc >= 0, gc < gridW {
                    line.append(grid[gr][gc])
                } else {
                    let ref = CellReference(column: col, row: row)
                    line.append(destOverlay[ref] ?? context.cellValue(sheet: sh, ref: ref))
                }
            }
            out.append(line)
        }
        return .array(out)
    }

    /// OFFSET trên biến LET/LAMBDA giữ cửa sổ một sheet (M7 lát 203):
    /// dịch cửa sổ đã ghi như `offsetSpillAnchor` dịch lưới neo — vùng
    /// đích đọc lưới cửa sổ chỗ chồng lấn, ngoài đó đọc ô thật (kể cả
    /// phủ tràn khác trong vùng đích). Cao/rộng mặc định = kích thước
    /// cửa sổ; dịch ra khỏi bảng → #REF!; cao/rộng ≤ 0 → #VALUE!;
    /// vượt 4M ô → #CALC!.
    private func offsetWindowValue(window: (sheet: String, range: CellRange), grid: [[CellValue]], _ a: [FormulaExpr]) throws -> EvalValue {
        let (sh, r) = window
        let gridH = grid.count, gridW = grid.first?.count ?? 0
        let dRows = try nm(a[1]).rounded(.towardZero)
        let dCols = try nm(a[2]).rounded(.towardZero)
        guard dRows.isFinite, dCols.isFinite,
              abs(dRows) <= Double(CellReference.maxRow),
              abs(dCols) <= Double(CellReference.maxColumn) else { throw fail(FormulaErrors.ref) }
        let dH = a.count > 3 ? try nm(a[3]).rounded(.towardZero) : Double(gridH)
        let dW = a.count > 4 ? try nm(a[4]).rounded(.towardZero) : Double(gridW)
        guard dH.isFinite, dW.isFinite else { throw fail(FormulaErrors.value) }
        guard dH >= 1, dW >= 1 else { throw fail(FormulaErrors.value) }
        guard dH <= Double(CellReference.maxRow),
              dW <= Double(CellReference.maxColumn) else { throw fail(FormulaErrors.ref) }
        guard dH * dW <= Double(maxGridCells) else { throw fail(FormulaErrors.calc) }
        let r0 = r.start.row + Int(dRows), c0 = r.start.column + Int(dCols)
        let r1 = r0 + Int(dH) - 1, c1 = c0 + Int(dW) - 1
        guard r0 >= 1, c0 >= 1,
              r1 <= CellReference.maxRow, c1 <= CellReference.maxColumn else { throw fail(FormulaErrors.ref) }
        var out: [[CellValue]] = []
        out.reserveCapacity(Int(dH))
        let destRange = CellRange(CellReference(column: c0, row: r0), CellReference(column: c1, row: r1))
        let destOverlay = spillOverlay(sheet: sh, range: destRange)
        for row in r0...r1 {
            var line: [CellValue] = []
            line.reserveCapacity(Int(dW))
            for col in c0...c1 {
                let gr = row - r.start.row, gc = col - r.start.column
                if gr >= 0, gr < gridH, gc >= 0, gc < gridW {
                    line.append(grid[gr][gc])
                } else {
                    let ref = CellReference(column: col, row: row)
                    line.append(destOverlay[ref] ?? context.cellValue(sheet: sh, ref: ref))
                }
            }
            out.append(line)
        }
        return .array(out)
    }

    // MARK: TRIMRANGE (M7 lát 101)

    /// TRIMRANGE(vùng, [trim_rows=3], [trim_cols=3]): cắt hàng/cột trống ở rìa
    /// (Excel 365, Microsoft Support "TRIMRANGE function"): trim_rows/trim_cols
    /// 0 = giữ nguyên, 1 = đầu, 2 = cuối, 3 = cả hai đầu (mặc định). Trống =
    /// ô thật sự rỗng (.empty); ô chứa công thức trả "" là chuỗi nên KHÔNG
    /// trống; ô lỗi tính là có nội dung; ô trống GIỮA vùng không bị cắt.
    /// Vùng toàn trống → #REF! (Excel); trim ngoài 0...3 → #VALUE!;
    /// số/chuỗi/lambda → #VALUE!; hợp nhất nhiều vùng → #VALUE!;
    /// lỗi trong đối số lan truyền nguyên vẹn. Hằng mảng cũng cắt được (trả
    /// mảng đã cắt); vùng trả `.ref` nên dùng được làm đối số vùng của
    /// SUM/ROWS/... như OFFSET. LO 24.2 chưa có hàm này → #NAME? (probe
    /// lát 101: 14 ca LO #NAME?; khác biệt đã biết, chưa kiểm bằng Excel
    /// thật — cần #11).
    private func trimRange(_ a: [FormulaExpr]) throws -> EvalValue {
        try need(a, 1...3)
        // M7 lat 418: hop nhat chua phan loi tham chieu (giao rong
        // #NULL!, cot la #REF!) lan loi do truoc chan da vung.
        if let e = firstStackedRefError(of: a[0]) { throw Abort(value: .error(e)) }
        if case .union = a[0] { throw fail(FormulaErrors.value) }
        let trimRows = a.count > 1 ? try nm(a[1]).rounded(.towardZero) : 3
        let trimCols = a.count > 2 ? try nm(a[2]).rounded(.towardZero) : 3
        guard trimRows.isFinite, trimCols.isFinite,
              (0...3).contains(trimRows), (0...3).contains(trimCols) else {
            throw fail(FormulaErrors.value)
        }
        // M7 lat 384: 3D thuong -> #VALUE! (Excel chi nhan 3D o ho
        // tong hop); hop nhat nhieu vung qua ten/LET/IF (eval ra
        // `.areas` nen lot qua chan `.union` truc tiep o tren) cung
        // -> #VALUE! qua mo ta; giao tran thu gon mot vung van cat
        // duoc (mo ta khong phai `.union` nhieu phan).
        let v0 = eval(a[0])
        if isPlain3DBlocked(v0, a[0]) { throw fail(FormulaErrors.value) }
        if let d = multiAreaDescriptor(of: a[0]), case .union(let parts) = d, parts.count > 1 {
            throw fail(FormulaErrors.value)
        }
        let isRef: Bool
        let sh: String
        let r: CellRange
        let rows: [[CellValue]]
        switch v0 {
        case .scalar(let v):
            if case .error = v { throw Abort(value: v) }
            // M7 lat 425: `@` tren tran/vung tra THAM CHIEU o giao
            // (Excel: TRIMRANGE(@A1#) cat tren o giao nhu tham chieu
            // mot o; truoc day eval `@` ra vo huong nen TRIMRANGE
            // nem #VALUE! — SUM(@A1#) van dung vi SUM nhan vo huong).
            // Giai o giao nhu lat 413 (vung mot cot -> hang o cong
            // thuc, mot hang -> cot o cong thuc, hai chieu -> o cong
            // thuc); o giao trong -> cat het -> #REF! o guard duoi
            // nhu vung mot o trong. `@` tren mang hang (khong mo ta
            // tham chieu) giu #VALUE! nhu Excel.
            if case .intersect(let inner) = a[0], let anchor = intersectAnchor {
                let single: (sheet: String, range: CellRange)?
                if let d = multiAreaDescriptor(of: inner), case .single(let s0, let rg0) = d {
                    single = (s0, rg0)
                } else if let sr = try? spillRange(inner) {
                    single = (sr.sheet, sr.range)
                } else { single = nil }
                if let (sh0, rg) = single {
                    let target: CellReference
                    if rg.start.column == rg.end.column {
                        target = CellReference(column: rg.start.column, row: anchor.row)
                    } else if rg.start.row == rg.end.row {
                        target = CellReference(column: anchor.column, row: rg.start.row)
                    } else {
                        target = anchor
                    }
                    if rg.contains(target) {
                        isRef = true; sh = sh0; r = CellRange(target, target)
                        rows = [[v]]
                        break
                    }
                }
            }
            throw fail(FormulaErrors.value)
        case .lambda, .omitted: throw fail(FormulaErrors.value)
        case .array(let arr), .areas(let arr, _):
            isRef = false; sh = ""; r = CellRange(CellReference(column: 1, row: 1),
                                                  CellReference(column: 1, row: 1))
            rows = arr
        case .ref(let s, let rg):
            isRef = true; sh = s; r = rg
            rows = try grid(a[0]).rows
            // M7 lát 395: vùng toàn trống -> grid rỗng. Excel cho
            // #REF! khi cắt hết (trước đây #VALUE! ở guard dưới);
            // không cắt gì (0,0) thì trả nguyên vùng.
            if rows.isEmpty {
                if trimRows == 0 && trimCols == 0 { return .ref(sheet: sh, range: r) }
                throw fail(FormulaErrors.ref)
            }
        }
        let nRows = rows.count, nCols = rows.first?.count ?? 0
        guard nRows > 0, nCols > 0 else { throw fail(FormulaErrors.value) }
        func isBlank(_ v: CellValue) -> Bool { if case .empty = v { return true }; return false }
        func rowBlank(_ i: Int) -> Bool { rows[i].allSatisfy(isBlank) }
        func colBlank(_ j: Int) -> Bool { rows.allSatisfy { isBlank($0[j]) } }
        var r0 = 0, r1 = nRows - 1, c0 = 0, c1 = nCols - 1
        if trimRows == 1 || trimRows == 3 { while r0 <= r1 && rowBlank(r0) { r0 += 1 } }
        if trimRows == 2 || trimRows == 3 { while r1 >= r0 && rowBlank(r1) { r1 -= 1 } }
        if trimCols == 1 || trimCols == 3 { while c0 <= c1 && colBlank(c0) { c0 += 1 } }
        if trimCols == 2 || trimCols == 3 { while c1 >= c0 && colBlank(c1) { c1 -= 1 } }
        guard r0 <= r1, c0 <= c1 else { throw fail(FormulaErrors.ref) }
        if isRef {
            return .ref(sheet: sh, range: CellRange(
                CellReference(column: r.start.column + c0, row: r.start.row + r0),
                CellReference(column: r.start.column + c1, row: r.start.row + r1)))
        }
        return .array(Array(rows[r0...r1].map { Array($0[c0...c1]) }))
    }

    /// ROW([tham_chiếu]) / COLUMN([tham_chiếu]): hàng/cột của ô đầu vùng; không
    /// đối số → hàng/cột của ô chứa công thức. Vùng nhiều ô lấy ô góc trên-trái;
    /// hằng mảng lấy 1 (ngữ cảnh đơn như Excel); số/chuỗi/lambda → #VALUE!;
    /// lỗi trong đối số lan truyền nguyên vẹn.
    private func rowColumn(_ isRow: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 0...1)
        if a.isEmpty {
            // Vị trí ô chứa công thức: engine đặt luôn intersectAnchor (lát 36);
            // position chỉ có cho ô thuộc công thức mảng CSE.
            guard let pos = intersectAnchor ?? position else { throw fail(FormulaErrors.value) }
            return .number(Double(isRow ? pos.row : pos.column))
        }
        // M7 lát 84: hợp nhất nhiều vùng không phải một tham chiếu đơn — Excel
        // trả #VALUE! (xếp chồng trong unionValue chỉ phục vụ hàm tổng hợp).
        if case .union = a[0] { throw fail(FormulaErrors.value) }
        // M7 lát 322: tham chiếu đa vùng qua LET/IF/CHOOSE/tên hoặc vùng 3D
        // thường qua LET — eval ra `.areas` nhưng đã xếp lưới, mất ranh
        // giới vùng, nên tính từ mô tả (`multiAreaDescriptor`, theo được
        // LET/LAMBDA qua `descriptorRefs` và tràn 3D qua
        // `spaceOperandDescriptor`): ROW/COLUMN của Ô ĐẦU VÙNG ĐẦU TIÊN
        // (quy tắc MS Learn); hợp nhất → #VALUE! (như lát 84, không lấy
        // vùng đầu). Tràn 3D trần eval ra `.array` nên không vào đây (neo
        // qua `rowColumnArray`); mảng thường → `multiAreaDescriptor` nil
        // nên rơi xuống đường eval dưới như cũ.
        if case .areas = eval(a[0]), let desc = multiAreaDescriptor(of: a[0]) {
            guard let box = desc.firstAreaRange else { throw fail(FormulaErrors.value) }
            return .number(Double(isRow ? box.start.row : box.start.column))
        }
        switch eval(a[0]) {
        case .scalar(let v):
            if case .error = v { throw Abort(value: v) }
            throw fail(FormulaErrors.value)
        case .lambda, .omitted: throw fail(FormulaErrors.value)
        case .array, .areas: return .number(1) // M7 lát 183: hằng mảng đã
            // đi qua rowColumnArray (→ #VALUE!); chỉ .areas (hợp nhất/3D)
            // còn về đây và giữ 1 như trước.
        case .ref(_, let r): return .number(Double(isRow ? r.start.row : r.start.column))
        }
    }

    /// ROWS(vùng) / COLUMNS(vùng): số hàng/cột của vùng hoặc hằng mảng; số/chuỗi/
    /// lambda → #VALUE!; lỗi trong đối số lan truyền nguyên vẹn.
    /// AREAS(tham chiếu) (M7 lát 84): số vùng trong tham chiếu. Vùng đơn → 1;
    /// hợp nhất "(A1:B2,C3:D4)" → số phần (đệ quy qua hợp nhất lồng nhau);
    /// tên vùng → 1 nếu đích là tham chiếu; cuộc gọi trả tham chiếu
    /// (INDIRECT/OFFSET/INDEX/CHOOSE) → 1; hằng/mảng/giá trị → #VALUE!;
    /// lỗi trong đối số lan truyền nguyên vẹn; sai số lượng đối số → #VALUE!.
    /// Tham chiếu 3D (Sheet1:Sheet3!A1) chưa được parser hỗ trợ nên AREAS
    /// của nó vẫn lỗi — cần hỗ trợ tham chiếu 3D riêng.
    private func areasFn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        return .number(Double(try countAreas(a[0])))
    }

    private func countAreas(_ e: FormulaExpr) throws -> Int {
        switch e {
        case .cell, .range: return 1
        case .range3D(let first, let last, _):
            // M7 lát 106: AREAS đếm số sheet trong khoảng 3D (Excel).
            guard let sheets = threeDSheets(first: first, last: last) else {
                throw fail(FormulaErrors.ref)
            }
            return sheets.count
        case .union(let parts):
            var n = 0
            for p in parts {
                // M7 lát 275: thành viên hợp nhất là lời gọi trả giá trị
                // vô hướng → #NAME? (khóa lát 84); lỗi của thành viên lan
                // nguyên vẹn.
                if p.isUnionableCall {
                    switch eval(p) {
                    case .scalar(let v):
                        if case .error = v { throw Abort(value: v) }
                        throw fail(FormulaErrors.name)
                    default: break
                    }
                }
                n += try countAreas(p)
            }
            return n
        case .spaceIntersect(let a, let b):
            // M7 lát 313: giao 3D — AREAS đếm số sheet của tham chiếu giao
            // (quy ước lát 106: AREAS(3D) = số sheet); giao suy về một
            // sheet / giao 2D → 1 qua `.ref`. Lỗi vô hướng của toán hạng
            // lan nguyên vẹn (kể cả #NULL! khi không giao nhau).
            switch eval(e) {
            case .scalar(let v):
                if case .error = v { throw Abort(value: v) }
                throw fail(FormulaErrors.value)
            case .ref: return 1
            case .areas:
                guard let lDesc = spaceOperandDescriptor(of: a, eval: eval(a)),
                      let rDesc = spaceOperandDescriptor(of: b, eval: eval(b)),
                      let hit = lDesc.intersection(rDesc) else {
                    throw fail(FormulaErrors.value)
                }
                // M7 lát 314: giao hợp nhất đếm tổng số vùng (3D tính
                // theo số sheet, quy ước lát 106).
                return hit.areaCount
            case .lambda, .omitted, .array: throw fail(FormulaErrors.value)
            }
        default:
            switch eval(e) {
            case .scalar(let v):
                if case .error = v { throw Abort(value: v) }
                // M7 lát 318: kết quả INDEX 1 ô trên tràn — eval là vô
                // hướng nên rơi vào đây thay vì `.array` (hàng/cột 0)
                // hay `.ref` (vùng thường); hình qua `spillWindow`
                // (INDEX trực tiếp, biến LET/LAMBDA giữ kết quả INDEX).
                // Chỉ số lỗi / vượt lưới → `spillWindow` nil nên vẫn
                // #VALUE! như cũ.
                if spillWindow(of: e) != nil { return 1 }
                throw fail(FormulaErrors.value)
            case .lambda, .omitted: throw fail(FormulaErrors.value)
            case .array:
                // M7 lát 185: tham chiếu tràn (D1# / biến LET giữ tràn /
                // INDIRECT("D1#")) là một tham chiếu → 1 (như SHEET/SHEETS/
                // CELL, lát 184); mảng hằng/kết quả hàm không phải tham
                // chiếu → #VALUE!. Neo không tràn không về đây: toán tử "#"
                // trực tiếp trả #VALUE! (nhánh .scalar trên), như lát 111;
                // INDIRECT("...#") không tràn trả #REF! (lát 112).
                // M7 lát 243: cửa sổ qua tên LAMBDA — như ROW/CELL, lấy
                // neo qua spillWindow khi spillAnchor nil.
                // M7 lát 275: cửa sổ 3D qua tên cũng là một tham chiếu → 1.
                // M7 lát 309: vùng thường qua nhánh IF / ràng buộc
                // LAMBDA/LET — một tham chiếu → 1 (như vùng trực tiếp).
                // M7 lát 324: tràn 3D trực tiếp (`S1:S3!A1#`, cả dạng
                // nháy `'S1:S3'!A1#`) cũng là một tham chiếu → 1 (như
                // cửa sổ 3D qua tên đã khóa lát 275, và ISREF 3D = TRUE
                // lát 247); `threeDSpillWindows` chỉ đọc bản đồ biến
                // LET/LAMBDA nên tràn trực tiếp cần `threeDSpillWindowList`
                // tính từ biểu thức (như `spaceOperandDescriptor`).
                if spillAnchor(of: e) != nil || spillWindow(of: e) != nil
                    || threeDSpillWindows(of: e) != nil || plainRangeRef(of: e) != nil
                    || threeDSpillWindowList(of: e) != nil { return 1 }
                if case .call(let fname, let fargs) = e, fname.uppercased() == "INDIRECT",
                   (try? indirectSpillInner(fargs)) != nil { return 1 }
                // M7 lát 324: nhánh IF/IFS/SWITCH/CHOOSE trải kết quả
                // giao/hợp nhất/3D (`.areas`) thành lưới thường (`.array`,
                // `ifScalarCond` lát 117) nên các kiểm trên trượt, nhưng
                // mô tả vẫn còn qua `selectedBranch` (như nhánh `.areas`
                // dưới) — đếm theo mô tả; mảng hằng/kết quả hàm không có
                // mô tả nên vẫn #VALUE! như cũ.
                if let desc = multiAreaDescriptor(of: e) { return desc.areaCount }
                throw fail(FormulaErrors.value)
            case .areas:
                // M7 lát 324: tham chiếu đa vùng bọc trong LET/IF/CHOOSE/
                // tên/lời gọi LAMBDA (giao nhau/hợp nhất/vùng 3D — eval
                // ra `.areas` nhưng đã xếp lưới, mất ranh giới vùng) —
                // đếm từ mô tả (`multiAreaDescriptor`, theo được LET/
                // LAMBDA qua `descriptorRefs`, như ROWS ở lát 322); giao
                // tràn 3D đếm theo số cửa sổ, 3D theo số sheet (quy ước
                // lát 106/319). Không mô tả được (hằng/mảng/lỗi) → giữ
                // #VALUE! như cũ.
                if let desc = multiAreaDescriptor(of: e) { return desc.areaCount }
                throw fail(FormulaErrors.value)
            case .ref: return 1
            }
        }
    }

    private func rowsColumns(_ isRows: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        // M7 lát 106: tham chiếu 3D có hình của MỘT sheet (Excel), không phải
        // lưới xếp chồng; khoảng không hợp lệ → #REF!.
        if case .range3D(let first, let last, let r) = a[0] {
            guard threeDSheets(first: first, last: last) != nil else { throw fail(FormulaErrors.ref) }
            return .number(Double(isRows ? r.end.row - r.start.row + 1
                                         : r.end.column - r.start.column + 1))
        }
        // M7 lát 313: giao 3D — hình của MỘT sheet (như tham chiếu 3D,
        // lát 106), không phải lưới xếp chồng; giao suy về một sheet /
        // giao 2D đi đường eval dưới (`.ref`). M7 lát 314: giao hợp nhất
        // còn nhiều vùng → #VALUE! (như hợp nhất trần — lát 84).
        // M7 lát 319: giao tràn 3D còn nhiều cửa sổ khác hộp → hình của
        // cửa sổ sheet đầu (quy ước lát 106: hình của MỘT sheet; các
        // cửa sổ sau có thể khác kích thước — cần Windows kiểm chứng
        // trên Excel thật qua #11). Không khớp `.areas` thì rơi xuống
        // đường eval dưới (lỗi vô hướng lan ở đó).
        if case .spaceIntersect(let x, let y) = a[0],
           case .areas = eval(a[0]),
           let lDesc = spaceOperandDescriptor(of: x, eval: eval(x)),
           let rDesc = spaceOperandDescriptor(of: y, eval: eval(y)),
           let hit = lDesc.intersection(rDesc) {
            let r: CellRange
            if case .spill3D(let windows) = hit, let first = windows.first {
                r = first.range
            } else {
                guard let rr = hit.range else { throw fail(FormulaErrors.value) }
                r = rr
            }
            return .number(Double(isRows ? r.end.row - r.start.row + 1
                                         : r.end.column - r.start.column + 1))
        }
        // M7 lát 84: hợp nhất nhiều vùng không phải một tham chiếu đơn — Excel
        // trả #VALUE! (xếp chồng trong unionValue chỉ phục vụ hàm tổng hợp).
        if case .union = a[0] { throw fail(FormulaErrors.value) }
        // M7 lát 322: tham chiếu đa vùng qua LET/IF/CHOOSE/tên hoặc vùng 3D
        // thường qua LET — eval ra `.areas` nhưng đã xếp lưới, mất ranh
        // giới vùng, nên tính từ mô tả (`multiAreaDescriptor`, theo được
        // LET/LAMBDA qua `descriptorRefs` và tràn 3D qua
        // `spaceOperandDescriptor`): ROWS/COLUMNS của VÙNG ĐẦU TIÊN (quy
        // tắc MS Learn); hợp nhất → #VALUE! (như lát 84, không lấy vùng
        // đầu). Tràn 3D trần eval ra `.array` nên không vào đây (giữ 7×2
        // của lát 134); mảng thường → `multiAreaDescriptor` nil nên rơi
        // xuống đường eval dưới như cũ.
        if case .areas = eval(a[0]), let desc = multiAreaDescriptor(of: a[0]) {
            guard let box = desc.firstAreaRange else { throw fail(FormulaErrors.value) }
            return .number(Double(isRows ? box.end.row - box.start.row + 1
                                         : box.end.column - box.start.column + 1))
        }
        switch eval(a[0]) {
        case .scalar(let v):
            if case .error = v { throw Abort(value: v) }
            // M7 lát 318: kết quả INDEX 1 ô trên tràn — eval là vô hướng
            // nên rơi vào đây thay vì `.array` (hàng/cột 0) hay `.ref`
            // (vùng thường); hình qua `spillWindow` (INDEX trực tiếp,
            // biến LET/LAMBDA giữ kết quả INDEX). Chỉ số lỗi / vượt lưới
            // → `spillWindow` nil nên vẫn #VALUE! như cũ.
            if let w = spillWindow(of: a[0]) {
                let r = w.range
                return .number(Double(isRows ? r.end.row - r.start.row + 1
                                             : r.end.column - r.start.column + 1))
            }
            throw fail(FormulaErrors.value)
        case .lambda, .omitted: throw fail(FormulaErrors.value)
        case .array(let rows), .areas(let rows, _):
            return .number(Double(isRows ? rows.count : (rows.first?.count ?? 0)))
        case .ref(_, let r):
            return .number(Double(isRows ? r.end.row - r.start.row + 1
                                         : r.end.column - r.start.column + 1))
        }
    }

    // MARK: INDIRECT (M7 lát 41, INBOX-MAC #17)

    /// INDIRECT(văn_bản_tham_chiếu, [kiểu_a1=TRUE]): dựng tham chiếu từ chuỗi.
    /// - Kiểu A1 (mặc định): chuỗi phải phân tích được thành đúng một ô/vùng/tên
    ///   (dùng chung FormulaParser: "A1", "Data!B2", "'Du lieu'!A1:B2", "A:A",
    ///   tên định nghĩa); biểu thức khác ("1+1", "SUM(A1)") → #REF!.
    /// - M7 lát 105: chuỗi là tham chiếu có cấu trúc ("Bang1[Gia]",
    ///   "Bang1[#Totals]", "Bang1[@Gia]") hoặc tên bảng trần ("Bang1") cũng
    ///   dựng được, dùng chung đường đánh giá của tham chiếu trực tiếp (lát 103):
    ///   bảng/cột lạ → #REF!, `#This Row` lấy hàng ô công thức làm neo.
    /// - Kiểu R1C1 (a1=FALSE): chỉ nhận cú pháp R<hàng>C<cột>, "R"/"C" trần hoặc
    ///   "R[±n]"/"C[±n]" tương đối so với ô công thức (neo = intersectAnchor).
    ///   Trả về `.ref` nên dùng được làm đối số vùng của SUM/AVERAGE/...; tên không
    ///   tồn tại, sheet không tồn tại, tọa độ ngoài giới hạn → #REF! (Excel cũng
    ///   trả #REF! cho tên lạ qua INDIRECT, khác #NAME? của tham chiếu trực tiếp).
    /// - M7 lát 112: toán tử tràn "#" — `INDIRECT("D1#")` / `INDIRECT("R1C4#", FALSE)`
    ///   trả về lưới tràn của neo (như toán tử "#" trực tiếp, xem `indirectSpill`);
    ///   neo không tràn → #REF!; "#" sau vùng/hàng/cột → #REF!; neo bị chặn tràn
    ///   → #SPILL!.
    /// Lỗi trong đối số lan truyền nguyên vẹn; đối số a1 không ép được kiểu bool
    /// → #VALUE!. Chưa mô phỏng tính volatile của Excel (engine tính lại toàn
    /// bộ công thức mỗi lần recalculate nên không ảnh hưởng kết quả).
    /// Phần của chuỗi hợp nhất/giao trong INDIRECT có phải tham chiếu
    /// thuần không (M7 lát 385, mở rộng lát 404): ô/vùng/3D/tên/tham
    /// chiếu cấu trúc/hợp nhất lồng nhau/giao của hai tham chiếu/tràn
    /// của neo ô-tên-3D; hằng, lời gọi → không.
    private static func isIndirectUnionPart(_ e: FormulaExpr) -> Bool {
        switch e {
        case .cell, .range, .range3D, .name, .qualifiedName, .structuredRef:
            return true
        case .union(let parts):
            return parts.allSatisfy { isIndirectUnionPart($0) }
        case .spaceIntersect(let x, let y):
            // M7 lát 404: giao trong chuỗi INDIRECT là tham chiếu
            // hợp lệ khi cả hai toán hạng đều là tham chiếu (kể cả
            // giao lồng nhau); toán hạng không phải tham chiếu →
            // #REF! theo hợp đồng INDIRECT.
            return isIndirectUnionPart(x) && isIndirectUnionPart(y)
        case .spill(let inner):
            switch inner {
            case .cell, .name, .qualifiedName, .range3D:
                return true
            default:
                return false
            }
        default:
            return false
        }
    }

    private func indirect(_ a: [FormulaExpr]) throws -> EvalValue {
        try need(a, 1...2)
        let refText = try tx(a[0])
        let a1 = a.count > 1 ? try bl(a[1]) : true
        if a1 {
            let expr: FormulaExpr
            do { expr = try FormulaParser.parse(refText) } catch { throw fail(FormulaErrors.ref) }
            switch expr {
            case .cell(let sh, let r):
                guard let s = context.resolveSheet(sh) else { throw fail(FormulaErrors.ref) }
                return .ref(sheet: s, range: CellRange(r, r))
            case .range(let sh, let r):
                guard let s = context.resolveSheet(sh) else { throw fail(FormulaErrors.ref) }
                return .ref(sheet: s, range: r)
            case .range3D(let first, let last, let r):
                // M7 lát 106: INDIRECT("S1:S3!A1") — dùng chung đường đánh giá
                // của tham chiếu 3D trực tiếp; khoảng không hợp lệ → #REF!.
                return eval(.range3D(firstSheet: first, lastSheet: last, range: r))
            case .name(let n):
                if let (sh, r) = context.definedNameTarget(n) {
                    guard let s = context.resolveSheet(sh) else { throw fail(FormulaErrors.ref) }
                    return .ref(sheet: s, range: r)
                }
                // M7 lát 105: tên bảng trần qua INDIRECT = toàn bảng [#All],
                // như tham chiếu trực tiếp (lát 103); LO qua INDIRECT chỉ trả
                // vùng dữ liệu — Excel thật chưa kiểm, #11 (probe-lat105 ca 8–9).
                if let t = context.table(named: n) {
                    guard let s = context.resolveSheet(t.sheet) else { throw fail(FormulaErrors.ref) }
                    return .ref(sheet: s, range: t.ref)
                }
                if context.definedNameExpr(n) != nil { return eval(expr) }
                throw fail(FormulaErrors.ref)
            case .structuredRef(let table, let sections, let columns):
                // M7 lát 105: INDIRECT("Bang1[Gia]") — dùng chung đường đánh giá
                // của tham chiếu trực tiếp (lát 103): bảng/cột lạ → #REF!,
                // `#This Row` lấy hàng ô công thức làm neo.
                return eval(.structuredRef(table: table, sections: sections, columns: columns))
            case .union(let parts):
                // M7 lát 385: INDIRECT("(S1!A1:A2,S2!A1:A2)") — Excel nhận
                // chuỗi hợp nhất có ngoặc làm tham chiếu đa vùng; dùng
                // chung đường đánh giá của hợp nhất trực tiếp (`.areas`
                // xếp chồng). Phần không phải tham chiếu (hằng, lời gọi)
                // → #REF! theo hợp đồng INDIRECT.
                guard parts.allSatisfy({ Self.isIndirectUnionPart($0) }) else {
                    throw fail(FormulaErrors.ref)
                }
                return eval(expr)
            case .spaceIntersect:
                // M7 lát 404: INDIRECT("Tbl[Gia] Data!B3:B4") — giao
                // khoảng trắng là toán tử tham chiếu (ECMA-376) nên
                // chuỗi giao là tham chiếu hợp lệ như chuỗi hợp nhất
                // (lát 385); dùng chung đường đánh giá của giao trực
                // tiếp (`.ref`/`.areas`, giao rỗng → #NULL! lan nguyên
                // vẹn). Toán hạng không phải tham chiếu → #REF! theo
                // hợp đồng INDIRECT. Trước đây rơi xuống `default` →
                // #REF! cả khi giao hợp lệ.
                guard Self.isIndirectUnionPart(expr) else {
                    throw fail(FormulaErrors.ref)
                }
                return eval(expr)
            case .spill(let inner):
                // M7 lát 112: INDIRECT("D1#") — vùng tràn của neo.
                return try indirectSpill(inner)
            case .rangeOp(let a, let b):
                // M7 lát 134: INDIRECT("S1:S3!A1#") — tham chiếu tràn 3D qua
                // `:`; các dạng `:` khác vẫn #REF! như trước (INDIRECT chỉ
                // nhận tham chiếu đơn). Lỗi neo theo hợp đồng của INDIRECT
                // (lát 112): không tràn → #REF!, bị chặn → #SPILL!.
                guard let v = threeDSpillValue(a, b) else { throw fail(FormulaErrors.ref) }
                if case .scalar(let c) = v, case .error(let e) = c {
                    if e == FormulaErrors.spill { throw fail(FormulaErrors.spill) }
                    throw fail(FormulaErrors.ref)
                }
                guard case .array = v else { throw fail(FormulaErrors.ref) }
                return v
            default:
                throw fail(FormulaErrors.ref)
            }
        }
        let trimmed = refText.trimmingCharacters(in: .whitespaces)
        // M7 lat 412: chuoi R1C1 hop nhat/giao co ngoac — "(R2C2:R6C2,
        // R2C5:R6C5)", "(R2C2:R6C2 Tbl[Gia],R2C3:R6C3)" — Excel nhan
        // toan tu tham chieu trong van ban R1C1 nhu A1 (lat 385/404);
        // moi phan la vung R1C1 (co the kem tien to sheet) hoac tham
        // chieu cau truc/ten (khong phu thuoc kieu A1/R1C1). Phan
        // khong phai tham chieu -> #REF! theo hop dong INDIRECT.
        if trimmed.hasPrefix("("), trimmed.hasSuffix(")") {
            let anchor = intersectAnchor ?? position
            func r1c1Operand(_ text: String) -> FormulaExpr? {
                let t = text.trimmingCharacters(in: .whitespaces)
                if t.isEmpty { return nil }
                let (sh, bd) = Self.splitSheetPrefix(t)
                let ps = bd.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
                if ps.count == 1 || ps.count == 2,
                   let f = Self.parseR1C1Endpoint(ps[0], anchor: anchor) {
                    let l = ps.count == 2 ? Self.parseR1C1Endpoint(ps[1], anchor: anchor) : f
                    guard let l, let s = context.resolveSheet(sh) else { return nil }
                    return .range(sheet: s, range: CellRange(f, l))
                }
                // Tham chieu cau truc / ten: phan tich nhu A1 (khong
                // phu thuoc kieu); dang khac -> nil (#REF!).
                guard let ex = try? FormulaParser.parse(t) else { return nil }
                switch ex {
                case .structuredRef, .name, .qualifiedName: return ex
                default: return nil
                }
            }
            func r1c1Part(_ text: String) -> FormulaExpr? {
                // Giao khoang trang o cap tren cung (ngoai ngoac vuong).
                var depth = 0
                var ops: [String] = []
                var cur = ""
                for ch in text {
                    if ch == "[" { depth += 1 }
                    if ch == "]" { depth -= 1 }
                    if ch == " ", depth == 0 {
                        if !cur.isEmpty { ops.append(cur); cur = "" }
                    } else { cur.append(ch) }
                }
                if !cur.isEmpty { ops.append(cur) }
                guard !ops.isEmpty else { return nil }
                var acc: FormulaExpr? = nil
                for op in ops {
                    guard let e = r1c1Operand(op) else { return nil }
                    acc = acc.map { .spaceIntersect($0, e) } ?? e
                }
                return acc
            }
            let inner = String(trimmed.dropFirst().dropLast())
            var depth = 0
            var parts: [String] = []
            var cur = ""
            for ch in inner {
                if ch == "[" || ch == "(" { depth += 1 }
                if ch == "]" || ch == ")" { depth -= 1 }
                if ch == ",", depth == 0 {
                    parts.append(cur); cur = ""
                } else { cur.append(ch) }
            }
            parts.append(cur)
            var exprs: [FormulaExpr] = []
            for p in parts {
                guard let e = r1c1Part(p) else { throw fail(FormulaErrors.ref) }
                exprs.append(e)
            }
            return eval(exprs.count == 1 ? exprs[0] : .union(exprs))
        }
        let (sheetName, body) = Self.splitSheetPrefix(trimmed)
        // M7 lát 112: "R1C4#" (kiểu R1C1) — vùng tràn của neo; "#" sau vùng
        // ("R1C4:R3C4#"), sau hàng ("R3#") hay sau cột ("C4#") → #REF!.
        if body.hasSuffix("#") {
            let base = String(body.dropLast())
            guard !base.contains(":"),
                  let cell = Self.parseR1C1Endpoint(base, anchor: intersectAnchor ?? position) else {
                throw fail(FormulaErrors.ref)
            }
            return try indirectSpill(.cell(sheet: sheetName, ref: cell))
        }
        let parts = body.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 1 || parts.count == 2 else { throw fail(FormulaErrors.ref) }
        let anchor = intersectAnchor ?? position
        guard let first = Self.parseR1C1Endpoint(parts[0], anchor: anchor) else { throw fail(FormulaErrors.ref) }
        let last = parts.count == 2 ? Self.parseR1C1Endpoint(parts[1], anchor: anchor) : first
        guard let last else { throw fail(FormulaErrors.ref) }
        guard let s = context.resolveSheet(sheetName) else { throw fail(FormulaErrors.ref) }
        return .ref(sheet: s, range: CellRange(first, last))
    }

    /// Vùng tràn của neo qua INDIRECT (M7 lát 112, INBOX-MAC #17): `INDIRECT("D1#")`
    /// trả về lưới tràn của công thức mảng động neo tại D1, để dùng như tham chiếu
    /// trực tiếp `D1#` trong SUM/AVERAGE/COUNT/ROWS/... Trả về `.array` chứ không
    /// phải `.ref`: engine chưa lưu giá trị tràn vào ô kề (xem lát 90) nên một
    /// `.ref` tới vùng tràn sẽ chỉ đọc được góc trên-trái, còn `.array` thì các
    /// hàm tổng hợp tính đúng như Excel.
    /// - Neo phải là một ô duy nhất (trực tiếp, tên định nghĩa, hoặc tên có định
    ///   rõ sheet — như toán tử "#" trực tiếp, lát 37); "#" sau vùng/hàng/cột
    ///   → #REF! (parser đã tách các dạng đó thành `.spill(.range)` / lỗi cú pháp).
    /// - Hình vùng tràn lấy từ cùng đường đánh giá với toán tử "#" trực tiếp
    ///   (`spillValue`, lát 37/111): công thức neo trả vùng nhiều ô (ví dụ
    ///   `=B1:B3`) thì vùng tràn là neo + hình đó; chuỗi tràn (neo chứa `E1#`)
    ///   giải đệ quy.
    /// - Neo bị chặn tràn → #SPILL! lan qua (như `D1#`, lát 111). Mọi trường hợp
    ///   khác mà neo không tràn (hằng, công thức vô hướng/lỗi, ô trống, CSE) →
    ///   #REF!, theo hợp đồng của INDIRECT: Excel trả #REF! khi "A1#" không chỉ
    ///   tới vùng tràn nào ("A1# ... is #REF! where A1 does not spill").
    /// - M7 lát 143: dạng nháy tràn 3D `'S1:S3'!A1#` (`.spill(.range3D)`,
    ///   lát 134) — tràn của neo một ô trên từng sheet, xếp chồng dọc như
    ///   toán tử "#" trực tiếp; đảo thứ tự/sheet lạ/neo không tràn → #REF!,
    ///   neo bị chặn → #SPILL!; vùng nhiều ô (`'S1:S3'!A1:B2#`) → #REF!.
    private func indirectSpill(_ inner: FormulaExpr) throws -> EvalValue {
        switch inner {
        case .cell, .name, .qualifiedName:
            break
        case .range3D(let first, let last, let r):
            // M7 lát 143: INDIRECT("'S1:S3'!A1#") — dùng chung đường đánh giá
            // của toán tử "#" trực tiếp (`spillValue`, lát 134) rồi áp hợp
            // đồng lỗi của INDIRECT như nhánh thường dưới đây.
            guard r.start == r.end else { throw fail(FormulaErrors.ref) }
            let v3d = eval(.spill(.range3D(firstSheet: first, lastSheet: last, range: r)))
            if case .scalar(let c) = v3d, case .error(let e) = c {
                // M7 lat 425: neo la mang dong rong (#CALC!) thi vung tran
                // ton tai nhung rong — INDIRECT lan #CALC! nhu tham chieu
                // tran truc tiep, khac neo khong tran (#REF!).
                if e == FormulaErrors.spill || e == FormulaErrors.calc { throw fail(e) }
                throw fail(FormulaErrors.ref)
            }
            guard case .array = v3d else { throw fail(FormulaErrors.ref) }
            return v3d
        default:
            throw fail(FormulaErrors.ref)
        }
        let v = eval(.spill(inner))
        if case .scalar(let c) = v, case .error(let e) = c {
            // M7 lat 425: nhu nhanh 3D tren — #CALC! (mang dong rong)
            // lan nguyen ven, neo khong tran moi #REF!.
            if e == FormulaErrors.spill || e == FormulaErrors.calc { throw fail(e) }
            throw fail(FormulaErrors.ref)
        }
        guard case .array = v else { throw fail(FormulaErrors.ref) }
        return v
    }

    /// Biểu thức neo tràn của `INDIRECT("D1#")` (M7 lát 116): chuỗi của
    /// INDIRECT trỏ tới vùng tràn thì OFFSET(INDIRECT("D1#"),...) dịch trên
    /// lưới tràn như OFFSET(D1#,...) trực tiếp (lát 113). Nội bộ module
    /// (không private) để `spillExpr(ofName:)` (FormulaEvaluator) theo
    /// chuỗi INDIRECT khi tên có công thức là INDIRECT("D1#").
    /// - Kiểu A1 (mặc định): chuỗi phân tích thành `.spill` của ô/tên/tên có
    ///   định rõ sheet; kiểu R1C1 (a1=FALSE): "R<hàng>C<cột>#" → ô neo đó.
    /// - Trả nil khi chuỗi không phải tham chiếu tràn (INDIRECT thường, tên,
    ///   vùng...), khi neo không tràn, hay khi neo bị chặn — để đường đánh
    ///   giá thường cho INDIRECT tự trả lỗi đúng hợp đồng (#REF!/#SPILL!).
    /// - Lỗi trong chính đối số (lỗi tính toán, a1 không ép được bool, sai
    ///   số lượng đối số) vẫn ném để lan truyền như INDIRECT trực tiếp.
    func indirectSpillInner(_ fargs: [FormulaExpr]) throws -> FormulaExpr? {
        try need(fargs, 1...2)
        let refText = try tx(fargs[0])
        let a1 = fargs.count > 1 ? try bl(fargs[1]) : true
        let inner: FormulaExpr
        if a1 {
            let expr: FormulaExpr
            do { expr = try FormulaParser.parse(refText) } catch { return nil }
            guard case .spill(let s) = expr else { return nil }
            inner = s
        } else {
            let trimmed = refText.trimmingCharacters(in: .whitespaces)
            let (sheetName, body) = Self.splitSheetPrefix(trimmed)
            guard body.hasSuffix("#") else { return nil }
            let base = String(body.dropLast())
            guard !base.contains(":"),
                  let cell = Self.parseR1C1Endpoint(base, anchor: intersectAnchor ?? position) else { return nil }
            inner = .cell(sheet: sheetName, ref: cell)
        }
        switch inner {
        case .cell, .name, .qualifiedName:
            break
        default:
            return nil
        }
        // Chỉ nhận khi neo thật sự tràn: kiểm chứng qua `indirectSpill`
        // (đánh giá lại lưới tràn của neo); neo không tràn → #REF!, neo bị
        // chặn → #SPILL! — cả hai đều để đường thường trả thay.
        do { _ = try indirectSpill(inner) } catch { return nil }
        return inner
    }

    /// Biểu thức neo tràn của `CHOOSE(k, D1#, ...)` (M7 lát 118): CHOOSE trả
    /// `.array` nên OFFSET(CHOOSE(1,D1#),...) chỉ thấy mảng → #VALUE!; nay
    /// theo CHOOSE tới neo tràn rồi dịch trên lưới tràn như OFFSET(D1#,...)
    /// trực tiếp (lát 113). Nội bộ module (không private) để `spillExpr(ofName:)`
    /// (FormulaEvaluator) theo tên có công thức là CHOOSE(1,D1#).
    /// - Chỉ số cắt về nguyên (hướng 0); ngoài phạm vi → nil để đường thường
    ///   cho CHOOSE tự trả #VALUE!; chỉ số không phải số / lỗi trong đối số
    ///   vẫn ném để lan truyền như CHOOSE trực tiếp.
    /// - Nhánh được chọn: `.spill` → neo đó (kiểm chứng tràn qua
    ///   `indirectSpill`, như lát 116); `.name` → biến LET/LAMBDA giữ tràn
    ///   (ghi trong `spillAnchors`, lát 114) hoặc tên có công thức tràn qua
    ///   `spillExpr` (lát 115, biến che tên định nghĩa cùng tên);
    ///   `.qualifiedName` → tên có định rõ sheet; `.call` INDIRECT →
    ///   `indirectSpillInner`; `.call` CHOOSE lồng nhau → đệ quy, tối đa 8.
    /// - Trả nil khi nhánh không phải tràn (vùng thường, hằng mảng, ô/vô
    ///   hướng...) để đường thường xử lý: vùng thường vẫn là tham chiếu cho
    ///   OFFSET, còn lại #VALUE! như Excel.
    func chooseSpillInner(_ fargs: [FormulaExpr], depth: Int = 0) throws -> FormulaExpr? {
        try need(fargs, 2...Int.max)
        let i = try nm(fargs[0]).rounded(.towardZero)
        guard i >= 1, Int(i) < fargs.count else { return nil }
        let sel = fargs[Int(i)]
        switch sel {
        case .spill(let inner):
            switch inner {
            case .cell, .name, .qualifiedName:
                break
            default:
                return nil
            }
            // Chỉ nhận khi neo thật sự tràn; neo không tràn/bị chặn → nil
            // để đường thường cho CHOOSE tự trả lỗi đúng hợp đồng (#VALUE!/#SPILL!).
            do { _ = try indirectSpill(inner) } catch { return nil }
            return inner
        case .name(let n):
            let key = n.uppercased()
            if env[key] != nil {
                // Biến LET/LAMBDA che tên định nghĩa cùng tên (lát 115):
                // giữ tràn thì theo neo của biến, không thì nil (không rơi
                // xuống tên định nghĩa).
                if let anchor = spillAnchors[key] {
                    return .cell(sheet: anchor.sheet, ref: anchor.anchor)
                }
                return nil
            }
            return spillExpr(ofName: n)
        case .qualifiedName(let sh, let n):
            guard let scope = context.resolveSheet(sh) else { return nil }
            return spillExpr(ofName: n, scopeSheet: scope)
        case .call(let fname, let fargs2):
            if fname.uppercased() == "INDIRECT" {
                return try indirectSpillInner(fargs2)
            }
            if fname.uppercased() == "CHOOSE", depth < 8 {
                return try chooseSpillInner(fargs2, depth: depth + 1)
            }
            return nil
        default:
            return nil
        }
    }

    /// Tách tiền tố sheet "Tên!" / "'Tên có khoảng trắng'!" khỏi chuỗi tham chiếu
    /// (dấu ! trong cặp nháy đơn không tính). Trả (tên sheet đã bỏ trích, phần còn lại).
    private static func splitSheetPrefix(_ s: String) -> (String?, String) {
        var inQuotes = false
        var idx = s.startIndex
        while idx < s.endIndex {
            let ch = s[idx]
            if ch == "'" {
                let nxt = s.index(after: idx)
                if inQuotes, nxt < s.endIndex, s[nxt] == "'" { idx = s.index(after: nxt); continue }
                inQuotes.toggle()
            } else if ch == "!", !inQuotes {
                var name = String(s[..<idx])
                if name.hasPrefix("'"), name.hasSuffix("'"), name.count >= 2 {
                    name = String(name.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
                }
                return (name, String(s[s.index(after: idx)...]))
            }
            idx = s.index(after: idx)
        }
        return (nil, s)
    }

    /// Một đầu mút R1C1: "R<hàng>C<cột>" tuyệt đối; "R"/"C" trần = cùng hàng/cột
    /// với ô công thức; "R[±n]"/"C[±n]" = lệch tương đối so với ô công thức
    /// (cần neo; không có neo → nil). Ngoài giới hạn hàng/cột → nil.
    private static func parseR1C1Endpoint(_ s: String, anchor: CellReference?) -> CellReference? {
        let u = s.uppercased()
        guard u.hasPrefix("R") else { return nil }
        var i = u.index(after: u.startIndex)
        var row: Int
        if i < u.endIndex, u[i] == "[" {
            guard let close = u[i...].firstIndex(of: "]"),
                  let d = Int(u[u.index(after: i)..<close]),
                  let a = anchor else { return nil }
            row = a.row + d
            i = u.index(after: close)
        } else {
            var digits = ""
            while i < u.endIndex, u[i].isNumber { digits.append(u[i]); i = u.index(after: i) }
            if digits.isEmpty {
                guard let a = anchor else { return nil }
                row = a.row
            } else if let d = Int(digits) {
                row = d
            } else { return nil }
        }
        guard i < u.endIndex, u[i] == "C" else { return nil }
        i = u.index(after: i)
        var col: Int
        if i < u.endIndex, u[i] == "[" {
            guard let close = u[i...].firstIndex(of: "]"),
                  let d = Int(u[u.index(after: i)..<close]),
                  let a = anchor else { return nil }
            col = a.column + d
            i = u.index(after: close)
        } else {
            var digits = ""
            while i < u.endIndex, u[i].isNumber { digits.append(u[i]); i = u.index(after: i) }
            if digits.isEmpty {
                guard let a = anchor else { return nil }
                col = a.column
            } else if let d = Int(digits) {
                col = d
            } else { return nil }
        }
        guard i == u.endIndex,
              (1...CellReference.maxRow).contains(row),
              (1...CellReference.maxColumn).contains(col) else { return nil }
        return CellReference(column: col, row: row)
    }

    // MARK: Văn bản

    private func leftRight(_ isLeft: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...2)
        let s = us(try tx(a[0]))
        let n = a.count == 2 ? try nm(a[1]).rounded(.towardZero) : 1
        guard n >= 0 else { throw fail(FormulaErrors.value) }
        let k = min(Int(min(n, 1e9)), s.count)
        return .string(str(isLeft ? s.prefix(k) : s.suffix(k)))
    }

    private func mid(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let s = us(try tx(a[0]))
        let start = try nm(a[1]).rounded(.towardZero), n = try nm(a[2]).rounded(.towardZero)
        guard start >= 1, n >= 0 else { throw fail(FormulaErrors.value) }
        guard start <= Double(s.count) else { return .string("") }
        let from = Int(start) - 1
        let to = min(s.count, from + Int(min(n, 1e9)))
        return .string(str(s[from..<to]))
    }

    private func findSearch(_ isSearch: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...3)
        let find = try tx(a[0]), within = try tx(a[1])
        let start = a.count == 3 ? try nm(a[2]).rounded(.towardZero) : 1
        let w = us(within)
        guard start >= 1, start <= Double(w.count) + (w.isEmpty && start == 1 ? 1 : 0) else { throw fail(FormulaErrors.value) }
        let from = Int(start) - 1
        if isSearch {
            guard let i = WildcardPattern(find).firstIndex(in: within, from: from) else { throw fail(FormulaErrors.value) }
            return .number(Double(i + 1))
        }
        let f = us(find)
        if f.isEmpty { return .number(Double(from + 1)) }
        if f.count <= w.count {
            for i in from...(w.count - f.count) where Array(w[i..<(i + f.count)]) == f { return .number(Double(i + 1)) }
        }
        throw fail(FormulaErrors.value)
    }

    private func substitute(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...4)
        let text = us(try tx(a[0])), old = us(try tx(a[1])), new = try tx(a[2])
        var instance = 0
        if a.count == 4 {
            let n = try nm(a[3]).rounded(.towardZero)
            guard n >= 1 else { throw fail(FormulaErrors.value) }
            instance = Int(n)
        }
        if old.isEmpty { return .string(str(text)) }
        var out = "", i = 0, seen = 0
        while i < text.count {
            if i + old.count <= text.count, Array(text[i..<(i + old.count)]) == old {
                seen += 1
                if instance == 0 || seen == instance {
                    out += new; i += old.count
                    if instance != 0 { out += str(text[i...]); return .string(out) }
                    continue
                }
                out += str(text[i..<(i + old.count)]); i += old.count
                continue
            }
            out += str([text[i]]); i += 1
        }
        return .string(out)
    }

    private func replace(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...4)
        let s = us(try tx(a[0]))
        let start = try nm(a[1]).rounded(.towardZero), n = try nm(a[2]).rounded(.towardZero)
        let new = try tx(a[3])
        guard start >= 1, n >= 0 else { throw fail(FormulaErrors.value) }
        let from = min(s.count, Int(min(start, 1e9)) - 1)
        let to = min(s.count, from + Int(min(n, 1e9)))
        return .string(str(s[..<from]) + new + str(s[to...]))
    }

    // MARK: Văn bản byte đôi DBCS (M7 lát 83, INBOX-MAC #17)
    //
    // Excel đếm byte theo ngôn ngữ DBCS mặc định: ký tự rộng (CJK toàn chiều
    // rộng, Hangul, kana toàn chiều rộng, ký tự ngoài BMP) = 2 byte, còn lại
    // = 1 byte (kể cả katakana nửa chiều rộng U+FF61–U+FF9F và ký tự Latin).
    // Vị trí byte rơi giữa một ký tự rộng thì các hàm cắt (LEFTB/RIGHTB/MIDB)
    // bỏ ký tự bị cắt dở; REPLACEB thay cả ký tự giao với vùng byte.
    // PHONETIC không có dữ liệu furigana trong engine nên trả lại đúng chuỗi
    // đầu vào — cùng hành vi LibreOffice khi không có furigana.

    /// Số byte của một ký tự theo mô hình DBCS của Excel.
    private static func byteWidth(_ v: UInt32) -> Int {
        switch v {
        case 0x1100...0x115F, 0x2E80...0x303E, 0x3041...0x33FF, 0x3400...0x4DBF,
             0x4E00...0x9FFF, 0xA000...0xA4CF, 0xAC00...0xD7A3, 0xF900...0xFAFF,
             0xFE10...0xFE19, 0xFE30...0xFE6F, 0xFF00...0xFF60, 0xFFE0...0xFFE6:
            return 2
        default:
            return v > 0xFFFF ? 2 : 1
        }
    }

    /// Vị trí byte (0-based) nơi mỗi ký tự bắt đầu; offs.count == s.count + 1,
    /// offs.last == tổng số byte.
    private func byteOffsets(_ s: [Unicode.Scalar]) -> [Int] {
        var offs = [0]
        offs.reserveCapacity(s.count + 1)
        for sc in s { offs.append(offs.last! + Self.byteWidth(sc.value)) }
        return offs
    }

    private func lenB(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let s = us(try tx(a[0]))
        return .number(Double(s.reduce(0) { $0 + Self.byteWidth($1.value) }))
    }

    private func leftRightB(left: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...2)
        let s = us(try tx(a[0]))
        let n = a.count == 2 ? try nm(a[1]).rounded(.towardZero) : 1
        guard n >= 0 else { throw fail(FormulaErrors.value) }
        let offs = byteOffsets(s)
        let total = offs.last!
        let k = Int(min(n, 1e9))
        if left {
            var end = 0
            for i in s.indices where offs[i + 1] <= k { end = i + 1 }
            return .string(str(s[..<end]))
        }
        var start = s.count
        for i in s.indices where total - offs[i] <= k { start = i; break }
        return .string(str(s[start...]))
    }

    private func midB(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let s = us(try tx(a[0]))
        let start = try nm(a[1]).rounded(.towardZero), n = try nm(a[2]).rounded(.towardZero)
        guard start >= 1, n >= 0 else { throw fail(FormulaErrors.value) }
        let offs = byteOffsets(s)
        let total = offs.last!
        let startByte = Int(min(start, 1e9)) - 1
        guard startByte < total else { return .string("") }
        // Ký tự đầu tiên bắt đầu tại hoặc sau startByte (vị trí rơi giữa ký
        // tự thì bỏ ký tự đó); chỉ giữ ký tự nằm gọn trong [startByte, endByte).
        var from = s.count
        for i in s.indices where offs[i] >= startByte { from = i; break }
        let endByte = startByte + Int(min(n, 1e9))
        var to = from
        for i in from..<s.count where offs[i + 1] <= endByte { to = i + 1 }
        return .string(str(s[from..<to]))
    }

    private func findSearchB(search isSearch: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...3)
        let find = try tx(a[0]), within = try tx(a[1])
        let start = a.count == 3 ? try nm(a[2]).rounded(.towardZero) : 1
        let w = us(within)
        let offs = byteOffsets(w)
        let total = offs.last!
        guard start >= 1, start <= Double(total) + (total == 0 && start == 1 ? 1 : 0) else { throw fail(FormulaErrors.value) }
        // Tìm từ ký tự đầu tiên bắt đầu tại hoặc sau vị trí byte start.
        var from = w.count
        for i in w.indices where offs[i] >= Int(start) - 1 { from = i; break }
        if isSearch {
            guard let i = WildcardPattern(find).firstIndex(in: within, from: from) else { throw fail(FormulaErrors.value) }
            return .number(Double(offs[i] + 1))
        }
        let f = us(find)
        if f.isEmpty { return .number(Double(Int(start))) }
        if f.count <= w.count, from <= w.count - f.count {
            for i in from...(w.count - f.count) where Array(w[i..<(i + f.count)]) == f { return .number(Double(offs[i] + 1)) }
        }
        throw fail(FormulaErrors.value)
    }

    private func replaceB(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...4)
        let s = us(try tx(a[0]))
        let start = try nm(a[1]).rounded(.towardZero), n = try nm(a[2]).rounded(.towardZero)
        let new = try tx(a[3])
        guard start >= 1, n >= 0 else { throw fail(FormulaErrors.value) }
        let offs = byteOffsets(s)
        let startByte = Int(min(start, 1e9)) - 1
        // from: ký tự đầu tiên bắt đầu tại hoặc sau startByte; khi n > 0 và
        // startByte rơi giữa một ký tự thì ký tự đó cũng nằm trong vùng thay.
        var from = s.count
        for i in s.indices where offs[i] >= startByte { from = i; break }
        var to = from
        if n > 0 {
            if from > 0 && offs[from] > startByte { from -= 1 }
            let endByte = startByte + Int(min(n, 1e9))
            to = s.count
            for i in from..<s.count where offs[i] >= endByte { to = i; break }
        }
        return .string(str(s[..<from]) + new + str(s[to...]))
    }

    private func phonetic(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        return .string(try tx(a[0]))
    }

    private func text(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let v = try sc(a[0])
        let fmt = try tx(a[1])
        // Định dạng văn bản "@": trả nguyên văn bản của giá trị.
        if fmt == "@" { return .string(FormulaEvaluator.text(v)) }
        var x: Double
        switch v {
        case .number(let d): x = d
        case .empty: x = 0
        // Chuỗi/bool: chuỗi số thì ép sang số (Excel), còn lại dùng section văn bản
        // (thứ 4 nếu có) với '@' thay bằng chính văn bản — M7 lát 89.
        case .bool: return .string(FormulaTextFormat.formatText(FormulaEvaluator.text(v), fmt))
        case .string(let s):
            guard let d = FormulaEvaluator.parseValue(s) else {
                return .string(FormulaTextFormat.formatText(s, fmt))
            }
            x = d
        case .error: return v
        }
        guard let out = FormulaTextFormat.format(x, fmt) else { throw fail(FormulaErrors.value) }
        return .string(out)
    }


    /// Phân tích chuỗi thành số theo kiểu VALUE(): số, "12%", "1,234.5", ngày ISO, giờ hh:mm[:ss].
    static func parseValue(_ raw: String) -> Double? {
        let t = raw.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return nil }
        var body = t, scale = 1.0
        if body.hasSuffix("%") { body.removeLast(); scale = 0.01 }
        if body.contains(",") {
            let parts = body.split(separator: ",", omittingEmptySubsequences: false)
            let head = parts[0].trimmingCharacters(in: CharacterSet(charactersIn: "+-"))
            let lastInt = parts.last!.split(separator: ".", omittingEmptySubsequences: false).first.map(String.init) ?? ""
            let midOK = parts.dropFirst().dropLast().allSatisfy { $0.count == 3 }
            guard !head.isEmpty, head.count <= 3, midOK, lastInt.count == 3 else { return nil }
            body = body.replacingOccurrences(of: ",", with: "")
        }
        if FormulaCriterion.isPlainNumber(body), let d = Double(body), d.isFinite { return d * scale }
        if scale == 1.0, let d = ExcelDate.parse(t) { return d }
        return nil
    }

    private func flattenText(_ a: [FormulaExpr]) throws -> [CellValue] {
        var out: [CellValue] = []
        for e in a {
            for v in try grid(e).flat {
                if case .error = v { throw Abort(value: v) }
                out.append(v)
            }
        }
        return out
    }

    private func concat(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...Int.max)
        return .string(try flattenText(a).map(FormulaEvaluator.text).joined())
    }

    private func textjoin(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...Int.max)
        let delim = try tx(a[0])
        let ignore = try bl(a[1])
        var parts: [String] = []
        for v in try flattenText(Array(a[2...])) {
            let s = FormulaEvaluator.text(v)
            if ignore && s.isEmpty { continue }
            parts.append(s)
        }
        return .string(parts.joined(separator: delim))
    }

    /// Giá trị khi TEXTBEFORE/TEXTAFTER không tìm thấy phân_cách: đối số thứ 6
    /// nếu có (ô trống → 0 như XLOOKUP), không thì #N/A.
    private func textNotFound(_ a: [FormulaExpr]) throws -> CellValue {
        if a.count == 6, a[5] != .empty {
            let v = try sc(a[5])
            return v == .empty ? .number(0) : v
        }
        throw fail(FormulaErrors.na)
    }

    /// M7 lát 27: TEXTBEFORE/TEXTAFTER(văn_bản, phân_cách, [lần=1],
    /// [chế_độ_khớp=0], [khớp_cuối=0], [nếu_không_tìm_thấy]): phần trước/sau
    /// lần xuất hiện thứ `lần` của phân_cách. lần dương đếm từ đầu, lần âm
    /// đếm từ cuối; lần = 0 → #VALUE!; chế_độ_khớp chỉ 0 (phân biệt hoa/thường)
    /// hoặc 1, khớp_cuối chỉ 0/1, ngoài ra → #VALUE!; phân_cách rỗng → #VALUE!;
    /// không tìm thấy: trả nếu_không_tìm_thấy nếu có, không thì #N/A;
    /// khớp_cuối = 1 coi đầu/cuối văn bản như một lần xuất hiện nữa (cuối văn
    /// bản khi lần dương, đầu văn bản khi lần âm); lỗi trong đối số lan truyền.
    private func textBeforeAfter(before: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...6)
        let text = us(try tx(a[0]))
        let delim = us(try tx(a[1]))
        guard !delim.isEmpty else { throw fail(FormulaErrors.value) }
        var instance = 1
        if a.count >= 3, a[2] != .empty {
            let n = try nm(a[2]).rounded(.towardZero)
            guard n.isFinite, n != 0 else { throw fail(FormulaErrors.value) }
            guard abs(n) <= 1_000_000 else { return try textNotFound(a) }
            instance = Int(n)
        }
        var caseInsensitive = false
        if a.count >= 4, a[3] != .empty {
            let m = try nm(a[3]).rounded(.towardZero)
            guard m == 0 || m == 1 else { throw fail(FormulaErrors.value) }
            caseInsensitive = m == 1
        }
        var matchEnd = false
        if a.count >= 5, a[4] != .empty {
            let m = try nm(a[4]).rounded(.towardZero)
            guard m == 0 || m == 1 else { throw fail(FormulaErrors.value) }
            matchEnd = m == 1
        }
        let occ = FormulaEvaluator.findOccurrences(in: text, delimiter: delim, caseInsensitive: caseInsensitive)
        let n = occ.count
        var start: Int? = nil, end: Int? = nil
        if instance > 0 {
            if instance <= n { start = occ[instance - 1]; end = start! + delim.count }
            else if matchEnd, instance == n + 1 { start = text.count; end = text.count }
        } else {
            let k = -instance
            if k <= n { start = occ[n - k]; end = start! + delim.count }
            else if matchEnd, k == n + 1 { start = 0; end = 0 }
        }
        guard let ms = start, let me = end else { return try textNotFound(a) }
        return .string(str(before ? text[..<ms] : text[me...]))
    }

    /// M7 lát 44: CLEAN/PROPER/REPT/T/CODE/CHAR/UNICODE/UNICHAR/NUMBERVALUE.
    /// CLEAN bỏ ký tự điều khiển 0–31 (giữ 127); PROPER viết hoa chữ cái đầu
    /// mỗi từ — ký tự không phải chữ là ranh giới từ, như Excel ("don't" →
    /// "Don'T"); REPT lặp chuỗi, số lần < 0 hoặc kết quả > 32.767 ký tự →
    /// #VALUE!; T chỉ giữ lại chuỗi, mọi kiểu khác → ""; CODE/CHAR theo bảng
    /// Windows-1252 (ký tự ngoài bảng lấy mã Unicode; đối chiếu COM thật là
    /// việc của Windows ở cổng M1 #11); UNICODE/UNICHAR theo mã điểm Unicode
    /// đầy đủ (loại dải surrogate); NUMBERVALUE đổi chuỗi thành số theo dấu
    /// thập phân/nhóm cho trước (mặc định "." / ","), chuỗi rỗng → 0.
    private func cleanText(_ s: String) -> String {
        String(String.UnicodeScalarView(s.unicodeScalars.filter { $0.value >= 32 }))
    }

    private func properText(_ s: String) -> String {
        var out = "", prevLetter = false
        for sc in s.unicodeScalars {
            let isLetter = CharacterSet.letters.contains(sc)
            if isLetter {
                out += prevLetter ? String(sc).lowercased() : String(sc).uppercased()
            } else {
                out.unicodeScalars.append(sc)
            }
            prevLetter = isLetter
        }
        return out
    }

    private func rept(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let s = try tx(a[0])
        if s.isEmpty { return .string("") }
        let n = try nm(a[1]).rounded(.towardZero)
        guard n.isFinite, n >= 0, n <= 32_767 else { throw fail(FormulaErrors.value) }
        guard us(s).count * Int(n) <= 32_767 else { throw fail(FormulaErrors.value) }
        return .string(String(repeating: s, count: Int(n)))
    }

    private func tFn(_ e: FormulaExpr) throws -> CellValue {
        if case .string(let s) = try sc(e) { return .string(s) }
        return .string("")
    }

    /// Dấu câu Windows-1252 ở 128–159 (không có trong Latin-1).
    private static let win1252Punct: [UInt32: UInt32] = [
        0x20AC: 128, 0x201A: 130, 0x0192: 131, 0x201E: 132, 0x2026: 133,
        0x2020: 134, 0x2021: 135, 0x02C6: 136, 0x2030: 137, 0x0160: 138,
        0x2039: 139, 0x0152: 140, 0x017D: 142, 0x2018: 145, 0x2019: 146,
        0x201C: 147, 0x201D: 148, 0x2022: 149, 0x2013: 150, 0x2014: 151,
        0x02DC: 152, 0x2122: 153, 0x0161: 154, 0x203A: 155, 0x0153: 156,
        0x017E: 158, 0x0178: 159,
    ]

    private func codePoint(_ a: [FormulaExpr], unicode: Bool) throws -> CellValue {
        try need(a, 1...1)
        guard let first = us(try tx(a[0])).first else { throw fail(FormulaErrors.value) }
        if unicode { return .number(Double(first.value)) }
        if first.value <= 255 { return .number(Double(first.value)) }
        if let b = Self.win1252Punct[first.value] { return .number(Double(b)) }
        return .number(Double(first.value))
    }

    private func charFromCode(_ a: [FormulaExpr], unicode: Bool) throws -> CellValue {
        try need(a, 1...1)
        let n = try nm(a[0]).rounded(.towardZero)
        guard n.isFinite else { throw fail(FormulaErrors.value) }
        if unicode {
            guard n >= 1, n <= 0x10FFFF else { throw fail(FormulaErrors.value) }
            let v = UInt32(n)
            guard !(0xD800...0xDFFF).contains(v), let sc = Unicode.Scalar(v) else {
                throw fail(FormulaErrors.value)
            }
            return .string(String(sc))
        }
        guard n >= 1, n <= 255 else { throw fail(FormulaErrors.value) }
        let v = UInt32(n)
        if let cp = Self.win1252Punct.first(where: { $0.value == v })?.key,
           let sc = Unicode.Scalar(cp) { return .string(String(sc)) }
        guard let sc = Unicode.Scalar(v) else { throw fail(FormulaErrors.value) }
        return .string(String(sc))
    }

    private func numberValue(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...3)
        let raw = try tx(a[0]).trimmingCharacters(in: .whitespaces)
        if raw.isEmpty { return .number(0) }
        var dec: Unicode.Scalar? = "."
        var grp: Unicode.Scalar? = ","
        if a.count >= 2, a[1] != .empty {
            let s = us(try tx(a[1]))
            guard s.count == 1 else { throw fail(FormulaErrors.value) }
            dec = s[0]
        }
        if a.count >= 3, a[2] != .empty {
            let s = us(try tx(a[2]))
            guard s.count == 1 else { throw fail(FormulaErrors.value) }
            grp = s[0]
        }
        if dec == grp { throw fail(FormulaErrors.value) }
        var body = raw, scale = 1.0
        if body.hasSuffix("%") { body.removeLast(); scale = 0.01 }
        if let g = grp { body = body.replacingOccurrences(of: String(g), with: "") }
        if let d = dec, d != "." { body = body.replacingOccurrences(of: String(d), with: ".") }
        guard FormulaCriterion.isPlainNumber(body), let v = Double(body), v.isFinite else {
            throw fail(FormulaErrors.value)
        }
        return .number(v * scale)
    }

    // MARK: Ngày giờ

    private func dateArg(_ e: FormulaExpr) throws -> Int {
        let v = try sc(e)
        var d: Double
        if case .string(let s) = v {
            // Excel ép chuỗi số thành serial (YEAR("45292") = 2024,
            // YEAR("7") = 1900) trước khi thử đọc dạng ngày/giờ.
            if let n = Double(s.trimmingCharacters(in: .whitespaces)) {
                d = n
            } else if let p = ExcelDate.parse(s) {
                d = p
            } else {
                throw fail(FormulaErrors.value)
            }
        } else {
            guard let n = number(v) else { throw fail(FormulaErrors.value) }
            d = n
        }
        guard d >= 0, d < 2_958_466 else { throw fail(FormulaErrors.num) }
        return Int(d.rounded(.down))
    }

    private func date(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        var y = Int(try nm(a[0]).rounded(.towardZero))
        let m = Int(try nm(a[1]).rounded(.towardZero))
        let d = Int(try nm(a[2]).rounded(.towardZero))
        guard y >= 0, y < 10000 else { throw fail(FormulaErrors.num) }
        if y < 1900 { y += 1900 }
        guard let s = ExcelDate.serial(year: y, month: m, day: d) else { throw fail(FormulaErrors.num) }
        return .number(Double(s))
    }

    private func ymd(_ name: String, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let s = try dateArg(a[0])
        guard let c = ExcelDate.civil(fromSerial: s) else { throw fail(FormulaErrors.num) }
        // Excel: YEAR(0) = 1899 (serial 0 = 1899-12-31) nhưng MONTH(0) = 1, DAY(0) = 0.
        let year = s == 0 ? 1899 : c.year
        return .number(Double(name == "YEAR" ? year : (name == "MONTH" ? c.month : c.day)))
    }

    /// M7 lát 85: THAIYEAR / THAIMONTHOFYEAR / THAIDAYOFWEEK — lịch Thái (Phật giáo):
    /// tháng/ngày giống hệt lịch Gregorian, năm = năm Gregorian + 543.
    /// THAIDAYOFWEEK: 1 = Chủ nhật … 7 = Thứ bảy (như WEEKDAY loại 1).
    /// Đối số xử lý như YEAR/MONTH/WEEKDAY (dateArg): chuỗi ngày được ép kiểu,
    /// serial âm hoặc vượt 9999-12-31 → #NUM!, không phải ngày → #VALUE!.
    private func thaiDate(_ name: String, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let s = try dateArg(a[0])
        guard let c = ExcelDate.civil(fromSerial: s) else { throw fail(FormulaErrors.num) }
        switch name {
        // Excel: THAIYEAR(0) = 2442 (1899 + 543, như YEAR(0) = 1899).
        case "THAIYEAR": return .number(Double((s == 0 ? 1899 : c.year) + 543))
        case "THAIMONTHOFYEAR": return .number(Double(c.month))
        default: return .number(Double(ExcelDate.weekday(s)))
        }
    }

    private func monthShift(_ eom: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let s = try dateArg(a[0])
        let months = Int(try nm(a[1]).rounded(.towardZero))
        guard let r = eom ? ExcelDate.endOfMonth(serial: s, months: months) : ExcelDate.addMonths(serial: s, months: months) else {
            throw fail(FormulaErrors.num)
        }
        return .number(Double(r))
    }

    private func datedif(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let s = try dateArg(a[0]), e = try dateArg(a[1])
        let unit = try tx(a[2])
        guard s <= e else { throw fail(FormulaErrors.num) }
        guard let r = ExcelDate.datedif(start: s, end: e, unit: unit) else { throw fail(FormulaErrors.num) }
        return .number(Double(r))
    }

    /// M7: WEEKDAY(serial, [return_type]): 1 = Chủ nhật 1..Thứ bảy 7 (mặc định),
    /// 2 = Thứ hai 1..Chủ nhật 7, 3 = Thứ hai 0..Chủ nhật 6; loại khác → #NUM!.
    /// Serial 0 → 7 (thứ Bảy theo cách đếm của Excel); serial âm → #NUM! (dateArg).
    /// M7 lát 87: ISOMITTED(tên_tham_số) — TRUE khi tham số LAMBDA đang xét bị
    /// bỏ qua ở lần gọi này (Excel 365). Chỉ nhận đúng 1 đối số là tên trần;
    /// tên đó phải là tham số LAMBDA đang trong phạm vi (kể cả tham số của
    /// lambda ngoài qua bao đóng, xem `lambdaParamNames`); tên khác — biến
    /// LET, tên định nghĩa, ô, hoặc tên không có trong phạm vi — và mọi dạng
    /// đối số khác đều → #VALUE!. LƯU Ý: tập `lambdaParamNames` hợp cả tham
    /// số tại điểm GỌI, nên trường hợp rất hiếm — biến LET trong môi trường đã
    /// chụp trùng tên với tham số của lambda bao ngoài tại điểm gọi — sẽ trả
    /// FALSE thay vì #VALUE!; cần Excel thật (COM, #11) mới phân biệt được.
    private func isOmitted(_ a: [FormulaExpr]) throws -> CellValue {
        guard a.count == 1, case .name(let n) = a[0] else { throw fail(FormulaErrors.value) }
        let key = n.uppercased()
        if let v = env[key], case .omitted = v { return .bool(true) }
        guard lambdaParamNames.contains(key) else {
            // M7 lát 395: tên không phải tham số LAMBDA trong phạm vi
            // (gồm dùng ngoài LAMBDA) -> #CALC! như Excel; trước đây
            // #VALUE!. Đối số không phải tên / sai số lượng giữ #VALUE!.
            throw fail(FormulaErrors.calc)
        }
        return .bool(false)
    }

    /// Họ hàm kiểm tra loại giá trị. Khác các hàm khác, đối số lỗi KHÔNG làm cả hàm lỗi:
    /// `ISERROR(1/0)` là TRUE, `ERROR.TYPE(1/0)` là 2.
    private func info(_ name: String, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let raw = eval(a[0])
        let v = scalar(raw)
        // Vùng/mảng nhiều ô mà scalar() không rút về được (giao ngầm thất bại) → #VALUE!
        // như Excel; ô đơn chứa lỗi thì IS* trả FALSE/kiểm lỗi, không lan truyền.
        // TYPE đã trả 64 ở dưới; N/T/ISEVEN/ISODD tự lan truyền lỗi scalar nên không cần chặn.
        if isMultiValue(raw), case .error(let e) = v, e == FormulaErrors.value, !scalarReduced(raw) {
            switch name {
            case "ISBLANK", "ISNUMBER", "ISTEXT", "ISLOGICAL", "ISERROR", "ISERR", "ISNA", "ISNONTEXT", "ISTHAIDIGIT", "ERROR.TYPE":
                throw fail(FormulaErrors.value)
            default: break
            }
        }
        func isError(_ e: String?) -> Bool { if case .error(let x) = v { return e == nil || x == e } else { return false } }
        switch name {
        case "ISBLANK":
            if case .empty = v { return .bool(true) }
            return .bool(false)
        case "ISNUMBER": if case .number = v { return .bool(true) }; return .bool(false)
        case "ISTEXT": if case .string = v { return .bool(true) }; return .bool(false)
        case "ISLOGICAL": if case .bool = v { return .bool(true) }; return .bool(false)
        case "ISNONTEXT": if case .string = v { return .bool(false) }; return .bool(true)
        case "ISTHAIDIGIT":
            // M7 lát 86: TRUE khi giá trị là chuỗi không rỗng và mọi ký tự đều
            // là chữ số Thái ๐–๙ (U+0E50–U+0E59); số/logic/trống → FALSE; lỗi
            // trong đối số → FALSE như mọi hàm IS* (không lan truyền).
            if case .string(let s) = v, !s.isEmpty,
               s.unicodeScalars.allSatisfy({ $0.value >= 0x0E50 && $0.value <= 0x0E59 }) {
                return .bool(true)
            }
            return .bool(false)
        case "ISERROR": return .bool(isError(nil))
        case "ISNA": return .bool(isError(FormulaErrors.na))
        case "ISERR":
            if case .error(let e) = v { return .bool(e != FormulaErrors.na) }
            return .bool(false)
        case "ISEVEN", "ISODD":
            if case .error = v { return v }
            if case .bool = v { throw fail(FormulaErrors.value) }
            guard let n = number(v), n.isFinite else { throw fail(FormulaErrors.value) }
            let even = Int(n.rounded(.towardZero)) % 2 == 0
            return .bool(name == "ISEVEN" ? even : !even)
        case "N":
            switch v {
            case .number, .error: return v
            case .bool(let b): return .number(b ? 1 : 0)
            default: return .number(0)
            }
        case "T":
            switch v {
            case .string, .error: return v
            default: return .string("")
            }
        case "TYPE":
            if isMultiValue(raw) { return .number(64) }
            switch v {
            case .number, .empty: return .number(1)
            case .string: return .number(2)
            case .bool: return .number(4)
            case .error: return .number(16)
            }
        default: // ERROR.TYPE
            guard case .error(let e) = v else { return .error(FormulaErrors.na) }
            let codes = ["#NULL!": 1, "#DIV/0!": 2, "#VALUE!": 3, "#REF!": 4, "#NAME?": 5, "#NUM!": 6, "#N/A": 7,
                         "#SPILL!": 9, "#CALC!": 14]
            guard let c = codes[e] else { return .error(FormulaErrors.na) }
            return .number(Double(c))
        }
    }

    private func isMultiValue(_ v: EvalValue) -> Bool {
        switch v {
        case .scalar, .lambda, .omitted: return false
        case .array(let rows), .areas(let rows, _): return rows.count > 1 || (rows.first?.count ?? 0) > 1
        case .ref(_, let r): return r.start != r.end
        }
    }

    /// scalar() có rút được vùng/mảng nhiều ô về một giá trị không? Giao ngầm thành công
    /// thì v là giá trị ô giao nhau — kể cả khi ô đó chứa lỗi #VALUE!; thất bại thì v = #VALUE!.
    /// Giữ đồng bộ với scalar() (FormulaEvaluator.swift) — M7 lát 70: trong CSE,
    /// scalar() luôn rút được (giá trị, hoặc #N/A khi ô vượt mảng), nên trả true.
    private func scalarReduced(_ raw: EvalValue) -> Bool {
        switch raw {
        case .ref(_, let r):
            guard r.start != r.end else { return true } // ô đơn: luôn rút được
            guard let pos = position else { return false } // không có vị trí: giao ngầm thất bại
            let col = r.start.column == r.end.column ? r.start.column : pos.column
            let row = r.start.row == r.end.row ? r.start.row : pos.row
            if r.contains(CellReference(column: col, row: row)) { return true }
            // Trong CSE, scalar() rút được về giá trị (ánh xạ phát) hoặc #N/A.
            return arrayOrigin != nil
        case .array(let rows):
            guard rows.count > 1 || (rows.first?.count ?? 0) > 1 else { return true }
            // Trong CSE, scalar() rút được về giá trị hoặc #N/A.
            return position != nil && arrayOrigin != nil
        case .areas(let rows, _):
            // M7 lát 108: như .array, nhưng scalar() ngoài CSE KHÔNG rút được
            // (.areas → #VALUE!); trong CSE rút được như mảng.
            guard rows.count > 1 || (rows.first?.count ?? 0) > 1 else { return true }
            return position != nil && arrayOrigin != nil
        default:
            return true
        }
    }

    /// XOR: TRUE khi số đối số TRUE là lẻ. Trong vùng/mảng, chữ và ô trống bị bỏ qua; số khác 0 tính là TRUE;
    /// không có giá trị logic/số nào → #VALUE!. Chuỗi viết thẳng làm đối số → ép "TRUE"/"FALSE" như AND/OR
    /// (M7 lát 186 — trước đây ném #VALUE! với mọi chuỗi viết thẳng, kể cả "TRUE", trái Excel; đường cũ
    /// dùng grid() nên mất phân biệt trực tiếp/gián tiếp). Chuỗi không ép được → #VALUE!.
    private func xor(_ a: [FormulaExpr]) throws -> CellValue {
        guard !a.isEmpty else { throw fail(FormulaErrors.value) }
        var seen = false
        var trues = 0
        for (v, direct) in flatten(a) {
            switch v {
            case .error: throw Abort(value: v)
            case .empty: continue
            case .string:
                if !direct { continue }
                guard let b = bool(v) else { throw fail(FormulaErrors.value) }
                seen = true; if b { trues += 1 }
            default:
                guard let b = bool(v) else { continue }
                seen = true; if b { trues += 1 }
            }
        }
        guard seen else { throw fail(FormulaErrors.value) }
        return .bool(trues % 2 == 1)
    }

    private func weekday(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...2)
        let s = try dateArg(a[0])
        var type = 1
        if a.count == 2 { type = Int(try nm(a[1]).rounded(.towardZero)) }
        let w = ExcelDate.weekday(s) // 1 = Chủ nhật … 7 = Thứ bảy
        switch type {
        case 1: return .number(Double(w))
        case 2: return .number(Double(((w + 5) % 7) + 1))
        case 3: return .number(Double((w + 5) % 7))
        case 11...17:
            // 11 = tuần bắt đầu Thứ hai (Thứ hai = 1) … 17 = bắt đầu Chủ nhật (Chủ nhật = 1).
            let dowMon1 = ((w + 5) % 7) + 1
            return .number(Double((dowMon1 - (type - 10) + 7) % 7 + 1))
        default: throw fail(FormulaErrors.num)
        }
    }

    /// M7: WEEKNUM(serial, [return_type]): tuần 1 là tuần chứa 1/1, trừ loại 21 (ISO 8601:
    /// tuần 1 là tuần chứa thứ Năm đầu tiên). Loại hợp lệ: 1 (tuần bắt đầu Chủ nhật),
    /// 2 (Thứ hai), 11–17 (tuần bắt đầu Thứ hai…Chủ nhật), 21 (ISO). Loại khác → #NUM!;
    /// serial 0 → #NUM! (Excel không có tuần của ngày 1900-01-00).
    private func weeknum(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...2)
        let s = try dateArg(a[0])
        var type = 1
        if a.count == 2 { type = Int(try nm(a[1]).rounded(.towardZero)) }
        guard s >= 1, let c = ExcelDate.civil(fromSerial: s),
              let jan1 = ExcelDate.serial(year: c.year, month: 1, day: 1) else {
            throw fail(FormulaErrors.num)
        }
        let doy = s - jan1 + 1
        /// Thứ trong tuần theo cách đếm Thứ hai 1 … Chủ nhật 7.
        func dowMon1(_ serial: Int) -> Int { ((ExcelDate.weekday(serial) + 5) % 7) + 1 }
        switch type {
        case 1:
            return .number(Double((doy + ExcelDate.weekday(jan1) - 2) / 7 + 1))
        case 2:
            return .number(Double((doy + dowMon1(jan1) - 2) / 7 + 1))
        case 11...17:
            let startDow = type - 10 // 11 = Thứ hai … 17 = Chủ nhật
            let offset = (dowMon1(jan1) - startDow + 7) % 7
            return .number(Double((doy + offset - 1) / 7 + 1))
        case 21:
            let thursday = s + (4 - dowMon1(s))
            guard let tc = ExcelDate.civil(fromSerial: thursday),
                  let jan1Thu = ExcelDate.serial(year: tc.year, month: 1, day: 1) else {
                throw fail(FormulaErrors.num)
            }
            return .number(Double((thursday - jan1Thu) / 7 + 1))
        default:
            throw fail(FormulaErrors.num)
        }
    }

    /// Ngày lễ cho NETWORKDAYS/WORKDAY: số/chuỗi ngày hợp lệ → serial; ô trống, chữ
    /// không phải ngày, TRUE/FALSE → bỏ qua; ô lỗi → lan truyền; số ngoài miền ngày → bỏ qua.
    private func holidaySet(_ e: FormulaExpr) throws -> Set<Int> {
        var out = Set<Int>()
        for v in try grid(e).flat {
            switch v {
            case .empty: continue
            case .number(let n):
                guard n >= 0, n < 2_958_466 else { continue }
                out.insert(Int(n.rounded(.down)))
            case .string(let s):
                if let p = ExcelDate.parse(s) { out.insert(Int(p.rounded(.down))) }
            case .bool: continue
            case .error(let er): throw Abort(value: .error(er))
            }
        }
        return out
    }

    /// Thứ hai–Thứ sáu và không nằm trong danh sách ngày lễ.
    private func isWorkday(_ s: Int, _ holidays: Set<Int>) -> Bool {
        let w = ExcelDate.weekday(s)
        if w == 1 || w == 7 { return false }
        return !holidays.contains(s)
    }

    /// M7: NETWORKDAYS(start, end, [holidays]): số ngày làm việc kể cả hai đầu;
    /// start > end → đếm âm (Excel trả số âm).
    private func networkdays(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...3)
        let s = try dateArg(a[0]), e = try dateArg(a[1])
        let holidays = a.count == 3 ? try holidaySet(a[2]) : Set<Int>()
        let lo = min(s, e), hi = max(s, e)
        var count = 0
        var d = lo
        while d <= hi {
            if isWorkday(d, holidays) { count += 1 }
            d += 1
        }
        return .number(Double(s <= e ? count : -count))
    }

    /// M7 lát 78: WORKDAY(start, days, [holidays]): ngày làm việc thứ `days` sau/trước start
    /// (bản thân start không tính; days = 0 → giữ nguyên start, kể cả cuối tuần — theo Excel).
    private func workday(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...3)
        let s = try dateArg(a[0])
        let days = Int(try nm(a[1]).rounded(.towardZero))
        let holidays = a.count == 3 ? try holidaySet(a[2]) : Set<Int>()
        var d = s
        var remaining = abs(days)
        let step = days >= 0 ? 1 : -1
        while remaining > 0 {
            d += step
            guard d >= 0, d < 2_958_466 else { throw fail(FormulaErrors.num) }
            if isWorkday(d, holidays) { remaining -= 1 }
        }
        return .number(Double(d))
    }

    /// M7 lát 78: mã cuối tuần cho NETWORKDAYS.INTL/WORKDAY.INTL — trả tập thứ
    /// Excel (1 = Chủ nhật … 7 = Thứ bảy) là ngày nghỉ cuối tuần.
    /// Số: 1 = T7+CN (mặc định), 2 = CN+T2, 3 = T2+T3, 4 = T3+T4, 5 = T4+T5,
    /// 6 = T5+T6, 7 = T6+T7, 11–17 = chỉ một ngày (11 = CN … 17 = T7).
    /// Chuỗi: đúng 7 ký tự 0/1, bắt đầu từ Thứ hai ("1" = nghỉ); chuỗi sai độ
    /// dài/ký tự khác → #VALUE!. Số ngoài miền (0, 8–10, 18+, ...) → #NUM!
    /// (tài liệu Microsoft Learn; golden batch4: mã 20 → #NUM!; LibreOffice
    /// gom lỗi nội bộ về #VALUE! khi xuất XLSX nên probe LO không phân biệt
    /// được — xem probe-lat90.log).
    /// Chuỗi số ("1") ép về mã số như mọi đối số số khác; chuỗi 7 ký tự 0/1
    /// luôn là đặc tả cuối tuần, không ép số (tránh "0000011" thành 11).
    private func weekendSet(_ e: FormulaExpr) throws -> Set<Int> {
        let v = try sc(e)
        if case .string(let s) = v {
            guard s.count == 7, s.allSatisfy({ $0 == "0" || $0 == "1" }) else {
                throw fail(FormulaErrors.value)
            }
            // Vị trí 0 = Thứ hai … 6 = Chủ nhật; thứ Excel: T2=2 … T7=7, CN=1.
            var out = Set<Int>()
            for (i, ch) in s.enumerated() where ch == "1" {
                out.insert(i == 6 ? 1 : i + 2)
            }
            return out
        }
        guard let n = number(v) else { throw fail(FormulaErrors.value) }
        let code = Int(n.rounded(.towardZero))
        switch code {
        case 1: return [7, 1]
        case 2: return [1, 2]
        case 3: return [2, 3]
        case 4: return [3, 4]
        case 5: return [4, 5]
        case 6: return [5, 6]
        case 7: return [6, 7]
        case 11...17: return [code - 10]
        default: throw fail(FormulaErrors.num) // M7 lát 90: mã số ngoài miền → #NUM!
        }
    }

    /// Ngày làm việc với tập cuối tuần tùy chọn: không rơi vào cuối tuần, không lễ.
    private func isWorkdayIntl(_ s: Int, _ weekend: Set<Int>, _ holidays: Set<Int>) -> Bool {
        !weekend.contains(ExcelDate.weekday(s)) && !holidays.contains(s)
    }

    /// M7 lát 78: NETWORKDAYS.INTL(start, end, [weekend], [holidays]): như
    /// NETWORKDAYS nhưng cuối tuần tùy chọn (mặc định T7+CN); start > end → đếm âm.
    private func networkdaysIntl(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...4)
        let s = try dateArg(a[0]), e = try dateArg(a[1])
        let weekend = a.count >= 3 ? try weekendSet(a[2]) : Set([1, 7])
        let holidays = a.count == 4 ? try holidaySet(a[3]) : Set<Int>()
        let lo = min(s, e), hi = max(s, e)
        var count = 0
        var d = lo
        while d <= hi {
            if isWorkdayIntl(d, weekend, holidays) { count += 1 }
            d += 1
        }
        return .number(Double(s <= e ? count : -count))
    }

    /// M7 lát 78: WORKDAY.INTL(start, days, [weekend], [holidays]): như WORKDAY
    /// nhưng cuối tuần tùy chọn; days = 0 → giữ nguyên start (kể cả cuối tuần).
    private func workdayIntl(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...4)
        let s = try dateArg(a[0])
        let days = Int(try nm(a[1]).rounded(.towardZero))
        let weekend = a.count >= 3 ? try weekendSet(a[2]) : Set([1, 7])
        let holidays = a.count == 4 ? try holidaySet(a[3]) : Set<Int>()
        var d = s
        var remaining = abs(days)
        let step = days >= 0 ? 1 : -1
        while remaining > 0 {
            d += step
            guard d >= 0, d < 2_958_466 else { throw fail(FormulaErrors.num) }
            if isWorkdayIntl(d, weekend, holidays) { remaining -= 1 }
        }
        return .number(Double(d))
    }

    /// Serial ngày/giờ (có phần thập phân) cho HOUR/MINUTE/SECOND: số, chuỗi ngày/giờ,
    /// TRUE/FALSE → 1/0; âm hoặc ≥ 2958466 → #NUM!; chuỗi không phải ngày/giờ → #VALUE!.
    private func serialArg(_ e: FormulaExpr) throws -> Double {
        let v = try sc(e)
        var d: Double
        if case .string(let s) = v {
            // Excel ép chuỗi số thành serial (HOUR("0.5") = 12) trước khi
            // thử đọc dạng ngày/giờ, như dateArg.
            if let n = Double(s.trimmingCharacters(in: .whitespaces)) {
                d = n
            } else if let p = ExcelDate.parse(s) {
                d = p
            } else {
                throw fail(FormulaErrors.value)
            }
        } else {
            guard let n = number(v) else { throw fail(FormulaErrors.value) }
            d = n
        }
        guard d >= 0, d < 2_958_466 else { throw fail(FormulaErrors.num) }
        return d
    }

    /// Tách giờ/phút/giây từ serial. Cộng epsilon 1e-4 s để bù sai số nhị phân của
    /// serial Double (tới ~2e-5 s ở serial tối đa; NOW() có độ phân giải ms nên không
    /// bị lật sai), rồi kẹp tổng số giây về [0, 86399].
    private func timeParts(_ serial: Double) -> (h: Int, m: Int, s: Int) {
        let frac = serial - serial.rounded(.down)
        var total = Int((frac * 86400 + 1e-4).rounded(.down))
        if total >= 86400 { total = 86399 }
        if total < 0 { total = 0 }
        return (total / 3600, (total % 3600) / 60, total % 60)
    }

    /// M7: TIME(hour, minute, second): mỗi đối số cắt về nguyên, phải 0...32767
    /// (ngoài miền → #NUM!); tổng số giây cuộn theo ngày (TIME(25,0,0) = 1:00).
    private func timeFn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        var parts: [Int] = []
        for e in a {
            let t = Int(try nm(e).rounded(.towardZero))
            guard (0...32767).contains(t) else { throw fail(FormulaErrors.num) }
            parts.append(t)
        }
        let total = parts[0] * 3600 + parts[1] * 60 + parts[2]
        return .number(Double(total % 86400) / 86400)
    }

    /// M7: HOUR / MINUTE / SECOND(serial): thành phần giờ của serial (chuỗi ngày/giờ
    /// cũng được); serial âm → #NUM!.
    private func hms(_ name: String, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let p = timeParts(try serialArg(a[0]))
        return .number(Double(name == "HOUR" ? p.h : (name == "MINUTE" ? p.m : p.s)))
    }

    /// M7: DATEVALUE(text): chuỗi ngày → serial nguyên (bỏ phần giờ nếu có);
    /// chỉ nhận chuỗi (số/bool → #VALUE!), chuỗi chỉ có giờ → #VALUE!.
    private func dateValue(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let v = try sc(a[0])
        guard case .string(let s) = v, let p = ExcelDate.parse(s), p >= 1 else {
            throw fail(FormulaErrors.value)
        }
        return .number(Double(Int(p.rounded(.down))))
    }

    /// M7: TIMEVALUE(text): chuỗi giờ/ngày-giờ → phần thập phân trong ngày
    /// (bỏ phần ngày nếu có); chỉ nhận chuỗi, chuỗi không phải giờ/ngày → #VALUE!.
    private func timeValue(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let v = try sc(a[0])
        guard case .string(let s) = v, let p = ExcelDate.parse(s) else {
            throw fail(FormulaErrors.value)
        }
        return .number(p - p.rounded(.down))
    }

    /// M7: DAYS(end, start): hiệu serial đã cắt phần giờ (âm được, khác DATEDIF).
    private func days(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        return .number(Double(try dateArg(a[0]) - dateArg(a[1])))
    }

    /// Số ngày theo quy ước 30/360. US (method FALSE): ngày 31 → 30; ngày cuối tháng 2
    /// của start → 30; end là 31 hoặc cuối tháng 2 mà start < 30 → mùng 1 tháng sau,
    /// còn start = 30 thì end 31 → 30. Châu Âu (method TRUE): chỉ 31 → 30 hai đầu.
    /// (Theo tài liệu Microsoft Learn; engine JS của repo lược bỏ quy tắc tháng 2 của US.)
    private static func days360Value(start: ExcelDate.Civil, end: ExcelDate.Civil, european: Bool) -> Int {
        func lastDayOfFeb(_ c: ExcelDate.Civil) -> Bool {
            c.month == 2 && (c.day == ExcelDate.daysInMonth(c.year, 2) || (c.year == 1900 && c.day == 29))
        }
        var (y1, m1, d1) = (start.year, start.month, start.day)
        var (y2, m2, d2) = (end.year, end.month, end.day)
        if european {
            if d1 == 31 { d1 = 30 }
            if d2 == 31 { d2 = 30 }
        } else {
            if lastDayOfFeb(start) { d1 = 30 } else if d1 == 31 { d1 = 30 }
            if lastDayOfFeb(end) {
                if d1 < 30 {
                    d2 = 1; m2 += 1
                    if m2 > 12 { m2 = 1; y2 += 1 }
                }
            } else if d2 == 31 {
                if d1 < 30 {
                    d2 = 1; m2 += 1
                    if m2 > 12 { m2 = 1; y2 += 1 }
                } else { d2 = 30 }
            }
        }
        return (y2 - y1) * 360 + (m2 - m1) * 30 + (d2 - d1)
    }

    /// M7: DAYS360(start, end, [method]): method TRUE/1 = châu Âu, FALSE/0 = Mỹ
    /// (mặc định); số khác 0/1 → #NUM!, chuỗi không phải TRUE/FALSE → #VALUE!.
    private func days360(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...3)
        let s = try dateArg(a[0]), e = try dateArg(a[1])
        var european = false
        if a.count == 3 {
            let v = try sc(a[2])
            if case .string = v {
                guard let b = bool(v) else { throw fail(FormulaErrors.value) }
                european = b
            } else if let n = number(v) {
                guard n == 0 || n == 1 else { throw fail(FormulaErrors.num) }
                european = n == 1
            } else {
                throw fail(FormulaErrors.value)
            }
        }
        guard let cs = ExcelDate.civil(fromSerial: s), let ce = ExcelDate.civil(fromSerial: e) else {
            throw fail(FormulaErrors.num)
        }
        return .number(Double(Self.days360Value(start: cs, end: ce, european: european)))
    }

    /// M7: YEARFRAC(start, end, [basis]): 0 = 30/360 Mỹ, 1 = actual/actual,
    /// 2 = actual/360, 3 = actual/365, 4 = 30/360 châu Âu. Basis ngoài 0...4 hoặc
    /// không nguyên → #NUM!. Đảo ngày → âm (quy ước của engine JS trong repo).
    private func yearfrac(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...3)
        let s = try dateArg(a[0]), e = try dateArg(a[1])
        var basis = 0
        if a.count == 3 {
            let b = try nm(a[2])
            basis = Int(b.rounded(.towardZero))
            guard (0...4).contains(basis), b == Double(basis) else { throw fail(FormulaErrors.num) }
        }
        switch basis {
        case 2: return .number(Double(e - s) / 360)
        case 3: return .number(Double(e - s) / 365)
        case 1:
            let dir = s <= e ? 1.0 : -1.0
            let lo = min(s, e), hi = max(s, e)
            var frac = 0.0, cursor = lo
            while cursor < hi {
                guard let cc = ExcelDate.civil(fromSerial: cursor) else {
                    throw fail(FormulaErrors.num)
                }
                // Jan 1 năm sau; ở năm 9999 thì serial vượt miền → lấy hi làm cuối đoạn.
                let nextJan1 = ExcelDate.serial(year: cc.year + 1, month: 1, day: 1) ?? hi
                let segEnd = min(nextJan1, hi)
                let yearLen = ExcelDate.isLeap(cc.year) ? 366.0 : 365.0
                frac += Double(segEnd - cursor) / yearLen
                cursor = segEnd
            }
            return .number(frac * dir)
        default:
            guard let cs = ExcelDate.civil(fromSerial: s), let ce = ExcelDate.civil(fromSerial: e) else {
                throw fail(FormulaErrors.num)
            }
            return .number(Double(Self.days360Value(start: cs, end: ce, european: basis == 4)) / 360)
        }
    }

    /// M7: ISOWEEKNUM(date): tuần ISO 8601 (tuần 1 chứa thứ Năm đầu tiên) — dùng
    /// chung nhánh loại 21 của WEEKNUM; serial 0 → #NUM!.
    private func isoWeeknum(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        return try weeknum([a[0], .number(21)])
    }

    // MARK: Toán

    private func roundDir(_ up: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let x = try nm(a[0])
        let digits = Int(try nm(a[1]).rounded(.towardZero))
        if x == 0 { return .number(0) }
        let ax = abs(x)
        var result: Double
        if abs(digits) <= 100, var dec = Decimal(string: String(format: "%.15g", ax)) {
            let shift = Decimal(sign: .plus, exponent: digits, significand: 1)
            var scaled = dec * shift
            var out = Decimal()
            NSDecimalRound(&out, &scaled, 0, up ? .up : .down)
            dec = out / shift
            result = Double("\(dec)") ?? NSDecimalNumber(decimal: dec).doubleValue
        } else {
            let f = pow(10.0, Double(digits))
            result = (up ? (ax * f).rounded(.up) : (ax * f).rounded(.down)) / f
        }
        guard result.isFinite else { throw fail(FormulaErrors.num) }
        return .number(x < 0 ? -result : result)
    }

    private func mod(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let n = try nm(a[0]), d = try nm(a[1])
        guard d != 0 else { throw fail(FormulaErrors.div0) }
        let r = n - d * (n / d).rounded(.down)
        return r.isFinite ? .number(r) : .error(FormulaErrors.num)
    }

    private func power(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let x = try nm(a[0]), y = try nm(a[1])
        if x == 0 && y == 0 { throw fail(FormulaErrors.num) }
        if x == 0 && y < 0 { throw fail(FormulaErrors.div0) }
        let r = pow(x, y)
        return r.isFinite ? .number(r) : .error(FormulaErrors.num)
    }

    /// M7: logarit/mũ — quy ước Excel: đối số ≤ 0 cho LN/LOG10/LOG,
    /// cơ số ≤ 0 hoặc = 1 cho LOG → #NUM!; tràn → #NUM!; lỗi đối số lan truyền.
    private func logExp(_ name: String, _ a: [FormulaExpr]) throws -> CellValue {
        switch name {
        case "EXP":
            try need(a, 1...1)
            let r = exp(try nm(a[0]))
            return r.isFinite ? .number(r) : .error(FormulaErrors.num)
        case "LN":
            try need(a, 1...1)
            let x = try nm(a[0])
            guard x > 0 else { throw fail(FormulaErrors.num) }
            return .number(log(x))
        case "LOG10":
            try need(a, 1...1)
            let x = try nm(a[0])
            guard x > 0 else { throw fail(FormulaErrors.num) }
            return .number(log10(x))
        case "LOG":
            try need(a, 1...2)
            let x = try nm(a[0])
            let base = a.count == 2 ? try nm(a[1]) : 10
            // M7 lát 260: cơ số 1 → #DIV/0! như Excel (log(x)/log(1),
            // mẫu số 0) — 4 nguồn công khai độc lập đều ghi vậy
            // (excelmojo, exceldemy ×2, tutorialspoint, educba); trước
            // đây gộp chung vào #NUM!. x ≤ 0 hoặc base ≤ 0 vẫn #NUM!;
            // LibreOffice trả #VALUE! (artefact xuất Err nội bộ, xem
            // KNOWN_ORACLE_DIFFERENCES/UNVERIFIED_VS_EXCEL trong
            // run_oracle.py — oracle ghi LOG(10,1) "chưa kiểm được với
            // Excel", nay đã đối chiếu xong bằng tài liệu công khai).
            guard x > 0, base > 0 else { throw fail(FormulaErrors.num) }
            guard base != 1 else { throw fail(FormulaErrors.div0) }
            let r = log(x) / log(base)
            return r.isFinite ? .number(r) : .error(FormulaErrors.num)
        default:
            throw fail(FormulaErrors.value)
        }
    }

    /// M7 lát 52: hàm lượng giác + chuyển đổi góc + SQRTPI.
    /// Quy ước Excel: ACOS/ASIN ngoài [-1,1] → #NUM!; ACOSH < 1 → #NUM!;
    /// ATANH |x| ≥ 1 → #NUM!; SQRTPI < 0 → #NUM!; tràn → #NUM!; lỗi đối số lan truyền.
    /// M7 lát 64: nghịch đảo + đối ứng — ACOT = π/2 − atan(x) (miền (0,π));
    /// ACOTH |x| ≤ 1 → #NUM!; COT/CSC/SEC mẫu số = 0, COTH/CSCH tại 0 → #DIV/0!
    /// (theo tài liệu Microsoft; LibreOffice trả #NUM! cho các ca này — xem probe lát 64);
    /// COTH = 1/tanh(x) để đúng 1 khi |x| lớn; SECH = 1/cosh(x) → 0 khi |x| lớn.
    private func trig(_ name: String, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let x = try nm(a[0])
        let r: Double
        switch name {
        case "ACOS":
            guard x >= -1, x <= 1 else { throw fail(FormulaErrors.num) }
            r = acos(x)
        case "ASIN":
            guard x >= -1, x <= 1 else { throw fail(FormulaErrors.num) }
            r = asin(x)
        case "ATAN": r = atan(x)
        case "COS": r = cos(x)
        case "SIN": r = sin(x)
        case "TAN": r = tan(x)
        case "ACOSH":
            guard x >= 1 else { throw fail(FormulaErrors.num) }
            r = acosh(x)
        case "ASINH": r = asinh(x)
        case "ATANH":
            guard x > -1, x < 1 else { throw fail(FormulaErrors.num) }
            r = atanh(x)
        case "COSH": r = cosh(x)
        case "SINH": r = sinh(x)
        case "TANH": r = tanh(x)
        case "ACOT": r = .pi / 2 - atan(x)
        case "ACOTH":
            guard abs(x) > 1 else { throw fail(FormulaErrors.num) }
            r = atanh(1 / x)
        case "COT":
            let d = tan(x)
            guard d != 0 else { throw fail(FormulaErrors.div0) }
            r = 1 / d
        case "COTH":
            let d = tanh(x)
            guard d != 0 else { throw fail(FormulaErrors.div0) }
            r = 1 / d
        case "CSC":
            let d = sin(x)
            guard d != 0 else { throw fail(FormulaErrors.div0) }
            r = 1 / d
        case "CSCH":
            let d = sinh(x)
            guard d != 0 else { throw fail(FormulaErrors.div0) }
            r = 1 / d
        case "SEC":
            let d = cos(x)
            guard d != 0 else { throw fail(FormulaErrors.div0) }
            r = 1 / d
        case "SECH": r = 1 / cosh(x)
        case "DEGREES": r = x * 180 / .pi
        case "RADIANS": r = x * .pi / 180
        case "SQRTPI":
            guard x >= 0 else { throw fail(FormulaErrors.num) }
            r = (x * .pi).squareRoot()
        default: throw fail(FormulaErrors.value)
        }
        return r.isFinite ? .number(r) : .error(FormulaErrors.num)
    }

    /// M7 lát 52: ATAN2 — Excel nhận (x_num, y_num), trả atan2(y, x);
    /// cả hai bằng 0 → #DIV/0!.
    private func atan2Fn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let x = try nm(a[0]), y = try nm(a[1])
        guard x != 0 || y != 0 else { throw fail(FormulaErrors.div0) }
        let r = atan2(y, x)
        return r.isFinite ? .number(r) : .error(FormulaErrors.num)
    }

    /// M7 lát 52: ROMAN — số 0...3999 (cắt phần lẻ về 0), form 0...4;
    /// ngoài khoảng → #VALUE!. Bảng cặp trừ theo từng form, theo ví dụ
    /// Microsoft Learn (499: CDXCIX / LDVLIV / XDIX / VDIV / ID).
    private func roman(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...2)
        let n = try nm(a[0])
        let form = a.count == 2 ? try nm(a[1]) : 0
        guard n.isFinite, n >= 0, n <= 3999,
              form.isFinite, form >= 0, form <= 4 else { throw fail(FormulaErrors.value) }
        let x = Int(n.rounded(.towardZero))
        let f = Int(form.rounded(.towardZero))
        let tables: [[(Int, String)]] = [
            [(1000, "M"), (900, "CM"), (500, "D"), (400, "CD"), (100, "C"), (90, "XC"),
             (50, "L"), (40, "XL"), (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")],
            [(1000, "M"), (950, "LM"), (500, "D"), (450, "LD"), (100, "C"), (95, "VC"),
             (50, "L"), (45, "VL"), (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")],
            [(1000, "M"), (990, "XM"), (500, "D"), (490, "XD"), (100, "C"), (99, "IC"),
             (50, "L"), (49, "IL"), (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")],
            [(1000, "M"), (995, "VM"), (500, "D"), (495, "VD"), (100, "C"), (99, "IC"),
             (50, "L"), (49, "IL"), (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")],
            [(1000, "M"), (999, "IM"), (500, "D"), (499, "ID"), (100, "C"), (99, "IC"),
             (50, "L"), (49, "IL"), (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")],
        ]
        var rest = x, out = ""
        for (v, sym) in tables[f] {
            while rest >= v { out += sym; rest -= v }
        }
        return .string(out)
    }

    /// M7 lát 52: ARABIC — cộng dồn từ phải sang, ký tự nhỏ trước lớn thì trừ;
    /// ký tự lạ → #VALUE!; chuỗi rỗng → 0; không phân biệt hoa thường.
    private func arabic(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let t = try tx(a[0]).uppercased()
        let values: [Character: Int] = ["I": 1, "V": 5, "X": 10, "L": 50, "C": 100, "D": 500, "M": 1000]
        var total = 0, prev = 0
        for ch in t.reversed() {
            guard let v = values[ch] else { throw fail(FormulaErrors.value) }
            if v < prev { total -= v } else { total += v; prev = v }
        }
        return .number(Double(total))
    }

    // MARK: Kỹ thuật (M7 lát 53, INBOX-MAC #17)

    /// M7 lát 53: đọc chuỗi số ở cơ số `base` (2/8/16), tối đa 10 ký tự,
    /// trả giá trị có dấu theo bù 2 với `bits` bit (chỉ chuỗi đủ 10 ký tự
    /// mới có dấu: giá trị ≥ 2^(bits-1) → trừ 2^bits); chuỗi rỗng → 0;
    /// ký tự lạ hoặc quá dài → #NUM! (như Excel).
    private func parseBase(_ s: String, base: Int, bits: Int) throws -> Int64 {
        guard s.count <= 10 else { throw fail(FormulaErrors.num) }
        if s.isEmpty { return 0 }
        var v: Int64 = 0
        for ch in s {
            guard let d = ch.hexDigitValue, d < base else { throw fail(FormulaErrors.num) }
            v = v * Int64(base) + Int64(d)
        }
        if s.count == 10, v >= (1 << (bits - 1)) { v -= 1 << bits }
        return v
    }

    /// M7 lát 53: ghi giá trị `v` ở cơ số `base` với `bits` bit bù 2;
    /// `places` (1...10) chêm 0 ở đầu, số âm bỏ qua places; kết quả dài
    /// hơn places → #NUM!.
    private func formatBase(_ v: Int64, base: Int, bits: Int, places: Int?) throws -> String {
        let mask: Int64 = (1 << bits) - 1
        var u = UInt64(bitPattern: v & mask)
        let table: [Character] = ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9",
                                  "A", "B", "C", "D", "E", "F"]
        var digits = ""
        repeat {
            digits.append(table[Int(u % UInt64(base))])
            u /= UInt64(base)
        } while u > 0
        var out = String(digits.reversed())
        if v >= 0, let p = places {
            guard p >= 1, p <= 10 else { throw fail(FormulaErrors.num) }
            guard out.count <= p else { throw fail(FormulaErrors.num) }
            while out.count < p { out = "0" + out }
        }
        return out
    }

    /// M7 lát 53: đối số `places` tùy chọn — cắt về nguyên; thiếu hoặc rỗng → nil.
    private func optPlaces(_ a: [FormulaExpr], _ i: Int) throws -> Int? {
        guard i < a.count else { return nil }
        let v = try sc(a[i])
        if v == .empty { return nil }
        guard let d = number(v), d.isFinite else { throw fail(FormulaErrors.value) }
        return Int(d.rounded(.towardZero))
    }

    /// M7 lát 53: BIN2DEC / OCT2DEC / HEX2DEC — chuỗi → số có dấu.
    private func baseToDec(_ a: [FormulaExpr], base: Int, bits: Int) throws -> CellValue {
        try need(a, 1...1)
        return .number(Double(try parseBase(try tx(a[0]), base: base, bits: bits)))
    }

    /// M7 lát 53: DEC2BIN / DEC2OCT / DEC2HEX — số cắt về nguyên, ngoài
    /// khoảng có dấu của `bits` bit → #NUM!.
    private func decToBase(_ a: [FormulaExpr], base: Int, bits: Int) throws -> CellValue {
        try need(a, 1...2)
        let d = try nm(a[0])
        // M7 lat 391: Excel cat so ve nguyen truoc khi kiem mien
        // (DEC2BIN(511.9) = "111111111", DEC2BIN(-512.9) = "1000000000").
        let td = d.rounded(.towardZero)
        let lo = -Double(1 << (bits - 1)), hi = Double((1 << (bits - 1)) - 1)
        guard d.isFinite, td >= lo, td <= hi else { throw fail(FormulaErrors.num) }
        let v = Int64(td)
        return .string(try formatBase(v, base: base, bits: bits, places: try optPlaces(a, 1)))
    }

    /// M7 lát 53: BIN2HEX / BIN2OCT / HEX2BIN / HEX2OCT / OCT2BIN / OCT2HEX —
    /// đổi cơ số qua giá trị trung gian; ngoài khoảng đích → #NUM!.
    private func baseToBase(_ a: [FormulaExpr], fromBase: Int, fromBits: Int,
                            toBase: Int, toBits: Int) throws -> CellValue {
        try need(a, 1...2)
        let v = try parseBase(try tx(a[0]), base: fromBase, bits: fromBits)
        let lo = -(1 << (toBits - 1)), hi = (1 << (toBits - 1)) - 1
        guard v >= lo, v <= hi else { throw fail(FormulaErrors.num) }
        return .string(try formatBase(v, base: toBase, bits: toBits, places: try optPlaces(a, 1)))
    }

    private enum BitOp { case and, or, xor }

    /// M7 lát 53: toán tử BIT — đối số phải là số nguyên 0...2^48-1,
    /// ngược lại → #NUM! (như Excel).
    private func bitInt(_ e: FormulaExpr) throws -> UInt64 {
        let d = try nm(e)
        guard d.isFinite, d == d.rounded(.towardZero), d >= 0,
              d < 281474976710656 else { throw fail(FormulaErrors.num) }
        return UInt64(d)
    }

    private func bitOp(_ op: BitOp, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let x = try bitInt(a[0]), y = try bitInt(a[1])
        let r: UInt64
        switch op {
        case .and: r = x & y
        case .or: r = x | y
        case .xor: r = x ^ y
        }
        return .number(Double(r))
    }

    /// M7 lát 53: BITLSHIFT / BITRSHIFT — dịch âm = dịch ngược chiều;
    /// kết quả ≥ 2^48 → #NUM!; độ dịch kẹp ±64 để phép << / >> an toàn.
    private func bitShift(left: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let v = try bitInt(a[0])
        let sd = try nm(a[1])
        guard sd.isFinite, sd == sd.rounded(.towardZero) else { throw fail(FormulaErrors.num) }
        let s = sd > 63 ? 64 : sd < -63 ? -64 : Int(sd)
        let limit: UInt64 = 281474976710656 // 2^48
        var r: UInt64
        if left {
            if s >= 0 {
                if s >= 48 { guard v == 0 else { throw fail(FormulaErrors.num) }; r = 0 }
                else { r = v << s; guard r < limit else { throw fail(FormulaErrors.num) } }
            } else {
                r = -s >= 64 ? 0 : v >> (-s)
            }
        } else {
            if s >= 0 {
                r = s >= 64 ? 0 : v >> s
            } else {
                if -s >= 48 { guard v == 0 else { throw fail(FormulaErrors.num) }; r = 0 }
                else { r = v << (-s); guard r < limit else { throw fail(FormulaErrors.num) } }
            }
        }
        return .number(Double(r))
    }

    /// M7 lát 53: DELTA — 1 nếu hai số bằng nhau, ngược lại 0; đối số
    /// thứ hai mặc định 0; không phải số → #VALUE!.
    private func delta(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...2)
        let x = try nm(a[0]), y = a.count == 2 ? try nm(a[1]) : 0
        return .number(x == y ? 1 : 0)
    }

    /// M7 lát 53: GESTEP — 1 nếu số thứ nhất ≥ số thứ hai, ngược lại 0;
    /// đối số thứ hai mặc định 0.
    private func gestep(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...2)
        let x = try nm(a[0]), y = a.count == 2 ? try nm(a[1]) : 0
        return .number(x >= y ? 1 : 0)
    }

    /// M7 lát 53: ERF / ERF.PRECISE / ERFC / ERFC.PRECISE.
    /// ERF(lower, [upper]) = erf(upper) − erf(lower); một đối số → erf(x).
    private func erfFn(complement: Bool, precise: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        if precise || complement { try need(a, 1...1) } else { try need(a, 1...2) }
        let lo = try nm(a[0])
        let r: Double
        if complement {
            r = erfc(lo)
        } else if precise || a.count == 1 {
            r = erf(lo)
        } else {
            r = erf(try nm(a[1])) - erf(lo)
        }
        guard r.isFinite else { throw fail(FormulaErrors.num) }
        return .number(r)
    }

    // MARK: Số phức (M7 lát 54, INBOX-MAC #17)

    /// Số phức: (phần thực, phần ảo).
    private typealias Complex = (re: Double, im: Double)

    /// Phân tích chuỗi số phức Excel ("3+4i", "3-4i", "-i", "5j", "4").
    /// Hậu tố i/j (không phân biệt hoa thường); hệ số ảo bỏ trống nghĩa là 1.
    /// Chuỗi không hợp lệ → nil (gọi #NUM! như Excel: "abc", "1+").
    private func parseComplex(_ s: String) -> Complex? {
        var t = s.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return nil }
        guard t.lowercased().hasSuffix("i") || t.lowercased().hasSuffix("j") else {
            guard let r = Double(t), r.isFinite else { return nil }
            return (r, 0)
        }
        t = String(t.dropLast())
        if t.isEmpty || t == "+" { return (0, 1) }
        if t == "-" { return (0, -1) }
        // Dấu + / - cuối cùng không nằm trong số mũ ("1e+3+4i").
        var sep: String.Index?
        var i = t.index(after: t.startIndex)
        while i < t.endIndex {
            let c = t[i]
            if c == "+" || c == "-" {
                let prev = t[t.index(before: i)]
                if prev != "e" && prev != "E" { sep = i }
            }
            i = t.index(after: i)
        }
        if let sep = sep {
            let rePart = String(t[..<sep]), imPart = String(t[sep...])
            guard let re = Double(rePart), re.isFinite else { return nil }
            if imPart == "+" { return (re, 1) }
            if imPart == "-" { return (re, -1) }
            guard let im = Double(imPart), im.isFinite else { return nil }
            return (re, im)
        }
        guard let im = Double(t), im.isFinite else { return nil }
        return (0, im)
    }

    /// Định dạng số phức theo Excel — mỗi phần theo General 15 chữ số có
    /// nghĩa; phần ảo ±1 viết gọn "i"/"-i"; phần bằng 0 được bỏ.
    private func formatComplex(_ z: Complex, suffix: String = "i") -> String {
        let re = z.re == 0 ? 0 : z.re
        let im = z.im == 0 ? 0 : z.im
        if im == 0 { return FormulaEvaluator.generalNumberString(re) }
        let mag = FormulaEvaluator.generalNumberString(abs(im))
        let imPart = mag == "1" ? suffix : mag + suffix
        if re == 0 { return im < 0 ? "-" + imPart : imPart }
        return FormulaEvaluator.generalNumberString(re) + (im < 0 ? "-" : "+") + imPart
    }

    /// Đọc một đối số thành số phức; chuỗi không hợp lệ → #NUM!.
    /// M7 lát 188: logic viết thẳng ép thành 1/0 (như SUM(TRUE) = 1;
    /// LO IMSUM(TRUE) = 1, IMSUB(TRUE,"1") = 0, IMREAL(TRUE) = 1) —
    /// Excel ép đối số trực tiếp thành số trong mọi hàm số học.
    private func cx(_ e: FormulaExpr) throws -> Complex {
        let v = try sc(e)
        if case .bool(let b) = v { return (b ? 1 : 0, 0) }
        // M7 lat 430: o trong ep so phuc 0 nhu moi ham so hoc Excel
        // (IMREAL(o trong) = 0, IMARGUMENT(o trong) = #DIV/0!); truoc
        // day text(.empty) = "" khong parse duoc nen ra #NUM!.
        if case .empty = v { return (0, 0) }
        guard let z = parseComplex(FormulaEvaluator.text(v)) else { throw fail(FormulaErrors.num) }
        return z
    }

    /// Chia số phức; mẫu số 0 hoặc tràn số → #NUM!.
    private func complexDiv(_ x: Complex, _ y: Complex) throws -> Complex {
        let d = y.re * y.re + y.im * y.im
        guard d != 0 else { throw fail(FormulaErrors.num) }
        let re = (x.re * y.re + x.im * y.im) / d
        let im = (x.im * y.re - x.re * y.im) / d
        guard re.isFinite, im.isFinite else { throw fail(FormulaErrors.num) }
        return (re, im)
    }

    /// M7 lát 54: COMPLEX(real, imag, [suffix]) — suffix "i"/"j", mặc định
    /// "i"; suffix khác → #VALUE!.
    private func complexFn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...3)
        let re = try nm(a[0]), im = try nm(a[1])
        var suffix = "i"
        if a.count == 3 {
            let s = try tx(a[2]).lowercased()
            guard s == "i" || s == "j" else { throw fail(FormulaErrors.value) }
            suffix = s
        }
        guard re.isFinite, im.isFinite else { throw fail(FormulaErrors.num) }
        return .string(formatComplex((re, im), suffix: suffix))
    }

    /// M7 lát 54: IMREAL / IMAGINARY / IMABS / IMARGUMENT.
    /// IMARGUMENT(0) → #DIV/0! như Excel.
    private func imReal(_ name: String, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let z = try cx(a[0])
        switch name {
        case "IMREAL": return .number(z.re)
        case "IMAGINARY": return .number(z.im)
        case "IMABS": return .number(hypot(z.re, z.im))
        default: // IMARGUMENT
            guard z.re != 0 || z.im != 0 else { throw fail(FormulaErrors.div0) }
            return .number(atan2(z.im, z.re))
        }
    }

    /// M7 lát 54: IMCONJUGATE — đổi dấu phần ảo.
    private func imConjugate(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let z = try cx(a[0])
        return .string(formatComplex((z.re, -z.im)))
    }

    /// M7 lát 188: trải phẳng các đối số thành số phức cho IMSUM/
    /// IMPRODUCT — qua flatten() như họ SUM (trải phẳng hằng mảng/vùng/
    /// tràn/union/3D, giữ cờ trực_tiếp): số → (n,0); chuỗi (kể cả trong
    /// vùng/mảng — số phức trong Excel vốn là chữ) → parse, không ép
    /// được → #NUM! (golden batch6: IMREAL("abc") → #NUM!; LO ghi
    /// #VALUE! là gom mã lỗi đã biết); rỗng → bỏ qua; logic viết thẳng
    /// → 1/0 (như SUM(TRUE), LO IMSUM(TRUE) = 1), logic trong vùng/mảng
    /// → bỏ qua (quy tắc họ SUM — LO cộng là lệch đã biết, như
    /// SUM(D!E1:E2)); "" viết thẳng → #NUM!, "" trong mảng/vùng → bỏ
    /// qua (LO IMSUM({"","1+2i"}) = "1+2i"); lỗi → lan truyền.
    private func flattenComplex(_ a: [FormulaExpr]) throws -> [Complex] {
        var out: [Complex] = []
        for (v, direct) in flatten(a) {
            switch v {
            case .error: throw Abort(value: v)
            case .empty: continue
            case .number(let d):
                guard d.isFinite else { throw fail(FormulaErrors.num) }
                out.append((d, 0))
            case .bool(let b):
                if direct { out.append((b ? 1 : 0, 0)) }
            case .string(let s):
                if s.isEmpty {
                    if direct { throw fail(FormulaErrors.num) }
                    continue
                }
                guard let z = parseComplex(s) else { throw fail(FormulaErrors.num) }
                out.append(z)
            }
        }
        return out
    }

    /// M7 lát 54: IMSUM — cộng 1...255 số phức; tràn số → #NUM!.
    /// M7 lát 188: gộp — trải phẳng mọi đối số qua flattenComplex (hằng
    /// mảng/vùng/tràn) thay vì chỉ lấy phần tử góc trên-trái qua cx();
    /// không có số phức nào sau khi trải phẳng → "0" (LO IMSUM trên vùng
    /// toàn trống = 0).
    private func imSum(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...255)
        var re = 0.0, im = 0.0
        for z in try flattenComplex(a) {
            re += z.re
            im += z.im
        }
        guard re.isFinite, im.isFinite else { throw fail(FormulaErrors.num) }
        return .string(formatComplex((re, im)))
    }

    /// M7 lát 54: IMSUB — trừ đúng 2 số phức.
    private func imSub(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let x = try cx(a[0]), y = try cx(a[1])
        let re = x.re - y.re, im = x.im - y.im
        guard re.isFinite, im.isFinite else { throw fail(FormulaErrors.num) }
        return .string(formatComplex((re, im)))
    }

    /// M7 lát 54: IMPRODUCT — nhân 1...255 số phức; tràn số → #NUM!.
    /// M7 lát 188: gộp — trải phẳng mọi đối số qua flattenComplex như
    /// IMSUM; không có số phức nào sau khi trải phẳng → "0" (LO
    /// IMPRODUCT trên vùng toàn trống = 0; PRODUCT rỗng của engine
    /// cũng 0).
    private func imProduct(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...255)
        var re = 1.0, im = 0.0
        var seen = false
        for z in try flattenComplex(a) {
            seen = true
            let nr = re * z.re - im * z.im
            let ni = re * z.im + im * z.re
            re = nr
            im = ni
        }
        guard re.isFinite, im.isFinite else { throw fail(FormulaErrors.num) }
        return .string(formatComplex(seen ? (re, im) : (0, 0)))
    }

    /// M7 lát 54: IMDIV — chia đúng 2 số phức; mẫu số 0 → #NUM!.
    private func imDiv(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        return .string(formatComplex(try complexDiv(try cx(a[0]), try cx(a[1]))))
    }

    /// M7 lát 54: IMEXP — e^z = e^a·(cos b + i·sin b); tràn số → #NUM!.
    private func imExp(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let z = try cx(a[0])
        let m = exp(z.re)
        let re = m * cos(z.im), im = m * sin(z.im)
        guard re.isFinite, im.isFinite else { throw fail(FormulaErrors.num) }
        return .string(formatComplex((re, im)))
    }

    /// M7 lát 54: IMLN — ln|z| + i·arg(z); z = 0 → #NUM!.
    private func imLn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let z = try cx(a[0])
        guard z.re != 0 || z.im != 0 else { throw fail(FormulaErrors.num) }
        let re = log(hypot(z.re, z.im)), im = atan2(z.im, z.re)
        guard re.isFinite, im.isFinite else { throw fail(FormulaErrors.num) }
        return .string(formatComplex((re, im)))
    }

    /// M7 lát 54: IMLOG10 / IMLOG2 — IMLN(z)/ln(cơ số); z = 0 → #NUM!.
    private func imLogBase(_ base: Double, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let z = try cx(a[0])
        guard z.re != 0 || z.im != 0 else { throw fail(FormulaErrors.num) }
        let lb = log(base)
        let re = log(hypot(z.re, z.im)) / lb, im = atan2(z.im, z.re) / lb
        guard re.isFinite, im.isFinite else { throw fail(FormulaErrors.num) }
        return .string(formatComplex((re, im)))
    }

    /// M7 lát 54: IMSQRT — dạng cực: √r·(cos θ/2 + i·sin θ/2).
    private func imSqrt(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let z = try cx(a[0])
        let r = hypot(z.re, z.im).squareRoot()
        let half = atan2(z.im, z.re) / 2
        let re = r * cos(half), im = r * sin(half)
        guard re.isFinite, im.isFinite else { throw fail(FormulaErrors.num) }
        return .string(formatComplex((re, im)))
    }

    /// M7 lát 54: IMPOWER — dạng cực De Moivre r^n·(cos nθ + i·sin nθ)
    /// (như Excel: (2+3i)^3 ra 9.00000000000001i chứ không phải 9i tròn);
    /// 0^n: n > 0 → 0, n ≤ 0 → #NUM!.
    private func imPower(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let z = try cx(a[0]), n = try nm(a[1])
        guard n.isFinite else { throw fail(FormulaErrors.num) }
        let r = hypot(z.re, z.im)
        if r == 0 {
            guard n > 0 else { throw fail(FormulaErrors.num) }
            return .string("0")
        }
        let m = pow(r, n), th = atan2(z.im, z.re) * n
        let re = m * cos(th), im = m * sin(th)
        guard re.isFinite, im.isFinite else { throw fail(FormulaErrors.num) }
        return .string(formatComplex((re, im)))
    }

    /// sin/cos/sinh/cosh trên số phức (công thức góc cộng).
    private func complexSin(_ z: Complex) -> Complex {
        (sin(z.re) * cosh(z.im), cos(z.re) * sinh(z.im))
    }
    private func complexCos(_ z: Complex) -> Complex {
        (cos(z.re) * cosh(z.im), -sin(z.re) * sinh(z.im))
    }
    private func complexSinh(_ z: Complex) -> Complex {
        (sinh(z.re) * cos(z.im), cosh(z.re) * sin(z.im))
    }
    private func complexCosh(_ z: Complex) -> Complex {
        (cosh(z.re) * cos(z.im), sinh(z.re) * sin(z.im))
    }

    /// M7 lát 54: IMSIN / IMCOS / IMTAN / IMSINH / IMCOSH / IMTANH và các
    /// hàm nghịch đảo IMSEC / IMCSC / IMCOT / IMSECH / IMCSCH (= 1/hàm gốc);
    /// mẫu số 0 hoặc tràn số → #NUM!.
    private func imTrig(_ name: String, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let z = try cx(a[0])
        let r: Complex
        switch name {
        case "IMSIN": r = complexSin(z)
        case "IMCOS": r = complexCos(z)
        case "IMSINH": r = complexSinh(z)
        case "IMCOSH": r = complexCosh(z)
        case "IMTAN": r = try complexDiv(complexSin(z), complexCos(z))
        case "IMTANH": r = try complexDiv(complexSinh(z), complexCosh(z))
        case "IMSEC": r = try complexDiv((1, 0), complexCos(z))
        case "IMCSC": r = try complexDiv((1, 0), complexSin(z))
        case "IMCOT": r = try complexDiv(complexCos(z), complexSin(z))
        case "IMSECH": r = try complexDiv((1, 0), complexCosh(z))
        case "IMCSCH": r = try complexDiv((1, 0), complexSinh(z))
        default: throw fail(FormulaErrors.value)
        }
        guard r.re.isFinite, r.im.isFinite else { throw fail(FormulaErrors.num) }
        return .string(formatComplex(r))
    }
    /// vd MROUND(1.3, 0.2) = 1.4 chứ không phải 1.2). `mode` áp cho thương x/m.
    private func roundMultiple(_ x: Double, _ m: Double, _ mode: NSDecimalNumber.RoundingMode) -> Double? {
        guard var q = Decimal(string: String(format: "%.15g", x)),
              let dm = Decimal(string: String(format: "%.15g", m)), dm != 0 else { return nil }
        q /= dm
        var r = Decimal()
        NSDecimalRound(&r, &q, 0, mode)
        // M7 lát 286: như FormulaEvaluator.round — Double("\(…)") làm tròn
        // đúng, NSDecimalNumber.doubleValue trên Linux lệch 1 ulp.
        return Double("\(r * dm)") ?? NSDecimalNumber(decimal: r * dm).doubleValue
    }

    /// M7 lát 47: MROUND — làm tròn về bội số gần nhất, giữa chừng ra xa 0;
    /// multiple = 0 → 0; khác dấu → #NUM! (như Excel).
    private func mround(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let x = try nm(a[0]), m = try nm(a[1])
        if m == 0 { return .number(0) }
        guard (x >= 0) == (m >= 0) || x == 0 else { throw fail(FormulaErrors.num) }
        guard let r = roundMultiple(x, m, .plain), r.isFinite else { throw fail(FormulaErrors.num) }
        return .number(r)
    }

    /// M7 lát 47: CEILING/FLOOR (cũ) và CEILING.MATH/FLOOR.MATH.
    /// Bản cũ: significance = 0 → 0; khác dấu với number → #NUM!;
    /// CEILING ra xa 0, FLOOR về phía 0. Bản .MATH: significance lấy trị
    /// tuyệt đối, mặc định 1; số âm: mode = 0 → về phía 0, mode ≠ 0 → ra xa 0.
    private func ceilingFloor(ceiling: Bool, math: Bool, _ a: [FormulaExpr], forceAwayForNegative: Bool = false) throws -> CellValue {
        try need(a, math ? 1...3 : 2...2)
        let x = try nm(a[0])
        if x == 0 { return .number(0) }
        let sig: Double
        var awayForNegative = forceAwayForNegative
        if math {
            sig = abs(a.count >= 2 ? try nm(a[1]) : 1)
            if a.count == 3 {
                let modeArg = try nm(a[2]).rounded(.towardZero) != 0
                awayForNegative = awayForNegative || modeArg
            }
        } else {
            sig = try nm(a[1])
            guard (x >= 0) == (sig >= 0) else { throw fail(FormulaErrors.num) }
        }
        if sig == 0 { return .number(0) }
        // Thương x/sig: bản cũ luôn dương (cùng dấu); bản .MATH cùng dấu với x.
        // NSDecimalRound: .up = về phía +∞, .down = về phía −∞.
        // M7 lát 90 (golden batch1, probe LO 24.2.7.2): mode của FLOOR.MATH bị
        // đảo — mặc định (mode 0/bỏ qua) số âm làm tròn RA XA 0 (FLOOR.MATH(-4.2)
        // = -5), mode ≠ 0 về phía 0 (-4); CEILING.MATH thì ngược lại (mặc định
        // về phía 0: -4; mode ≠ 0 ra xa 0: -5). Nói cách khác mode=1 đảo chiều
        // của hàm đối với số âm.
        let mode: NSDecimalNumber.RoundingMode
        if math {
            if ceiling {
                mode = x > 0 || !awayForNegative ? .up : .down
            } else {
                mode = x > 0 || !awayForNegative ? .down : .up
            }
        } else {
            mode = ceiling ? .up : .down
        }
        guard let r = roundMultiple(x, sig, mode), r.isFinite else { throw fail(FormulaErrors.num) }
        return .number(r)
    }

    // MARK: Tên tương thích cũ + làm tròn chính xác (M7 lát 79, INBOX-MAC #17)

    /// CEILING.PRECISE / ISO.CEILING: trần về phía +∞ với |significance|;
    /// FLOOR.PRECISE: sàn về phía −∞. significance mặc định 1, dấu bị bỏ qua,
    /// significance = 0 → 0 (như Excel). Dùng chung ceilingFloor bản .MATH với
    /// mode mặc định (awayForNegative = false): trần .up, sàn .down với số âm
    /// — đúng cả hai hàm PRECISE (probe LO 24.2.7.2: FLOOR.PRECISE(-4.2) = -5,
    /// CEILING.PRECISE(-4.2) = -4).
    private func preciseCeilFloor(ceiling: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...2)
        return try ceilingFloor(ceiling: ceiling, math: true, a)
    }

    /// TRUNC(number, [num_digits]) — cắt về phía 0 tới num_digits chữ số
    /// thập phân (âm: cắt bên trái dấu thập phân). num_digits cắt về nguyên.
    /// M7 lát 286: KHÔNG dùng x - remainder nhị phân với unit = 10^-digits
    /// (0.1 nhị phân làm 2.5 → 2.4 và -3.7 → -3.6); cắt trên Decimal như
    /// roundDir, chuyển về Double qua Double("\(dec)").
    private func truncFn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...2)
        let x = try nm(a[0])
        let digits = a.count >= 2 ? (truncInt(try nm(a[1])) ?? 0) : 0
        if x == 0 { return .number(0) }
        if abs(digits) <= 100, var dec = Decimal(string: String(format: "%.15g", x)) {
            let shift = Decimal(sign: .plus, exponent: digits, significand: 1)
            var scaled = dec * shift
            var out = Decimal()
            // Cắt về phía 0: số dương làm tròn xuống, số âm làm tròn lên.
            NSDecimalRound(&out, &scaled, 0, x > 0 ? .down : .up)
            dec = out / shift
            let r = Double("\(dec)") ?? NSDecimalNumber(decimal: dec).doubleValue
            guard r.isFinite else { throw fail(FormulaErrors.num) }
            return .number(r == 0 ? 0 : r) // tránh −0
        }
        let unit = pow(10.0, Double(-digits))
        guard unit.isFinite, unit > 0 else {
            // digits quá lớn: dương → x giữ nguyên; âm → về 0.
            return .number(digits > 0 ? x : 0)
        }
        let r = x - x.truncatingRemainder(dividingBy: unit)
        guard r.isFinite else { throw fail(FormulaErrors.num) }
        return .number(r == 0 ? 0 : r) // tránh −0
    }

    /// GAMMALN / GAMMALN.PRECISE(x) = ln Γ(x). x ≤ 0 → #NUM! (Excel).
    private func gammaLnFn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let x = try nm(a[0])
        guard x > 0 else { throw fail(FormulaErrors.num) }
        let v = logGamma(x)
        guard v.isFinite else { throw fail(FormulaErrors.num) }
        return .number(v)
    }

    /// NORMSDIST(z) = NORM.S.DIST(z, TRUE).
    private func normsDist(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        return try normSDist([a[0], .bool(true)])
    }

    /// LOGNORMDIST(x, mean, sd) = LOGNORM.DIST(x, mean, sd, TRUE).
    private func lognormDistLegacy(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        return try lognormDist([a[0], a[1], a[2], .bool(true)])
    }

    /// BETADIST(x, alpha, beta [, A] [, B]) = BETA.DIST(x, alpha, beta, TRUE [, A] [, B]).
    private func betaDistLegacy(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...5)
        return try betaDist([a[0], a[1], a[2], .bool(true)] + Array(a[3...]))
    }

    /// TDIST(x, df, tails): tails = 1 → một phía (T.DIST.RT), 2 → hai phía
    /// (T.DIST.2T); tails khác → #NUM! (Excel).
    private func tDistLegacy(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        guard let tails = truncInt(try nm(a[2])), tails == 1 || tails == 2 else { throw fail(FormulaErrors.num) }
        return try tails == 1 ? tDistRT([a[0], a[1]]) : tDist2T([a[0], a[1]])
    }

    /// NEGBINOMDIST(number_f, number_s, p) = NEGBINOM.DIST(number_f, number_s, p, FALSE).
    private func negbinomDistLegacy(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        return try negbinomDist([a[0], a[1], a[2], .bool(false)])
    }

    /// HYPGEOMDIST(sample_s, number_sample, population_s, number_pop)
    /// = HYPGEOM.DIST(sample_s, number_sample, population_s, number_pop, FALSE).
    private func hypgeomDistLegacy(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...4)
        return try hypgeomDist([a[0], a[1], a[2], a[3], .bool(false)])
    }

    /// M7 lát 47: EVEN/ODD — làm tròn ra xa 0 tới số chẵn/lẻ gần nhất;
    /// EVEN(0) = 0, ODD(0) = 1 (như Excel).
    private func evenOdd(even: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let x = try nm(a[0])
        if x == 0 { return .number(even ? 0 : 1) }
        var n = abs(x).rounded(.up)
        if n.truncatingRemainder(dividingBy: 2) != (even ? 0 : 1) { n += 1 }
        guard n.isFinite else { throw fail(FormulaErrors.num) }
        return .number(x < 0 ? -n : n)
    }

    /// M7 lát 47: QUOTIENT — phần nguyên của phép chia, cắt về 0;
    /// chia cho 0 → #DIV/0!.
    private func quotient(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let n = try nm(a[0]), d = try nm(a[1])
        guard d != 0 else { throw fail(FormulaErrors.div0) }
        let r = (n / d).rounded(.towardZero)
        guard r.isFinite else { throw fail(FormulaErrors.num) }
        return .number(r)
    }

    // MARK: Toán tổ hợp (M7 lát 49)

    /// Số nguyên sau khi cắt về 0; nil khi không hữu hạn hoặc vượt 2^53
    /// (vượt là #NUM! ở các hàm tổ hợp, vì kết quả chắc chắn tràn Double).
    private func truncInt(_ x: Double) -> Int? {
        guard x.isFinite, abs(x) <= 9_007_199_254_740_992 else { return nil }
        return Int(x.rounded(.towardZero))
    }

    /// C(n, k) bằng tích rút gọn, k lấy min(k, n−k). Giả thiết 0 ≤ k ≤ n.
    /// k > 1030 thì chắc chắn tràn (C(2k,k) ≥ 4^k/(2k+1) > 1e308).
    /// M7 lát 392: hệ số nhị thức luôn là số nguyên — làm tròn về
    /// nguyên gần nhất để khử nhiễu ulp của tích lặp (trước đây
    /// C(11,5) = 462.00000000000006 qua 210·(11/5), Excel trả 462
    /// đúng; MULTINOMIAL(1,2,5,6) lệch 504504.00000000006).
    private func combinValue(_ n: Int, _ k: Int) throws -> Double {
        let kk = min(k, n - k)
        guard kk <= 1030 else { throw fail(FormulaErrors.num) }
        var r = 1.0
        if kk > 0 {
            for i in 1...kk {
                r *= Double(n - kk + i) / Double(i)
                guard r.isFinite else { throw fail(FormulaErrors.num) }
            }
        }
        return r.rounded()
    }

    /// M7 lát 49: FACT — n! với n cắt về nguyên; n < 0 hoặc n > 170 → #NUM!
    /// (171! ≈ 7.3e309 tràn Double).
    private func fact(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        guard let n = truncInt(try nm(a[0])), n >= 0, n <= 170 else { throw fail(FormulaErrors.num) }
        var r = 1.0
        if n >= 2 { for i in 2...n { r *= Double(i) } }
        return .number(r)
    }

    /// M7 lát 49: FACTDOUBLE — n!! (tích bước 2); n = −1 hoặc 0 → 1,
    /// n < −1 → #NUM!; tràn Double → #NUM!. Không đặt trần 170 cứng như
    /// FACT vì 171!! ≈ 1.1e155 vẫn hữu hạn — chờ COM đối chiếu ở cổng M1 (#11).
    private func factDouble(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        guard let n = truncInt(try nm(a[0])) else { throw fail(FormulaErrors.num) }
        if n == -1 || n == 0 { return .number(1) }
        guard n > 0 else { throw fail(FormulaErrors.num) }
        var r = 1.0
        var i = n
        while i >= 1 {
            r *= Double(i)
            guard r.isFinite else { throw fail(FormulaErrors.num) }
            i -= 2
        }
        return .number(r)
    }

    /// M7 lát 49: COMBIN — C(n,k); cắt về nguyên; n < 0, k < 0 hoặc k > n → #NUM!.
    private func combin(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        guard let n = truncInt(try nm(a[0])), let k = truncInt(try nm(a[1])),
              n >= 0, k >= 0, k <= n else { throw fail(FormulaErrors.num) }
        return .number(try combinValue(n, k))
    }

    /// M7 lát 49: COMBINA — tổ hợp có lặp C(n+m−1, m); (0,0) → 1;
    /// n < 0, m < 0, hoặc n = 0 với m > 0 → #NUM!.
    private func combina(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        guard let n = truncInt(try nm(a[0])), let m = truncInt(try nm(a[1])),
              n >= 0, m >= 0, !(n == 0 && m > 0) else { throw fail(FormulaErrors.num) }
        if n == 0 { return .number(1) }
        return .number(try combinValue(n + m - 1, m))
    }

    /// M7 lát 49: PERMUT — P(n,k) = n!/(n−k)!; n < 0, k < 0 hoặc k > n → #NUM!.
    /// Vòng lặp có kiểm tra tràn từng bước nên dừng sớm khi tràn (≤ ~1025 bước).
    private func permut(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        guard let n = truncInt(try nm(a[0])), let k = truncInt(try nm(a[1])),
              n >= 0, k >= 0, k <= n else { throw fail(FormulaErrors.num) }
        var r = 1.0
        if k > 0 {
            for i in 0..<k {
                r *= Double(n - i)
                guard r.isFinite else { throw fail(FormulaErrors.num) }
            }
        }
        return .number(r)
    }

    /// M7 lát 49: PERMUTATIONA — n^k; n < 0 hoặc k < 0 → #NUM!.
    private func permutationa(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        guard let n = truncInt(try nm(a[0])), let k = truncInt(try nm(a[1])),
              n >= 0, k >= 0 else { throw fail(FormulaErrors.num) }
        let r = pow(Double(n), Double(k))
        guard r.isFinite else { throw fail(FormulaErrors.num) }
        return .number(r)
    }

    /// Ước chung lớn nhất trên Int64 (Euclid); gcd(0, 0) = 0.
    private func gcdPair(_ a: Int64, _ b: Int64) -> Int64 {
        var x = a < 0 ? -a : a, y = b < 0 ? -b : b
        while y != 0 { let t = x % y; x = y; y = t }
        return x
    }

    /// Số nguyên đã cắt cho GCD/LCM/MULTINOMIAL: lỗi lan truyền; chữ/logic
    /// trong vùng bị bỏ qua; đối số trực tiếp được ép (như orderStatsNumbers);
    /// không có số nào → #VALUE!; vượt 2^53 → #NUM!.
    private func combinInts(_ a: [FormulaExpr]) throws -> [Int] {
        try need(a, 1...255)
        let nums = try orderStatsNumbers(a)
        guard !nums.isEmpty else { throw fail(FormulaErrors.value) }
        return try nums.map {
            guard let n = truncInt($0) else { throw fail(FormulaErrors.num) }
            return n
        }
    }

    /// M7 lát 49: GCD — ước chung lớn nhất; số âm lấy trị tuyệt đối;
    /// GCD(0, 0) = 0; thập phân cắt về nguyên.
    private func gcdFn(_ a: [FormulaExpr]) throws -> CellValue {
        let ns = try combinInts(a)
        var g: Int64 = 0
        for n in ns { g = gcdPair(g, Int64(n)) }
        return .number(Double(g))
    }

    /// M7 lát 49: LCM — bội chung nhỏ nhất; số âm → #NUM!; có 0 → 0;
    /// tràn Int64 → #NUM!.
    private func lcmFn(_ a: [FormulaExpr]) throws -> CellValue {
        let ns = try combinInts(a)
        guard !ns.contains(where: { $0 < 0 }) else { throw fail(FormulaErrors.num) }
        if ns.contains(0) { return .number(0) }
        var l: Int64 = 1
        for n in ns {
            let v = Int64(n), g = gcdPair(l, v), q = l / g
            let (r, overflow) = q.multipliedReportingOverflow(by: v)
            guard !overflow else { throw fail(FormulaErrors.num) }
            l = r
        }
        return .number(Double(l))
    }

    /// M7 lát 49: MULTINOMIAL — (Σn)! / Π(n!); số âm → #NUM!;
    /// tính qua tích các COMBIN để tránh sai số chia giai thừa
    /// (MULTINOMIAL(2,3,4) = 1260 đúng, không phải 1259.99…).
    private func multinomial(_ a: [FormulaExpr]) throws -> CellValue {
        let ns = try combinInts(a)
        guard !ns.contains(where: { $0 < 0 }) else { throw fail(FormulaErrors.num) }
        var remaining = ns.reduce(0, +)
        var r = 1.0
        for n in ns {
            r *= try combinValue(remaining, n)
            guard r.isFinite else { throw fail(FormulaErrors.num) }
            remaining -= n
        }
        return .number(r)
    }

    /// M7 lát 50: SUMSQ — tổng bình phương; 1–255 đối số; không có số
    /// nào → 0 (vùng rỗng/chỉ chữ → 0, như SUM); lỗi lan truyền; chữ/logic
    /// trực tiếp ép kiểu như SUM; tràn số → #NUM!.
    private func sumsq(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...255)
        var total = 0.0
        for x in try orderStatsNumbers(a) {
            total += x * x
            guard total.isFinite else { throw fail(FormulaErrors.num) }
        }
        return .number(total)
    }

    private enum SumX2Kind { case x2my2, x2py2, xmy2 }

    /// M7 lát 50: SUMX2MY2 / SUMX2PY2 / SUMXMY2 — tổng theo từng cặp
    /// (x²−y²) / (x²+y²) / (x−y)². Đúng 2 đối số; hai phía khác số lượng
    /// giá trị → #N/A (theo tài liệu Microsoft Learn và pairSum của engine
    /// JS trong repo); lỗi lan truyền; cặp có một phía không phải số trong
    /// vùng thì bỏ qua, còn đối số trực tiếp không phải số thì ép kiểu
    /// hoặc #VALUE! (quy ước của pairedNumbers).
    private func sumX2(_ a: [FormulaExpr], _ kind: SumX2Kind) throws -> CellValue {
        try need(a, 2...2)
        let xg = try grid(a[0]), yg = try grid(a[1])
        var xv = xg.flat, yv = yg.flat
        // M7 lat 430: cung quy uoc pairedNumbers — loi tham chieu cua
        // phan hop nhat (giao rong #NULL!) lan truoc kiem lech kich
        // thuoc, va hai phia cung so o logic thi dem o trong cho
        // phia bi cat (cat canh sheet lat 427/429, cat hang trong
        // duoi cua luoi xep chong lat 430); khac so o logic van
        // #N/A. Truoc day dem so o phang nen SUMXMY2 tren hop nhat
        // toan cot chua giao rong ra #N/A thay #NULL! (khoa lat 429).
        if let e = unionPartReferenceError(a[0]) ?? unionPartReferenceError(a[1]) {
            throw fail(e)
        }
        if xv.count != yv.count {
            guard xg.logicalFlatCount == yg.logicalFlatCount else { throw fail(FormulaErrors.na) }
            if xv.count < yv.count { xv += [CellValue](repeating: .empty, count: yv.count - xv.count) }
            else { yv += [CellValue](repeating: .empty, count: xv.count - yv.count) }
        }
        func isNum(_ v: CellValue) -> Bool { if case .number = v { return true }; return false }
        // M7 lát 238: cửa sổ qua tên LAMBDA cũng là tham chiếu vùng — cặp
        // có ô chữ/rỗng bị bỏ như vùng thường (như pairedNumbers); trước
        // đây chỉ vùng thường (grid.sheet != nil) được bỏ nên chữ trong
        // cửa sổ → #VALUE!.
        let xIsRef = xg.sheet != nil || isRegressionRefExpr(a[0])
        let yIsRef = yg.sheet != nil || isRegressionRefExpr(a[1])
        var total = 0.0
        for (x, y) in zip(xv, yv) {
            if case .error(let e) = x { throw fail(e) }
            if case .error(let e) = y { throw fail(e) }
            if case .number(let xd) = x, case .number(let yd) = y {
                total += sumX2Term(xd, yd, kind)
                guard total.isFinite else { throw fail(FormulaErrors.num) }
                continue
            }
            // Một phía từ vùng mà không phải số → bỏ cả cặp.
            if (xIsRef && !isNum(x)) || (yIsRef && !isNum(y)) { continue }
            guard let xd = number(x), let yd = number(y) else { throw fail(FormulaErrors.value) }
            total += sumX2Term(xd, yd, kind)
            guard total.isFinite else { throw fail(FormulaErrors.num) }
        }
        return .number(total)
    }

    private func sumX2Term(_ x: Double, _ y: Double, _ kind: SumX2Kind) -> Double {
        switch kind {
        case .x2my2: return x * x - y * y
        case .x2py2: return x * x + y * y
        case .xmy2: return (x - y) * (x - y)
        }
    }

    // MARK: Thống kê thứ tự

    /// Số trong các đối số theo quy ước của AGGREGATE: lỗi lan truyền; chữ/logic
    /// trong vùng bị bỏ qua; đối số trực tiếp (kể cả chuỗi số) được ép sang số,
    /// ép không được → #VALUE!.
    private func orderStatsNumbers(_ a: [FormulaExpr]) throws -> [Double] {
        var nums: [Double] = []
        for (v, direct) in flatten(a) {
            switch v {
            case .error(let e): throw fail(e)
            case .number(let d): nums.append(d)
            case .bool, .string:
                if direct {
                    guard let n = number(v) else { throw fail(FormulaErrors.value) }
                    nums.append(n)
                }
            case .empty: break
            }
        }
        return nums
    }

    /// M7: MEDIAN — trung vị; không có số nào → #DIV/0! (như Excel).
    private func median(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...255)
        let nums = try orderStatsNumbers(a).sorted()
        // M7 lát 373: không có số nào → #NUM! như Excel (MEDIAN rỗng),
        // không phải #DIV/0! (đó là của AVERAGE); khớp groupAggregate.
        guard !nums.isEmpty else { throw fail(FormulaErrors.num) }
        let m = nums.count / 2
        if nums.count % 2 == 1 { return .number(nums[m]) }
        return .number((nums[m - 1] + nums[m]) / 2)
    }

    /// M7: LARGE/SMALL — phần tử lớn/thứ k (k cắt về nguyên, k < 1 hoặc k > số lượng → #NUM!).
    private func largeSmall(_ large: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let nums = try orderStatsNumbers([a[0]]).sorted()
        let k = try nm(a[1]).rounded(.towardZero)
        guard k >= 1, k <= Double(nums.count) else { throw fail(FormulaErrors.num) }
        let i = Int(k) - 1
        return .number(large ? nums[nums.count - 1 - i] : nums[i])
    }

    /// M7: RANK — hạng của một số trong danh sách (bỏ qua chữ/logic trong vùng).
    /// order = 0 (mặc định): giảm dần (lớn nhất hạng 1); khác 0: tăng dần.
    /// Số không có trong danh sách, hoặc danh sách rỗng → #N/A; hạng bằng nhau chia sẻ cùng hạng.
    /// M7 lát 91: ref phải là tham chiếu thật — hằng mảng / mảng trả về → #VALUE!
    /// (RANK(2,{3,2,1}) theo Excel).
    private func rank(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...3)
        let x = try nm(a[0])
        // Hợp nhất "(A1:B2,C3:D4)" là tham chiếu nhiều vùng, vẫn được chấp nhận;
        // hằng mảng / mảng trả về không phải tham chiếu → #VALUE!.
        // M7 lát 237: cửa sổ tràn là tham chiếu theo Excel nên RANK nhận
        // (cùng quy tắc lát 236 cho họ *IF(S)); hằng mảng / mảng do hàm trả
        // về vẫn #VALUE! như lát 91.
        if case .union = a[1] {} else if case .array = eval(a[1]) {
            let isWindow: Bool
            if case .spill = a[1] { isWindow = true }
            // M7 lat 382: tran 3D truc tiep `S1:S3!A1#` la `.rangeOp`
            // (lat 124) nen khong khop `.spill`/`threeDSpillWindows`
            // — nhan qua danh sach cua so tran 3D (lat 319) nhu mot
            // tham chieu vung; truoc day RANK(20,S1:S3!A1#) -> #VALUE!.
            else { isWindow = spillWindow(of: a[1]) != nil || threeDSpillWindows(of: a[1]) != nil || threeDSpillWindowList(of: a[1]) != nil }
            guard isWindow else { throw fail(FormulaErrors.value) }
        }
        let nums = try orderStatsNumbers([a[1]])
        guard !nums.isEmpty, nums.contains(x) else { throw fail(FormulaErrors.na) }
        let ascending = a.count == 3 ? try nm(a[2]).rounded(.towardZero) != 0 : false
        let beaten = ascending ? nums.filter { $0 < x }.count : nums.filter { $0 > x }.count
        return .number(Double(beaten + 1))
    }

    /// M7: RANK.AVG — hạng trung bình khi bằng nhau: trung bình các vị trí
    /// (1-based) mà giá trị chiếm trong dãy đã sắp theo thứ tự; RANK.EQ là
    /// bí danh của RANK (hạng cao nhất trong nhóm bằng nhau). Không tìm
    /// thấy giá trị hoặc vùng rỗng → #N/A (như RANK).
    /// M7 lát 91: ref phải là tham chiếu thật — hằng mảng / mảng trả về → #VALUE!.
    private func rankAvg(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...3)
        let x = try nm(a[0])
        // M7 lát 237: như rank(): cửa sổ tràn là tham chiếu nên RANK.AVG nhận;
        // hằng mảng / mảng do hàm trả về vẫn #VALUE! như lát 91.
        if case .union = a[1] {} else if case .array = eval(a[1]) {
            let isWindow: Bool
            if case .spill = a[1] { isWindow = true }
            // M7 lat 382: tran 3D truc tiep `S1:S3!A1#` la `.rangeOp`
            // (lat 124) nen khong khop `.spill`/`threeDSpillWindows`
            // — nhan qua danh sach cua so tran 3D (lat 319) nhu mot
            // tham chieu vung; truoc day RANK(20,S1:S3!A1#) -> #VALUE!.
            else { isWindow = spillWindow(of: a[1]) != nil || threeDSpillWindows(of: a[1]) != nil || threeDSpillWindowList(of: a[1]) != nil }
            guard isWindow else { throw fail(FormulaErrors.value) }
        }
        let nums = try orderStatsNumbers([a[1]])
        guard !nums.isEmpty, nums.contains(x) else { throw fail(FormulaErrors.na) }
        let ascending = a.count == 3 ? try nm(a[2]).rounded(.towardZero) != 0 : false
        let sorted = ascending ? nums.sorted() : nums.sorted(by: >)
        var sum = 0.0, count = 0.0
        for (i, v) in sorted.enumerated() where v == x {
            sum += Double(i + 1); count += 1
        }
        return .number(sum / count)
    }

    /// M7: PROB — xác suất X nằm trong [lower, upper] theo bảng phân phối rời
    /// rạc (x_range, prob_range). Bỏ upper → xác suất X đúng bằng lower;
    /// bỏ lower → xác suất X ≤ upper; bỏ cả hai → 1. Xác suất ngoài [0, 1],
    /// tổng khác 1 (sai số 1e-9), hoặc lower > upper → #NUM!; hai vùng khác
    /// cỡ lưới hoặc không còn cặp số nào → #N/A (như CORREL).
    private func prob(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...4)
        let (xs, ps) = try pairedNumbers(a[0], a[1])
        guard !xs.isEmpty else { throw fail(FormulaErrors.na) }
        for p in ps { guard p >= 0, p <= 1 else { throw fail(FormulaErrors.num) } }
        guard abs(ps.reduce(0, +) - 1) <= 1e-9 else { throw fail(FormulaErrors.num) }
        let lower = a.count >= 3 ? try nm(a[2]) : nil
        let upper = a.count >= 4 ? try nm(a[3]) : nil
        if let lo = lower, let hi = upper, lo > hi { throw fail(FormulaErrors.num) }
        var total = 0.0
        for (x, p) in zip(xs, ps) {
            if let lo = lower, let hi = upper { if x >= lo, x <= hi { total += p } }
            else if let lo = lower { if x == lo { total += p } }
            else if let hi = upper { if x <= hi { total += p } }
            else { total += p }
        }
        return .number(total)
    }

    /// M7: STANDARDIZE — điểm z: (x − mean) / stddev; stddev = 0 → #DIV/0!.
    private func standardize(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let x = try nm(a[0]), mean = try nm(a[1]), sd = try nm(a[2])
        guard sd != 0 else { throw fail(FormulaErrors.div0) }
        return .number((x - mean) / sd)
    }

    // MARK: Phân phối chuẩn (M7 lát 15)

    /// Mật độ chuẩn tắc φ(z) = exp(−z²/2) / √(2π).
    private func normalPDF(_ z: Double) -> Double { exp(-z * z / 2) / sqrt(2 * Double.pi) }

    /// Hàm phân phối tích lũy chuẩn tắc Φ(z) qua erf.
    private func normalCDF(_ z: Double) -> Double { 0.5 * (1 + erf(z / sqrt(2))) }

    /// Nghịch đảo Φ theo xấp xỉ Acklam (sai số tuyệt đối ~1.15e-9),
    /// rồi 2 bước Newton với Φ/φ để đạt ~1e-12. p ∈ (0, 1).
    private func normalInv(_ p: Double) -> Double {
        let a = [-3.969683028665376e+01, 2.209460984245205e+02,
                 -2.759285984469534e+02, 1.383577518672690e+02,
                 -3.066479806614716e+01, 2.506628277459239e+00]
        let b = [-5.447609879822406e+01, 1.615858368580409e+02,
                 -1.556989798598866e+02, 6.680131188771972e+01,
                 -1.328068155288572e+01]
        let c = [-7.784894002430293e-03, -3.223964580411365e-01,
                 -2.400758277161838e+00, -2.549732539343734e+00,
                 4.374664141464968e+00, 2.938163982698783e+00]
        let d = [7.784695709041462e-03, 3.224671290700398e-01,
                 2.445134137142996e+00, 3.754408661907416e+00]
        let plow = 0.02425, phigh = 1 - plow
        var x: Double
        if p < plow {
            let q = sqrt(-2 * log(p))
            x = (((((c[0] * q + c[1]) * q + c[2]) * q + c[3]) * q + c[4]) * q + c[5])
                / ((((d[0] * q + d[1]) * q + d[2]) * q + d[3]) * q + 1)
        } else if p <= phigh {
            let q = p - 0.5, r = q * q
            x = (((((a[0] * r + a[1]) * r + a[2]) * r + a[3]) * r + a[4]) * r + a[5]) * q
                / (((((b[0] * r + b[1]) * r + b[2]) * r + b[3]) * r + b[4]) * r + 1)
        } else {
            let q = sqrt(-2 * log(1 - p))
            x = -(((((c[0] * q + c[1]) * q + c[2]) * q + c[3]) * q + c[4]) * q + c[5])
                / ((((d[0] * q + d[1]) * q + d[2]) * q + d[3]) * q + 1)
        }
        for _ in 0..<2 {
            let e = normalCDF(x) - p, u = e * sqrt(2 * Double.pi) * exp(x * x / 2)
            x -= u / (1 + x * u / 2)
        }
        return x
    }

    /// M7: NORM.S.DIST(z, cumulative) — Φ(z) hoặc φ(z).
    private func normSDist(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let z = try nm(a[0]), cumulative = try bl(a[1])
        return .number(cumulative ? normalCDF(z) : normalPDF(z))
    }

    /// M7: NORM.DIST(x, mean, sd, cumulative) — Φ((x−mean)/sd)
    /// hoặc φ((x−mean)/sd)/sd. sd ≤ 0 → #NUM!.
    private func normDist(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...4)
        let x = try nm(a[0]), mean = try nm(a[1]), sd = try nm(a[2]), cumulative = try bl(a[3])
        guard sd > 0 else { throw fail(FormulaErrors.num) }
        let z = (x - mean) / sd
        return .number(cumulative ? normalCDF(z) : normalPDF(z) / sd)
    }

    /// M7: NORM.S.INV(p) — nghịch đảo Φ. p ∉ (0, 1) → #NUM!.
    private func normSInv(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let p = try nm(a[0])
        guard p > 0, p < 1 else { throw fail(FormulaErrors.num) }
        return .number(normalInv(p))
    }

    /// M7: NORM.INV(p, mean, sd) = mean + sd · NORM.S.INV(p).
    private func normInv(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let p = try nm(a[0]), mean = try nm(a[1]), sd = try nm(a[2])
        guard sd > 0 else { throw fail(FormulaErrors.num) }
        guard p > 0, p < 1 else { throw fail(FormulaErrors.num) }
        return .number(mean + sd * normalInv(p))
    }

    // MARK: Phân phối rời rạc (M7 lát 65, INBOX-MAC #17)

    /// ln(n!) — tổng log khi n ≤ 10_000, xấp xỉ Stirling (sai số ~1e-9)
    /// khi lớn hơn để pmf log-space không bị tràn/không tính được.
    private func logFactorial(_ n: Int) -> Double {
        if n <= 1 { return 0 }
        if n <= 10_000 {
            var s = 0.0
            for i in 2...n { s += log(Double(i)) }
            return s
        }
        let x = Double(n)
        return (x + 0.5) * log(x) - x + 0.5 * log(2 * Double.pi)
            + 1 / (12 * x) - 1 / (360 * x * x * x)
    }

    /// ln pmf nhị thức: ln C(n,k) + k·ln p + (n−k)·ln(1−p).
    private func binomLogPMF(n: Int, k: Int, p: Double) -> Double {
        logFactorial(n) - logFactorial(k) - logFactorial(n - k)
            + Double(k) * log(p) + Double(n - k) * log(1 - p)
    }

    /// pmf nhị thức qua log-space (không tràn như C(n,k) trực tiếp).
    /// p = 0 / p = 1: toàn bộ khối lượng ở một đầu.
    private func binomPMF(n: Int, k: Int, p: Double) -> Double {
        if p == 0 { return k == 0 ? 1 : 0 }
        if p == 1 { return k == n ? 1 : 0 }
        let lp = binomLogPMF(n: n, k: k, p: p)
        return lp < -745 ? 0 : exp(lp)
    }

    /// CDF nhị thức P(X ≤ k) — cộng dồn bằng truy hồi
    /// t(i+1) = t(i)·(n−i)/(i+1)·p/(1−p) để tránh tính lại từng pmf.
    /// k < 0 → 0 (dùng cho BINOM.DIST.RANGE khi number_s = 0).
    private func binomCDF(n: Int, k: Int, p: Double) -> Double {
        guard k >= 0 else { return 0 }
        if p == 0 { return 1 }
        if p == 1 { return k >= n ? 1 : 0 }
        let kk = min(k, n)
        var t = binomPMF(n: n, k: 0, p: p)
        var s = t
        if kk >= 1 {
            let r = p / (1 - p)
            for i in 0..<kk {
                t *= Double(n - i) / Double(i + 1) * r
                s += t
            }
        }
        return min(s, 1)
    }

    /// M7 lát 65: BINOM.DIST(number_s, trials, probability_s, cumulative) —
    /// pmf hoặc CDF; number_s/trials cắt về nguyên; number_s < 0, > trials,
    /// trials < 0, hoặc p ngoài [0, 1] → #NUM! (tài liệu Microsoft).
    private func binomDist(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...4)
        guard let k = truncInt(try nm(a[0])), let n = truncInt(try nm(a[1])) else { throw fail(FormulaErrors.num) }
        let p = try nm(a[2]), cumulative = try bl(a[3])
        guard n >= 0, k >= 0, k <= n, p >= 0, p <= 1 else { throw fail(FormulaErrors.num) }
        return .number(cumulative ? binomCDF(n: n, k: k, p: p) : binomPMF(n: n, k: k, p: p))
    }

    /// M7 lát 65: BINOM.DIST.RANGE(trials, probability_s, number_s [, number_s2]) —
    /// P(number_s ≤ X ≤ number_s2); thiếu number_s2 thì P(X = number_s).
    private func binomDistRange(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...4)
        guard let n = truncInt(try nm(a[0])) else { throw fail(FormulaErrors.num) }
        let p = try nm(a[1])
        guard let k1 = truncInt(try nm(a[2])) else { throw fail(FormulaErrors.num) }
        let k2 = a.count >= 4 ? truncInt(try nm(a[3])) : nil
        guard n >= 0, p >= 0, p <= 1, k1 >= 0, k1 <= n else { throw fail(FormulaErrors.num) }
        if let k2 = k2 {
            guard k2 >= k1, k2 <= n else { throw fail(FormulaErrors.num) }
            return .number(binomCDF(n: n, k: k2, p: p) - binomCDF(n: n, k: k1 - 1, p: p))
        }
        return .number(binomPMF(n: n, k: k1, p: p))
    }

    /// M7 lát 65: BINOM.INV(trials, probability_s, alpha) — k nhỏ nhất sao cho
    /// CDF(k) ≥ alpha; alpha = 0 → 0; trials < 0, p ngoài [0, 1],
    /// alpha ngoài [0, 1] → #NUM!.
    private func binomInv(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        guard let n = truncInt(try nm(a[0])) else { throw fail(FormulaErrors.num) }
        let p = try nm(a[1]), alpha = try nm(a[2])
        guard n >= 0, p >= 0, p <= 1, alpha >= 0, alpha <= 1 else { throw fail(FormulaErrors.num) }
        if alpha == 0 || p == 0 { return .number(0) }
        if p == 1 { return .number(Double(n)) }
        var t = binomPMF(n: n, k: 0, p: p)
        var s = t
        if s >= alpha { return .number(0) }
        let r = p / (1 - p)
        for k in 1...n {
            t *= Double(n - k + 1) / Double(k) * r
            s += t
            if s >= alpha { return .number(Double(k)) }
        }
        return .number(Double(n))
    }

    /// ln pmf Poisson: −λ + x·ln λ − ln(x!).
    private func poissonLogPMF(x: Int, mean: Double) -> Double {
        -mean + Double(x) * log(mean) - logFactorial(x)
    }

    /// pmf Poisson qua log-space.
    private func poissonPMF(x: Int, mean: Double) -> Double {
        let lp = poissonLogPMF(x: x, mean: mean)
        return lp < -745 ? 0 : exp(lp)
    }

    /// CDF Poisson P(X ≤ x) — truy hồi từ t(0) = e^-λ; λ > 700 thì e^-λ
    /// tràn dưới 0 nên cộng dồn từng pmf log-space với ln(x!) tăng dần.
    private func poissonCDF(x: Int, mean: Double) -> Double {
        if mean <= 700 {
            var t = exp(-mean)
            var s = t
            if x >= 1 {
                for i in 0..<x {
                    t *= mean / Double(i + 1)
                    s += t
                }
            }
            return min(s, 1)
        }
        var s = 0.0
        var lf = 0.0 // ln(i!) tăng dần
        for i in 0...x {
            if i >= 2 { lf += log(Double(i)) }
            let lp = -mean + Double(i) * log(mean) - lf
            if lp >= -745 { s += exp(lp) }
        }
        return min(s, 1)
    }

    /// M7 lát 65: POISSON.DIST(x, mean, cumulative) — pmf hoặc CDF;
    /// x cắt về nguyên; x < 0 hoặc mean ≤ 0 → #NUM!.
    private func poissonDist(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        guard let x = truncInt(try nm(a[0])) else { throw fail(FormulaErrors.num) }
        let mean = try nm(a[1]), cumulative = try bl(a[2])
        guard x >= 0, mean > 0 else { throw fail(FormulaErrors.num) }
        return .number(cumulative ? poissonCDF(x: x, mean: mean) : poissonPMF(x: x, mean: mean))
    }

    /// ln pmf siêu bội: ln C(K,k) + ln C(N−K,n−k) − ln C(N,n).
    private func hypgeomLogPMF(k: Int, n: Int, K: Int, N: Int) -> Double {
        (logFactorial(K) - logFactorial(k) - logFactorial(K - k))
            + (logFactorial(N - K) - logFactorial(n - k) - logFactorial(N - K - n + k))
            - (logFactorial(N) - logFactorial(n) - logFactorial(N - n))
    }

    /// pmf siêu bội qua log-space; ngoài miền khả thi → 0 (không gọi khi
    /// đã kiểm miền ở hypgeomDist).
    private func hypgeomPMF(k: Int, n: Int, K: Int, N: Int) -> Double {
        let lp = hypgeomLogPMF(k: k, n: n, K: K, N: N)
        return lp < -745 ? 0 : exp(lp)
    }

    /// CDF siêu bội P(X ≤ k) — truy hồi từ đầu khả thi kMin:
    /// t(i+1) = t(i)·(K−i)/(i+1)·(n−i)/(N−K−n+i+1).
    private func hypgeomCDF(k: Int, n: Int, K: Int, N: Int) -> Double {
        let kMin = max(0, n + K - N)
        var t = hypgeomPMF(k: kMin, n: n, K: K, N: N)
        var s = t
        if k > kMin {
            for i in kMin..<k {
                t *= Double(K - i) / Double(i + 1) * Double(n - i) / Double(N - K - n + i + 1)
                s += t
            }
        }
        return min(s, 1)
    }

    /// M7 lát 65: HYPGEOM.DIST(sample_s, number_sample, population_s,
    /// number_pop, cumulative) — các đối số cắt về nguyên; number_sample ≤ 0
    /// hoặc > number_pop, population_s ≤ 0 hoặc > number_pop, number_pop ≤ 0,
    /// sample_s ngoài [max(0, n+K−N), min(n, K)] → #NUM! (tài liệu Microsoft).
    private func hypgeomDist(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 5...5)
        guard let k = truncInt(try nm(a[0])), let n = truncInt(try nm(a[1])),
              let K = truncInt(try nm(a[2])), let N = truncInt(try nm(a[3])) else { throw fail(FormulaErrors.num) }
        let cumulative = try bl(a[4])
        guard N > 0, n > 0, n <= N, K > 0, K <= N else { throw fail(FormulaErrors.num) }
        let kMin = max(0, n + K - N), kMax = min(n, K)
        guard k >= kMin, k <= kMax else { throw fail(FormulaErrors.num) }
        return .number(cumulative ? hypgeomCDF(k: k, n: n, K: K, N: N) : hypgeomPMF(k: k, n: n, K: K, N: N))
    }

    /// ln pmf nhị thức âm: ln C(x+r−1, r−1) + r·ln p + x·ln(1−p).
    private func negbinomLogPMF(x: Int, r: Int, p: Double) -> Double {
        logFactorial(x + r - 1) - logFactorial(r - 1) - logFactorial(x)
            + Double(r) * log(p) + Double(x) * log(1 - p)
    }

    /// pmf nhị thức âm qua log-space (p = 1: khối lượng chỉ ở x = 0).
    private func negbinomPMF(x: Int, r: Int, p: Double) -> Double {
        if p == 1 { return x == 0 ? 1 : 0 }
        let lp = negbinomLogPMF(x: x, r: r, p: p)
        return lp < -745 ? 0 : exp(lp)
    }

    /// CDF nhị thức âm P(X ≤ x) — truy hồi t(i+1) = t(i)·(i+r)/(i+1)·(1−p).
    private func negbinomCDF(x: Int, r: Int, p: Double) -> Double {
        if p == 1 { return 1 }
        var t = negbinomPMF(x: 0, r: r, p: p)
        var s = t
        if x >= 1 {
            for i in 0..<x {
                t *= Double(i + r) / Double(i + 1) * (1 - p)
                s += t
            }
        }
        return min(s, 1)
    }

    /// M7 lát 65: NEGBINOM.DIST(number_f, number_s, probability_s, cumulative) —
    /// pmf hoặc CDF; number_f < 0, number_s < 1, p ≤ 0 hoặc p > 1 → #NUM!.
    private func negbinomDist(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...4)
        guard let x = truncInt(try nm(a[0])), let r = truncInt(try nm(a[1])) else { throw fail(FormulaErrors.num) }
        let p = try nm(a[2]), cumulative = try bl(a[3])
        guard x >= 0, r >= 1, p > 0, p <= 1 else { throw fail(FormulaErrors.num) }
        return .number(cumulative ? negbinomCDF(x: x, r: r, p: p) : negbinomPMF(x: x, r: r, p: p))
    }

    // MARK: Phân phối liên tục t / chi-square / F / mũ (M7 lát 66, INBOX-MAC #17)

    /// ln Γ(x) qua lgamma của libm (độ chính xác ~1e-15 tương đối).
    private func logGamma(_ x: Double) -> Double { lgamma(x) }

    /// Phân số liên tục cho hàm beta không đầy đủ (Numerical Recipes betacf,
    /// Lentz, dừng khi |del − 1| < 3e-14, tối đa 200 vòng).
    private func incompleteBetaCF(x: Double, a: Double, b: Double) -> Double {
        let qab = a + b, qap = a + 1, qam = a - 1
        var c = 1.0
        var d = 1 - qab * x / qap
        if abs(d) < 1e-300 { d = 1e-300 }
        d = 1 / d
        var h = d
        for m in 1...200 {
            let m2 = Double(2 * m)
            var aa = Double(m) * (b - Double(m)) * x / ((qam + m2) * (a + m2))
            d = 1 + aa * d; if abs(d) < 1e-300 { d = 1e-300 }
            c = 1 + aa / c; if abs(c) < 1e-300 { c = 1e-300 }
            d = 1 / d; h *= d * c
            aa = -(a + Double(m)) * (qab + Double(m)) * x / ((a + m2) * (qap + m2))
            d = 1 + aa * d; if abs(d) < 1e-300 { d = 1e-300 }
            c = 1 + aa / c; if abs(c) < 1e-300 { c = 1e-300 }
            d = 1 / d
            let del = d * c
            h *= del
            if abs(del - 1) < 3e-14 { break }
        }
        return h
    }

    /// Hàm beta không đầy đủ chuẩn hóa I_x(a, b), 0 ≤ x ≤ 1, a, b > 0.
    /// Dùng nhánh ổn định: x < (a+1)/(a+b+2) tính trực tiếp, ngược lại tính phần bù.
    private func regularizedIncompleteBeta(x: Double, a: Double, b: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        let bt = exp(logGamma(a + b) - logGamma(a) - logGamma(b)
            + a * log(x) + b * log(1 - x))
        if x < (a + 1) / (a + b + 2) {
            return bt * incompleteBetaCF(x: x, a: a, b: b) / a
        }
        return 1 - bt * incompleteBetaCF(x: 1 - x, a: b, b: a) / b
    }

    /// P(a, x) = γ(a, x)/Γ(a) — chuỗi khi x < a+1, phân số liên tục cho Q rồi
    /// lấy phần bù khi ngược lại (Numerical Recipes gser/gcf).
    private func regularizedGammaP(a: Double, x: Double) -> Double {
        if x <= 0 { return 0 }
        if x < a + 1 {
            var ap = a, sum = 1 / a, del = sum
            for _ in 1...500 {
                ap += 1
                del *= x / ap
                sum += del
                if abs(del) < abs(sum) * 1e-14 { break }
            }
            return sum * exp(-x + a * log(x) - logGamma(a))
        }
        return 1 - regularizedGammaQ(a: a, x: x)
    }

    /// Q(a, x) = Γ(a, x)/Γ(a) — phân số liên tục khi x ≥ a+1, chuỗi cho P rồi
    /// lấy phần bù khi ngược lại.
    private func regularizedGammaQ(a: Double, x: Double) -> Double {
        if x <= 0 { return 1 }
        if x < a + 1 {
            return 1 - regularizedGammaP(a: a, x: x)
        }
        var b = x + 1 - a, c = 1e300, d = 1 / b, h = d
        for i in 1...500 {
            let an = -Double(i) * (Double(i) - a)
            b += 2
            d = an * d + b; if abs(d) < 1e-300 { d = 1e-300 }
            c = b + an / c; if abs(c) < 1e-300 { c = 1e-300 }
            d = 1 / d
            let del = d * c
            h *= del
            if abs(del - 1) < 1e-14 { break }
        }
        return exp(-x + a * log(x) - logGamma(a)) * h
    }

    /// Mật độ gamma: shape > 0, scale > 0. x = 0: shape = 1 → 1/scale,
    /// shape > 1 → 0, shape < 1 → +∞ (nơi gọi đổi thành #NUM! như Excel).
    private func gammaPDF(x: Double, shape: Double, scale: Double) -> Double {
        if x == 0 {
            if shape == 1 { return 1 / scale }
            return shape > 1 ? 0 : .infinity
        }
        return exp((shape - 1) * log(x) - x / scale - shape * log(scale) - logGamma(shape))
    }

    /// Nghịch đảo của một CDF đơn điệu tăng trên [0, +∞) bằng chia đôi:
    /// cận trên nhân đôi tới khi CDF(hi) ≥ p, rồi 200 vòng (độ chính xác ~1e-12).
    private func invertNonnegativeCDF(p: Double, cdf: (Double) -> Double) -> Double {
        var lo = 0.0, hi = 1.0
        while cdf(hi) < p {
            hi *= 2
            if hi > 1e308 { break }
        }
        for _ in 0..<200 {
            let mid = lo + (hi - lo) / 2
            if cdf(mid) < p { lo = mid } else { hi = mid }
        }
        return lo + (hi - lo) / 2
    }

    /// Mật độ t Student: Γ((df+1)/2) / (√(df·π)·Γ(df/2)) · (1+x²/df)^(−(df+1)/2).
    private func tPDF(x: Double, df: Int) -> Double {
        let d = Double(df)
        return exp(logGamma((d + 1) / 2) - logGamma(d / 2)) / sqrt(d * Double.pi)
            * pow(1 + x * x / d, -(d + 1) / 2)
    }

    /// CDF t Student qua hàm beta: x ≥ 0 → 1 − ½·I_{df/(df+x²)}(df/2, ½),
    /// x < 0 → ½·I_{df/(df+x²)}(df/2, ½). df thực (Welch) dùng chung.
    private func tCDFd(x: Double, df: Double) -> Double {
        let ib = regularizedIncompleteBeta(x: df / (df + x * x), a: df / 2, b: 0.5)
        return x >= 0 ? 1 - 0.5 * ib : 0.5 * ib
    }

    private func tCDF(x: Double, df: Int) -> Double { tCDFd(x: x, df: Double(df)) }

    /// T.DIST.2T với df thực: I_{df/(df+x²)}(df/2, ½).
    private func tDist2Td(x: Double, df: Double) -> Double {
        regularizedIncompleteBeta(x: df / (df + x * x), a: df / 2, b: 0.5)
    }

    /// T.DIST.RT với df thực.
    private func tDistRTd(x: Double, df: Double) -> Double { 1 - tCDFd(x: x, df: df) }

    /// M7 lát 66: T.DIST(x, df, cumulative) — pdf hoặc CDF; df cắt về nguyên,
    /// df < 1 → #NUM! (tài liệu Microsoft).
    private func tDist(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let x = try nm(a[0])
        guard let df = truncInt(try nm(a[1])), df >= 1 else { throw fail(FormulaErrors.num) }
        let cumulative = try bl(a[2])
        return .number(cumulative ? tCDF(x: x, df: df) : tPDF(x: x, df: df))
    }

    /// M7 lát 66: T.DIST.2T(x, df) = 2·(1 − CDF(|x|)); x < 0 hoặc df < 1 → #NUM!.
    private func tDist2T(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let x = try nm(a[0])
        guard let df = truncInt(try nm(a[1])), df >= 1 else { throw fail(FormulaErrors.num) }
        guard x >= 0 else { throw fail(FormulaErrors.num) }
        let d = Double(df)
        return .number(regularizedIncompleteBeta(x: d / (d + x * x), a: d / 2, b: 0.5))
    }

    /// M7 lát 66: T.DIST.RT(x, df) = 1 − CDF(x); x < 0 hoặc df < 1 → #NUM!.
    private func tDistRT(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let x = try nm(a[0])
        guard let df = truncInt(try nm(a[1])), df >= 1 else { throw fail(FormulaErrors.num) }
        guard x >= 0 else { throw fail(FormulaErrors.num) }
        return .number(1 - tCDF(x: x, df: df))
    }

    /// M7 lát 66: T.INV(p, df) — nghịch đảo CDF t bằng chia đôi trên [−hi, hi];
    /// p ∉ (0, 1) hoặc df < 1 → #NUM!.
    private func tInv(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let p = try nm(a[0])
        guard let df = truncInt(try nm(a[1])), df >= 1 else { throw fail(FormulaErrors.num) }
        guard p > 0, p < 1 else { throw fail(FormulaErrors.num) }
        if p == 0.5 { return .number(0) }
        var lo = -1.0, hi = 1.0
        while tCDF(x: lo, df: df) > p { lo *= 2 }
        while tCDF(x: hi, df: df) < p { hi *= 2 }
        for _ in 0..<200 {
            let mid = lo + (hi - lo) / 2
            if tCDF(x: mid, df: df) < p { lo = mid } else { hi = mid }
        }
        return .number(lo + (hi - lo) / 2)
    }

    /// M7 lát 66: T.INV.2T(p, df) — t sao cho 2·(1 − CDF(t)) = p, tức CDF(t) = 1 − p/2;
    /// p ∉ (0, 1] hoặc df < 1 → #NUM!.
    private func tInv2T(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let p = try nm(a[0])
        guard let df = truncInt(try nm(a[1])), df >= 1 else { throw fail(FormulaErrors.num) }
        guard p > 0, p <= 1 else { throw fail(FormulaErrors.num) }
        if p == 1 { return .number(0) }
        return .number(tInv2TValue(p: p, df: df))
    }

    /// Giá trị t sao cho 2·(1 − CDF(t)) = p — chia đôi 200 vòng (lát 68 dùng chung).
    private func tInv2TValue(p: Double, df: Int) -> Double {
        var lo = 0.0, hi = 1.0
        let target = 1 - p / 2
        while tCDF(x: hi, df: df) < target { hi *= 2 }
        for _ in 0..<200 {
            let mid = lo + (hi - lo) / 2
            if tCDF(x: mid, df: df) < target { lo = mid } else { hi = mid }
        }
        return lo + (hi - lo) / 2
    }

    /// CDF chi-square = P(df/2, x/2); pdf = mật độ gamma (shape df/2, scale 2).
    private func chisqPDF(x: Double, df: Int) -> Double {
        gammaPDF(x: x, shape: Double(df) / 2, scale: 2)
    }

    /// M7 lát 66: CHISQ.DIST(x, df, cumulative) — x < 0 hoặc df < 1 → #NUM!;
    /// pdf vô hạn (x = 0, df = 1) → #NUM! như Excel.
    private func chisqDist(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let x = try nm(a[0])
        guard let df = truncInt(try nm(a[1])), df >= 1 else { throw fail(FormulaErrors.num) }
        let cumulative = try bl(a[2])
        guard x >= 0 else { throw fail(FormulaErrors.num) }
        if cumulative { return .number(regularizedGammaP(a: Double(df) / 2, x: x / 2)) }
        let pdf = chisqPDF(x: x, df: df)
        guard pdf.isFinite else { throw fail(FormulaErrors.num) }
        return .number(pdf)
    }

    /// M7 lát 66: CHISQ.DIST.RT(x, df) = Q(df/2, x/2); x < 0 hoặc df < 1 → #NUM!.
    private func chisqDistRT(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let x = try nm(a[0])
        guard let df = truncInt(try nm(a[1])), df >= 1 else { throw fail(FormulaErrors.num) }
        guard x >= 0 else { throw fail(FormulaErrors.num) }
        return .number(regularizedGammaQ(a: Double(df) / 2, x: x / 2))
    }

    /// M7 lát 66: CHISQ.INV(p, df) — nghịch đảo P(df/2, x/2); p ∉ [0, 1) → #NUM!;
    /// p = 0 → 0.
    private func chisqInv(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let p = try nm(a[0])
        guard let df = truncInt(try nm(a[1])), df >= 1 else { throw fail(FormulaErrors.num) }
        guard p >= 0, p < 1 else { throw fail(FormulaErrors.num) }
        if p == 0 { return .number(0) }
        let shape = Double(df) / 2
        return .number(invertNonnegativeCDF(p: p) { regularizedGammaP(a: shape, x: $0 / 2) })
    }

    /// M7 lát 66: CHISQ.INV.RT(p, df) = CHISQ.INV(1 − p, df); p ∉ (0, 1] → #NUM!.
    private func chisqInvRT(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let p = try nm(a[0])
        guard let df = truncInt(try nm(a[1])), df >= 1 else { throw fail(FormulaErrors.num) }
        guard p > 0, p <= 1 else { throw fail(FormulaErrors.num) }
        if p == 1 { return .number(0) }
        let shape = Double(df) / 2
        return .number(invertNonnegativeCDF(p: 1 - p) { regularizedGammaP(a: shape, x: $0 / 2) })
    }

    /// Mật độ F: exp(lnΓ((d1+d2)/2) − lnΓ(d1/2) − lnΓ(d2/2)) · (d1/d2)^(d1/2) ·
    /// x^(d1/2−1) · (1 + d1·x/d2)^(−(d1+d2)/2). x = 0: d1 = 1 → +∞ (thành #NUM!),
    /// d1 = 2 → hằng số, d1 > 2 → 0.
    private func fPDF(x: Double, d1: Int, d2: Int) -> Double {
        let a = Double(d1) / 2, b = Double(d2) / 2
        let c = exp(logGamma(a + b) - logGamma(a) - logGamma(b)) * pow(Double(d1) / Double(d2), a)
        if x == 0 {
            if a < 1 { return .infinity }
            if a == 1 { return c }
            return 0
        }
        return c * pow(x, a - 1) * pow(1 + Double(d1) * x / Double(d2), -(a + b))
    }

    /// CDF F qua hàm beta: I_{d1·x/(d1·x+d2)}(d1/2, d2/2).
    private func fCDF(x: Double, d1: Int, d2: Int) -> Double {
        let z = Double(d1) * x / (Double(d1) * x + Double(d2))
        return regularizedIncompleteBeta(x: z, a: Double(d1) / 2, b: Double(d2) / 2)
    }

    /// M7 lát 66: F.DIST(x, d1, d2, cumulative) — x < 0 hoặc d1/d2 < 1 → #NUM!;
    /// pdf vô hạn (x = 0, d1 = 1) → #NUM! như Excel.
    private func fDist(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...4)
        let x = try nm(a[0])
        guard let d1 = truncInt(try nm(a[1])), let d2 = truncInt(try nm(a[2])),
              d1 >= 1, d2 >= 1 else { throw fail(FormulaErrors.num) }
        let cumulative = try bl(a[3])
        guard x >= 0 else { throw fail(FormulaErrors.num) }
        if cumulative { return .number(fCDF(x: x, d1: d1, d2: d2)) }
        let pdf = fPDF(x: x, d1: d1, d2: d2)
        guard pdf.isFinite else { throw fail(FormulaErrors.num) }
        return .number(pdf)
    }

    /// M7 lát 66: F.DIST.RT(x, d1, d2) = 1 − CDF; x < 0 hoặc d1/d2 < 1 → #NUM!.
    private func fDistRT(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let x = try nm(a[0])
        guard let d1 = truncInt(try nm(a[1])), let d2 = truncInt(try nm(a[2])),
              d1 >= 1, d2 >= 1 else { throw fail(FormulaErrors.num) }
        guard x >= 0 else { throw fail(FormulaErrors.num) }
        return .number(1 - fCDF(x: x, d1: d1, d2: d2))
    }

    /// M7 lát 66: F.INV(p, d1, d2) — nghịch đảo CDF F; p ∉ [0, 1) → #NUM!; p = 0 → 0.
    private func fInv(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let p = try nm(a[0])
        guard let d1 = truncInt(try nm(a[1])), let d2 = truncInt(try nm(a[2])),
              d1 >= 1, d2 >= 1 else { throw fail(FormulaErrors.num) }
        guard p >= 0, p < 1 else { throw fail(FormulaErrors.num) }
        if p == 0 { return .number(0) }
        return .number(invertNonnegativeCDF(p: p) { fCDF(x: $0, d1: d1, d2: d2) })
    }

    /// M7 lát 66: F.INV.RT(p, d1, d2) = F.INV(1 − p, d1, d2); p ∉ (0, 1] → #NUM!.
    private func fInvRT(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let p = try nm(a[0])
        guard let d1 = truncInt(try nm(a[1])), let d2 = truncInt(try nm(a[2])),
              d1 >= 1, d2 >= 1 else { throw fail(FormulaErrors.num) }
        guard p > 0, p <= 1 else { throw fail(FormulaErrors.num) }
        if p == 1 { return .number(0) }
        return .number(invertNonnegativeCDF(p: 1 - p) { fCDF(x: $0, d1: d1, d2: d2) })
    }

    /// M7 lát 66: EXPON.DIST(x, lambda, cumulative) — λ·e^(−λx) hoặc 1 − e^(−λx);
    /// x < 0 hoặc λ ≤ 0 → #NUM!.
    private func exponDist(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let x = try nm(a[0]), lambda = try nm(a[1]), cumulative = try bl(a[2])
        guard x >= 0, lambda > 0 else { throw fail(FormulaErrors.num) }
        return .number(cumulative ? 1 - exp(-lambda * x) : lambda * exp(-lambda * x))
    }

    /// M7 lát 67: LOGNORM.DIST(x, mean, sd, cumulative) — Φ((ln x − mean)/sd)
    /// hoặc φ((ln x − mean)/sd)/(x·sd). x ≤ 0 hoặc sd ≤ 0 → #NUM!.
    private func lognormDist(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...4)
        let x = try nm(a[0]), mean = try nm(a[1]), sd = try nm(a[2]), cumulative = try bl(a[3])
        guard x > 0, sd > 0 else { throw fail(FormulaErrors.num) }
        let z = (log(x) - mean) / sd
        return .number(cumulative ? normalCDF(z) : normalPDF(z) / (x * sd))
    }

    /// M7 lát 67: LOGNORM.INV(p, mean, sd) = exp(mean + sd·Φ⁻¹(p)).
    /// p ∉ (0, 1) hoặc sd ≤ 0 → #NUM!.
    private func lognormInv(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let p = try nm(a[0]), mean = try nm(a[1]), sd = try nm(a[2])
        guard sd > 0 else { throw fail(FormulaErrors.num) }
        guard p > 0, p < 1 else { throw fail(FormulaErrors.num) }
        return .number(exp(mean + sd * normalInv(p)))
    }

    /// M7 lát 67: GAMMA.DIST(x, alpha, beta, cumulative) — CDF P(alpha, x/beta)
    /// hoặc mật độ gamma (shape alpha, scale beta). x < 0 hoặc alpha/beta ≤ 0 → #NUM!;
    /// pdf vô hạn (x = 0, alpha < 1) → #NUM! như Excel.
    private func gammaDist(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...4)
        let x = try nm(a[0]), alpha = try nm(a[1]), beta = try nm(a[2]), cumulative = try bl(a[3])
        guard alpha > 0, beta > 0 else { throw fail(FormulaErrors.num) }
        guard x >= 0 else { throw fail(FormulaErrors.num) }
        if cumulative { return .number(regularizedGammaP(a: alpha, x: x / beta)) }
        let pdf = gammaPDF(x: x, shape: alpha, scale: beta)
        guard pdf.isFinite else { throw fail(FormulaErrors.num) }
        return .number(pdf)
    }

    /// M7 lát 67: GAMMA.INV(p, alpha, beta) — nghịch đảo P(alpha, x/beta);
    /// p ∉ [0, 1) hoặc alpha/beta ≤ 0 → #NUM!; p = 0 → 0.
    private func gammaInv(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let p = try nm(a[0]), alpha = try nm(a[1]), beta = try nm(a[2])
        guard alpha > 0, beta > 0 else { throw fail(FormulaErrors.num) }
        guard p >= 0, p < 1 else { throw fail(FormulaErrors.num) }
        if p == 0 { return .number(0) }
        return .number(invertNonnegativeCDF(p: p) { regularizedGammaP(a: alpha, x: $0 / beta) })
    }

    /// Mật độ beta trên [A, B]: z^(alpha−1)·(1−z)^(beta−1) / (B(alpha,beta)·(B−A)),
    /// z = (x−A)/(B−A). z = 0/1 với alpha/beta < 1 → +∞ (nơi gọi đổi thành #NUM!).
    private func betaPDF(x: Double, alpha: Double, beta: Double, lower: Double, upper: Double) -> Double {
        let z = (x - lower) / (upper - lower)
        let logB = logGamma(alpha) + logGamma(beta) - logGamma(alpha + beta)
        if z == 0 { return alpha == 1 ? exp(-logB) / (upper - lower) : (alpha > 1 ? 0 : .infinity) }
        if z == 1 { return beta == 1 ? exp(-logB) / (upper - lower) : (beta > 1 ? 0 : .infinity) }
        return exp((alpha - 1) * log(z) + (beta - 1) * log(1 - z) - logB) / (upper - lower)
    }

    /// M7 lát 67: BETA.DIST(x, alpha, beta, cumulative, [A], [B]) — A mặc định 0,
    /// B mặc định 1. x ngoài [A, B], alpha/beta ≤ 0 hoặc A ≥ B → #NUM!;
    /// pdf vô hạn (x = biên, alpha/beta < 1) → #NUM! như Excel.
    private func betaDist(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...6)
        let x = try nm(a[0]), alpha = try nm(a[1]), beta = try nm(a[2]), cumulative = try bl(a[3])
        let lower = a.count > 4 ? try nm(a[4]) : 0
        let upper = a.count > 5 ? try nm(a[5]) : 1
        guard alpha > 0, beta > 0 else { throw fail(FormulaErrors.num) }
        guard lower < upper else { throw fail(FormulaErrors.num) }
        guard x >= lower, x <= upper else { throw fail(FormulaErrors.num) }
        let z = (x - lower) / (upper - lower)
        if cumulative { return .number(regularizedIncompleteBeta(x: z, a: alpha, b: beta)) }
        let pdf = betaPDF(x: x, alpha: alpha, beta: beta, lower: lower, upper: upper)
        guard pdf.isFinite else { throw fail(FormulaErrors.num) }
        return .number(pdf)
    }

    /// M7 lát 67: BETA.INV(p, alpha, beta, [A], [B]) — nghịch đảo I_z(alpha,beta)
    /// bằng chia đôi trên [A, B]; p ∉ [0, 1], alpha/beta ≤ 0 hoặc A ≥ B → #NUM!;
    /// p = 0 → A, p = 1 → B.
    private func betaInv(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...5)
        let p = try nm(a[0]), alpha = try nm(a[1]), beta = try nm(a[2])
        let lower = a.count > 3 ? try nm(a[3]) : 0
        let upper = a.count > 4 ? try nm(a[4]) : 1
        guard alpha > 0, beta > 0 else { throw fail(FormulaErrors.num) }
        guard lower < upper else { throw fail(FormulaErrors.num) }
        guard p >= 0, p <= 1 else { throw fail(FormulaErrors.num) }
        if p == 0 { return .number(lower) }
        if p == 1 { return .number(upper) }
        var lo = lower, hi = upper
        for _ in 0..<200 {
            let mid = lo + (hi - lo) / 2
            let z = (mid - lower) / (upper - lower)
            if regularizedIncompleteBeta(x: z, a: alpha, b: beta) < p { lo = mid } else { hi = mid }
        }
        return .number(lo + (hi - lo) / 2)
    }

    /// M7 lát 67: WEIBULL.DIST(x, alpha, beta, cumulative) — 1 − exp(−(x/beta)^alpha)
    /// hoặc (alpha/beta)·(x/beta)^(alpha−1)·exp(−(x/beta)^alpha).
    /// x < 0 hoặc alpha/beta ≤ 0 → #NUM!; pdf vô hạn (x = 0, alpha < 1) → #NUM!.
    private func weibullDist(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...4)
        let x = try nm(a[0]), alpha = try nm(a[1]), beta = try nm(a[2]), cumulative = try bl(a[3])
        guard alpha > 0, beta > 0 else { throw fail(FormulaErrors.num) }
        guard x >= 0 else { throw fail(FormulaErrors.num) }
        let t = pow(x / beta, alpha)
        if cumulative { return .number(1 - exp(-t)) }
        let pdf = alpha / beta * pow(x / beta, alpha - 1) * exp(-t)
        guard pdf.isFinite else { throw fail(FormulaErrors.num) }
        return .number(pdf)
    }

    // MARK: Kiểm định giả thuyết / khoảng tin cậy (M7 lát 68, INBOX-MAC #17)
    //
    // Quy ước lỗi theo tài liệu Microsoft; LibreOffice khác ở các ca lỗi
    // miền (trả #VALUE! thay cho #NUM!, #DIV/0! thay cho #N/A, v.v.) — đã
    // ghi nhận qua probe-lat68, chờ Excel thật đối chiếu ở #11.
    // CHISQ.TEST với bảng 1 hàng/1 cột: Excel theo công thức
    // df = (r−1)(c−1) = 0 → #NUM!; LO làm goodness-of-fit (df = n−1).

    /// Phương sai mẫu (ddof = 1), hai lượt qua trung bình.
    private func sampleVariance(_ nums: [Double]) -> Double {
        let n = Double(nums.count)
        let mean = nums.reduce(0, +) / n
        return nums.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / (n - 1)
    }

    /// M7 lát 68: CONFIDENCE.NORM(alpha, sd, size) = NORM.S.INV(1−alpha/2)·sd/√size.
    /// CONFIDENCE (không hậu tố) là bí danh cũ. alpha ∉ (0, 1), sd ≤ 0,
    /// size cắt về nguyên rồi < 1 → #NUM! (tài liệu Microsoft).
    private func confidenceNorm(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let alpha = try nm(a[0]), sd = try nm(a[1])
        guard let size = truncInt(try nm(a[2])) else { throw fail(FormulaErrors.num) }
        guard alpha > 0, alpha < 1, sd > 0, size >= 1 else { throw fail(FormulaErrors.num) }
        return .number(normalInv(1 - alpha / 2) * sd / Double(size).squareRoot())
    }

    /// M7 lát 68: CONFIDENCE.T(alpha, sd, size) = T.INV.2T(alpha, size−1)·sd/√size.
    /// size < 2 → df < 1 → #NUM!; cùng quy ước lỗi miền như CONFIDENCE.NORM.
    private func confidenceT(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let alpha = try nm(a[0]), sd = try nm(a[1])
        guard let size = truncInt(try nm(a[2])) else { throw fail(FormulaErrors.num) }
        guard alpha > 0, alpha < 1, sd > 0, size >= 2 else { throw fail(FormulaErrors.num) }
        return .number(tInv2TValue(p: alpha, df: size - 1) * sd / Double(size).squareRoot())
    }

    /// M7 lát 68: Z.TEST(array, x, [sigma]) — p một phía 1 − Φ(z),
    /// z = (mean − x)/(sigma/√n). sigma bỏ qua → STDEV.S của mảng;
    /// mảng rỗng → #N/A; sigma ≤ 0 → #NUM!; n < 2 mà không cho sigma
    /// (hoặc mảng hằng số) → #DIV/0!.
    private func zTest(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...3)
        let nums = try orderStatsNumbers([a[0]])
        let x = try nm(a[1])
        guard !nums.isEmpty else { throw fail(FormulaErrors.na) }
        let n = Double(nums.count)
        let mean = nums.reduce(0, +) / n
        let sigma: Double
        if a.count == 3 {
            sigma = try nm(a[2])
            guard sigma > 0 else { throw fail(FormulaErrors.num) }
        } else {
            guard nums.count >= 2 else { throw fail(FormulaErrors.div0) }
            sigma = sampleVariance(nums).squareRoot()
            guard sigma != 0 else { throw fail(FormulaErrors.div0) }
        }
        let z = (mean - x) / (sigma / n.squareRoot())
        return .number(1 - normalCDF(z))
    }

    /// M7 lát 68: F.TEST(array1, array2) — p hai phía của kiểm định F:
    /// F = var1/var2 (var mẫu); nếu F < 1 thì đảo F và hoán df rồi lấy
    /// 2·F.DIST.RT(F, df1, df2). Mỗi mảng < 2 điểm hoặc var = 0 → #DIV/0!.
    private func fTest(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let xs = try orderStatsNumbers([a[0]])
        let ys = try orderStatsNumbers([a[1]])
        guard xs.count >= 2, ys.count >= 2 else { throw fail(FormulaErrors.div0) }
        let v1 = sampleVariance(xs), v2 = sampleVariance(ys)
        guard v1 > 0, v2 > 0 else { throw fail(FormulaErrors.div0) }
        var f = v1 / v2, d1 = xs.count - 1, d2 = ys.count - 1
        if f < 1 { f = 1 / f; swap(&d1, &d2) }
        return .number(min(1, 2 * (1 - fCDF(x: f, d1: d1, d2: d2))))
    }

    /// M7 lát 68: T.TEST(array1, array2, tails, type) — tails 1/2, type 1
    /// (cặp), 2 (hai mẫu, phương sai bằng), 3 (Welch, df thực). tails/type
    /// ngoài miền → #NUM!; cặp khác cỡ → #N/A; mẫu < 2 điểm, sd cặp = 0,
    /// hoặc mẫu số phương sai = 0 → #DIV/0!. p một phía = T.DIST.RT(|t|),
    /// hai phía = T.DIST.2T(|t|).
    private func tTest(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...4)
        guard let tails = truncInt(try nm(a[2])), tails == 1 || tails == 2 else {
            throw fail(FormulaErrors.num)
        }
        guard let type = truncInt(try nm(a[3])), type >= 1, type <= 3 else {
            throw fail(FormulaErrors.num)
        }
        let t: Double, df: Double
        if type == 1 {
            let (ys, xs) = try pairedNumbers(a[0], a[1])
            guard ys.count >= 2 else { throw fail(FormulaErrors.div0) }
            let diffs = zip(ys, xs).map { $0 - $1 }
            let n = Double(diffs.count)
            let mean = diffs.reduce(0, +) / n
            let sd = sampleVariance(diffs).squareRoot()
            guard sd != 0 else { throw fail(FormulaErrors.div0) }
            t = mean / (sd / n.squareRoot())
            df = n - 1
        } else {
            let xs = try orderStatsNumbers([a[0]])
            let ys = try orderStatsNumbers([a[1]])
            guard xs.count >= 2, ys.count >= 2 else { throw fail(FormulaErrors.div0) }
            let n1 = Double(xs.count), n2 = Double(ys.count)
            let m1 = xs.reduce(0, +) / n1, m2 = ys.reduce(0, +) / n2
            let v1 = sampleVariance(xs), v2 = sampleVariance(ys)
            if type == 2 {
                let sp2 = ((n1 - 1) * v1 + (n2 - 1) * v2) / (n1 + n2 - 2)
                guard sp2 != 0 else { throw fail(FormulaErrors.div0) }
                t = (m1 - m2) / (sp2 * (1 / n1 + 1 / n2)).squareRoot()
                df = n1 + n2 - 2
            } else {
                let se2 = v1 / n1 + v2 / n2
                guard se2 != 0 else { throw fail(FormulaErrors.div0) }
                t = (m1 - m2) / se2.squareRoot()
                let num = se2 * se2
                let den = (v1 / n1) * (v1 / n1) / (n1 - 1) + (v2 / n2) * (v2 / n2) / (n2 - 1)
                df = num / den
            }
        }
        let p = tails == 1 ? tDistRTd(x: abs(t), df: df) : tDist2Td(x: abs(t), df: df)
        return .number(p)
    }

    /// M7 lát 68: CHISQ.TEST(actual, expected) — χ² = Σ(A−E)²/E,
    /// df = (r−1)(c−1), p = CHISQ.DIST.RT(χ², df). Khác cỡ → #N/A;
    /// E = 0 → #DIV/0!; E < 0 → #NUM!; df < 1 → #NUM!. Ô không phải số
    /// trong vùng bị bỏ qua như CORREL (cặp).
    private func chisqTest(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        var actual = try grid(a[0]), expected = try grid(a[1])
        // M7 lat 429: cung so o logic nhung khac so hang do cat canh
        // sheet (CHISQ.TEST toan cot 2 cot voi E = AX:AY-AX:AY nang
        // du 1048576 hang) thi dem hang trong cho phia ngan nhu
        // pairedNumbers; khac so o logic van #N/A.
        if actual.nRows != expected.nRows, actual.nCols == expected.nCols,
           actual.logicalFlatCount == expected.logicalFlatCount {
            let blankRow = [CellValue](repeating: .empty, count: actual.nCols)
            if actual.nRows < expected.nRows {
                actual.rows += [[CellValue]](repeating: blankRow, count: expected.nRows - actual.nRows)
            } else {
                expected.rows += [[CellValue]](repeating: blankRow, count: actual.nRows - expected.nRows)
            }
        }
        guard actual.nRows == expected.nRows, actual.nCols == expected.nCols else {
            throw fail(FormulaErrors.na)
        }
        var chi2 = 0.0
        for r in 0..<actual.nRows {
            for c in 0..<actual.nCols {
                let av = actual.rows[r][c], ev = expected.rows[r][c]
                if case .error(let e) = av { throw fail(e) }
                if case .error(let e) = ev { throw fail(e) }
                guard case .number(let obs) = av, case .number(let exp) = ev else { continue }
                guard exp > 0 else {
                    throw fail(exp == 0 ? FormulaErrors.div0 : FormulaErrors.num)
                }
                chi2 += (obs - exp) * (obs - exp) / exp
            }
        }
        let df = (actual.nRows - 1) * (actual.nCols - 1)
        guard df >= 1 else { throw fail(FormulaErrors.num) }
        return .number(regularizedGammaQ(a: Double(df) / 2, x: chi2 / 2))
    }

    /// M7 lát 68: PHI(x) — mật độ chuẩn tắc φ(x).
    private func phiFn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        return .number(normalPDF(try nm(a[0])))
    }

    /// M7 lát 68: GAUSS(z) — Φ(z) − 0.5.
    private func gaussFn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        return .number(normalCDF(try nm(a[0])) - 0.5)
    }

    /// Nội suy tuyến tính trên dãy đã sắp: rank = k * (n - 1), k ∈ [0, 1].
    private func percentileValue(_ nums: [Double], _ k: Double) -> Double {
        let rank = k * Double(nums.count - 1)
        let lo = Int(rank.rounded(.down))
        let frac = rank - Double(lo)
        guard lo + 1 < nums.count else { return nums[lo] }
        return nums[lo] * (1 - frac) + nums[lo + 1] * frac
    }

    /// M7: PERCENTILE.INC — phân vị nội suy tuyến tính (k ∈ [0, 1]).
    /// Dữ liệu rỗng hoặc k ngoài [0, 1] → #NUM!; PERCENTILE (không hậu tố) là bí danh cũ, cùng nghĩa.
    private func percentileInc(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let nums = try orderStatsNumbers([a[0]]).sorted()
        let k = try nm(a[1])
        guard !nums.isEmpty, k >= 0, k <= 1 else { throw fail(FormulaErrors.num) }
        return .number(percentileValue(nums, k))
    }

    /// M7: QUARTILE.INC — tứ phân vị qua PERCENTILE.INC với k = quart / 4.
    /// quart cắt về nguyên, ngoài 0...4 → #NUM!; QUARTILE (không hậu tố) là bí danh cũ, cùng nghĩa.
    private func quartileInc(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let nums = try orderStatsNumbers([a[0]]).sorted()
        let quart = try nm(a[1]).rounded(.towardZero)
        guard !nums.isEmpty, quart >= 0, quart <= 4 else { throw fail(FormulaErrors.num) }
        return .number(percentileValue(nums, quart / 4))
    }

    /// Nội suy loại trừ trên dãy đã sắp: rank = k * (n + 1), k ∈ (0, 1) — khác
    /// .INC ở chỗ rank tính trên n + 1 nên hai đầu 0% và 100% không tính được.
    /// rank < 1 hoặc rank > n → #NUM! (Excel).
    private func percentileExcValue(_ nums: [Double], _ k: Double) throws -> Double {
        let rank = k * Double(nums.count + 1)
        guard rank >= 1, rank <= Double(nums.count) else { throw fail(FormulaErrors.num) }
        let lo = Int(rank.rounded(.down))
        let frac = rank - Double(lo)
        guard lo < nums.count else { return nums[lo - 1] }
        if frac == 0 { return nums[lo - 1] }
        return nums[lo - 1] * (1 - frac) + nums[lo] * frac
    }

    /// M7: PERCENTILE.EXC — phân vị loại trừ (k ∈ (0, 1), hai đầu bị loại).
    /// Dữ liệu rỗng, k ngoài (0, 1), hoặc rank rơi ngoài dãy → #NUM!.
    private func percentileExc(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let nums = try orderStatsNumbers([a[0]]).sorted()
        let k = try nm(a[1])
        guard !nums.isEmpty, k > 0, k < 1 else { throw fail(FormulaErrors.num) }
        return .number(try percentileExcValue(nums, k))
    }

    /// M7: QUARTILE.EXC — tứ phân vị qua PERCENTILE.EXC với k = quart / 4.
    /// quart cắt về nguyên, ngoài 0...4 → #NUM!; quart 0 và 4 → #NUM! vì
    /// k = 0 và k = 1 bị loại khỏi phương pháp loại trừ (Excel).
    private func quartileExc(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let nums = try orderStatsNumbers([a[0]]).sorted()
        let quart = try nm(a[1]).rounded(.towardZero)
        guard !nums.isEmpty, quart >= 0, quart <= 4 else { throw fail(FormulaErrors.num) }
        return .number(try percentileExcValue(nums, quart / 4))
    }

    // MARK: SUBTOTAL / AGGREGATE (M7 lát 72, INBOX-MAC #17)

    /// Mã hàm 1–11 của SUBTOTAL (AGGREGATE dùng thêm 12–19).
    private static let subtotalFnNames = ["AVERAGE", "COUNT", "COUNTA", "MAX", "MIN",
                                          "PRODUCT", "STDEV.S", "STDEV.P", "SUM", "VAR.S", "VAR.P"]
    private static let aggregateFnNames = subtotalFnNames + ["MEDIAN", "MODE.SNGL", "LARGE",
                                                             "SMALL", "PERCENTILE.INC", "QUARTILE.INC",
                                                             "PERCENTILE.EXC", "QUARTILE.EXC"]

    /// Ô có chứa công thức SUBTOTAL/AGGREGATE lồng nhau không (để bỏ qua, tránh đếm trùng).
    private func isNestedAggregateCall(sheet: String, ref: CellReference) -> Bool {
        guard let ex = context.formulaExpr(sheet: sheet, ref: ref) else { return false }
        if case .call(let n, _) = ex {
            let u = n.uppercased()
            return u == "SUBTOTAL" || u == "AGGREGATE"
        }
        return false
    }

    /// Thu thập giá trị cho SUBTOTAL/AGGREGATE từ các đối số.
    /// - Đối số vùng/ô đơn: đọc từng ô để biết hàng ẩn + công thức lồng nhau (flatten
    ///   thường làm mất thông tin hàng). Chữ/logic trong vùng bị bỏ qua (trừ COUNTA
    ///   vẫn đếm — xử lý ở `groupAggregate`); ô trống bỏ qua.
    /// Mảng `.array` của biểu thức này có phải tham chiếu (cửa sổ tràn
    /// một sheet/3D, vùng thường qua nhánh/tên/LET/LAMBDA, giao nhau)
    /// hay giá trị mảng thuần (hằng mảng, kết quả hàm mảng)? Tham
    /// chiếu → ngữ nghĩa vùng trong họ tổng hợp (chữ/logic bỏ qua);
    /// giá trị thuần → trực tiếp (ép kiểu như SUM). Cùng tập kiểm tra
    /// với `grid(requireRange:)` (lát 236/334) cộng `plainRangeRef`
    /// (lát 309) và `spillAnchor` (lát 185).
    private func isReferenceArray(_ e: FormulaExpr) -> Bool {
        spillAnchor(of: e) != nil || spillWindow(of: e) != nil
            || threeDSpillWindows(of: e) != nil || threeDSpillWindowList(of: e) != nil
            || plainRangeRef(of: e) != nil || multiAreaDescriptor(of: e) != nil
    }

    /// - Đối số trực tiếp (số, chữ, logic, hằng mảng): giữ cờ direct để ép kiểu như SUM.
    /// - `ignoreErrors`: bỏ lỗi trong vùng (và cả lỗi trực tiếp, theo LO) thay vì lan truyền.
    private func collectAggregateValues(_ args: [FormulaExpr], ignoreHiddenRows: Bool,
                                        ignoreErrors: Bool, ignoreNested: Bool) throws -> [(CellValue, Bool)] {
        var out: [(CellValue, Bool)] = []
        for e in args {
            switch e {
            case .cell(let sh, let r):
                guard let s = context.resolveSheet(sh) else { throw fail(FormulaErrors.ref) }
                try appendRefCell(sheet: s, ref: r, ignoreHiddenRows: ignoreHiddenRows,
                                  ignoreErrors: ignoreErrors, ignoreNested: ignoreNested, into: &out)
            case .range(let sh, let r):
                guard let s = context.resolveSheet(sh) else { throw fail(FormulaErrors.ref) }
                try appendRefRange(sheet: s, range: r, ignoreHiddenRows: ignoreHiddenRows,
                                   ignoreErrors: ignoreErrors, ignoreNested: ignoreNested, into: &out)
            case .name(let n):
                if let (sh, r) = context.definedNameTarget(n) {
                    try appendRefRange(sheet: sh, range: r, ignoreHiddenRows: ignoreHiddenRows,
                                       ignoreErrors: ignoreErrors, ignoreNested: ignoreNested, into: &out)
                } else if let t = context.table(named: n) {
                    // M7 lát 103: tên bảng trần = toàn bảng [#All].
                    guard let s = context.resolveSheet(t.sheet) else { throw fail(FormulaErrors.ref) }
                    try appendRefRange(sheet: s, range: t.ref, ignoreHiddenRows: ignoreHiddenRows,
                                       ignoreErrors: ignoreErrors, ignoreNested: ignoreNested, into: &out)
                } else {
                    // Tên hằng/công thức: tính như giá trị trực tiếp.
                    // M7 lát 287: tên là công thức trả cửa sổ tràn (vd.
                    // LamRow(S1!X5#)) — scalar() rút gọn về ô góc trên-trái
                    // nên SUBTOTAL(9,WinS) chỉ còn 3; nay trải như mảng/vùng.
                    switch eval(e) {
                    case .scalar(let v):
                        try appendDirect(v, ignoreErrors: ignoreErrors, into: &out)
                    case .array(let rows):
                        // M7 lát 373: tên giữ cửa sổ tràn/vùng là tham
                        // chiếu — trải như vùng (chữ/logic bỏ qua), không
                        // như trực tiếp (xem isReferenceArray).
                        if isReferenceArray(e) {
                            appendAreaValues(rows, ignoreErrors: ignoreErrors, into: &out)
                        } else {
                            for v in rows.flatMap({ $0 }) {
                                try appendDirect(v, ignoreErrors: ignoreErrors, into: &out)
                            }
                        }
                    case .areas(let rows, _):
                        // M7 lát 334: lưới đa vùng là tham chiếu — trải như
                        // vùng (xem appendAreaValues), không như trực tiếp.
                        // M7 lát 385: có mô tả vùng thuần thì đọc từng
                        // vùng để bỏ hàm lồng/hàng ẩn (appendDescriptorAreas).
                        if !(try appendDescriptorAreas(e, ignoreHiddenRows: ignoreHiddenRows,
                                                       ignoreErrors: ignoreErrors, ignoreNested: ignoreNested,
                                                       into: &out)) {
                            appendAreaValues(rows, ignoreErrors: ignoreErrors, into: &out)
                        }
                    case .ref(let sh, let r):
                        try appendRefRange(sheet: sh, range: r, ignoreHiddenRows: ignoreHiddenRows,
                                           ignoreErrors: ignoreErrors, ignoreNested: ignoreNested, into: &out)
                    case .lambda, .omitted:
                        throw fail(FormulaErrors.value)
                    }
                }
            case .union(let parts):
                // M7 lát 84: hợp nhất trải thành từng vùng (chữ/logic trong vùng
                // bị bỏ qua như vùng thường; hàng ẩn vẫn được tôn trọng từng vùng).
                // M7 lát 275: thành viên là lời gọi trả giá trị → lỗi của nó
                // (#NAME? cho vô hướng, #VALUE! cho mảng giá trị).
                for p in parts {
                    if let err = unionCallPartError(p) { throw fail(err) }
                    out += try collectAggregateValues([p], ignoreHiddenRows: ignoreHiddenRows,
                                                      ignoreErrors: ignoreErrors, ignoreNested: ignoreNested)
                }
            default:
                switch eval(e) {
                case .scalar(let v):
                    try appendDirect(v, ignoreErrors: ignoreErrors, into: &out)
                case .array(let rows):
                    // M7 lát 373: mảng từ cửa sổ tràn/vùng (A1#, tràn 3D,
                    // OFFSET/INDEX/TRIMRANGE trên tràn, nhánh chọn tràn)
                    // là tham chiếu theo Excel — chữ/logic trong đó bị
                    // bỏ qua như vùng, không ép kiểu như hằng mảng trực
                    // tiếp (trước đây AGGREGATE(9,6, tràn chứa "t") trả
                    // #VALUE! thay vì bỏ qua chữ như Excel).
                    if isReferenceArray(e) {
                        appendAreaValues(rows, ignoreErrors: ignoreErrors, into: &out)
                    } else {
                        for v in rows.flatMap({ $0 }) {
                            try appendDirect(v, ignoreErrors: ignoreErrors, into: &out)
                        }
                    }
                case .areas(let rows, _):
                    // M7 lát 334: lưới đa vùng là tham chiếu — trải như
                    // vùng (xem appendAreaValues), không như trực tiếp.
                    // M7 lát 385: có mô tả vùng thuần thì đọc từng vùng
                    // để bỏ hàm lồng/hàng ẩn (appendDescriptorAreas).
                    if !(try appendDescriptorAreas(e, ignoreHiddenRows: ignoreHiddenRows,
                                                   ignoreErrors: ignoreErrors, ignoreNested: ignoreNested,
                                                   into: &out)) {
                        appendAreaValues(rows, ignoreErrors: ignoreErrors, into: &out)
                    }
                case .ref(let sh, let r):
                    try appendRefRange(sheet: sh, range: r, ignoreHiddenRows: ignoreHiddenRows,
                                       ignoreErrors: ignoreErrors, ignoreNested: ignoreNested, into: &out)
                case .lambda, .omitted:
                    throw fail(FormulaErrors.value)
                }
            }
        }
        return out
    }

    /// Một giá trị trực tiếp (không qua vùng): lỗi bị bỏ khi đang bỏ lỗi, còn không thì giữ để lan truyền.
    private func appendDirect(_ v: CellValue, ignoreErrors: Bool, into out: inout [(CellValue, Bool)]) throws {
        if case .error = v, ignoreErrors { return }
        if case .empty = v { return }
        out.append((v, true))
    }

    /// M7 lát 385: lưới đa vùng (`.areas`) có mô tả vùng thuần (đơn/3D/
    /// hợp nhất, kể cả qua tên/LET/INDIRECT) thì đọc từng vùng qua
    /// `appendRefRange` để tôn trọng hàng ẩn + bỏ SUBTOTAL/AGGREGATE
    /// lồng nhau như hợp nhất viết thẳng — lưới xếp chồng đã mất thông
    /// tin ô nên `appendAreaValues` không bỏ được hàm lồng qua
    /// tên/LET/INDIRECT. Mô tả chứa cửa sổ tràn 3D hoặc không có mô tả
    /// → false, giữ đường lưới cũ (ô tràn không chứa công thức lồng).
    private func appendDescriptorAreas(_ e: FormulaExpr, ignoreHiddenRows: Bool,
                                       ignoreErrors: Bool, ignoreNested: Bool,
                                       into out: inout [(CellValue, Bool)]) throws -> Bool {
        guard let desc = multiAreaDescriptor(of: e) else { return false }
        var areas: [(String, CellRange)] = []
        func collect(_ d: ReferenceDescriptor) -> Bool {
            switch d {
            case .single(let sh, let r):
                areas.append((sh, r)); return true
            case .multi(let sheets, let r):
                for s in sheets { areas.append((s, r)) }
                return true
            case .union(let ds):
                return ds.allSatisfy { collect($0) }
            case .spill3D:
                return false
            }
        }
        guard collect(desc) else { return false }
        for (sh, r) in areas {
            try appendRefRange(sheet: sh, range: r, ignoreHiddenRows: ignoreHiddenRows,
                               ignoreErrors: ignoreErrors, ignoreNested: ignoreNested, into: &out)
        }
        return true
    }

    /// Các giá trị của một lưới đa vùng (`.areas`: tham chiếu 3D, giao nhau
    /// bằng khoảng trắng, hợp nhất qua eval) — ngữ nghĩa VÙNG như Excel:
    /// chữ/logic bị bỏ qua (trừ COUNTA vẫn đếm), KHÁC mảng/hằng (direct).
    /// M7 lát 334: trước đây trải như trực tiếp nên SUBTOTAL(2, giao)
    /// đếm TRUE thành 1 và AGGREGATE(9,6, giao) vấp #VALUE! ở chuỗi "t".
    private func appendAreaValues(_ rows: [[CellValue]], ignoreErrors: Bool, into out: inout [(CellValue, Bool)]) {
        for v in rows.flatMap({ $0 }) {
            if case .empty = v { continue }
            if case .error = v, ignoreErrors { continue }
            out.append((v, false))
        }
    }

    private func appendRefCell(sheet: String, ref: CellReference, ignoreHiddenRows: Bool,
                               ignoreErrors: Bool, ignoreNested: Bool,
                               into out: inout [(CellValue, Bool)]) throws {
        if ignoreHiddenRows, context.isRowHidden(sheet: sheet, row: ref.row) { return }
        if ignoreNested, isNestedAggregateCall(sheet: sheet, ref: ref) { return }
        // M7 lát 125: ô kề của vùng tràn đọc giá trị tràn thay vì rỗng.
        let v = valueAt(sheet: sheet, ref: ref)
        if case .empty = v { return }
        if case .error = v, ignoreErrors { return }
        out.append((v, false))
    }

    private func appendRefRange(sheet: String, range: CellRange, ignoreHiddenRows: Bool,
                                ignoreErrors: Bool, ignoreNested: Bool,
                                into out: inout [(CellValue, Bool)]) throws {
        let nRows = range.end.row - range.start.row + 1
        let nCols = range.end.column - range.start.column + 1
        guard nRows > 0, nCols > 0, nRows * nCols <= maxGridCells else { throw fail(FormulaErrors.value) }
        // M7 lát 125: vùng thường bao neo tràn đọc cả giá trị tràn.
        let overlay = spillOverlay(sheet: sheet, range: range)
        for row in range.start.row...range.end.row {
            if ignoreHiddenRows, context.isRowHidden(sheet: sheet, row: row) { continue }
            for col in range.start.column...range.end.column {
                let ref = CellReference(column: col, row: row)
                if ignoreNested, isNestedAggregateCall(sheet: sheet, ref: ref) { continue }
                let v = overlay[ref] ?? context.cellValue(sheet: sheet, ref: ref)
                if case .empty = v { continue }
                if case .error = v, ignoreErrors { continue }
                out.append((v, false))
            }
        }
    }

    /// Trích số cho mã 14–19 của AGGREGATE: chữ/logic trong vùng bỏ qua, trực tiếp
    /// ép số; lỗi còn lại (sau khi bỏ lỗi theo options) lan truyền.
    private func aggregateKNumbers(_ vals: [(CellValue, Bool)]) throws -> [Double] {
        var nums: [Double] = []
        for (v, direct) in vals {
            switch v {
            case .error(let e): throw fail(e)
            case .number(let d): nums.append(d)
            case .bool, .string:
                if direct {
                    guard let n = number(v) else { throw fail(FormulaErrors.value) }
                    nums.append(n)
                }
            case .empty: break
            }
        }
        return nums
    }

    /// M7: SUBTOTAL — tổng hợp có chọn lọc. Mã 1–11 tính cả hàng ẩn tay, mã
    /// 101–111 bỏ hàng ẩn tay (hàng ẩn do lọc chưa phân biệt được — engine chưa
    /// đánh giá bộ lọc — nên tạm tính như hàng hiện). Hàm lồng nhau trong vùng
    /// hoặc làm đối số riêng đều bị bỏ qua (theo tài liệu Excel; LO chỉ bỏ khi
    /// nằm trong vùng — khác biệt đã biết, probe-lat72). Mã khác → #VALUE!.
    private func subtotal(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...255)
        let code = try Int(nm(a[0]).rounded(.towardZero))
        let ignoreHidden = code >= 101
        let base = ignoreHidden ? code - 100 : code
        guard (1...11).contains(base) else { throw fail(FormulaErrors.value) }
        let vals = try collectAggregateValues(Array(a[1...]), ignoreHiddenRows: ignoreHidden,
                                              ignoreErrors: false, ignoreNested: true)
        return Self.groupAggregate(Self.subtotalFnNames[base - 1], vals)
    }

    /// M7: AGGREGATE — tổng hợp có chọn lọc với options. Mã 1–19; mã 14–19 cần
    /// thêm đối số k (đối số cuối). Options: 0–3 bỏ hàm lồng nhau (cộng thêm:
    /// 1 bỏ hàng ẩn, 2 bỏ lỗi, 3 bỏ cả hai); 4–7 không bỏ hàm lồng (5 bỏ hàng
    /// ẩn, 6 bỏ lỗi, 7 bỏ cả hai). Mã/options ngoài miền, thiếu k → #VALUE!.
    private func aggregateFn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...255)
        let code = try Int(nm(a[0]).rounded(.towardZero))
        let options = try Int(nm(a[1]).rounded(.towardZero))
        guard (1...19).contains(code), (0...7).contains(options) else { throw fail(FormulaErrors.value) }
        let ignoreNested = options <= 3
        let ignoreHidden = options == 1 || options == 3 || options == 5 || options == 7
        let ignoreErrors = options == 2 || options == 3 || options == 6 || options == 7
        var refArgs = Array(a[2...])
        var k: Double? = nil
        if code >= 14 {
            guard refArgs.count >= 2 else { throw fail(FormulaErrors.value) }
            let kv = try scalar(eval(refArgs.removeLast()))
            if case .error(let e) = kv { throw fail(e) }
            guard let n = number(kv) else { throw fail(FormulaErrors.value) }
            k = n
        }
        let vals = try collectAggregateValues(refArgs, ignoreHiddenRows: ignoreHidden,
                                              ignoreErrors: ignoreErrors, ignoreNested: ignoreNested)
        if code <= 13 {
            return Self.groupAggregate(Self.aggregateFnNames[code - 1], vals)
        }
        let nums = try aggregateKNumbers(vals).sorted()
        guard let kk = k else { throw fail(FormulaErrors.value) }
        switch code {
        case 14: // LARGE
            let ki = kk.rounded(.towardZero)
            guard ki >= 1, ki <= Double(nums.count) else { throw fail(FormulaErrors.num) }
            return .number(nums[nums.count - Int(ki)])
        case 15: // SMALL
            let ki = kk.rounded(.towardZero)
            guard ki >= 1, ki <= Double(nums.count) else { throw fail(FormulaErrors.num) }
            return .number(nums[Int(ki) - 1])
        case 16: // PERCENTILE.INC
            guard !nums.isEmpty, kk >= 0, kk <= 1 else { throw fail(FormulaErrors.num) }
            return .number(percentileValue(nums, kk))
        case 17: // QUARTILE.INC
            let quart = kk.rounded(.towardZero)
            guard !nums.isEmpty, quart >= 0, quart <= 4 else { throw fail(FormulaErrors.num) }
            return .number(percentileValue(nums, quart / 4))
        case 18: // PERCENTILE.EXC
            guard !nums.isEmpty, kk > 0, kk < 1 else { throw fail(FormulaErrors.num) }
            return .number(try percentileExcValue(nums, kk))
        default: // 19 QUARTILE.EXC
            let quart = kk.rounded(.towardZero)
            guard !nums.isEmpty, quart >= 0, quart <= 4 else { throw fail(FormulaErrors.num) }
            return .number(try percentileExcValue(nums, quart / 4))
        }
    }

    /// M7: STDEV.S / STDEV.P — độ lệch chuẩn mẫu (mẫu số n − 1) / tổng thể
    /// (mẫu số n). STDEV là bí danh cũ của STDEV.S, STDEVP của STDEV.P.
    /// Mẫu cần n ≥ 2, tổng thể cần n ≥ 1; ít hơn → #DIV/0! (Excel).
    /// Tính hai lượt (trung bình rồi tổng bình phương độ lệch) để tránh
    /// mất chính xác khi các giá trị lớn và gần nhau.
    private func stdev(sample: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        let v = try varianceValue(sample: sample, a)
        return .number(v.squareRoot())
    }

    /// M7: VAR.S / VAR.P — phương sai mẫu / tổng thể. VAR là bí danh cũ
    /// của VAR.S, VARP của VAR.P. Cùng quy ước lỗi như STDEV.
    private func variance(sample: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        return .number(try varianceValue(sample: sample, a))
    }

    private func varianceValue(sample: Bool, _ a: [FormulaExpr]) throws -> Double {
        try need(a, 1...255)
        let nums = try orderStatsNumbers(a)
        let n = nums.count
        guard n >= (sample ? 2 : 1) else { throw fail(FormulaErrors.div0) }
        let mean = nums.reduce(0, +) / Double(n)
        let ss = nums.reduce(0) { $0 + ($1 - mean) * ($1 - mean) }
        return ss / Double(sample ? n - 1 : n)
    }

    // MARK: Thống kê "A" — gồm chữ/logic (M7 lát 74, INBOX-MAC #17)

    /// Số cho họ hàm "A": như orderStatsNumbers nhưng chữ/logic TRONG VÙNG
    /// cũng được tính — logic TRUE → 1 / FALSE → 0, chữ → 0 (kể cả chữ
    /// "5" trong ô). Đối số trực tiếp giữ quy ước cũ: chuỗi số ép thành
    /// số, chuỗi không ép được → #VALUE!; ô trống vẫn bị bỏ qua.
    private func aNumbers(_ a: [FormulaExpr]) throws -> [Double] {
        var nums: [Double] = []
        for (v, direct) in flatten(a) {
            switch v {
            case .error(let e): throw fail(e)
            case .number(let d): nums.append(d)
            case .bool(let b): nums.append(b ? 1 : 0)
            case .string:
                if direct {
                    guard let n = number(v) else { throw fail(FormulaErrors.value) }
                    nums.append(n)
                } else {
                    nums.append(0)
                }
            case .empty: break
            }
        }
        return nums
    }

    /// M7 lát 74: AVERAGEA — trung bình gồm chữ/logic; không có giá trị
    /// nào → #DIV/0! (Excel).
    private func averageA(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...255)
        let nums = try aNumbers(a)
        guard !nums.isEmpty else { throw fail(FormulaErrors.div0) }
        return .number(nums.reduce(0, +) / Double(nums.count))
    }

    /// M7 lát 74: MINA — nhỏ nhất gồm chữ/logic; không có giá trị → 0.
    private func minA(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...255)
        return .number(try aNumbers(a).min() ?? 0)
    }

    /// M7 lát 74: MAXA — lớn nhất gồm chữ/logic; không có giá trị → 0.
    private func maxA(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...255)
        return .number(try aNumbers(a).max() ?? 0)
    }

    /// M7 lát 74: STDEVA / STDEVPA — như STDEV.S / STDEV.P nhưng gồm
    /// chữ/logic; cùng ngưỡng n (mẫu n ≥ 2, tổng thể n ≥ 1).
    private func stdevA(sample: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        return .number(try varianceAValue(sample: sample, a).squareRoot())
    }

    /// M7 lát 74: VARA / VARPA — như VAR.S / VAR.P nhưng gồm chữ/logic.
    private func varA(sample: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        return .number(try varianceAValue(sample: sample, a))
    }

    private func varianceAValue(sample: Bool, _ a: [FormulaExpr]) throws -> Double {
        try need(a, 1...255)
        let nums = try aNumbers(a)
        let n = nums.count
        guard n >= (sample ? 2 : 1) else { throw fail(FormulaErrors.div0) }
        let mean = nums.reduce(0, +) / Double(n)
        let ss = nums.reduce(0) { $0 + ($1 - mean) * ($1 - mean) }
        return ss / Double(sample ? n - 1 : n)
    }

    /// M7: MODE.SNGL — giá trị xuất hiện nhiều nhất; MODE là bí danh cũ.
    /// Không có giá trị nào lặp lại (kể cả không có số nào) → #N/A (Excel).
    /// Hòa nhau → giá trị gặp đầu tiên theo thứ tự đối số. MODE.MULT
    /// (trả về mảng) chưa làm — thuộc phần array/dynamic array sau.
    private func mode(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...255)
        let nums = try orderStatsNumbers(a)
        var counts: [Double: Int] = [:]
        var firstSeen: [Double: Int] = [:]
        for (i, v) in nums.enumerated() {
            counts[v, default: 0] += 1
            if firstSeen[v] == nil { firstSeen[v] = i }
        }
        guard let best = counts.max(by: { x, y in
            if x.value != y.value { return x.value < y.value }
            return (firstSeen[x.key] ?? 0) > (firstSeen[y.key] ?? 0)
        }), best.value > 1 else { throw fail(FormulaErrors.na) }
        return .number(best.key)
    }

    /// M7: AVEDEV — trung bình độ lệch tuyệt đối khỏi trung bình.
    /// Không có số nào → #DIV/0! (như MEDIAN).
    private func avedev(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...255)
        let nums = try orderStatsNumbers(a)
        guard !nums.isEmpty else { throw fail(FormulaErrors.div0) }
        let mean = nums.reduce(0, +) / Double(nums.count)
        let s = nums.reduce(0) { $0 + abs($1 - mean) }
        return .number(s / Double(nums.count))
    }

    /// M7: DEVSQ — tổng bình phương độ lệch khỏi trung bình.
    /// Không có số nào → #DIV/0! (như MEDIAN).
    private func devsq(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...255)
        let nums = try orderStatsNumbers(a)
        guard !nums.isEmpty else { throw fail(FormulaErrors.div0) }
        let mean = nums.reduce(0, +) / Double(nums.count)
        let ss = nums.reduce(0) { $0 + ($1 - mean) * ($1 - mean) }
        return .number(ss)
    }

    /// M7: GEOMEAN — trung bình nhân; bất kỳ giá trị nào ≤ 0 hoặc
    /// không có số nào → #NUM! (Excel).
    private func geomean(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...255)
        let nums = try orderStatsNumbers(a)
        guard !nums.isEmpty, nums.allSatisfy({ $0 > 0 }) else { throw fail(FormulaErrors.num) }
        let logSum = nums.reduce(0) { $0 + log($1) }
        return .number(exp(logSum / Double(nums.count)))
    }

    /// M7: HARMEAN — trung bình điều hòa; bất kỳ giá trị nào ≤ 0 hoặc
    /// không có số nào → #NUM! (Excel).
    private func harmean(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...255)
        let nums = try orderStatsNumbers(a)
        guard !nums.isEmpty, nums.allSatisfy({ $0 > 0 }) else { throw fail(FormulaErrors.num) }
        let invSum = nums.reduce(0) { $0 + 1 / $1 }
        return .number(Double(nums.count) / invSum)
    }

    /// M7: TRIMMEAN — trung bình sau khi cắt đối xứng hai đầu.
    /// percent ∉ [0, 1] → #NUM!; số lượng cắt = percent × n, làm tròn
    /// xuống bội số chẵn gần nhất, chia đều hai đầu (Excel). Không có
    /// số nào, hoặc cắt hết → #DIV/0!.
    private func trimmean(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let nums = try orderStatsNumbers([a[0]]).sorted()
        let percent = try nm(a[1])
        guard percent >= 0, percent <= 1 else { throw fail(FormulaErrors.num) }
        guard !nums.isEmpty else { throw fail(FormulaErrors.div0) }
        let excluded = Int((percent * Double(nums.count)).rounded(.down)) / 2 * 2
        let eachEnd = excluded / 2
        let kept = Array(nums[eachEnd..<(nums.count - eachEnd)])
        guard !kept.isEmpty else { throw fail(FormulaErrors.div0) }
        return .number(kept.reduce(0, +) / Double(kept.count))
    }

    /// M7: SKEW — độ lệch mẫu: n / ((n − 1)(n − 2)) × Σ((x − mean) / s)³,
    /// s là độ lệch chuẩn mẫu. Cần n ≥ 3; s = 0 → #DIV/0! (Excel).
    /// SKEW.P — độ lệch tổng thể: (1/n) × Σ((x − mean) / σ)³, σ là độ
    /// lệch chuẩn tổng thể; σ = 0 (kể cả n = 1) → #DIV/0!.
    private func skew(population: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...255)
        let nums = try orderStatsNumbers(a)
        let n = nums.count
        guard !nums.isEmpty else { throw fail(FormulaErrors.div0) }
        let mean = nums.reduce(0, +) / Double(n)
        if population {
            let m2 = nums.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(n)
            guard m2 > 0 else { throw fail(FormulaErrors.div0) }
            let sigma = m2.squareRoot()
            let m3 = nums.reduce(0) { $0 + pow(($1 - mean) / sigma, 3) } / Double(n)
            return .number(m3)
        }
        guard n >= 3 else { throw fail(FormulaErrors.div0) }
        let s2 = nums.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(n - 1)
        guard s2 > 0 else { throw fail(FormulaErrors.div0) }
        let s = s2.squareRoot()
        let sum = nums.reduce(0) { $0 + pow(($1 - mean) / s, 3) }
        return .number(Double(n) / Double((n - 1) * (n - 2)) * sum)
    }

    /// M7: KURT — độ nhọn thừa mẫu (excess kurtosis):
    /// n(n + 1) / ((n − 1)(n − 2)(n − 3)) × Σ((x − mean) / s)⁴
    /// − 3(n − 1)² / ((n − 2)(n − 3)), s là độ lệch chuẩn mẫu.
    /// Cần n ≥ 4; s = 0 → #DIV/0! (Excel).
    private func kurt(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...255)
        let nums = try orderStatsNumbers(a)
        let n = nums.count
        guard n >= 4 else { throw fail(FormulaErrors.div0) }
        let mean = nums.reduce(0, +) / Double(n)
        let s2 = nums.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(n - 1)
        guard s2 > 0 else { throw fail(FormulaErrors.div0) }
        let s = s2.squareRoot()
        let m4 = nums.reduce(0) { $0 + pow(($1 - mean) / s, 4) }
        let nn = Double(n)
        let term1 = nn * (nn + 1) / Double((n - 1) * (n - 2) * (n - 3)) * m4
        let term2 = 3 * pow(nn - 1, 2) / Double((n - 2) * (n - 3))
        return .number(term1 - term2)
    }

    /// M7: PERCENTRANK.INC / PERCENTRANK.EXC — hạng phần trăm của x trong dãy.
    /// INC: hạng = vị trí (0-based, nội suy giữa hai giá trị kề) / (n − 1);
    /// EXC: hạng = (vị trí + 1) / (n + 1) nên kết quả không bao giờ chạm 0 hay 1.
    /// Giá trị trùng: khi x khớp đúng một giá trị, lấy hạng của lần xuất hiện
    /// đầu (số giá trị nhỏ hơn x) — golden Excel 2016: PERCENTRANK.INC(A1:A8,5)
    /// = 0.571 với A1:A8 = 2,4,4,4,5,5,7,9. Nhưng khi x nằm GIỮA hai giá trị,
    /// Excel nội suy theo vị trí neo ở lần xuất hiện CUỐI của giá trị dưới
    /// (không phải lần đầu): PERCENTRANK(A1:A8,6) = 0.785 (= 5.5/7, vị trí 5
    /// là lần cuối của 5, nội suy nửa đường tới 7) và
    /// PERCENTRANK.INC(A1:A8,4.5,4) = 0.5 (= 3.5/7, lần cuối của 4 là vị trí 3).
    /// Dùng lần đầu ở đây cho 0.642 và 0.2142 — sai theo golden, đã sửa 05/11.
    /// x ngoài [min, max], hoặc dãy rỗng, hoặc n = 1 → #N/A; significance < 1
    /// → #NUM!; significance mặc định 3 và kết quả bị CẮT (không làm tròn) về
    /// bấy nhiêu chữ số thập phân (Excel). PERCENTRANK (không hậu tố) là bí
    /// danh cũ, cùng nghĩa với .INC.
    private func percentRank(exclusive: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...3)
        let nums = try orderStatsNumbers([a[0]]).sorted()
        let x = try nm(a[1])
        let sig = a.count == 3 ? try nm(a[2]).rounded(.towardZero) : 3
        guard sig >= 1 else { throw fail(FormulaErrors.num) }
        let n = nums.count
        guard n > 1, let lo = nums.first, let hi = nums.last, x >= lo, x <= hi else {
            throw fail(FormulaErrors.na)
        }
        let rank: Double
        if nums.contains(x) {
            let less = Double(nums.filter { $0 < x }.count)
            rank = exclusive ? (less + 1) / Double(n + 1) : less / Double(n - 1)
        } else {
            let lower = nums.filter { $0 < x }.max()!
            let upper = nums.filter { $0 > x }.min()!
            // Nội suy Excel neo ở lần xuất hiện CUỐI của giá trị dưới và lần
            // ĐẦU của giá trị trên (xem chú thích hàm): với dãy có trùng,
            // vị trí = lastLowerIdx + frac * (firstUpperIdx - lastLowerIdx).
            // Dãy không trùng: khoảng bằng 1 nên trùng công thức cũ.
            let lastLowerIdx = Double(nums.filter { $0 <= lower }.count - 1)
            let firstUpperIdx = Double(nums.filter { $0 < upper }.count)
            let frac = (x - lower) / (upper - lower)
            let pos = lastLowerIdx + frac * (firstUpperIdx - lastLowerIdx)
            rank = exclusive ? (pos + 1) / Double(n + 1) : pos / Double(n - 1)
        }
        guard sig <= 15 else { return .number(rank) }
        // Excel CẮT (không làm tròn) theo significance — khóa bởi golden
        // (PERCENTRANK 2/3 = 0.666, 5.5/7 = 0.785); lát 287 đã thử đổi sang
        // làm tròn và golden lệch 2 case nên hoàn lại.
        // M7 lat 412: significance la so chu so CO NGHIA (Microsoft):
        // rank 1/11 = 0.0909... cat 3 chu so co nghia -> 0.0909, khong
        // phai 0.09 (cat 3 chu so thap phan). Voi rank >= 0.1 hai cach
        // trung nhau nen golden cu khong doi.
        if rank == 0 { return .number(0) }
        let exp10 = floor(log10(rank))
        let scale = pow(10.0, sig - 1 - exp10)
        return .number((rank * scale).rounded(.towardZero) / scale)
    }

    // MARK: Hồi quy tuyến tính

    /// Ghép cặp (y, x) theo vị trí cho SLOPE/INTERCEPT/RSQ/FORECAST.
    /// Hai phía khác số ô → #N/A (Excel); ô chữ/logic/rỗng trong vùng
    /// bị bỏ cùng với cặp của nó; đối số trực tiếp được ép sang số,
    /// ép không được → #VALUE!; lỗi lan truyền; không còn cặp nào → #N/A.
    private func pairedNumbers(_ yExpr: FormulaExpr, _ xExpr: FormulaExpr) throws -> ([Double], [Double]) {
        let yg = try grid(yExpr), xg = try grid(xExpr)
        var yv = yg.flat, xv = xg.flat
        // M7 lat 430: loi tham chieu cua phan hop nhat (giao rong
        // #NULL!) lan truoc kiem lech kich thuoc — COVARIANCE tren
        // hop nhat chua giao rong tra #NULL! nhu Excel thay #N/A
        // (tien le MDETERM lat 418); loi du lieu giu thu tu cu.
        if let e = unionPartReferenceError(yExpr) ?? unionPartReferenceError(xExpr) {
            throw fail(e)
        }
        // M7 lat 429: hai phia cung so o logic (vd. toan cot cat theo
        // vung dung 43 o va mang nang toan cot 1048576 o) thi dem o
        // trong cho phia ngan nhu Excel thay ca cot; khac so o logic
        // van #N/A (PROB toan cot voi {0.5,0.5}, SLOPE toan cot voi
        // SEQUENCE(10)).
        if yv.count != xv.count {
            // Dem o trong khi hai phia cung so o logic: phia ngan
            // hon chac chan bi cat (cat canh sheet lat 427/429
            // hoac cat hang trong duoi cua luoi xep chong lat 430)
            // va phan bi cat toan o trong nen dem duoi la dung vi
            // tri; khac so o logic van #N/A (khoa T.TEST lat 389:
            // hop nhat ghep SEQUENCE(5) khac so o logic).
            guard yg.logicalFlatCount == xg.logicalFlatCount else { throw fail(FormulaErrors.na) }
            if yv.count < xv.count { yv += [CellValue](repeating: .empty, count: xv.count - yv.count) }
            else { xv += [CellValue](repeating: .empty, count: yv.count - xv.count) }
        }
        // M7 lát 192: tham chiếu tràn (D1#) / tên LET giữ neo tràn LÀ một
        // tham chiếu vùng — ô chữ/logic/rỗng trong lưới tràn bị bỏ cùng
        // cặp như vùng thường (như regressionData lát 191); chỉ hằng
        // mảng/kết quả hàm mới ép trực tiếp (chữ → #VALUE!).
        // M7 lát 197: INDIRECT("D1#") cũng là tham chiếu tràn
        // (isSpillRefExpr, qua indirectSpillInner).
        // M7 lát 201: nhánh IF/IFS/SWITCH/CHOOSE chọn tràn và OFFSET
        // trên tràn cũng là tham chiếu vùng (isRegressionRefExpr).
        // M7 lát 201: nhánh IF/IFS/SWITCH/CHOOSE chọn tràn và OFFSET
        // trên tràn cũng là tham chiếu vùng (isRegressionRefExpr).
        let yIsRef = yg.sheet != nil || isRegressionRefExpr(yExpr)
        let xIsRef = xg.sheet != nil || isRegressionRefExpr(xExpr)
        func isNum(_ v: CellValue) -> Bool { if case .number = v { return true }; return false }
        var ys: [Double] = [], xs: [Double] = []
        for (yv1, xv1) in zip(yv, xv) {
            if case .error(let e) = yv1 { throw fail(e) }
            if case .error(let e) = xv1 { throw fail(e) }
            if case .number(let y) = yv1, case .number(let x) = xv1 {
                ys.append(y); xs.append(x); continue
            }
            // Một phía từ vùng mà không phải số → bỏ cả cặp.
            if (yIsRef && !isNum(yv1)) || (xIsRef && !isNum(xv1)) { continue }
            guard let y = number(yv1), let x = number(xv1) else { throw fail(FormulaErrors.value) }
            ys.append(y); xs.append(x)
        }
        return (ys, xs)
    }

    /// Hồi quy hai lượt (trung bình rồi tổng chéo) như STDEV, để tránh
    /// mất chính xác khi các giá trị lớn và gần nhau.
    private func regressionValues(_ ys: [Double], _ xs: [Double]) -> (slope: Double, intercept: Double, sxx: Double, sxy: Double, syy: Double) {
        let n = Double(ys.count)
        let mx = xs.reduce(0, +) / n, my = ys.reduce(0, +) / n
        var sxx = 0.0, sxy = 0.0, syy = 0.0
        for (y, x) in zip(ys, xs) {
            let dx = x - mx, dy = y - my
            sxx += dx * dx; sxy += dx * dy; syy += dy * dy
        }
        let slope = sxx == 0 ? 0 : sxy / sxx
        return (slope, my - slope * mx, sxx, sxy, syy)
    }

    /// M7: SLOPE — hệ số góc của đường hồi quy tuyến tính; INTERCEPT —
    /// tung độ gốc của đường đó. Không còn cặp nào → #N/A; phương sai
    /// của x bằng 0 (mọi x bằng nhau, kể cả chỉ 1 cặp) → #DIV/0! (Excel).
    private func slopeIntercept(slope: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let (ys, xs) = try pairedNumbers(a[0], a[1])
        guard !ys.isEmpty else { throw fail(FormulaErrors.na) }
        let r = regressionValues(ys, xs)
        guard r.sxx != 0 else { throw fail(FormulaErrors.div0) }
        return .number(slope ? r.slope : r.intercept)
    }

    /// M7: RSQ — bình phương hệ số tương quan Pearson (sxy² / (sxx·syy)).
    /// Không còn cặp nào → #N/A; phương sai x hoặc y bằng 0 → #DIV/0! (Excel).
    private func rsq(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let (ys, xs) = try pairedNumbers(a[0], a[1])
        guard !ys.isEmpty else { throw fail(FormulaErrors.na) }
        let r = regressionValues(ys, xs)
        guard r.sxx != 0, r.syy != 0 else { throw fail(FormulaErrors.div0) }
        return .number(r.sxy * r.sxy / (r.sxx * r.syy))
    }

    /// M7: FORECAST.LINEAR — giá trị dự báo tại x trên đường hồi quy
    /// (intercept + slope·x). FORECAST (không hậu tố) là bí danh cũ, cùng
    /// nghĩa. Thứ tự đối số: (x, known_y, known_x) — x đứng trước, khác
    /// SLOPE/INTERCEPT/RSQ. Cùng quy ước lỗi như SLOPE.
    private func forecast(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let x = try nm(a[0])
        let (ys, xs) = try pairedNumbers(a[1], a[2])
        guard !ys.isEmpty else { throw fail(FormulaErrors.na) }
        let r = regressionValues(ys, xs)
        guard r.sxx != 0 else { throw fail(FormulaErrors.div0) }
        return .number(r.intercept + r.slope * x)
    }

    // MARK: Dự báo ETS (M7 lát 82, INBOX-MAC #17)

    /// ETS AAA dạng không gian trạng thái (lỗi cộng, xu hướng cộng, mùa cộng):
    ///   y_t = l_{t-1} + b_{t-1} + s_{t-m} + e_t
    ///   l_t = l_{t-1} + b_{t-1} + α·e_t;  b_t = b_{t-1} + αβ·e_t;  s_t = s_{t-m} + γ·e_t
    /// Tối ưu cả tham số làm mịn (α, β, γ) lẫn trạng thái khởi tạo (l0, b0, s_0..s_{m-1})
    /// theo SSE của sai số một bước — như Excel/LibreOffice (khác với AAA khởi tạo
    /// heuristic ở lát 80: SSE 181,8 → ≈ 8,2 trên chuỗi quý mẫu). Vì hai bộ tối ưu
    /// khác nhau cho đáp số khác nhau ở chữ số thứ 3–4, các ca dự báo chỉ đối chiếu
    /// ở probe riêng, KHÔNG đưa vào cases.txt nghiêm ngặt (ngưỡng 1e-9).
    private struct ETSFit {
        var alpha: Double, beta: Double, gamma: Double
        var level: Double, trend: Double, season: [Double]
        var m: Int, n: Int, step: Double
        var sse: Double, errors: [Double], preds: [Double]
    }

    /// Trích cặp (giá trị, timeline) từ hai đối số vùng/đơn. Kích thước khác nhau
    /// → #N/A; ô chữ/logic → #VALUE!; ô trống ở values = điểm thiếu (hoàn thiện
    /// theo data_completion), ô trống ở timeline → #VALUE!; lỗi lan truyền.
    /// Cặp được sắp theo timeline tăng dần.
    private func etsPairs(_ vExpr: FormulaExpr, _ tExpr: FormulaExpr) throws -> [(t: Double, y: Double?)] {
        // M7 lat 384: values/timeline la 3D thuong -> #VALUE! (cong
        // plain3D; grid() xep chong ca 3D thuong truoc day).
        if isPlain3DBlocked(eval(vExpr), vExpr) || isPlain3DBlocked(eval(tExpr), tExpr) {
            throw fail(FormulaErrors.value)
        }
        let vg = try grid(vExpr), tg = try grid(tExpr)
        let vv = vg.flat, tv = tg.flat
        guard vv.count == tv.count else { throw fail(FormulaErrors.na) }
        var out: [(t: Double, y: Double?)] = []
        out.reserveCapacity(vv.count)
        for (v, t) in zip(vv, tv) {
            if case .error(let e) = v { throw fail(e) }
            if case .error(let e) = t { throw fail(e) }
            guard case .number(let tt) = t else { throw fail(FormulaErrors.value) }
            switch v {
            case .number(let y): out.append((tt, y))
            case .empty: out.append((tt, nil))
            default: throw fail(FormulaErrors.value)
            }
        }
        return out.sorted { $0.t < $1.t }
    }

    /// Gộp các điểm trùng timeline theo aggregation (0 trung bình, 1 tổng, 2 đếm,
    /// 3 đếm không trống, 4 lớn nhất, 5 trung vị, 6 nhỏ nhất), dựng lưới bước đều
    /// từ timeline đầu tới cuối, hoàn thiện điểm thiếu theo data_completion
    /// (0 → 0; 1 → nội suy tuyến tính). Thiếu > 30% lưới → #VALUE! (Excel).
    /// Trả (chuỗi đã chuẩn hoá, bước timeline).
    private func etsNormalize(_ pairs: [(t: Double, y: Double?)], dataCompletion: Int, aggregation: Int) throws -> ([Double], Double) {
        guard pairs.count >= 3 else { throw fail(FormulaErrors.value) }
        var grouped: [Double: [Double]] = [:]
        var order: [Double] = []
        for p in pairs {
            if grouped[p.t] == nil { order.append(p.t) }
            grouped[p.t, default: []].append(p.y ?? Double.nan)
        }
        let ts = order.sorted()
        var agg: [Double: Double] = [:]
        for t in ts {
            let vals = grouped[t]!.filter { !$0.isNaN }
            switch aggregation {
            case 0: agg[t] = vals.isEmpty ? Double.nan : vals.reduce(0, +) / Double(vals.count)
            case 1: agg[t] = vals.reduce(0, +)
            case 2: agg[t] = Double(vals.count)
            case 3: agg[t] = Double(grouped[t]!.count)
            case 4: agg[t] = vals.max() ?? Double.nan
            case 5:
                let s = vals.sorted()
                agg[t] = s.isEmpty ? Double.nan : (s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2)
            case 6: agg[t] = vals.min() ?? Double.nan
            default: throw fail(FormulaErrors.value)
            }
        }
        var diffs: [Double] = []
        for i in 1..<ts.count {
            let d = ts[i] - ts[i - 1]
            guard d > 0 else { continue }
            diffs.append(d)
        }
        guard let step = diffs.min(), step > 0, step.isFinite else { throw fail(FormulaErrors.value) }
        let first = ts.first!, last = ts.last!
        let nGrid = Int(((last - first) / step).rounded()) + 1
        guard nGrid >= 3, nGrid <= 100_000 else { throw fail(FormulaErrors.value) }
        var y = [Double](repeating: .nan, count: nGrid)
        for t in ts {
            let k = Int(((t - first) / step).rounded())
            guard k >= 0, k < nGrid, abs(first + Double(k) * step - t) <= step * 1e-9 else { throw fail(FormulaErrors.value) }
            if let v = agg[t], !v.isNaN { y[k] = v }
        }
        let missing = y.filter { $0.isNaN }.count
        guard Double(missing) / Double(nGrid) <= 0.30 else { throw fail(FormulaErrors.value) }
        if missing > 0 {
            if dataCompletion == 0 {
                for k in 0..<nGrid where y[k].isNaN { y[k] = 0 }
            } else {
                var k = 0
                while k < nGrid {
                    if !y[k].isNaN { k += 1; continue }
                    var j = k
                    while j < nGrid, y[j].isNaN { j += 1 }
                    if k == 0 {
                        for q in 0..<j { y[q] = y[j] }
                    } else if j >= nGrid {
                        // M7 lát 395: đoạn thiếu ở CUỐI chuỗi (giá trị trống
                        // tại điểm timeline cuối) — trước đây đọc y[nGrid]
                        // ngoài mảng; nay giữ giá trị biết cuối cùng (Excel
                        // nội suy điểm thiếu giữa hai điểm biết; điểm cuối
                        // thiếu chờ Windows xác nhận qua #11).
                        for q in k..<j { y[q] = y[k - 1] }
                    } else {
                        let lo = y[k - 1], hi = y[j]
                        for q in k..<j { y[q] = lo + (hi - lo) * Double(q - k + 1) / Double(j - k + 1) }
                    }
                    k = j
                }
            }
        }
        return (y, step)
    }

    /// SSE + trạng thái cuối của ETS AAA với một bộ tham số thô.
    /// sInit: vector mùa khởi tạo đủ m phần tử (Σ = 0). m == 1: gamma = 0, sInit = [0].
    private func etsRunRaw(_ alpha: Double, _ beta: Double, _ gamma: Double, _ l0: Double, _ b0: Double, _ sInit: [Double], _ y: [Double], _ m: Int) -> (sse: Double, level: Double, trend: Double, season: [Double], errors: [Double], preds: [Double]) {
        var level = l0, trend = b0
        var season = sInit
        var sse = 0.0, errors: [Double] = [], preds: [Double] = []
        errors.reserveCapacity(y.count); preds.reserveCapacity(y.count)
        for t in 0..<y.count {
            let s = season[t % m]
            let pred = level + trend + s
            let e = y[t] - pred
            errors.append(e); preds.append(pred); sse += e * e
            let lNew = alpha * (y[t] - s) + (1 - alpha) * (level + trend)
            let bNew = beta * (lNew - level) + (1 - beta) * trend
            if m > 1 { season[t % m] = gamma * (y[t] - level - trend) + (1 - gamma) * s }
            level = lNew; trend = bNew
        }
        return (sse, level, trend, season, errors, preds)
    }

    /// SSE + trạng thái cuối của ETS AAA với một bộ tham số. Tham số thô x:
    /// [uα, uβ, uγ, l0, b0, s_0..s_{m-2}] — α/β/γ qua sigmoid (giữ trong (0,1)),
    /// s_{m-1} = −Σ s_0..s_{m-2} (ràng buộc Σs = 0). m == 1: x = [uα, uβ, l0, b0].
    private func etsRun(_ x: [Double], _ y: [Double], _ m: Int) -> (sse: Double, level: Double, trend: Double, season: [Double], errors: [Double], preds: [Double]) {
        func sig(_ u: Double) -> Double { 1 / (1 + exp(-max(-30, min(30, u)))) }
        let alpha = sig(x[0]), beta = sig(x[1])
        let gamma = m > 1 ? sig(x[2]) : 0
        let l0 = x[m > 1 ? 3 : 2], b0 = x[m > 1 ? 4 : 3]
        var sInit: [Double] = []
        if m > 1 {
            sInit = (0..<(m - 1)).map { x[5 + $0] }
            sInit.append(-sInit.reduce(0, +))
        } else { sInit = [0] }
        return etsRunRaw(alpha, beta, gamma, l0, b0, sInit, y, m)
    }

    /// Tinh chỉnh toạ độ trên tham số thô p = [α, β, γ, l0, b0, s_0..s_{m-2}]
    /// (m == 1: [α, β, l0, b0]): thử ±bước từng thành phần, thu hẹp bước khi
    /// không cải thiện. Cần vì tối ưu trên không gian sigmoid bão hoà ở biên
    /// (α → 0, β/γ → 1 như optimum của LibreOffice) làm Nelder–Mead chững lại.
    private func etsPolish(_ p: inout [Double], _ y: [Double], _ m: Int) {
        func sseOf(_ q: [Double]) -> Double {
            let a = min(1, max(0, q[0])), b = min(1, max(0, q[1]))
            let g = m > 1 ? min(1, max(0, q[2])) : 0
            let l0 = q[m > 1 ? 3 : 2], b0 = q[m > 1 ? 4 : 3]
            var sInit: [Double] = []
            if m > 1 {
                sInit = (0..<(m - 1)).map { q[5 + $0] }
                sInit.append(-sInit.reduce(0, +))
            } else { sInit = [0] }
            return etsRunRaw(a, b, g, l0, b0, sInit, y, m).sse
        }
        var steps: [Double] = [0.1, 0.1]
        if m > 1 { steps.append(0.1) }
        steps.append(max(1, abs(p[m > 1 ? 3 : 2]) * 0.05))
        steps.append(max(0.5, abs(p[m > 1 ? 4 : 3]) * 0.05))
        if m > 1 { steps.append(contentsOf: [Double](repeating: 1, count: m - 1)) }
        var best = sseOf(p)
        var rounds = 0
        while rounds < 200 {
            rounds += 1
            var improved = false
            for i in 0..<p.count {
                for dir in [steps[i], -steps[i]] {
                    var q = p; q[i] += dir
                    if i <= 2 { q[i] = min(1, max(0, q[i])) }
                    let s = sseOf(q)
                    if s < best - 1e-12 * (1 + best) { p = q; best = s; improved = true; break }
                }
            }
            if !improved {
                steps = steps.map { $0 / 2 }
                if steps.max()! < 1e-10 { break }
            }
        }
    }

    /// Nelder–Mead tối thiểu hoá f (đơn điệu, tất định, không ngẫu nhiên).
    private func etsNelderMead(_ f: ([Double]) -> Double, _ x0: [Double], _ steps: [Double], maxIter: Int) -> [Double] {
        let n = x0.count
        var simplex: [[Double]] = [x0]
        for i in 0..<n {
            var p = x0; p[i] += steps[i]; simplex.append(p)
        }
        var vals = simplex.map(f)
        for _ in 0..<maxIter {
            let order = vals.indices.sorted { vals[$0] < vals[$1] }
            simplex = order.map { simplex[$0] }; vals = order.map { vals[$0] }
            let spread = vals.map { abs($0 - vals[0]) }.max() ?? 0
            // Dừng chỉ khi cả giá trị lẫn hình đơn hình đều đã hội tụ — dừng
            // theo spread giá trị riêng sẽ chững sớm ở vùng sigmoid bão hoà.
            var maxEdge = 0.0
            for i in 1...n { for j in 0..<n { maxEdge = max(maxEdge, abs(simplex[i][j] - simplex[0][j]) / (1 + abs(simplex[0][j]))) } }
            if spread < 1e-12 * (1 + abs(vals[0])) && maxEdge < 1e-7 { break }
            var centroid = [Double](repeating: 0, count: n)
            for i in 0..<n { for j in 0..<n { centroid[j] += simplex[i][j] } }
            centroid = centroid.map { $0 / Double(n) }
            func refl(_ c: Double) -> [Double] { (0..<n).map { centroid[$0] + c * (centroid[$0] - simplex[n][$0]) } }
            let xr = refl(1), fr = f(xr)
            if fr < vals[0] {
                let xe = refl(2), fe = f(xe)
                if fe < fr { simplex[n] = xe; vals[n] = fe } else { simplex[n] = xr; vals[n] = fr }
            } else if fr < vals[n - 1] {
                simplex[n] = xr; vals[n] = fr
            } else {
                let xc = refl(0.5), fc = f(xc)
                if fc < vals[n] { simplex[n] = xc; vals[n] = fc } else {
                    for i in 1...n {
                        simplex[i] = (0..<n).map { simplex[0][$0] + 0.5 * (simplex[i][$0] - simplex[0][$0]) }
                        vals[i] = f(simplex[i])
                    }
                }
            }
        }
        let best = vals.indices.min { vals[$0] < vals[$1] } ?? 0
        return simplex[best]
    }

    /// Khởi tạo heuristic (Hyndman): l0 = trung bình m điểm đầu, b0 = chênh hai
    /// nửa mùa đầu chia m, s_i = y_i − l0 rồi căn giữa (Σs = 0, cộng phần lệch vào l0).
    private func etsHeuristicInit(_ y: [Double], _ m: Int) -> (l0: Double, b0: Double, s: [Double]) {
        let n = y.count
        var l0: Double, b0 = 0.0
        var s: [Double] = []
        if m > 1 {
            l0 = y[0..<m].reduce(0, +) / Double(m)
            if n >= 2 * m {
                let second = y[m..<(2 * m)].reduce(0, +) / Double(m)
                b0 = (second - l0) / Double(m)
            } else if n > 1 { b0 = (y[1] - y[0]) / Double(m) }
            s = (0..<m).map { y[$0] - l0 }
            let meanS = s.reduce(0, +) / Double(m)
            s = s.map { $0 - meanS }; l0 += meanS
        } else {
            l0 = y[0]
            if n > 1 { b0 = y[1] - y[0] }
            s = [0]
        }
        return (l0, b0, s)
    }

    /// Fit ETS AAA cho chuỗi y với mùa m: tối ưu Nelder–Mead đa điểm khởi đầu
    /// (bốn bộ α/β/γ, kể cả góc α nhỏ/β,γ lớn như optimum của LibreOffice),
    /// rồi tinh chỉnh toạ độ trên tham số thô.
    private func etsFit(_ y: [Double], _ m: Int, _ step: Double) -> ETSFit {
        let h = etsHeuristicInit(y, m)
        func logit(_ p: Double) -> Double { log(max(0.01, min(0.99, p)) / (1 - max(0.01, min(0.99, p)))) }
        func sig(_ u: Double) -> Double { 1 / (1 + exp(-max(-30, min(30, u)))) }
        var best: [Double]? = nil, bestSSE = Double.infinity
        let dim = m > 1 ? m + 4 : 4
        for (a0, b0, g0) in [(0.3, 0.1, 0.3), (0.1, 0.1, 0.1), (0.8, 0.5, 0.8), (0.05, 0.9, 0.9)] {
            var x0: [Double] = [logit(a0), logit(b0)]
            if m > 1 { x0.append(logit(g0)) }
            x0.append(h.l0); x0.append(h.b0)
            if m > 1 { x0.append(contentsOf: h.s[0..<(m - 1)]) }
            var steps = [0.5, 0.5]
            if m > 1 { steps.append(0.5) }
            steps.append(max(1, abs(h.l0) * 0.1)); steps.append(max(1, abs(h.b0) * 0.1 + 0.1))
            if m > 1 { steps.append(contentsOf: [Double](repeating: max(1, abs(h.s.max() ?? 1) * 0.1), count: m - 1)) }
            let x = etsNelderMead({ etsRun($0, y, m).sse }, x0, steps, maxIter: 300 * dim)
            let sse = etsRun(x, y, m).sse
            if sse < bestSSE { bestSSE = sse; best = x }
        }
        var raw: [Double] = [sig(best![0]), sig(best![1])]
        if m > 1 { raw.append(sig(best![2])) }
        raw.append(best![m > 1 ? 3 : 2]); raw.append(best![m > 1 ? 4 : 3])
        if m > 1 { raw.append(contentsOf: best![5..<(5 + m - 1)]) }
        etsPolish(&raw, y, m)
        let a = min(1, max(0, raw[0])), b = min(1, max(0, raw[1]))
        let g = m > 1 ? min(1, max(0, raw[2])) : 0
        var sInit: [Double] = []
        if m > 1 {
            sInit = (0..<(m - 1)).map { raw[5 + $0] }
            sInit.append(-sInit.reduce(0, +))
        } else { sInit = [0] }
        let r = etsRunRaw(a, b, g, raw[m > 1 ? 3 : 2], raw[m > 1 ? 4 : 3], sInit, y, m)
        return ETSFit(alpha: a, beta: b, gamma: g,
                      level: r.level, trend: r.trend, season: r.season, m: m, n: y.count, step: step,
                      sse: r.sse, errors: r.errors, preds: r.preds)
    }

    /// Tự phát hiện mùa bằng periodogram của chuỗi đã khử xu hướng tuyến tính
    /// (DFT thô, O(n²) — n của ETS thường nhỏ): tần số chiếm ≥ 50% công suất
    /// phổ và không phải chu kỳ dài (k = 1) mới tính là mùa; chu kỳ m được
    /// tinh chỉnh quanh n/k* bằng DTFT. Trả 1 khi không có chu kỳ trội — như
    /// Excel (LibreOffice trả 3 trên chuỗi không mùa mẫu, khác biệt đã biết).
    private func etsDetectSeasonality(_ y: [Double], _ step: Double) -> Int {
        let n = y.count
        guard n >= 6 else { return 1 }
        // Khử xu hướng tuyến tính (bình phương tối thiểu hai lượt).
        let mx = Double(n - 1) / 2, my = y.reduce(0, +) / Double(n)
        var sxx = 0.0, sxy = 0.0
        for (i, v) in y.enumerated() { let dx = Double(i) - mx; sxx += dx * dx; sxy += dx * (v - my) }
        let slope = sxx == 0 ? 0 : sxy / sxx, intercept = my - slope * mx
        let r = y.enumerated().map { $0.element - (intercept + slope * Double($0.offset)) }
        let half = n / 2
        guard half >= 2 else { return 1 }
        // Công suất DFT tại các bin k = 1...n/2.
        var powers: [Double] = []
        powers.reserveCapacity(half)
        for k in 1...half {
            var re = 0.0, im = 0.0
            for t in 0..<n {
                let ang = -2 * Double.pi * Double(k * t) / Double(n)
                re += r[t] * cos(ang); im += r[t] * sin(ang)
            }
            powers.append(re * re + im * im)
        }
        let total = powers.reduce(0, +)
        guard total > 0 else { return 1 }
        var bestK = 1, bestP = powers[0]
        for k in 1..<half where powers[k] > bestP { bestK = k + 1; bestP = powers[k] }
        guard bestK > 1, bestP / total >= 0.5 else { return 1 }
        // Tinh chỉnh chu kỳ quanh n/k* bằng DTFT (xử lý cả khi n không chia hết cho k*).
        let maxM = min(12, n / 2)
        let m0 = Double(n) / Double(bestK)
        let lo = max(2, Int(m0.rounded()) - 1), hi = min(maxM, Int(m0.rounded()) + 1)
        guard lo <= hi else { return 1 }
        var bestM = lo, bestQ = -1.0
        for m in lo...hi {
            var re = 0.0, im = 0.0
            for t in 0..<n {
                let ang = -2 * Double.pi * Double(t) / Double(m)
                re += r[t] * cos(ang); im += r[t] * sin(ang)
            }
            let q = re * re + im * im
            if q > bestQ { bestQ = q; bestM = m }
        }
        guard bestQ / total >= 0.5 else { return 1 }
        return bestM
    }

    /// Đọc đối số seasonality (Excel): vắng hoặc 1 → tự phát hiện; 0 → không mùa;
    /// nguyên 2...8760 → dùng đúng số đó (vượt số điểm → #NUM!); khác → #NUM!.
    private func etsResolveSeasonality(_ e: FormulaExpr?, _ y: [Double], _ step: Double) throws -> Int {
        guard let e else { return etsDetectSeasonality(y, step) }
        let v = try nm(e)
        guard v == v.rounded(.towardZero) else { throw fail(FormulaErrors.num) }
        let m = Int(v)
        if m == 1 { return etsDetectSeasonality(y, step) }
        if m == 0 { return 1 }
        guard m >= 2, m <= 8760, m <= y.count else { throw fail(FormulaErrors.num) }
        return m
    }

    /// Đọc data_completion (0/1, mặc định 1) và aggregation (0...6, mặc định 0);
    /// giá trị khác → #VALUE! (Excel).
    private func etsCompletion(_ e: FormulaExpr?) throws -> Int {
        guard let e else { return 1 }
        let v = try nm(e)
        guard v == 0 || v == 1 else { throw fail(FormulaErrors.value) }
        return Int(v)
    }

    private func etsAggregation(_ e: FormulaExpr?) throws -> Int {
        guard let e else { return 0 }
        let v = try nm(e)
        guard v == v.rounded(.towardZero), v >= 0, v <= 6 else { throw fail(FormulaErrors.value) }
        return Int(v)
    }

    /// Dự báo h bước: level + h·trend + mùa của pha (n + h − 1) % m.
    private func etsForecastValue(_ fit: ETSFit, _ h: Int) -> Double {
        fit.level + Double(h) * fit.trend + (fit.m > 1 ? fit.season[(fit.n + h - 1) % fit.m] : 0)
    }

    /// Σ ψ_j² (j = 0..<h) cho phương sai dự báo ETS(A,A,A): ψ_0 = 1,
    /// ψ_j = α + αβ·j (+ γ khi j ≡ 0 mod m, j ≥ 1).
    private func etsPsiSum(_ fit: ETSFit, _ h: Int) -> Double {
        var sum = 0.0
        for j in 0..<h {
            let psi: Double
            if j == 0 { psi = 1 }
            else {
                psi = fit.alpha + fit.alpha * fit.beta * Double(j)
                    + (fit.m > 1 && j % fit.m == 0 ? fit.gamma : 0)
            }
            sum += psi * psi
        }
        return sum
    }

    /// Số bước từ cuối timeline tới target: làm tròn tới bước gần nhất; ≤ 0 → #NUM!.
    private func etsHorizon(target: Double, lastT: Double, step: Double) throws -> Int {
        let h = Int(((target - lastT) / step).rounded())
        guard h >= 1 else { throw fail(FormulaErrors.num) }
        return h
    }

    /// M7: FORECAST.ETS(target_date, values, timeline, [seasonality],
    /// [data_completion], [aggregation]).
    private func forecastETS(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...6)
        let target = try nm(a[0])
        let pairs = try etsPairs(a[1], a[2])
        let completion = try etsCompletion(a.count > 4 ? a[4] : nil)
        let aggregation = try etsAggregation(a.count > 5 ? a[5] : nil)
        let (y, step) = try etsNormalize(pairs, dataCompletion: completion, aggregation: aggregation)
        let m = try etsResolveSeasonality(a.count > 3 ? a[3] : nil, y, step)
        let fit = etsFit(y, m, step)
        let h = try etsHorizon(target: target, lastT: pairs.last!.t, step: step)
        return .number(etsForecastValue(fit, h))
    }

    /// M7: FORECAST.ETS.SEASONALITY(values, timeline, [data_completion], [aggregation]).
    private func etsSeasonality(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...4)
        let pairs = try etsPairs(a[0], a[1])
        let completion = try etsCompletion(a.count > 2 ? a[2] : nil)
        let aggregation = try etsAggregation(a.count > 3 ? a[3] : nil)
        let (y, step) = try etsNormalize(pairs, dataCompletion: completion, aggregation: aggregation)
        return .number(Double(etsDetectSeasonality(y, step)))
    }

    /// M7: FORECAST.ETS.CONFINT(target_date, values, timeline, [confidence_level],
    /// [seasonality], [data_completion], [aggregation]) — nửa khoảng tin cậy:
    /// z·σ·√(Σψ²), σ = RMSE (√(SSE/n)). Mức tin cậy ∉ (0,1) → #NUM!.
    private func etsConfint(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...7)
        let target = try nm(a[0])
        let pairs = try etsPairs(a[1], a[2])
        let cl: Double
        if a.count > 3 { cl = try nm(a[3]); guard cl > 0, cl < 1 else { throw fail(FormulaErrors.num) } } else { cl = 0.95 }
        let completion = try etsCompletion(a.count > 5 ? a[5] : nil)
        let aggregation = try etsAggregation(a.count > 6 ? a[6] : nil)
        let (y, step) = try etsNormalize(pairs, dataCompletion: completion, aggregation: aggregation)
        let m = try etsResolveSeasonality(a.count > 4 ? a[4] : nil, y, step)
        let fit = etsFit(y, m, step)
        let h = try etsHorizon(target: target, lastT: pairs.last!.t, step: step)
        let sigma = (fit.sse / Double(fit.n)).squareRoot()
        return .number(normalInv((1 + cl) / 2) * sigma * etsPsiSum(fit, h).squareRoot())
    }

    /// M7: FORECAST.ETS.STAT(values, timeline, statistic_type, [seasonality],
    /// [data_completion], [aggregation]). Loại: 1 α, 2 β, 3 γ, 4 MASE, 5 SMAPE,
    /// 6 MAE, 7 RMSE, 8 bước timeline đã phát hiện; ngoài 1...8 → #VALUE!.
    private func etsStat(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...6)
        let pairs = try etsPairs(a[0], a[1])
        let st = try nm(a[2])
        guard st == st.rounded(.towardZero), st >= 1, st <= 8 else { throw fail(FormulaErrors.value) }
        let completion = try etsCompletion(a.count > 4 ? a[4] : nil)
        let aggregation = try etsAggregation(a.count > 5 ? a[5] : nil)
        let (y, step) = try etsNormalize(pairs, dataCompletion: completion, aggregation: aggregation)
        let m = try etsResolveSeasonality(a.count > 3 ? a[3] : nil, y, step)
        let fit = etsFit(y, m, step)
        let n = Double(fit.n)
        switch Int(st) {
        case 1: return .number(fit.alpha)
        case 2: return .number(fit.beta)
        case 3: return .number(fit.gamma)
        case 4:
            let mae = fit.errors.map(abs).reduce(0, +) / n
            let lag = fit.m > 1 ? fit.m : 1
            var naive = 0.0, cnt = 0
            for t in lag..<fit.n { naive += abs(y[t] - y[t - lag]); cnt += 1 }
            guard cnt > 0, naive > 0 else { throw fail(FormulaErrors.div0) }
            return .number(mae / (naive / Double(cnt)))
        case 5:
            var s = 0.0
            for t in 0..<fit.n {
                let d = abs(y[t]) + abs(fit.preds[t])
                s += d == 0 ? 0 : 2 * abs(fit.errors[t]) / d
            }
            return .number(s / n)
        case 6: return .number(fit.errors.map(abs).reduce(0, +) / n)
        case 7: return .number((fit.sse / n).squareRoot())
        default: return .number(step)
        }
    }

    /// M7: CORREL / PEARSON — hệ số tương quan Pearson (sxy / √(sxx·syy)).
    /// Hai hàm đồng nghĩa trong Excel. Không còn cặp nào → #N/A;
    /// phương sai x hoặc y bằng 0 → #DIV/0! (cùng quy ước lát 11).
    private func correl(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let (ys, xs) = try pairedNumbers(a[0], a[1])
        guard !ys.isEmpty else { throw fail(FormulaErrors.na) }
        let r = regressionValues(ys, xs)
        guard r.sxx != 0, r.syy != 0 else { throw fail(FormulaErrors.div0) }
        return .number(r.sxy / (r.sxx * r.syy).squareRoot())
    }

    /// M7: STEYX — sai số chuẩn của y dự báo trên đường hồi quy:
    /// √(Σ(y − ŷ)² / (n − 2)), với ŷ = intercept + slope·x.
    /// Σ(y − ŷ)² tính qua syy − slope·sxy (dạng hai lượt, kẹp sai số
    /// làm tròn âm nhỏ về 0). Dưới 3 cặp → #DIV/0! (mẫu số n−2 ≤ 0);
    /// x hằng số → #DIV/0!; không còn cặp nào → #N/A.
    private func steyx(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let (ys, xs) = try pairedNumbers(a[0], a[1])
        guard !ys.isEmpty else { throw fail(FormulaErrors.na) }
        let r = regressionValues(ys, xs)
        guard r.sxx != 0 else { throw fail(FormulaErrors.div0) }
        guard ys.count > 2 else { throw fail(FormulaErrors.div0) }
        let sse = max(0, r.syy - r.slope * r.sxy)
        return .number((sse / Double(ys.count - 2)).squareRoot())
    }

    /// M7: COVARIANCE.S / COVARIANCE.P — hiệp phương sai mẫu / tổng thể:
    /// Σ((x − mx)(y − my)) / (n − 1) hoặc / n, tính hai lượt qua trung bình.
    /// Không còn cặp nào → #N/A; mẫu (n − 1) với dưới 2 cặp → #DIV/0!
    /// (Excel); tổng thể với 1 cặp cho 0. Cùng quy ước cặp như CORREL.
    private func covariance(sample: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let (ys, xs) = try pairedNumbers(a[0], a[1])
        guard !ys.isEmpty else { throw fail(FormulaErrors.na) }
        if sample { guard ys.count > 1 else { throw fail(FormulaErrors.div0) } }
        let n = Double(ys.count)
        let mx = xs.reduce(0, +) / n, my = ys.reduce(0, +) / n
        var sxy = 0.0
        for (y, x) in zip(ys, xs) { sxy += (x - mx) * (y - my) }
        return .number(sxy / (sample ? n - 1 : n))
    }

    /// M7: GAMMA(x) — hàm gamma Γ(x) qua tgamma của libm (M7 lát 71).
    /// x = 0 hoặc nguyên âm → #NUM! (Excel; LO cho #VALUE! ở probe-lat71b);
    /// tràn (x ≳ 171.624) → #NUM!; đối số không phải số → #VALUE!.
    private func gammaFn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let x = try nm(a[0])
        guard !(x == 0 || (x < 0 && x == x.rounded(.towardZero))) else { throw fail(FormulaErrors.num) }
        // Γ(n) = (n−1)! biểu diễn đúng tuyệt đối bằng Double tới 22!; tgamma của Windows lệch ở bit cuối (GAMMA(10) = 362880.00000000006).
        if x >= 1, x <= 23, x == x.rounded(.towardZero) {
            return .number(stride(from: 2.0, to: x, by: 1).reduce(1, *))
        }
        let g = tgamma(x)
        guard g.isFinite else { throw fail(FormulaErrors.num) }
        return .number(g)
    }

    /// M7: FISHER — biến đổi Fisher: 0.5 · ln((1 + x) / (1 − x)).
    /// |x| ≥ 1 → #NUM! (Excel); đối số không phải số → #VALUE!.
    private func fisher(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let x = try nm(a[0])
        guard x > -1, x < 1 else { throw fail(FormulaErrors.num) }
        return .number(0.5 * log((1 + x) / (1 - x)))
    }

    /// M7: FISHERINV — biến đổi Fisher ngược: tanh(y), tức
    /// (e^(2y) − 1) / (e^(2y) + 1). Dùng tanh để ổn định với |y| lớn
    /// (không tràn như dạng e^(2y) trực tiếp); mọi y thực đều hợp lệ.
    private func fisherinv(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        return .number(tanh(try nm(a[0])))
    }

    // MARK: BESSEL (M7 lát 73, INBOX-MAC #17)

    /// Hằng số Euler–Mascheroni γ (dùng trong chuỗi log của K/Y).
    private static let besselEulerGamma = 0.5772156649015328606

    /// BESSELI/BESSELJ/BESSELK/BESSELY — hàm Bessel cấp nguyên n ≥ 0.
    /// Excel cắt cụt n không nguyên về số nguyên; n < 0 → #NUM!;
    /// BESSELK/BESSELY yêu cầu x > 0 (x ≤ 0 → #NUM!); tràn số → #NUM!;
    /// đối số không phải số → #VALUE! (quy ước chung của slice-2).
    /// I/J: chuỗi lũy thừa lấy tương đối quanh số hạng lớn nhất (tránh
    /// tràn khi (x/2)^n lớn); J dùng Miller khi |x| > 12 và tiệm cận
    /// Hankel khi |x| > 50. K/Y: chuỗi log cho x nhỏ (K: x ≤ 8,
    /// Y: x ≤ 10) + tiệm cận cho x lớn, rồi truy hồi thuận lên cấp n.
    private func bessel(_ name: String, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let x = try nm(a[0])
        let nd = try nm(a[1])
        guard x.isFinite, nd.isFinite else { throw fail(FormulaErrors.num) }
        guard nd < 100_001 else {
            // n quá lớn: I/J tràn dưới về 0 chắc chắn; K/Y tràn trên.
            if name == "BESSELI" || name == "BESSELJ" { return .number(0) }
            throw fail(FormulaErrors.num)
        }
        let n = Int(nd.rounded(.towardZero))
        guard n >= 0 else { throw fail(FormulaErrors.num) }
        let v: Double
        switch name {
        case "BESSELI": v = besselI(x, n)
        case "BESSELJ": v = besselJ(x, n)
        case "BESSELK":
            guard x > 0 else { throw fail(FormulaErrors.num) }
            v = besselK(x, n)
        default:
            guard x > 0 else { throw fail(FormulaErrors.num) }
            v = besselY(x, n)
        }
        guard v.isFinite else { throw fail(FormulaErrors.num) }
        return .number(v)
    }

    /// Chuỗi I/J: Σ (±1)^k·(x/2)^(2k+n)/(k!·(k+n)!), tính tương đối
    /// quanh số hạng lớn nhất (không tràn khi (x/2)^n lớn, không mất
    /// chính xác do các số hạng trung gian lớn). `alternating` = true
    /// cho J (dấu xen kẽ), false cho I. Dấu của (x/2)^n được giữ
    /// riêng (J_n(−x) = (−1)^n·J_n(x)).
    private func besselIJSeries(_ x: Double, _ n: Int, alternating: Bool) -> Double {
        let half = x / 2
        let x2 = half * half
        guard x2 > 0, x2.isFinite else { return n == 0 ? 1 : 0 }
        let ah = abs(half)
        // Số hạng lớn nhất ở k ≈ nghiệm của (k+1)(k+n+1) = x²/4.
        let disc = Double(n + 2) * Double(n + 2) - 4 * Double(n + 1) + 4 * x2
        var kPeak = Int((-(Double(n + 2)) + disc.squareRoot()) / 2)
        if kPeak < 0 { kPeak = 0 }
        // log |số hạng kPeak| = (2k+n)·ln|half| − ln k! − ln (k+n)!
        let logPeak = Double(2 * kPeak + n) * log(ah)
            - logGamma(Double(kPeak + 1)) - logGamma(Double(kPeak + n + 1))
        guard logPeak > -745 else { return 0 }
        guard logPeak < 709 else { return .infinity }
        let baseSign: Double = (half < 0 && n % 2 == 1) ? -1 : 1
        var sgn = baseSign
        if alternating && kPeak % 2 == 1 { sgn = -sgn }
        var term = exp(logPeak)
        var sum = sgn * term
        // Đi xuống kPeak−1 … 0: term_{k−1} = term_k · k(k+n)/x².
        var k = kPeak
        while k > 0 {
            term *= Double(k) * Double(k + n) / x2
            if alternating { sgn = -sgn }
            sum += sgn * term
            if term < 1e-17 * abs(sum) { break }
            k -= 1
        }
        // Đi lên kPeak+1 …: term_{k+1} = term_k · x²/((k+1)(k+n+1)).
        term = exp(logPeak)
        sgn = baseSign
        if alternating && kPeak % 2 == 1 { sgn = -sgn }
        k = kPeak
        while k < 100_000 {
            term *= x2 / (Double(k + 1) * Double(k + n + 1))
            if alternating { sgn = -sgn }
            sum += sgn * term
            if term < 1e-17 * abs(sum) { break }
            k += 1
        }
        return sum
    }

    /// I_n(x): chuỗi lũy thừa (mọi số hạng cùng dấu nên không triệt tiêu).
    private func besselI(_ x: Double, _ n: Int) -> Double {
        besselIJSeries(x, n, alternating: false)
    }

    /// J_n(x): chuỗi khi |x| ≤ 12; Hankel khi |x| > 50 và n nhỏ so
    /// với x (n² ≤ x/4 — số hạng hiệu chỉnh đầu (4n²−1)/8x ≤ 1/8);
    /// còn lại Miller (truy hồi ngược, chuẩn hóa bằng Σ J_k = 1).
    /// M7 lát 379: trước đây mọi |x| > 50 đều qua Hankel, vỡ ở vùng
    /// chuyển tiếp n ≈ x (J_100(100) trả 3590 thay vì 0,0964) vì
    /// tiệm cận Hankel chỉ đúng khi x ≫ n²; Miller đúng ở mọi vùng
    /// (chuẩn hóa chính xác), Hankel giữ cho x rất lớn, n nhỏ.
    private func besselJ(_ x: Double, _ n: Int) -> Double {
        if x == 0 { return n == 0 ? 1 : 0 }
        let ax = abs(x)
        if ax <= 12 { return besselIJSeries(x, n, alternating: true) }
        if ax > 50, Double(n) * Double(n) <= ax / 4 { return besselJHankel(x, n) }
        return besselJMiller(x, n)
    }

    /// J_n(x) bằng thuật toán Miller: f_M = 0, f_{M−1} = 1, truy hồi
    /// ngược f_{k−1} = (2k/x)·f_k − f_{k+1}, rồi chuẩn hóa bằng đẳng
    /// thức J_0 + 2·Σ_{k≥1} J_{2k} = 1. Ổn định với |x| lớn (chuỗi
    /// trực tiếp triệt tiêu ở đó); không dùng khi |x| nhỏ (hệ số
    /// 2k/x phình quá lớn).
    private func besselJMiller(_ x: Double, _ n: Int) -> Double {
        let m = n + Int(abs(x)) + 60
        var fNext = 0.0   // f_{k+1}
        var fCurr = 1.0   // f_k, bắt đầu k = m−1
        var fN = 0.0
        var norm = 0.0
        var k = m - 1
        while k >= 0 {
            if k == n { fN = fCurr }
            if k % 2 == 0 { norm += (k == 0 ? 1 : 2) * fCurr }
            if k == 0 { break }
            let fPrev = (2 * Double(k) / x) * fCurr - fNext
            fNext = fCurr
            fCurr = fPrev
            k -= 1
            // M7 lát 379: khi n ≫ x, f phình siêu cấp số nhân trên
            // đoạn k từ m xuống x và tràn Double (J_330(20) → inf →
            // NaN → #NUM! oan); co giãn mọi lượng tích lũy cùng một
            // hệ số giữ nguyên tỉ số fN/norm.
            if abs(fCurr) > 1e200 {
                fCurr *= 1e-200
                fNext *= 1e-200
                fN *= 1e-200
                norm *= 1e-200
            }
        }
        guard norm != 0, norm.isFinite, fN.isFinite else { return .nan }
        return fN / norm
    }

    /// P = Σ (−1)^j·a_{2j}·x^{−2j}, Q = Σ (−1)^j·a_{2j+1}·x^{−(2j+1)}
    /// với a_k(ν) = Π_{j=1..k}(4ν²−(2j−1)²)/(k!·8^k) — cặp tổng dùng
    /// chung cho tiệm cận Hankel của J/Y. Dừng ở cắt tối ưu (số hạng
    /// bắt đầu tăng trở lại) hoặc khi số hạng < 1e-18.
    private func besselHankelPQ(_ x: Double, _ n: Int) -> (Double, Double) {
        let nu = Double(n)
        var p = 0.0, q = 0.0
        var a = 1.0       // a_0
        var powX = 1.0    // x^{−k}
        var prevAbs = Double.infinity
        var k = 0
        while k <= 80 {
            let term = a * powX
            if k > 4 && abs(term) > prevAbs { break }
            if k % 2 == 0 {
                p += (k / 2 % 2 == 0 ? term : -term)
            } else {
                q += ((k - 1) / 2 % 2 == 0 ? term : -term)
            }
            if k > 4 && abs(term) < 1e-18 * (abs(p) + abs(q) + 1) { break }
            prevAbs = abs(term)
            a = a * (4 * nu * nu - Double(2 * k + 1) * Double(2 * k + 1)) / (Double(k + 1) * 8)
            powX /= x
            k += 1
        }
        return (p, q)
    }

    /// J_n(x) tiệm cận Hankel (|x| > 50): √(2/πx)·(cos ω·P − sin ω·Q),
    /// ω = x − nπ/2 − π/4. Tính với |x| rồi đổi dấu (−1)^n khi x < 0.
    private func besselJHankel(_ x: Double, _ n: Int) -> Double {
        let ax = abs(x)
        let omega = ax - Double(n) * .pi / 2 - .pi / 4
        let (p, q) = besselHankelPQ(ax, n)
        let v = sqrt(2 / (.pi * ax)) * (cos(omega) * p - sin(omega) * q)
        return (x < 0 && n % 2 == 1) ? -v : v
    }

    /// K_0(x), K_1(x) bằng chuỗi log (x ≤ 8):
    /// K_0 = −(ln(x/2)+γ)·I_0 + Σ_{k≥1}(x²/4)^k·H_k/(k!)²;
    /// K_1 = 1/x + ln(x/2)·I_1 − (x/4)·Σ_{k≥0}(2H_k−2γ+1/(k+1))·(x²/4)^k/(k!(k+1)!).
    private func besselK01(_ x: Double) -> (Double, Double) {
        let lx = log(x / 2)
        let i0 = besselI(x, 0), i1 = besselI(x, 1)
        let x2 = (x / 2) * (x / 2)
        var s0 = 0.0, term = 1.0, h = 0.0
        var k = 1
        while k <= 1000 {
            term *= x2 / Double(k * k)
            h += 1.0 / Double(k)
            let add = term * h
            s0 += add
            if term == 0 || (k > 5 && abs(add) < 1e-17 * abs(s0)) { break }
            k += 1
        }
        let k0 = -(lx + Self.besselEulerGamma) * i0 + s0
        var s1 = 0.0
        term = 1.0
        h = 0.0
        k = 0
        while k <= 1000 {
            let coef = 2 * h - 2 * Self.besselEulerGamma + 1.0 / Double(k + 1)
            let add = term * coef
            s1 += add
            if term == 0 || (k > 5 && abs(add) < 1e-17 * abs(s1)) { break }
            term *= x2 / (Double(k + 1) * Double(k + 2))
            h += 1.0 / Double(k + 1)
            k += 1
        }
        let k1 = 1 / x + lx * i1 - (x / 4) * s1
        return (k0, k1)
    }

    /// K_ν(x) tiệm cận (x > 8): √(π/2x)·e^{−x}·Σ a_k(ν)/x^k, dừng ở
    /// cắt tối ưu (số hạng bắt đầu tăng) hoặc khi số hạng < 1e-17.
    private func besselKAsymptotic(_ x: Double, _ n: Int) -> Double {
        let nu = Double(n)
        var sum = 0.0
        var a = 1.0
        var powX = 1.0
        var prevAbs = Double.infinity
        var k = 0
        while k <= 60 {
            let term = a * powX
            if k > 4 && abs(term) > prevAbs { break }
            sum += term
            if k > 4 && abs(term) < 1e-17 * abs(sum) { break }
            prevAbs = abs(term)
            a = a * (4 * nu * nu - Double(2 * k + 1) * Double(2 * k + 1)) / (Double(k + 1) * 8)
            powX /= x
            k += 1
        }
        return sqrt(.pi / (2 * x)) * exp(-x) * sum
    }

    /// K_n(x): hạt K_0/K_1 (chuỗi khi x ≤ 8, tiệm cận khi x > 8) rồi
    /// truy hồi thuận K_{n+1} = K_{n−1} + (2n/x)·K_n (ổn định vì
    /// |K_n| tăng theo n).
    private func besselK(_ x: Double, _ n: Int) -> Double {
        let (k0, k1) = x <= 8 ? besselK01(x) : (besselKAsymptotic(x, 0), besselKAsymptotic(x, 1))
        if n == 0 { return k0 }
        if n == 1 { return k1 }
        var km1 = k0, k = k1
        for i in 1..<n {
            let kn = km1 + (2 * Double(i) / x) * k
            km1 = k
            k = kn
        }
        return k
    }

    /// Y_0(x), Y_1(x) bằng chuỗi log (x ≤ 10):
    /// Y_0 = (2/π)[(ln(x/2)+γ)·J_0 − Σ_{k≥1}(−1)^k·H_k·(x/2)^{2k}/(k!)²];
    /// Y_1 = −2/(πx) + (2/π)·ln(x/2)·J_1 − (x/2π)·Σ_{k≥0}(2H_k−2γ+1/(k+1))·(−x²/4)^k/(k!(k+1)!).
    /// J_0/J_1 lấy qua besselJ (chuỗi/Miller nên chính xác cả khi x lớn).
    private func besselY01(_ x: Double) -> (Double, Double) {
        let lx = log(x / 2)
        let j0 = besselJ(x, 0), j1 = besselJ(x, 1)
        let x2 = (x / 2) * (x / 2)
        var s0 = 0.0, term = 1.0, h = 0.0
        var k = 1
        while k <= 1000 {
            term *= -x2 / Double(k * k)
            h += 1.0 / Double(k)
            let add = term * h
            s0 += add
            if term == 0 || (k > 5 && abs(add) < 1e-17 * abs(s0)) { break }
            k += 1
        }
        let y0 = (2 / .pi) * ((lx + Self.besselEulerGamma) * j0 - s0)
        var s1 = 0.0
        term = 1.0
        h = 0.0
        k = 0
        while k <= 1000 {
            let coef = 2 * h - 2 * Self.besselEulerGamma + 1.0 / Double(k + 1)
            let add = term * coef
            s1 += add
            if term == 0 || (k > 5 && abs(add) < 1e-17 * abs(s1)) { break }
            term *= -x2 / (Double(k + 1) * Double(k + 2))
            h += 1.0 / Double(k + 1)
            k += 1
        }
        let y1 = -2 / (.pi * x) + (2 / .pi) * lx * j1 - (x / (2 * .pi)) * s1
        return (y0, y1)
    }

    /// Y_n(x) tiệm cận Hankel (x > 10): √(2/πx)·(sin ω·P + cos ω·Q),
    /// ω = x − nπ/2 − π/4.
    private func besselYHankel(_ x: Double, _ n: Int) -> Double {
        let omega = x - Double(n) * .pi / 2 - .pi / 4
        let (p, q) = besselHankelPQ(x, n)
        return sqrt(2 / (.pi * x)) * (sin(omega) * p + cos(omega) * q)
    }

    /// Y_n(x): hạt Y_0/Y_1 (chuỗi khi x ≤ 10, Hankel khi x > 10) rồi
    /// truy hồi thuận Y_{n+1} = (2n/x)·Y_n − Y_{n−1}.
    private func besselY(_ x: Double, _ n: Int) -> Double {
        let (y0, y1) = x <= 10 ? besselY01(x) : (besselYHankel(x, 0), besselYHankel(x, 1))
        if n == 0 { return y0 }
        if n == 1 { return y1 }
        var ym1 = y0, y = y1
        for i in 1..<n {
            let yn = (2 * Double(i) / x) * y - ym1
            ym1 = y
            y = yn
        }
        return y
    }

    // MARK: Điều kiện / thống kê

    private func criterion(_ e: FormulaExpr) throws -> FormulaCriterion {
        FormulaCriterion(scalar(eval(e)))
    }

    /// Ô cùng vị trí tương đối trong vùng `sum` (tính từ góc trên trái), kích thước như `shape`.
    private func aligned(_ sum: Grid, rows: Int, cols: Int) -> [[CellValue]] {
        guard let o = sum.origin, let sh = sum.sheet else {
            return (0..<rows).map { r in (0..<cols).map { c in (r < sum.nRows && c < sum.nCols) ? sum.rows[r][c] : .empty } }
        }
        return (0..<rows).map { r in
            (0..<cols).map { c in
                let col = o.column + c, row = o.row + r
                guard col <= CellReference.maxColumn, row <= CellReference.maxRow else { return .empty }
                // M7 lát 125: vùng tổng có thể bao neo tràn — đọc cả giá trị tràn.
                return valueAt(sheet: sh, ref: CellReference(column: col, row: row))
            }
        }
    }

    private func sumifSingle(_ average: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...3)
        // Sau hàng cuối có dữ liệu thì vùng cộng toàn trống: không đóng góp gì → cắt (issue #11, lan06 311 s).
        let rowsCap = rowsNeeded(a.count == 3 ? [a[0], a[2]] : [a[0]])
        // Chỉ mục dùng chung cho tiêu chí "=văn bản" (xem FormulaAggregateCache).
        var cacheKey: String?
        // Chỉ tham chiếu viết thẳng (A1:B5, Sheet!A:A): vùng sinh ra từ OFFSET/INDIRECT không nằm trong
        // phụ thuộc tĩnh nên ô trong đó chưa chắc đã tính xong khi SUMIF chạy.
        func literalRef(_ e: FormulaExpr) -> Bool {
            switch e { case .cell, .range: return true; default: return false }
        }
        if let cache = context.aggregateCache, literalRef(a[0]), a.count == 2 || literalRef(a[2]),
           case .ref(let s0, let r0) = eval(a[0]) {
            var k = "\(s0)\u{1}\(r0)\u{1}\(rowsCap ?? -1)"
            if a.count == 3 {
                if case .ref(let s2, let r2) = eval(a[2]) { k += "\u{1}\(s2)\u{1}\(r2)" } else { k = "" }
            }
            if !k.isEmpty {
                cacheKey = k
                if let index = cache.sumif[k] {
                    let crit = try criterion(a[1])
                    let hit: FormulaAggregateCache.Bucket?? = crit.plainEqualsKey.map { index.text[$0] }
                        ?? crit.plainEqualsNumber.map { index.number[$0] }
                    if let found = hit {
                        let b = found ?? FormulaAggregateCache.Bucket()
                        if let e = b.firstError { return .error(e) }
                        if average { return b.count > 0 ? .number(b.sum / Double(b.count)) : .error(FormulaErrors.div0) }
                        return .number(b.sum)
                    }
                }
            }
        }
        let cycleEventsBefore = context.cycleEvents
        let g = try grid(a[0], requireRange: true, maxRows: rowsCap)
        let crit = try criterion(a[1])
        let target = a.count == 3 ? aligned(try grid(a[2], requireRange: true, maxRows: rowsCap), rows: g.nRows, cols: g.nCols) : g.rows
        if let cacheKey, let cache = context.aggregateCache, crit.plainEqualsKey != nil || crit.plainEqualsNumber != nil,
           cache.sumif[cacheKey] == nil, context.cycleEvents == cycleEventsBefore {
            var index = FormulaAggregateCache.Index()
            func add(_ b: inout FormulaAggregateCache.Bucket, _ t: CellValue) {
                switch t {
                case .error(let e): if b.firstError == nil { b.firstError = e }
                case .number(let d): if b.firstError == nil { b.sum += d; b.count += 1 }
                default: break
                }
            }
            for r in 0..<g.nRows {
                for c in 0..<g.nCols {
                    switch g.rows[r][c] {
                    case .string(let s):
                        add(&index.text[FormulaCriterion.cellKey(s), default: FormulaAggregateCache.Bucket()], target[r][c])
                        if let d = FormulaCriterion.numberKey(s) {
                            add(&index.number[d, default: FormulaAggregateCache.Bucket()], target[r][c])
                        }
                    case .number(let d):
                        add(&index.number[d, default: FormulaAggregateCache.Bucket()], target[r][c])
                    default: break
                    }
                }
            }
            cache.sumif[cacheKey] = index
        }
        var total = 0.0, n = 0
        for r in 0..<g.nRows {
            for c in 0..<g.nCols where crit.matches(g.rows[r][c]) {
                switch target[r][c] {
                case .error(let e): return .error(e)
                case .number(let d): total += d; n += 1
                default: break
                }
            }
        }
        if average {
            guard n > 0 else { return .error(FormulaErrors.div0) }
            return .number(total / Double(n))
        }
        return .number(total)
    }

    private func countif(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let m = rowsNeeded([a[0]])
        let g = try grid(a[0], requireRange: true, maxRows: m)
        let crit = try criterion(a[1])
        if crit.plainEqualsKey != nil || crit.plainEqualsNumber != nil, let cache = context.aggregateCache,
           let key = cacheKey(a[0], trim: nil, maxRows: m), cache.grids[key] != nil {
            if cache.counts[key] == nil {
                var index = FormulaAggregateCache.Index()
                for v in g.rows.joined() {
                    switch v {
                    case .string(let s):
                        index.text[FormulaCriterion.cellKey(s), default: .init()].count += 1
                        if let d = FormulaCriterion.numberKey(s) { index.number[d, default: .init()].count += 1 }
                    case .number(let d): index.number[d, default: .init()].count += 1
                    default: break
                    }
                }
                cache.counts[key] = index
            }
            let index = cache.counts[key]!
            let bucket = crit.plainEqualsKey.map { index.text[$0] } ?? crit.plainEqualsNumber.map { index.number[$0] } ?? nil
            return .number(Double(bucket?.count ?? 0))
        }
        // Ô trống bị cắt vẫn được đếm nếu tiêu chí khớp ô trống (COUNTIF(A:A,"")).
        let extra = crit.matches(.empty) ? clippedEmptyCells(a[0], maxRows: m) : 0
        return .number(Double(g.flat.filter { crit.matches($0) }.count + extra))
    }

    /// Các cặp (vùng, tiêu chí) bắt đầu từ `a[from]`; trả về vị trí (theo hàng rồi cột) của các ô thỏa mọi tiêu chí.
    private func matching(_ a: [FormulaExpr], from: Int, shape: (Int, Int)?, maxRows: Int? = nil, requireRange: Bool = false) throws -> (hits: [Int], rows: Int, cols: Int) {
        guard (a.count - from) >= 2, (a.count - from) % 2 == 0 else { throw fail(FormulaErrors.value) }
        var size = shape
        var pairs: [(rows: [[CellValue]], criterion: FormulaCriterion)] = []
        /// Danh sách ngắn nhất trong các tiêu chí "=giá trị" có chỉ mục: chỉ cần thử các ô đó.
        var shortest: [Int]?
        var i = from
        while i < a.count {
            let g = try grid(a[i], requireRange: requireRange, maxRows: maxRows)
            let crit = try criterion(a[i + 1])
            if size == nil { size = (g.nRows, g.nCols) }
            guard g.nRows == size!.0, g.nCols == size!.1 else { throw fail(FormulaErrors.value) }
            if let found = indexedPositions(crit, in: g.rows, cacheKey: cacheKey(a[i], trim: nil, maxRows: maxRows)),
               found.count < shortest?.count ?? Int.max { shortest = found }
            pairs.append((g.rows, crit))
            i += 2
        }
        let (rows, cols) = size!
        func passes(_ at: Int) -> Bool {
            let r = at / cols, c = at % cols
            return pairs.allSatisfy { $0.criterion.matches($0.rows[r][c]) }
        }
        return (shortest?.filter(passes) ?? (0..<(rows * cols)).filter(passes), rows, cols)
    }

    /// Vị trí tăng dần của các ô khớp tiêu chí "=giá trị" qua chỉ mục dùng chung; nil = tiêu chí hoặc vùng không dùng được chỉ mục.
    private func indexedPositions(_ crit: FormulaCriterion, in rows: [[CellValue]], cacheKey: FormulaAggregateCache.RangeKey?) -> [Int]? {
        guard let cache = context.aggregateCache, let cacheKey, cache.grids[cacheKey] != nil else { return nil }
        let text = crit.plainEqualsKey, number = crit.plainEqualsNumber
        guard text != nil || number != nil else { return nil }
        if cache.positions[cacheKey] == nil {
            var index = FormulaAggregateCache.Positions()
            var at = 0
            for v in rows.joined() {
                switch v {
                case .string(let s):
                    index.text[FormulaCriterion.cellKey(s), default: []].append(at)
                    if let d = FormulaCriterion.numberKey(s) { index.number[d, default: []].append(at) }
                case .number(let d): index.number[d, default: []].append(at)
                default: break
                }
                at += 1
            }
            cache.positions[cacheKey] = index
        }
        if let text { return cache.positions[cacheKey]!.text[text] ?? [] }
        return cache.positions[cacheKey]!.number[number!] ?? []
    }

    private func countifs(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...Int.max)
        let ranges = stride(from: 0, to: a.count - 1, by: 2).map { a[$0] }
        let rowsCap = a.count % 2 == 0 ? rowsNeeded(ranges, sameHeight: true) : nil
        let m = try matching(a, from: 0, shape: nil, maxRows: rowsCap, requireRange: true)
        // Hàng bị cắt toàn trống: được đếm khi MỌI tiêu chí khớp ô trống.
        var extra = 0
        if rowsCap != nil, try stride(from: 1, to: a.count, by: 2).allSatisfy({ try criterion(a[$0]).matches(.empty) }) {
            extra = clippedEmptyCells(a[0], maxRows: rowsCap)
        }
        return .number(Double(m.hits.count + extra))
    }

    /// SUMPRODUCT: nhân từng cặp phần tử của các mảng cùng kích thước rồi cộng.
    /// Ô chữ/logic/rỗng trong mảng tính là 0 (kể cả chuỗi số); lỗi lan truyền; lệch kích thước -> #VALUE!.
    private func sumproduct(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...255)
        // Hàng sau dữ liệu toàn trống → tích = 0 → cắt (chỉ khi mọi vùng cao bằng nhau).
        let rowsCap = rowsNeeded(a, sameHeight: true)
        let grids = try a.map { try grid($0, maxRows: rowsCap) }
        let rows = grids[0].nRows, cols = grids[0].nCols
        for g in grids where g.nRows != rows || g.nCols != cols { throw fail(FormulaErrors.value) }
        var sum = 0.0
        for i in 0..<rows {
            for j in 0..<cols {
                var prod = 1.0
                for g in grids {
                    switch g.rows[i][j] {
                    case .number(let d): prod *= d
                    case .error(let e): throw fail(e)
                    default: prod = 0
                    }
                }
                sum += prod
            }
        }
        return .number(sum)
    }

    private func sumifs(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...Int.max)
        // Vùng cộng sau hàng cuối có dữ liệu toàn trống → cắt cả nhóm (chỉ khi mọi vùng cao bằng nhau).
        let rowsCap = a.count % 2 == 1 ? rowsNeeded([a[0]] + stride(from: 1, to: a.count - 1, by: 2).map { a[$0] }, sameHeight: true) : nil
        let sum = try grid(a[0], requireRange: true, maxRows: rowsCap)
        let m = try matching(a, from: 1, shape: (sum.nRows, sum.nCols), maxRows: rowsCap, requireRange: true)
        var total = 0.0
        for at in m.hits {
            switch sum.rows[at / m.cols][at % m.cols] {
            case .error(let e): return .error(e)
            case .number(let d): total += d
            default: break
            }
        }
        return .number(total)
    }

    /// M7 lát 42: MAXIFS / MINIFS / AVERAGEIFS — thống kê có điều kiện nhiều tiêu chí.
    /// Dùng chung mặt nạ với SUMIFS: vùng tiêu chí phải cùng kích thước với vùng giá trị,
    /// không thì #VALUE!; cặp tiêu chí lẻ (thiếu đối số) → #VALUE!.
    /// Ô lỗi trong vùng giá trị mà được khớp thì lan truyền (như SUMIFS); ô chữ/logic/rỗng
    /// trong vùng giá trị bị bỏ qua. Không có ô số nào khớp: MAXIFS/MINIFS → 0 (Excel),
    /// AVERAGEIFS → #DIV/0! (như AVERAGEIF).
    private enum IfsStat { case max, min, average }

    private func ifsStat(_ mode: IfsStat, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...Int.max)
        // Như SUMIFS: hàng sau dữ liệu của vùng giá trị toàn trống, không đóng góp gì.
        let rowsCap = a.count % 2 == 1 ? rowsNeeded([a[0]] + stride(from: 1, to: a.count - 1, by: 2).map { a[$0] }, sameHeight: true) : nil
        let value = try grid(a[0], requireRange: true, maxRows: rowsCap)
        let m = try matching(a, from: 1, shape: (value.nRows, value.nCols), maxRows: rowsCap)
        var total = 0.0, n = 0
        var best: Double?
        for at in m.hits {
            switch value.rows[at / m.cols][at % m.cols] {
            case .error(let e): return .error(e)
            case .number(let d):
                total += d; n += 1
                switch mode {
                case .max: best = best.map { Swift.max($0, d) } ?? d
                case .min: best = best.map { Swift.min($0, d) } ?? d
                case .average: break
                }
            default: break
            }
        }
        switch mode {
        case .max, .min: return .number(best ?? 0)
        case .average:
            guard n > 0 else { return .error(FormulaErrors.div0) }
            return .number(total / Double(n))
        }
    }

    // MARK: Cơ sở dữ liệu (M7 lát 57, INBOX-MAC #17)

    /// Ô trống theo nghĩa của engine JS: .empty hoặc chuỗi "".
    private func dbBlank(_ v: CellValue) -> Bool {
        if case .empty = v { return true }
        if case .string(let s) = v, s.isEmpty { return true }
        return false
    }

    /// Ép một giá trị về số theo Number() của JS: số giữ nguyên, bool → 1/0,
    /// chuỗi → Double sau khi trim (nil nếu không phải số), còn lại → nil.
    private func dbNumeric(_ v: CellValue) -> Double? {
        switch v {
        case .number(let d): return d
        case .bool(let b): return b ? 1 : 0
        case .string(let s): return Double(s.trimmingCharacters(in: .whitespaces))
        default: return nil
        }
    }

    /// _equals của engine JS: trống bằng trống; nếu một phía là số thì ép cả
    /// hai về số (chuỗi số được, bool = 1/0, chuỗi không phải số thì không bằng);
    /// còn lại so chuỗi không phân biệt hoa/thường.
    private func dbEquals(_ cell: CellValue, _ crit: CellValue) -> Bool {
        let cb = dbBlank(cell), rb = dbBlank(crit)
        if cb || rb { return cb && rb }
        if case .number = cell, let a = dbNumeric(cell), let b = dbNumeric(crit) { return a == b }
        if case .number = crit, let a = dbNumeric(cell), let b = dbNumeric(crit) { return a == b }
        return FormulaEvaluator.text(cell).lowercased() == FormulaEvaluator.text(crit).lowercased()
    }

    /// So sánh có thứ tự kiểu _compareValues của JS: hai số so số; còn lại so
    /// chuỗi (không phân biệt hoa/thường, sắp tự nhiên như localeCompare numeric:true).
    private func dbCompare(_ cell: CellValue, _ other: CellValue) -> Int {
        if case .number(let x) = cell, case .number(let y) = other {
            return x < y ? -1 : (x > y ? 1 : 0)
        }
        let c = FormulaEvaluator.text(cell).compare(FormulaEvaluator.text(other),
                                                   options: [.caseInsensitive, .numeric])
        return c == .orderedAscending ? -1 : (c == .orderedDescending ? 1 : 0)
    }

    /// Khớp phần đầu (không neo cuối) kiểu matchCell của JS: `*` = chuỗi bất kỳ,
    /// `?` = đúng 1 ký tự, còn lại là ký tự thường; không phân biệt hoa/thường.
    /// Khác WildcardPattern: không có thoát `~`, và chỉ neo đầu (tiêu chí "App"
    /// khớp ô "Apple" — quy ước riêng của hàm cơ sở dữ liệu trong Excel).
    private func dbPrefixMatch(pattern: String, text: String) -> Bool {
        let p = Array(pattern.lowercased().unicodeScalars)
        let t = Array(text.lowercased().unicodeScalars)
        func rec(_ pi: Int, _ ti: Int) -> Bool {
            if pi == p.count { return true }
            if p[pi] == "*" {
                var k = ti
                while k <= t.count {
                    if rec(pi + 1, k) { return true }
                    k += 1
                }
                return false
            }
            if p[pi] == "?" { return ti < t.count && rec(pi + 1, ti + 1) }
            return ti < t.count && t[ti] == p[pi] && rec(pi + 1, ti + 1)
        }
        return rec(0, 0)
    }

    /// Tiêu chí bắt đầu bằng toán tử so sánh, theo _matchesCriteria của JS:
    /// vế phải là số nếu trim xong vẫn là số, còn lại là chuỗi; "=" dùng
    /// _equals (không ký tự đại diện — "=A*" không khớp "Apple"); "<>"/"!="
    /// phủ định; "=" riêng lẻ khớp ô trống, "<>"/"!=" riêng lẻ khớp ô không trống.
    private func dbOperatorMatch(op: String, rest: String, cell: CellValue) -> Bool {
        if rest.isEmpty {
            switch op {
            case "=": return dbBlank(cell)
            case "<>", "!=": return !dbBlank(cell)
            default: break
            }
        }
        let trimmed = rest.trimmingCharacters(in: .whitespaces)
        let right: CellValue
        if !trimmed.isEmpty, let d = Double(trimmed), d.isFinite { right = .number(d) }
        else { right = .string(rest) }
        switch op {
        case "=": return dbEquals(cell, right)
        case "<>", "!=": return !dbEquals(cell, right)
        case "<": return dbCompare(cell, right) < 0
        case ">": return dbCompare(cell, right) > 0
        case "<=": return dbCompare(cell, right) <= 0
        default: return dbCompare(cell, right) >= 0
        }
    }

    /// Khớp một ô database với một ô tiêu chí, theo matchCell của engine JS.
    /// Tiêu chí số/bool so bằng _equals; tiêu chí chuỗi có toán tử đi qua
    /// _matchesCriteria; văn bản trần khớp phần đầu; tiêu chí lỗi coi như
    /// văn bản là mã lỗi; ô tiêu chí trống đã được bỏ qua ở vòng lặp ngoài.
    private func dbMatchCell(_ cell: CellValue, _ criterion: CellValue) -> Bool {
        switch criterion {
        case .number, .bool:
            return dbEquals(cell, criterion)
        case .error(let e):
            return dbPrefixMatch(pattern: e, text: FormulaEvaluator.text(cell))
        case .string(let s):
            for op in ["<=", ">=", "<>", "!=", "=", "<", ">"] where s.hasPrefix(op) {
                return dbOperatorMatch(op: op, rest: String(s.dropFirst(op.count)), cell: cell)
            }
            return dbPrefixMatch(pattern: s, text: FormulaEvaluator.text(cell))
        case .empty:
            return true
        }
    }

    /// Chọn các giá trị ở cột field của những hàng database khớp tiêu chí.
    /// Đúng 3 đối số, nếu không → #VALUE!; database/criteria rỗng → #VALUE!;
    /// field là số (cắt phần lẻ, 1-based, ngoài khoảng → #VALUE!) hoặc tên
    /// cột (không phân biệt hoa/thường, không có → #VALUE!); field trống →
    /// #VALUE!; lỗi ở field lan truyền. Nhiều dòng tiêu chí = OR, trong một
    /// dòng = AND; dòng tiêu chí toàn trống → khớp; nhãn tiêu chí không
    /// khớp nhãn cột nào của database → #VALUE! như Excel, trừ cột tiêu
    /// chí tính toán (nhãn trống/lạ + ô công thức, lát 381); criteria chỉ
    /// có tiêu đề → khớp tất cả.
    private func dbSelect(_ a: [FormulaExpr]) throws -> [CellValue] {
        try need(a, 3...3)
        // Database/criteria 3D thường xếp chồng qua grid() như lưới
        // `.areas` (đã khóa lát 339/360; Excel thật có xếp chồng đủ
        // các sheet hay không vẫn là câu hỏi mở #11 — LibreOffice chỉ
        // lấy sheet đầu). Field 3D thường thì không nâng (lát 381,
        // liftDbField).
        let db = try grid(a[0])
        let crit = try grid(a[2])
        guard db.nRows >= 1, crit.nRows >= 1 else { throw fail(FormulaErrors.value) }
        let headers = db.rows[0].map { FormulaEvaluator.text($0).lowercased() }
        let field = try sc(a[1])
        let column: Int
        switch field {
        case .number(let d):
            guard d.isFinite, d >= 1, d <= Double(headers.count) else { throw fail(FormulaErrors.value) }
            column = Int(d) - 1
        case .error(let e):
            throw fail(e)
        default:
            let name = FormulaEvaluator.text(field).lowercased()
            guard !name.isEmpty, let idx = headers.firstIndex(of: name) else { throw fail(FormulaErrors.value) }
            column = idx
        }
        let critHeaders = crit.rows[0].map { FormulaEvaluator.text($0).lowercased() }
        // M7 lát 381: tiêu chí tính toán (computed criteria của Excel):
        // cột tiêu chí có tiêu đề trống hoặc không khớp nhãn cột nào
        // của database, ô tiêu chí chứa công thức trả TRUE/FALSE tham
        // chiếu hàng bản ghi đầu tiên (vd. `=$B2>12`) — công thức được
        // đánh giá lại cho từng bản ghi với các tham chiếu tới hàng
        // bản ghi đầu tiên dịch theo bản ghi hiện tại. Chỉ áp dụng
        // khi database là vùng thật (có origin) và criteria là vùng
        // thật (lấy được công thức từng ô); cột tiêu đề khớp nhãn
        // database giữ nguyên đường thường (giá trị công thức là tiêu
        // chí, vd. `=">"&15`). Trước đây cột tiêu đề lạ làm dòng
        // không khớp nên tiêu chí tính toán luôn cho tập rỗng.
        var critFormulas: [Int: [Int: FormulaExpr]] = [:]
        var critSheet: String? = nil
        // M7 lát 415: database/criteria đa vùng (hợp nhất) — origin
        // lấy từ mô tả tham chiếu vùng đầu tiên (grid() của `.areas`
        // không giữ origin), hàng bản ghi dịch theo chỉ số xếp chồng;
        // công thức tiêu chí lấy theo từng vùng của mô tả tiêu chí.
        let dbOrigin = db.origin ?? multiAreaDescriptor(of: a[0])?.firstAreaIncludingUnion?.range.start
        let dbSheet = db.sheet ?? multiAreaDescriptor(of: a[0])?.firstAreaIncludingUnion?.sheet
        if dbOrigin != nil {
            var critAreas: [(sheet: String, range: CellRange)] = []
            if let desc = multiAreaDescriptor(of: a[2]) {
                for e in desc.rangeExprs() {
                    if case .range(let s, let r) = e { critAreas.append((s ?? "", r)) }
                }
            }
            if critAreas.isEmpty, case .ref(let csh, let cr) = eval(a[2]) {
                critAreas = [(csh, cr)]
            }
            if let first = critAreas.first {
                critSheet = first.sheet
                var rowBase = 0
                for area in critAreas {
                    let h = area.range.end.row - area.range.start.row + 1
                    for o in 0..<h {
                        let ri = rowBase + o
                        guard ri >= 1, ri < crit.nRows else { continue }
                        for k in 0..<critHeaders.count {
                            guard critHeaders[k].isEmpty || !headers.contains(critHeaders[k]) else { continue }
                            let ref = CellReference(column: area.range.start.column + k,
                                                    row: area.range.start.row + o)
                            if let f = context.formulaExpr(sheet: area.sheet, ref: ref) {
                                // M7 lát 415 (triage G1): chỉ công thức trả
                                // VÔ HƯỚNG (hoặc lưới/ref 1x1) mới là tiêu
                                // chí tính toán — công thức neo tràn/mảng
                                // nhiều ô SINH giá trị cho lưới tiêu chí
                                // (vd. S2!A1 =IF(SEQUENCE(2,1,10,10)=20,
                                // NA(),...) trong tiêu chí giao hợp nhất
                                // U1) nên giá trị của nó đã nằm trong lưới
                                // crit; nhận nó làm tiêu chí tính toán sẽ
                                // đánh giá mảng theo từng bản ghi (scalar
                                // lấy góc trên-trái 10 → khớp mọi hàng) và
                                // miễn trừ sai quy tắc nhãn lạ → #VALUE!.
                                let isComputed: Bool
                                switch eval(f) {
                                case .scalar: isComputed = true
                                case .array(let rows), .areas(let rows, _):
                                    isComputed = rows.count == 1 && (rows.first?.count ?? 0) == 1
                                case .ref(_, let r): isComputed = r.start == r.end
                                case .lambda, .omitted: isComputed = false
                                }
                                if isComputed {
                                    critFormulas[ri, default: [:]][k] = f
                                }
                            }
                        }
                    }
                    rowBase += h
                }
            }
        }
        // M7 lát 415: nhãn tiêu chí không khớp nhãn cột nào của
        // database → #VALUE! như Excel (trước đây dòng đó lặng lẽ
        // không khớp nên DSUM cho 0). Ngoại lệ: cột tiêu chí tính
        // toán (ô công thức dưới nhãn trống/lạ, lát 381) và cột nhãn
        // trống toàn ô trống (không đặt điều kiện).
        for k in 0..<critHeaders.count {
            if headers.contains(critHeaders[k]) { continue }
            let hasFormula = (1..<crit.nRows).contains { critFormulas[$0]?[k] != nil }
            if hasFormula { continue }
            if critHeaders[k].isEmpty {
                let hasValue = (1..<crit.nRows).contains { ri in
                    k < crit.rows[ri].count && !dbBlank(crit.rows[ri][k])
                }
                if !hasValue { continue }
            }
            throw fail(FormulaErrors.value)
        }
        var out: [CellValue] = []
        for r in 1..<db.nRows {
            let matched: Bool
            if crit.nRows == 1 {
                matched = true
            } else {
                matched = crit.rows[1...].enumerated().contains { (ri0, row) in
                    let ri = ri0 + 1
                    for k in 0..<critHeaders.count {
                        guard k < row.count else { continue }
                        if let f = critFormulas[ri]?[k] {
                            if !dbComputedMatch(f, recordIndex: r - 1, dbSheet: dbSheet,
                                                 critSheet: critSheet,
                                                 firstRecordRow: (dbOrigin?.row ?? 0) + 1) {
                                return false
                            }
                            continue
                        }
                        let c = row[k]
                        if dbBlank(c) { continue }
                        guard let dbCol = headers.firstIndex(of: critHeaders[k]) else { return false }
                        if !dbMatchCell(db.rows[r][dbCol], c) { return false }
                    }
                    return true
                }
            }
            if matched { out.append(db.rows[r][column]) }
        }
        return out
    }

    /// Đánh giá một ô tiêu chí tính toán cho một bản ghi: dịch các
    /// tham chiếu ô/vùng một hàng trỏ tới hàng bản ghi đầu tiên của
    /// database (cùng sheet với database; tham chiếu không ghi sheet
    /// tính theo sheet chứa criteria) xuống `recordIndex` hàng rồi
    /// đánh giá; khớp khi kết quả là TRUE hoặc số khác 0 (lỗi/chữ/
    /// trống -> không khớp). AST không giữ dấu `$` nên tham chiếu
    /// tuyệt đối tới hàng bản ghi đầu tiên cũng dịch — lệch Excel ở
    /// ca ngoại lệ đó (câu hỏi mở #11).
    private func dbComputedMatch(_ f: FormulaExpr, recordIndex: Int, dbSheet: String?,
                                 critSheet: String?, firstRecordRow: Int) -> Bool {
        func shift(_ e: FormulaExpr) -> FormulaExpr {
            switch e {
            case .cell(let s, let r):
                guard (s ?? critSheet) == dbSheet, r.row == firstRecordRow else { return e }
                return .cell(sheet: s, ref: CellReference(column: r.column, row: r.row + recordIndex))
            case .range(let s, let r):
                guard (s ?? critSheet) == dbSheet,
                      r.start.row == firstRecordRow, r.end.row == firstRecordRow else { return e }
                return .range(sheet: s, range: CellRange(
                    CellReference(column: r.start.column, row: r.start.row + recordIndex),
                    CellReference(column: r.end.column, row: r.end.row + recordIndex)))
            case .unary(let op, let x): return .unary(op, shift(x))
            case .percent(let x): return .percent(shift(x))
            case .intersect(let x): return .intersect(shift(x))
            case .spill(let x): return .spill(shift(x))
            case .binary(let op, let x, let y): return .binary(op, shift(x), shift(y))
            case .call(let n, let args): return .call(n, args.map(shift))
            case .apply(let c, let args): return .apply(shift(c), args.map(shift))
            case .union(let parts): return .union(parts.map(shift))
            case .rangeOp(let x, let y): return .rangeOp(shift(x), shift(y))
            case .spaceIntersect(let x, let y): return .spaceIntersect(shift(x), shift(y))
            default: return e
            }
        }
        switch scalar(eval(shift(f))) {
        case .bool(let b): return b
        case .number(let d): return d != 0
        default: return false
        }
    }

    /// Như dbSelect, cộng thêm: lỗi trong cột field của hàng khớp lan truyền
    /// nguyên vẹn (dfn của JS — áp dụng cho mọi hàm D*, kể cả DCOUNT).
    private func dbValues(_ a: [FormulaExpr]) throws -> [CellValue] {
        let values = try dbSelect(a)
        for v in values { if case .error(let e) = v { throw fail(e) } }
        return values
    }

    /// M7 lát 57: DSUM / DAVERAGE / DCOUNT / DCOUNTA / DMAX / DMIN /
    /// DPRODUCT / DVAR / DVARP / DSTDEV / DSTDEVP. Chỉ tính trên số
    /// (DCOUNTA đếm mọi ô không trống); không có số nào: DSUM/DCOUNT → 0,
    /// DAVERAGE → #DIV/0!, DMAX/DMIN/DPRODUCT → 0, phương sai mẫu cần n ≥ 2,
    /// phương sai tổng thể cần n ≥ 1, ít hơn → #DIV/0!. Phương sai tính hai
    /// lượt (trung bình rồi tổng bình phương độ lệch) như VAR/STDEV.
    private enum DbAgg { case sum, average, count, countA, max, min, product, varS, varP, stdevS, stdevP }

    private func dbAggregate(_ mode: DbAgg, _ a: [FormulaExpr]) throws -> CellValue {
        let values = try dbValues(a)
        let nums: [Double] = values.compactMap { if case .number(let d) = $0 { return d } else { return nil } }
        switch mode {
        case .sum: return .number(nums.reduce(0, +))
        case .average:
            guard !nums.isEmpty else { throw fail(FormulaErrors.div0) }
            return .number(nums.reduce(0, +) / Double(nums.count))
        case .count: return .number(Double(nums.count))
        case .countA: return .number(Double(values.filter { !dbBlank($0) }.count))
        case .max: return .number(nums.max() ?? 0)
        case .min: return .number(nums.min() ?? 0)
        case .product: return .number(nums.isEmpty ? 0 : nums.reduce(1, *))
        case .varS, .varP, .stdevS, .stdevP:
            let sample = mode == .varS || mode == .stdevS
            guard nums.count >= (sample ? 2 : 1) else { throw fail(FormulaErrors.div0) }
            let mean = nums.reduce(0, +) / Double(nums.count)
            let ss = nums.reduce(0) { $0 + ($1 - mean) * ($1 - mean) }
            let v = ss / Double(sample ? nums.count - 1 : nums.count)
            return .number(mode == .varS || mode == .varP ? v : v.squareRoot())
        }
    }

    /// M7 lát 57: DGET — giá trị duy nhất ở cột field của hàng khớp.
    /// 0 hàng → #VALUE!, >1 hàng → #NUM!, đúng 1 hàng: ô trống → 0, còn lại
    /// giữ nguyên giá trị (số/chuỗi/bool).
    private func dbGet(_ a: [FormulaExpr]) throws -> CellValue {
        let values = try dbValues(a)
        guard !values.isEmpty else { throw fail(FormulaErrors.value) }
        guard values.count == 1 else { throw fail(FormulaErrors.num) }
        return dbBlank(values[0]) ? .number(0) : values[0]
    }

    // MARK: Logic

    /// ISREF: TRUE khi đối số là tham chiếu (ô/vùng/tên vùng/INDIRECT); còn lại FALSE.
    /// Lỗi không phải tham chiếu → FALSE (không lan truyền).
    private func isRef(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        // M7 lát 275: hợp nhất (`.areas`) cũng là tham chiếu như Excel —
        // ISREF((A1:B2,C3:D4)) = TRUE; `.areas` chỉ sinh từ hợp nhất hoặc
        // xếp chồng 3D, đều là tham chiếu.
        switch eval(a[0]) {
        case .ref, .areas: return .bool(true)
        default: return .bool(false)
        }
    }

    /// ISFORMULA: TRUE khi ô đơn được tham chiếu chứa công thức; vùng nhiều ô hoặc
    /// đối số không phải tham chiếu → #VALUE!; lỗi đối số lan truyền nguyên vẹn.
    private func isFormula(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        switch eval(a[0]) {
        case .ref(let sh, let r):
            guard r.start == r.end else { throw fail(FormulaErrors.value) }
            return .bool(context.formulaExpr(sheet: sh, ref: r.start) != nil)
        case .scalar(let v):
            if case .error = v { throw Abort(value: v) }
            throw fail(FormulaErrors.value)
        default:
            throw fail(FormulaErrors.value)
        }
    }

    // MARK: Tài chính (M7 lát 23: PMT/FV/PV/NPV/IRR/RATE/NPER/IPMT/PPMT)

    /// Đối số số tùy chọn: thiếu hoặc rỗng → mặc định.
    private func optNum(_ a: [FormulaExpr], _ i: Int, _ def: Double) throws -> Double {
        guard i < a.count else { return def }
        let v = try sc(a[i])
        if v == .empty { return def }
        guard let d = number(v) else { throw fail(FormulaErrors.value) }
        return d
    }

    /// type: 0 cuối kỳ (mặc định), 1 đầu kỳ; khác → #NUM!.
    private func payType(_ a: [FormulaExpr], _ i: Int) throws -> Double {
        let t = try optNum(a, i, 0)
        guard t == 0 || t == 1 else { throw fail(FormulaErrors.num) }
        return t
    }

    /// Lãi kép (1 + rate)^nper; rate ≤ -1 hoặc tràn → #NUM!.
    private func growth(_ rate: Double, _ nper: Double) throws -> Double {
        guard rate > -1 else { throw fail(FormulaErrors.num) }
        let g = pow(1 + rate, nper)
        guard g.isFinite, g > 0 else { throw fail(FormulaErrors.num) }
        return g
    }

    /// Hệ số chiết khấu (1 + rate)^-nper tính ổn định qua exp/log1p
    /// (M7 lat 421): (1+rate)^nper tràn Double khi nper lớn (vd
    /// PV(0.1,45292,-100)) trong khi Excel cho giới hạn niên kim
    /// 1000; dạng q không tràn phía nper dương lớn. q tràn (nper âm
    /// lớn) hoặc rate ≤ -1 → #NUM!.
    private func discount(_ rate: Double, _ nper: Double) throws -> Double {
        guard rate > -1 else { throw fail(FormulaErrors.num) }
        let q = exp(-nper * log1p(rate))
        guard q.isFinite else { throw fail(FormulaErrors.num) }
        return q
    }

    /// PMT dạng số thuần (dùng chung cho IPMT/PPMT).
    private func pmtValue(rate: Double, nper: Double, pv: Double, fv: Double, type: Double) throws -> Double {
        if rate == 0 { return -(pv + fv) / nper }
        let q = try discount(rate, nper)
        return -(pv + fv * q) * rate / (1 - q) / (1 + rate * type)
    }

    /// PMT(rate, nper, pv, [fv], [type]): khoản trả định kỳ (âm = tiền ra).
    /// nper = 0, rate ≤ -1 hoặc type ngoài {0, 1} → #NUM!.
    private func pmt(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...5)
        let rate = try nm(a[0]), nper = try nm(a[1]), pv = try nm(a[2])
        let fv = try optNum(a, 3, 0), type = try payType(a, 4)
        guard nper != 0 else { throw fail(FormulaErrors.num) }
        let res = try pmtValue(rate: rate, nper: nper, pv: pv, fv: fv, type: type)
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// FV(rate, nper, pmt, [pv], [type]): giá trị tương lai.
    private func fv(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...5)
        let rate = try nm(a[0]), nper = try nm(a[1]), pmt = try nm(a[2])
        let pv = try optNum(a, 3, 0), type = try payType(a, 4)
        let res: Double
        if rate == 0 {
            res = -(pv + pmt * nper)
        } else {
            let g = try growth(rate, nper)
            res = -(pv * g + pmt * (1 + rate * type) * (g - 1) / rate)
        }
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// PV(rate, nper, pmt, [fv], [type]): giá trị hiện tại.
    private func pv(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...5)
        let rate = try nm(a[0]), nper = try nm(a[1]), pmt = try nm(a[2])
        let fv = try optNum(a, 3, 0), type = try payType(a, 4)
        let res: Double
        if rate == 0 {
            res = -(fv + pmt * nper)
        } else if rate == -1 {
            // Excel: PV(-1, ...) chia cho (1+rate)^nper = 0 → #DIV/0!.
            throw fail(FormulaErrors.div0)
        } else {
            // M7 lat 421: dang q=(1+rate)^-nper on dinh (xem discount).
            let q = try discount(rate, nper)
            res = -(fv * q + pmt * (1 + rate * type) * (1 - q) / rate)
        }
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// M7 lat 414: doi so danh gia thanh luoi 0 hang (`.areas`/
    /// `.array` rong — hop nhat/giao toan vung rong) khac cot cau
    /// truc rong tran (`.scalar(.empty)`, lat 103): ho gop tai
    /// chinh tren luoi 0 hang -> #VALUE! (khoa lat 406 tren truc
    /// giao: NPV/IRR/FVSCHEDULE giao cot 0 hang #VALUE!), con cot
    /// rong tran giu ngu nghia cu (NPV 0, IRR #NUM!, FVSCHEDULE
    /// principal — lat 398).
    private func isZeroRowGridArg(_ e: FormulaExpr) -> Bool {
        switch eval(e) {
        case .areas(let rows, _), .array(let rows): return rows.isEmpty
        default: return false
        }
    }

    /// NPV(rate, value1, [value2...]): chiết khấu từng giá trị về hiện tại, giá trị
    /// đầu tiên chiết khấu 1 kỳ. Chữ/logic trong vùng bị bỏ qua (như SUM); đối số
    /// trực tiếp không phải số → #VALUE!; rate = -1 → #DIV/0!.
    private func npv(_ a: [FormulaExpr]) throws -> CellValue {
        guard a.count >= 2 else { throw fail(FormulaErrors.value) }
        let rate = try nm(a[0])
        guard rate != -1 else { throw fail(FormulaErrors.div0) }
        let vals = try orderStatsNumbers(Array(a.dropFirst()))
        // M7 lat 414: khong con gia tri so nao va co doi so luoi
        // 0 hang -> #VALUE! (lat 406); vung toan o trong/chu van
        // cho 0 nhu cu (o trong bi bo qua, tong rong = 0).
        if vals.isEmpty, a.dropFirst().contains(where: isZeroRowGridArg) {
            throw fail(FormulaErrors.value)
        }
        var sum = 0.0
        for (i, v) in vals.enumerated() { sum += v / pow(1 + rate, Double(i + 1)) }
        guard sum.isFinite else { throw fail(FormulaErrors.num) }
        return .number(sum)
    }

    /// IRR(values, [guess]): lãi suất nội bộ — nghiệm NPV(r) = 0. Cần ít nhất một
    /// giá trị âm và một dương; Newton từ guess, dự phòng chia đôi khi Newton không
    /// hội tụ; không tìm được nghiệm → #NUM!.
    private func irr(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...2)
        let vals = try orderStatsNumbers([a[0]])
        // M7 lat 414: values la luoi 0 hang -> #VALUE! (lat 406);
        // cot rong tran (vals rong khong luoi 0 hang) giu #NUM!.
        if vals.isEmpty, isZeroRowGridArg(a[0]) { throw fail(FormulaErrors.value) }
        let guess = try optNum(a, 1, 0.1)
        guard vals.count >= 2, vals.contains(where: { $0 > 0 }), vals.contains(where: { $0 < 0 }) else {
            throw fail(FormulaErrors.num)
        }
        guard guess > -1 else { throw fail(FormulaErrors.num) }
        func npvAt(_ r: Double) -> Double {
            vals.enumerated().reduce(0) { $0 + $1.element / pow(1 + r, Double($1.offset)) }
        }
        func dNpvAt(_ r: Double) -> Double {
            vals.enumerated().reduce(0) { $0 - Double($1.offset) * $1.element / pow(1 + r, Double($1.offset + 1)) }
        }
        var r = guess
        for _ in 0..<100 {
            let f = npvAt(r), d = dNpvAt(r)
            guard f.isFinite, d.isFinite, d != 0 else { break }
            let next = r - f / d
            guard next.isFinite, next > -1 else { break }
            if abs(next - r) < 1e-10 { return .number(next) }
            r = next
        }
        var lo = -0.999999, hi = 10.0
        var flo = npvAt(lo)
        if !flo.isFinite { throw fail(FormulaErrors.num) }
        if flo == 0 { return .number(lo) }
        var prevR = lo, prevF = flo, step = lo
        var bracket: (Double, Double)? = nil
        while step < hi {
            let nextR = min(step + 0.5, hi)
            let f = npvAt(nextR)
            if f.isFinite {
                if f == 0 { return .number(nextR) }
                if prevF * f < 0 { bracket = (prevR, nextR); break }
                prevR = nextR; prevF = f
            }
            step = nextR
        }
        guard let (a0, b0) = bracket else { throw fail(FormulaErrors.num) }
        var x0 = a0, x1 = b0, f0 = npvAt(x0)
        for _ in 0..<200 {
            let mid = (x0 + x1) / 2
            let fm = npvAt(mid)
            guard fm.isFinite else { throw fail(FormulaErrors.num) }
            if abs(fm) < 1e-12 || (x1 - x0) < 1e-12 { return .number(mid) }
            if f0 * fm <= 0 { x1 = mid } else { x0 = mid; f0 = fm }
        }
        return .number((x0 + x1) / 2)
    }

    /// RATE(nper, pmt, pv, [fv], [type], [guess]): lãi suất mỗi kỳ — nghiệm của
    /// phương trình giá trị tương lai bằng 0. Newton với đạo hàm số, dự phòng chia
    /// đôi khi Newton không hội tụ; không tìm được nghiệm → #NUM!.
    private func rateFn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...6)
        let nper = try nm(a[0]), pmt = try nm(a[1]), pv = try nm(a[2])
        let fv = try optNum(a, 3, 0), type = try payType(a, 4)
        let guess = try optNum(a, 5, 0.1)
        guard nper != 0, guess > -1 else { throw fail(FormulaErrors.num) }
        func f(_ r: Double) -> Double {
            if r == 0 { return pv + pmt * nper + fv }
            let g = pow(1 + r, nper)
            return pv * g + pmt * (1 + r * type) * (g - 1) / r + fv
        }
        var r = guess
        for _ in 0..<100 {
            let fr = f(r)
            guard fr.isFinite else { break }
            let h = 1e-7 * max(1, abs(r))
            let d = (f(r + h) - f(r - h)) / (2 * h)
            guard d.isFinite, d != 0 else { break }
            let next = r - fr / d
            guard next.isFinite, next > -1 else { break }
            if abs(next - r) < 1e-12 { return .number(next) }
            r = next
        }
        var lo = -0.999999, hi = 10.0
        var flo = f(lo)
        if !flo.isFinite { throw fail(FormulaErrors.num) }
        if flo == 0 { return .number(lo) }
        var prevR = lo, prevF = flo, step = lo
        var bracket: (Double, Double)? = nil
        while step < hi {
            let nextR = min(step + 0.5, hi)
            let fv2 = f(nextR)
            if fv2.isFinite {
                if fv2 == 0 { return .number(nextR) }
                if prevF * fv2 < 0 { bracket = (prevR, nextR); break }
                prevR = nextR; prevF = fv2
            }
            step = nextR
        }
        guard let (a0, b0) = bracket else { throw fail(FormulaErrors.num) }
        var x0 = a0, x1 = b0, f0 = f(x0)
        for _ in 0..<200 {
            let mid = (x0 + x1) / 2
            let fm = f(mid)
            guard fm.isFinite else { throw fail(FormulaErrors.num) }
            if abs(fm) < 1e-9 || (x1 - x0) < 1e-12 { return .number(mid) }
            if f0 * fm <= 0 { x1 = mid } else { x0 = mid; f0 = fm }
        }
        return .number((x0 + x1) / 2)
    }

    /// NPER(rate, pmt, pv, [fv], [type]): số kỳ. rate = 0 → -(pv+fv)/pmt; pmt = 0
    /// hoặc tỉ số log không hợp lệ → #NUM!.
    private func nperFn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...5)
        let rate = try nm(a[0]), pmt = try nm(a[1]), pv = try nm(a[2])
        let fv = try optNum(a, 3, 0), type = try payType(a, 4)
        guard rate > -1 else { throw fail(FormulaErrors.num) }
        let res: Double
        if rate == 0 {
            guard pmt != 0 else { throw fail(FormulaErrors.num) }
            res = -(pv + fv) / pmt
        } else {
            let num = pmt * (1 + rate * type) - fv * rate
            let den = pmt * (1 + rate * type) + pv * rate
            guard den != 0, num / den > 0 else { throw fail(FormulaErrors.num) }
            res = log(num / den) / log(1 + rate)
        }
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// Số dư nợ sau `per - 1` kỳ (dùng chung cho IPMT/PPMT).
    /// M7 lat 421: dang on dinh qua qn=(1+rate)^-nper — so du bi
    /// chan ve mat toan hoc khi per <= nper nhung (1+rate)^(per-1)
    /// tran Double voi per lon; bal = (pv + fv*qn -
    /// (1+rate)^(per-1-nper)*(pv+fv)) / (1-qn).
    private func loanBalance(rate: Double, per: Int, nper: Double, pv: Double, fv: Double, type: Double) throws -> Double {
        // Sau 0 ky so du dung bang pv (dang on dinh cho 999.999... do
        // lam tron (pv - pv*qn)/(1-qn); Excel IPMT ky 1 = -pv*rate).
        if per == 1 { return pv }
        let qn = try discount(rate, nper)
        let back = exp((Double(per - 1) - nper) * log1p(rate))
        guard back.isFinite else { throw fail(FormulaErrors.num) }
        return (pv + fv * qn - back * (pv + fv)) / (1 - qn)
    }

    /// IPMT(rate, per, nper, pv, [fv], [type]): phần lãi của kỳ `per`.
    /// M7 lát 56: type = 1 thì kỳ 1 lãi 0, các kỳ sau chia (1 + rate)
    /// (Excel 2016; trước đây thiếu hệ số này nên type = 1 sai).
    private func ipmt(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...6)
        let rate = try nm(a[0])
        let per = Int(try nm(a[1]).rounded(.towardZero))
        let nper = try nm(a[2]), pv = try nm(a[3])
        let fv = try optNum(a, 4, 0), type = try payType(a, 5)
        guard nper != 0, per >= 1, Double(per) <= nper, rate > -1 else { throw fail(FormulaErrors.num) }
        guard rate != 0 else { return .number(0) }
        if type == 1, per == 1 { return .number(0) }
        let bal = try loanBalance(rate: rate, per: per, nper: nper, pv: pv, fv: fv, type: type)
        let res = -bal * rate / (1 + rate * type)
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// PPMT(rate, per, nper, pv, [fv], [type]): phần gốc của kỳ `per` = PMT - IPMT.
    /// M7 lát 56: chia (1 + rate*type) như IPMT (type = 0 không đổi).
    private func ppmt(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...6)
        let rate = try nm(a[0])
        let per = Int(try nm(a[1]).rounded(.towardZero))
        let nper = try nm(a[2]), pv = try nm(a[3])
        let fv = try optNum(a, 4, 0), type = try payType(a, 5)
        guard nper != 0, per >= 1, Double(per) <= nper, rate > -1 else { throw fail(FormulaErrors.num) }
        let p = try pmtValue(rate: rate, nper: nper, pv: pv, fv: fv, type: type)
        guard rate != 0 else { return .number(p) }
        if type == 1, per == 1 { return .number(p) }
        let bal = try loanBalance(rate: rate, per: per, nper: nper, pv: pv, fv: fv, type: type)
        let res = p + bal * rate / (1 + rate * type)
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    // MARK: Tài chính — giá trị thời gian/lãi suất (M7 lát 56, port từ
    // apps/sheet/formula-functions-financial.js, đối chiếu golden batch 5)

    /// FV dạng số thuần theo đúng thứ tự phép tính của engine JS (dùng cho CUMIPMT).
    private func fvOf(rate: Double, nper: Double, pmt: Double, pv: Double, type: Double) -> Double {
        if rate == 0 { return -(pv + pmt * nper) }
        let g = pow(1 + rate, nper)
        return -(pv * g + pmt * (1 + rate * type) * (g - 1) / rate)
    }

    /// PMT dạng số thuần (dùng cho CUMPRINC). M7 lat 421: dang
    /// q=(1+rate)^-nper on dinh nhu pmtValue (xem discount).
    private func pmtOf(rate: Double, nper: Double, pv: Double, fv: Double, type: Double) -> Double {
        if rate == 0 { return -(pv + fv) / nper }
        guard rate > -1 else { return .nan }
        let q = exp(-nper * log1p(rate))
        return -(pv + fv * q) * rate / ((1 + rate * type) * (1 - q))
    }

    /// IPMT dạng số thuần theo Excel: kỳ 1 với type = 1 lãi 0; các kỳ khác
    /// -số dư sau per-1 kỳ * rate / (1 + rate*type) (số dư dạng ổn định
    /// như loanBalance, M7 lat 421).
    /// (Engine JS của repo sai chỗ này với type = 1 — xem báo cáo lát 56.)
    private func ipmtOf(rate: Double, per: Int, nper: Double, pv: Double, fv: Double, type: Double) -> Double {
        if type == 1, per == 1 { return 0 }
        if rate == 0 { return 0 }
        // Ky 1: so du sau 0 ky dung bang pv (nhu loanBalance).
        if per == 1 { return -pv * rate / (1 + rate * type) }
        guard rate > -1 else { return .nan }
        let qn = exp(-nper * log1p(rate))
        let back = exp((Double(per - 1) - nper) * log1p(rate))
        let bal = (pv + fv * qn - back * (pv + fv)) / (1 - qn)
        return -bal * rate / (1 + rate * type)
    }

    /// CUMIPMT/CUMPRINC(rate, nper, pv, start, end, type): tổng lãi / tổng gốc
    /// các kỳ start...end. rate ≤ 0, nper ≤ 0, pv ≤ 0, start < 1, end < start,
    /// end > nper hoặc type ngoài {0, 1} → #NUM! (như Excel 2016).
    private func cumulative(principal: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 6...6)
        let rate = try nm(a[0])
        let n = Int((try nm(a[1])).rounded(.towardZero))
        let pv = try nm(a[2])
        let start = Int((try nm(a[3])).rounded(.towardZero))
        let end = Int((try nm(a[4])).rounded(.towardZero))
        let type = Int((try nm(a[5])).rounded(.towardZero))
        guard rate > 0, n > 0, pv > 0, start >= 1, end >= start, end <= n, type == 0 || type == 1 else {
            throw fail(FormulaErrors.num)
        }
        var total = 0.0
        for per in start...end {
            let interest = ipmtOf(rate: rate, per: per, nper: Double(n), pv: pv, fv: 0, type: Double(type))
            guard interest.isFinite else { throw fail(FormulaErrors.num) }
            if principal {
                let payment = pmtOf(rate: rate, nper: Double(n), pv: pv, fv: 0, type: Double(type))
                guard payment.isFinite else { throw fail(FormulaErrors.num) }
                total += payment - interest
            } else {
                total += interest
            }
        }
        guard total.isFinite else { throw fail(FormulaErrors.num) }
        return .number(total)
    }

    /// EFFECT(rate, nper): lãi suất hiệu dụng năm. rate ≤ 0 hoặc nper < 1 → #NUM!.
    private func effect(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let rate = try nm(a[0])
        let n = (try nm(a[1])).rounded(.towardZero)
        guard rate > 0, n >= 1 else { throw fail(FormulaErrors.num) }
        let res = pow(1 + rate / n, n) - 1
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// NOMINAL(effect, nper): lãi suất danh nghĩa năm. effect ≤ 0 hoặc nper < 1 → #NUM!.
    private func nominal(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let eff = try nm(a[0])
        let n = (try nm(a[1])).rounded(.towardZero)
        guard eff > 0, n >= 1 else { throw fail(FormulaErrors.num) }
        let res = n * (pow(1 + eff, 1 / n) - 1)
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// FVSCHEDULE(principal, schedule): gốc nhân lần lượt (1 + lãi suất từng kỳ).
    /// Ô trống trong vùng lãi suất được bỏ qua; chữ không phải số → #VALUE!.
    private func fvSchedule(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        // M7 lat 414: schedule la luoi 0 hang -> #VALUE! (lat
        // 406); cot rong tran giu principal (lat 398).
        if isZeroRowGridArg(a[1]) { throw fail(FormulaErrors.value) }
        var result = try nm(a[0])
        for v in try grid(a[1]).flat {
            switch v {
            case .empty: continue
            case .error(let e): throw fail(e)
            case .number(let d): result *= 1 + d
            case .string:
                guard let d = number(v) else { throw fail(FormulaErrors.value) }
                result *= 1 + d
            // M7 lat 428: logic trong schedule (vung) bi bo qua nhu
            // ho NPV doc vung (Excel bo qua chu/logic/o trong trong
            // vung; loi van lan) — truoc day #VALUE! chan ca loi
            // that dung sau logic trong cung schedule.
            case .bool: continue
            }
            guard result.isFinite else { throw fail(FormulaErrors.num) }
        }
        return .number(result)
    }

    /// ISPMT(rate, per, nper, pv): lãi của kỳ `per` khi gốc trả đều.
    /// nper = 0 → #DIV/0! (Excel 2016 trả số cả khi per = 0, theo golden).
    private func ispmt(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...4)
        let rate = try nm(a[0]), per = try nm(a[1]), nper = try nm(a[2]), pv = try nm(a[3])
        guard nper != 0 else { throw fail(FormulaErrors.div0) }
        // Excel: per < 0 hoặc per > nper → #NUM! (per = nper → 0).
        guard per >= 0, per <= nper else { throw fail(FormulaErrors.num) }
        let res = pv * rate * (per / nper - 1)
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// MIRR(values, finance_rate, reinvest_rate): lãi suất nội bộ điều chỉnh.
    /// Cần ≥ 2 giá trị, ít nhất một dương và một âm, không thì #DIV/0!.
    /// Chữ/logic/ô trống trong vùng bị bỏ qua (như các hàm thống kê); lỗi lan truyền.
    private func mirr(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let vals = try orderStatsNumbers([a[0]])
        // M7 lat 414: values la luoi 0 hang -> #VALUE! (nhu IRR).
        if vals.isEmpty, isZeroRowGridArg(a[0]) { throw fail(FormulaErrors.value) }
        let fr = try nm(a[1]), rr = try nm(a[2])
        let n = vals.count
        guard n >= 2, vals.contains(where: { $0 > 0 }), vals.contains(where: { $0 < 0 }) else {
            throw fail(FormulaErrors.div0)
        }
        func npvAt(_ rate: Double, _ list: [Double]) -> Double {
            list.enumerated().reduce(0) { $0 + $1.element / pow(1 + rate, Double($1.offset + 1)) }
        }
        let pos = vals.map { $0 > 0 ? $0 : 0 }
        let neg = vals.map { $0 < 0 ? $0 : 0 }
        let fvPos = -npvAt(rr, pos) * pow(1 + rr, Double(n))
        let pvNeg = npvAt(fr, neg) * (1 + fr)
        guard pvNeg != 0, fvPos / pvNeg > 0 else { throw fail(FormulaErrors.num) }
        let res = pow(fvPos / pvNeg, 1 / Double(n - 1)) - 1
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// PDURATION(rate, pv, fv): số kỳ để đạt giá trị tương lai. rate/pv/fv ≤ 0 → #NUM!.
    private func pduration(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let rate = try nm(a[0]), pv = try nm(a[1]), fv = try nm(a[2])
        guard rate > 0, pv > 0, fv > 0 else { throw fail(FormulaErrors.num) }
        let res = (log(fv) - log(pv)) / log(1 + rate)
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// RRI(nper, pv, fv): lãi suất tương đương. nper ≤ 0 hoặc pv = 0 → #NUM!;
    /// lũy thừa không xác định (cơ số âm với mũ lẻ) → #NUM!.
    private func rri(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let nper = try nm(a[0]), pv = try nm(a[1]), fv = try nm(a[2])
        // Excel: RRI(0, ...) = #NUM! (golden batch5 ghi tu Excel 2016).
        guard nper > 0, pv != 0 else { throw fail(FormulaErrors.num) }
        let res = pow(fv / pv, 1 / nper) - 1
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// Số cho XNPV/XIRR: chữ số parse được thì lấy, chữ khác/logic/trống → #VALUE!.
    private func xnpvNumber(_ v: CellValue) throws -> Double {
        switch v {
        case .number(let d): return d
        case .string:
            guard let d = number(v) else { throw fail(FormulaErrors.value) }
            return d
        case .error(let e): throw fail(e)
        case .bool, .empty: throw fail(FormulaErrors.value)
        }
    }

    /// Ngày cho XNPV/XIRR: số serial lấy phần nguyên; chuỗi ngày parse theo ExcelDate.
    private func xnpvDate(_ v: CellValue) throws -> Int {
        switch v {
        case .number(let d): return Int(d.rounded(.down))
        case .string(let s):
            guard let p = ExcelDate.parse(s) else { throw fail(FormulaErrors.value) }
            return Int(p.rounded(.down))
        case .error(let e): throw fail(e)
        case .bool, .empty: throw fail(FormulaErrors.value)
        }
    }

    /// Cặp (tiền, ngày) cho XNPV/XIRR: hai vùng phải cùng số ô; ngày sau không
    /// được trước ngày đầu (ngày đầu = ngày của dòng tiền đầu tiên).
    private func xnpvPairs(values: [CellValue], dates: [CellValue]) throws -> ([Double], [Int]) {
        guard values.count == dates.count else { throw fail(FormulaErrors.num) }
        var cash: [Double] = [], when: [Int] = []
        for (v, d) in zip(values, dates) {
            cash.append(try xnpvNumber(v))
            when.append(try xnpvDate(d))
        }
        return (cash, when)
    }

    /// XNPV(rate, values, dates): NPV với ngày thực tế, chiết khấu (ngày - ngày đầu)/365.
    /// rate ≤ 0, số ô lệch nhau, hoặc ngày trước ngày đầu → #NUM!.
    private func xnpv(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        // M7 lat 414: values/dates la luoi 0 hang -> #VALUE!
        // truoc kiem lech so o #NUM! (lat 406).
        if isZeroRowGridArg(a[1]) || isZeroRowGridArg(a[2]) {
            throw fail(FormulaErrors.value)
        }
        let vg = try grid(a[1]), dg = try grid(a[2])
        guard vg.flat.count == dg.flat.count else { throw fail(FormulaErrors.num) }
        let rate = try nm(a[0])
        guard rate > 0 else { throw fail(FormulaErrors.num) }
        let (cash, when) = try xnpvPairs(values: vg.flat, dates: dg.flat)
        guard let d0 = when.first else { return .number(0) }
        guard !when.contains(where: { $0 < d0 }) else { throw fail(FormulaErrors.num) }
        var sum = 0.0
        for (v, d) in zip(cash, when) { sum += v / pow(1 + rate, Double(d - d0) / 365) }
        guard sum.isFinite else { throw fail(FormulaErrors.num) }
        return .number(sum)
    }

    /// XIRR(values, dates, [guess]): lãi suất nội bộ theo ngày thực tế.
    /// Excel 2016 dừng lặp sớm theo guess (golden batch 5: guess mặc định
    /// cho 1.4315411210060125, guess 0.5 cho 1.4315411299467087, trong khi
    /// nghiệm đúng là 1.4315411281303407; probe LO 24.2.7.2 lát 109 cho
    /// nghiệm đúng với mọi guess — LO hội tụ đầy đủ, Excel thì không):
    /// tái tạo bằng chia đôi trên [guess, guess+1], mở rộng gấp đôi bề rộng
    /// tới khi f đổi dấu, dừng khi bước Newton ước lượng |f/f'| < 1e-8
    /// (độ chính xác 0,000001% theo tài liệu Microsoft), tối đa 100 lần
    /// lặp — không hội tụ → #NUM!. Quy tắc dừng |f| < 2e-6 cũng khớp cả
    /// hai ca golden nhưng phụ thuộc thang tiền; |f/f'| không phụ thuộc
    /// thang nên được chọn. Không có cả dòng tiền âm lẫn dương, hoặc ngày
    /// trước ngày đầu → #NUM!.
    private func xirr(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...3)
        // M7 lat 414: values/dates la luoi 0 hang -> #VALUE!
        // truoc kiem lech so o #NUM! (lat 406).
        if isZeroRowGridArg(a[0]) || isZeroRowGridArg(a[1]) {
            throw fail(FormulaErrors.value)
        }
        let vg = try grid(a[0]), dg = try grid(a[1])
        guard vg.flat.count == dg.flat.count else { throw fail(FormulaErrors.num) }
        let guess = a.count >= 3 ? try nm(a[2]) : 0.1
        guard guess > -1 else { throw fail(FormulaErrors.num) }
        let (cash, when) = try xnpvPairs(values: vg.flat, dates: dg.flat)
        guard cash.contains(where: { $0 > 0 }), cash.contains(where: { $0 < 0 }) else {
            throw fail(FormulaErrors.num)
        }
        guard let d0 = when.first, !when.contains(where: { $0 < d0 }) else {
            throw fail(FormulaErrors.num)
        }
        func f(_ r: Double) -> Double {
            zip(cash, when).reduce(0) { $0 + $1.0 / pow(1 + r, Double($1.1 - d0) / 365) }
        }
        func df(_ r: Double) -> Double {
            zip(cash, when).reduce(0) { $0 - (Double($1.1 - d0) / 365) * $1.0 / pow(1 + r, Double($1.1 - d0) / 365 + 1) }
        }
        // Khoảng [guess, guess+1]; mở rộng gấp đôi bề rộng tới khi f đổi
        // dấu (lên trên khi cả hai đầu > 0, xuống dưới khi cả hai < 0).
        var lo = guess, hi = guess + 1
        var flo = f(lo), fhi = f(hi)
        guard flo.isFinite, fhi.isFinite else { throw fail(FormulaErrors.num) }
        if flo == 0 { return .number(lo) }
        if fhi == 0 { return .number(hi) }
        for _ in 0..<100 where flo * fhi > 0 {
            if fhi > 0 {
                hi += hi - lo
                guard hi < 1e10 else { throw fail(FormulaErrors.num) }
                fhi = f(hi)
            } else {
                let newLo = lo - (hi - lo)
                lo = newLo <= -1 ? -0.999999 : newLo
                flo = f(lo)
            }
            guard flo.isFinite, fhi.isFinite else { throw fail(FormulaErrors.num) }
            if flo == 0 { return .number(lo) }
            if fhi == 0 { return .number(hi) }
        }
        guard flo * fhi <= 0 else { throw fail(FormulaErrors.num) }
        // Chia đôi tối đa 100 lần (giới hạn của Excel); dừng khi bước
        // Newton ước lượng còn dưới 1e-8, hoặc khoảng đã hẹp tới 1e-15.
        for _ in 0..<100 {
            let mid = (lo + hi) / 2
            let fm = f(mid), dm = df(mid)
            guard fm.isFinite, dm.isFinite else { throw fail(FormulaErrors.num) }
            if fm == 0 { return .number(mid) }
            if dm != 0, abs(fm / dm) < 1e-8 { return .number(mid) }
            if hi - lo < 1e-15 { return .number(mid) }
            if fm * flo < 0 { hi = mid } else { lo = mid; flo = fm }
        }
        throw fail(FormulaErrors.num)
    }

    /// Tỉ giá cố định 1 EUR = … (Quy định (EC) 1103/97; đối chiếu probe LO lát 100).
    private static let euroRates: [String: Double] = [
        "EUR": 1.0, "ATS": 13.7603, "BEF": 40.3399, "DEM": 1.95583,
        "ESP": 166.386, "FIM": 5.94573, "FRF": 6.55957, "GRD": 340.750,
        "IEP": 0.787564, "ITL": 1936.27, "LUF": 40.3399, "NLG": 2.20371,
        "PTE": 200.482,
    ]

    /// Tiền tệ đích làm tròn về 0 chữ số thập phân (probe LO lát 100: 1 EUR →
    /// ESP 166, ITL 1936; GRD giữ 2: 1 EUR → 340.75). Còn lại 2 chữ số.
    private static let euroZeroDecimals: Set<String> = ["ESP", "ITL"]

    /// EUROCONVERT(number, source, target, [full_precision],
    /// [triangulation_precision]): đổi tiền theo tỉ giá cố định trước euro.
    /// Mã tiền tệ không phân biệt hoa/thường, không cắt khoảng trắng; mã lạ →
    /// #VALUE!. full_precision TRUE → không làm tròn; FALSE/vắng → làm tròn
    /// theo số thập phân của tiền đích. triangulation_precision: số chữ số
    /// thập phân của giá trị EUR trung gian khi đổi giữa hai đồng phi-EUR
    /// (probe LO lát 100: 100 DEM → FRF với tri=3 cho trung gian 51.129,
    /// không phải 3 chữ số có nghĩa như tài liệu Microsoft ghi); < 3 → #NUM!
    /// theo tài liệu Microsoft (LO trả #VALUE! — khác biệt đã biết, xem
    /// KNOWN_ORACLE_DIFFERENCES trong run_oracle.py). Cùng tiền tệ → trả
    /// nguyên số, không làm tròn. Nâng lên mảng theo quy tắc lát 96 (nhóm
    /// tài chính). Hàm còn thiếu duy nhất có thể cài ngoại tuyến; các hàm
    /// cần dữ liệu ngoài (STOCKHISTORY/IMAGE/WEBSERVICE/RTD/CUBE*/GETPIVOTDATA)
    /// và macro XLM (CALL/REGISTER.ID/GOTO/HALT) nằm ngoài phạm vi engine
    /// ngoại tuyến — engine trả #NAME? cho chúng như mọi tên hàm chưa biết.
    private func euroConvert(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...5)
        let number = try nm(a[0])
        let source = try tx(a[1]).uppercased()
        let target = try tx(a[2]).uppercased()
        guard let srcRate = Self.euroRates[source], let tgtRate = Self.euroRates[target] else {
            throw fail(FormulaErrors.value)
        }
        let fullPrecision = a.count >= 4 ? try bl(a[3]) : false
        var triangulation: Int?
        if a.count >= 5 {
            let tri = Int((try nm(a[4])).rounded(.towardZero))
            guard tri >= 3 else { throw fail(FormulaErrors.num) }
            triangulation = tri
        }
        guard source != target else { return .number(number) }
        var eur = source == "EUR" ? number : number / srcRate
        if let tri = triangulation, source != "EUR", target != "EUR" {
            eur = FormulaEvaluator.round(eur, digits: tri)
        }
        var res = target == "EUR" ? eur : eur * tgtRate
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        if !fullPrecision {
            res = FormulaEvaluator.round(res, digits: Self.euroZeroDecimals.contains(target) ? 0 : 2)
        }
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// DOLLARDE/DOLLARFR(price, fraction): đổi giữa giá thập phân và giá phân số
    /// (mẫu số `fraction`). fraction < 0 → #NUM!, fraction = 0 → #DIV/0!.
    private func dollarDeFr(toFraction: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let price = try nm(a[0])
        let fraction = (try nm(a[1])).rounded(.towardZero)
        guard fraction >= 0 else { throw fail(FormulaErrors.num) }
        guard fraction != 0 else { throw fail(FormulaErrors.div0) }
        let integer = price.rounded(.towardZero)
        let frac = abs(price - integer)
        // Thang chữ số = số chữ số thập phân của mẫu số (Excel/MS-XLSX):
        // mẫu số 1 và 10^k cũng chiếm đủ chữ số (DOLLARDE(1.02,1) = 1.2,
        // DOLLARDE(1.02,10) = 1.2) — ceil(log10) cho 0/1 ở các mốc này là sai.
        var digits = 1
        var scale = 10.0
        while scale <= fraction { digits += 1; scale *= 10 }
        let sign: Double = price == 0 ? 1 : (price > 0 ? 1 : -1)
        let res: Double
        if toFraction {
            res = integer + sign * (frac * fraction) / pow(10, Double(digits))
        } else {
            res = integer + sign * (frac * pow(10, Double(digits))) / fraction
        }
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    // MARK: Tài chính — khấu hao + chứng khoán (M7 lát 58, port từ
    // apps/sheet/formula-functions-financial.js, đối chiếu golden batch 5)

    /// Độ dài năm (ngày) cho basis = 1 theo JS yearLengthActual: cùng năm
    /// thì 366 nếu nhuận; khoảng ≤ 1 năm thì 366 nếu chứa 29/02; dài hơn
    /// thì trung bình độ dài các năm từ năm bắt đầu đến năm kết thúc.
    private static func yearLengthActual(start: Int, end: Int) -> Double {
        guard let cs = ExcelDate.civil(fromSerial: start), let ce = ExcelDate.civil(fromSerial: end) else { return 365 }
        if cs.year == ce.year { return ExcelDate.isLeap(cs.year) ? 366 : 365 }
        let withinOneYear = ce.year == cs.year + 1 && (ce.month < cs.month || (ce.month == cs.month && ce.day <= cs.day))
        if withinOneYear {
            if ExcelDate.isLeap(cs.year) && (cs.month < 2 || (cs.month == 2 && cs.day <= 29)) { return 366 }
            if ExcelDate.isLeap(ce.year) && (ce.month > 2 || (ce.month == 2 && ce.day == 29)) { return 366 }
            return 365
        }
        var total = 0, count = 0
        for y in cs.year...ce.year { total += ExcelDate.isLeap(y) ? 366 : 365; count += 1 }
        return Double(total) / Double(count)
    }

    /// Cơ sở đếm ngày cho nhóm chứng khoán (port từ JS dayBasis): trả
    /// (số ngày, độ dài năm). Dùng chung days360Value với DAYS360/YEARFRAC
    /// cho basis 0/4 (theo Microsoft Learn; JS lược quy tắc tháng 2 — xem
    /// báo cáo lát 48; các ca golden ở đây không chạm điểm khác nhau).
    private func dayBasis(start: Int, end: Int, basis: Int) throws -> (days: Double, year: Double) {
        switch basis {
        case 0, 4:
            guard let cs = ExcelDate.civil(fromSerial: start), let ce = ExcelDate.civil(fromSerial: end) else {
                throw fail(FormulaErrors.num)
            }
            return (Double(Self.days360Value(start: cs, end: ce, european: basis == 4)), 360)
        case 1:
            return (Double(end - start), Self.yearLengthActual(start: start, end: end))
        case 2:
            return (Double(end - start), 360)
        default: // 3
            return (Double(end - start), 365)
        }
    }

    /// Basis đếm ngày 0...4 (mặc định 0 khi bỏ trống); ngoài khoảng hoặc
    /// không nguyên → #NUM! (quy ước như YEARFRAC của Swift; JS cắt phần lẻ).
    private func basisValue(_ a: [FormulaExpr], _ idx: Int) throws -> Int {
        guard a.count > idx, a[idx] != .empty else { return 0 }
        let b = try nm(a[idx])
        let basis = Int(b.rounded(.towardZero))
        guard (0...4).contains(basis), b == Double(basis) else { throw fail(FormulaErrors.num) }
        return basis
    }

    /// Hai ngày (settle, maturity) đã cắt phần lẻ, theo thứ tự đối số.
    private func twoDates(_ a: [FormulaExpr]) throws -> (s: Int, m: Int) {
        (try dateArg(a[0]), try dateArg(a[1]))
    }

    /// Khấu hao số dư giảm dần cho một kỳ nguyên (dạng đóng, port từ JS
    /// ddbClosed): rate = factor/life; giá trị đầu kỳ và cuối kỳ theo lũy
    /// thừa; khấu hao kỳ không vượt quá (giá trị đầu kỳ − salvage), không âm.
    private static func ddbClosed(cost: Double, salvage: Double, life: Double, period: Int, factor: Double) -> Double {
        var rate = factor / life
        let oldValue: Double
        if rate >= 1 {
            rate = 1
            oldValue = period == 1 ? cost : 0
        } else {
            oldValue = cost * pow(1 - rate, Double(period - 1))
        }
        let newValue = cost * pow(1 - rate, Double(period))
        let d = newValue < salvage ? oldValue - salvage : oldValue - newValue
        return d < 0 ? 0 : d
    }

    /// DDB(cost, salvage, life, period, [factor]): khấu hao số dư giảm dần
    /// một kỳ; period làm tròn lên. period ≤ 0, > life, factor ≤ 0,
    /// cost/salvage < 0 hoặc life ≤ 0 → #NUM!.
    private func ddb(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...5)
        let cost = try nm(a[0]), salvage = try nm(a[1]), life = try nm(a[2]), periodRaw = try nm(a[3])
        let factor = (a.count == 5 && a[4] != .empty) ? try nm(a[4]) : 2
        guard cost >= 0, salvage >= 0, life > 0, periodRaw > 0, periodRaw <= life, factor > 0 else {
            throw fail(FormulaErrors.num)
        }
        return .number(Self.ddbClosed(cost: cost, salvage: salvage, life: life, period: Int(periodRaw.rounded(.up)), factor: factor))
    }

    /// SYD(cost, salvage, life, per): khấu hao tổng số năm.
    /// life ≤ 0, per ≤ 0, per > life, cost/salvage < 0 → #NUM!.
    private func syd(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...4)
        let cost = try nm(a[0]), salvage = try nm(a[1]), life = try nm(a[2]), per = try nm(a[3])
        guard life > 0, per > 0, per <= life, salvage >= 0, cost >= 0 else { throw fail(FormulaErrors.num) }
        let res = (cost - salvage) * (life - per + 1) * 2 / (life * (life + 1))
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// Lõi VDB (port từ JS vdbCore): cộng khấu hao từng kỳ nguyên từ 1 đến
    /// ceil(period); chuyển sang đường thẳng ngay khi khấu hao đường thẳng
    /// (phần còn lại / số kỳ còn lại theo life1) lớn hơn khấu hao giảm dần,
    /// rồi giữ nguyên mức đường thẳng đó; kỳ cuối nhân hệ số phần lẻ.
    private static func vdbCore(cost: Double, salvage: Double, life: Double, life1: Double, period: Double, factor: Double) -> Double {
        let intEnd = Int(period.rounded(.up))
        guard intEnd >= 1 else { return 0 } // kỳ 0 (start = 0 hoặc start = end) → không khấu hao
        var result = 0.0, straightLine = 0.0, remaining = cost - salvage, switched = false
        for i in 1...intEnd {
            let term: Double
            if !switched {
                let declining = ddbClosed(cost: cost, salvage: salvage, life: life, period: i, factor: factor)
                straightLine = remaining / (life1 - Double(i - 1))
                if straightLine > declining {
                    term = straightLine
                    switched = true
                } else {
                    term = declining
                    remaining -= declining
                }
            } else {
                term = straightLine
            }
            result += i == intEnd ? term * (period + 1 - Double(intEnd)) : term
        }
        return result
    }

    /// VDB(cost, salvage, life, start, end, [factor], [no_switch]): khấu hao
    /// số dư giảm dần có chuyển sang đường thẳng, trên khoảng kỳ start...end.
    /// start < 0, end < start, end > life, factor ≤ 0, cost/salvage < 0,
    /// life ≤ 0 → #NUM!. no_switch TRUE chỉ dùng khấu hao giảm dần thuần.
    private func vdb(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 5...7)
        let cost = try nm(a[0]), salvage = try nm(a[1]), life = try nm(a[2])
        let start = try nm(a[3]), end = try nm(a[4])
        let factor = (a.count >= 6 && a[5] != .empty) ? try nm(a[5]) : 2
        let noSwitch = (a.count == 7 && a[6] != .empty) ? try bl(a[6]) : false
        guard cost >= 0, salvage >= 0, life > 0, start >= 0, end >= start, end <= life, factor > 0 else {
            throw fail(FormulaErrors.num)
        }
        return .number(Self.vdbValue(cost: cost, salvage: salvage, life: life, start: start, end: end, factor: factor, noSwitch: noSwitch))
    }

    /// Phần VDB (port từ JS vdb): no_switch thì cộng trực tiếp từng kỳ
    /// (hệ số phần lẻ ở hai đầu); ngược lại trừ phần trước start rồi tính
    /// lại trên phần còn lại với đời còn lại (life − start) — khởi động
    /// lại số dư tại start như Excel (golden batch 5:
    /// VDB(2400,300,10,3.5,6.2) = 497.221632, khác hiệu tích lũy
    /// 501.94 của LibreOffice). M7 lát 380: bỏ "hiệu chỉnh start lẻ sau
    /// nửa life" của bản port JS (dịch cửa sổ [6.5,8] về [5,6.5], cho
    /// 220.20 thay vì 158.5446912) — không có golden nào đỡ, trái ngữ
    /// nghĩa khởi động lại mà golden chứng minh.
    private static func vdbValue(cost: Double, salvage: Double, life: Double, start: Double, end: Double, factor: Double, noSwitch: Bool) -> Double {
        let intStart = Int(start.rounded(.down)), intEnd = Int(end.rounded(.up))
        if noSwitch {
            var total = 0.0
            if intStart + 1 <= intEnd {
                for i in (intStart + 1)...intEnd {
                    var term = ddbClosed(cost: cost, salvage: salvage, life: life, period: i, factor: factor)
                    if i == intStart + 1 {
                        term *= min(end, Double(intStart + 1)) - start
                    } else if i == intEnd {
                        term *= end + 1 - Double(intEnd)
                    }
                    total += term
                }
            }
            return total
        }
        let costAfter = cost - vdbCore(cost: cost, salvage: salvage, life: life, life1: life, period: start, factor: factor)
        return vdbCore(cost: costAfter, salvage: salvage, life: life, life1: life - start, period: end - start, factor: factor)
    }

    /// DISC(settle, maturity, pr, redemption, [basis]): tỷ lệ chiết khấu.
    /// settle ≥ maturity, pr ≤ 0 hoặc redemption ≤ 0 → #NUM!.
    private func disc(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...5)
        let d = try twoDates(a)
        let pr = try nm(a[2]), red = try nm(a[3])
        let basis = try basisValue(a, 4)
        guard d.s < d.m, pr > 0, red > 0 else { throw fail(FormulaErrors.num) }
        let c = try dayBasis(start: d.s, end: d.m, basis: basis)
        let res = (red - pr) / red * c.year / c.days
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// INTRATE(settle, maturity, investment, redemption, [basis]): lãi suất
    /// của chứng khoán đầu tư toàn bộ. settle ≥ maturity, investment ≤ 0
    /// hoặc redemption ≤ 0 → #NUM!.
    private func intrate(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...5)
        let d = try twoDates(a)
        let inv = try nm(a[2]), red = try nm(a[3])
        let basis = try basisValue(a, 4)
        guard d.s < d.m, inv > 0, red > 0 else { throw fail(FormulaErrors.num) }
        let c = try dayBasis(start: d.s, end: d.m, basis: basis)
        let res = (red - inv) / inv * c.year / c.days
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// RECEIVED(settle, maturity, investment, discount, [basis]): số tiền
    /// nhận được khi đáo hạn. settle ≥ maturity, investment ≤ 0 hoặc
    /// discount ≤ 0 → #NUM!.
    private func received(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...5)
        let d = try twoDates(a)
        let inv = try nm(a[2]), discRate = try nm(a[3])
        let basis = try basisValue(a, 4)
        guard d.s < d.m, inv > 0, discRate > 0 else { throw fail(FormulaErrors.num) }
        let c = try dayBasis(start: d.s, end: d.m, basis: basis)
        let res = inv / (1 - discRate * c.days / c.year)
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// PRICEDISC(settle, maturity, discount, redemption, [basis]): giá của
    /// chứng khoán chiết khấu. settle ≥ maturity, discount ≤ 0 hoặc
    /// redemption ≤ 0 → #NUM!.
    private func priceDisc(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...5)
        let d = try twoDates(a)
        let discRate = try nm(a[2]), red = try nm(a[3])
        let basis = try basisValue(a, 4)
        guard d.s < d.m, discRate > 0, red > 0 else { throw fail(FormulaErrors.num) }
        let c = try dayBasis(start: d.s, end: d.m, basis: basis)
        let res = red - discRate * red * c.days / c.year
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// YIELDDISC(settle, maturity, pr, redemption, [basis]): lợi suất của
    /// chứng khoán chiết khấu. settle ≥ maturity, pr ≤ 0 hoặc
    /// redemption ≤ 0 → #NUM!.
    private func yieldDisc(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...5)
        let d = try twoDates(a)
        let pr = try nm(a[2]), red = try nm(a[3])
        let basis = try basisValue(a, 4)
        guard d.s < d.m, pr > 0, red > 0 else { throw fail(FormulaErrors.num) }
        let c = try dayBasis(start: d.s, end: d.m, basis: basis)
        let res = (red - pr) / pr * c.year / c.days
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// TBILLPRICE(settle, maturity, discount): giá tín phiếu kho bạc
    /// (mệnh giá 100). settle ≥ maturity, discount ≤ 0 hoặc quá 365 ngày
    /// giữa hai ngày → #NUM!.
    private func tbillPrice(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let d = try twoDates(a)
        let discRate = try nm(a[2])
        let dsm = d.m - d.s
        guard d.s < d.m, discRate > 0, dsm <= 365 else { throw fail(FormulaErrors.num) }
        return .number(100 * (1 - discRate * Double(dsm) / 360))
    }

    /// TBILLYIELD(settle, maturity, pr): lợi suất tín phiếu kho bạc.
    /// settle ≥ maturity, pr ≤ 0 hoặc quá 365 ngày → #NUM!.
    private func tbillYield(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let d = try twoDates(a)
        let pr = try nm(a[2])
        let dsm = d.m - d.s
        guard d.s < d.m, pr > 0, dsm <= 365 else { throw fail(FormulaErrors.num) }
        let res = (100 - pr) / pr * 360 / Double(dsm)
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// TBILLEQ(settle, maturity, discount): lợi suất tương đương trái phiếu
    /// của tín phiếu kho bạc. settle ≥ maturity, discount ≤ 0 hoặc quá 365
    /// ngày → #NUM!; quá 182 ngày dùng công thức bậc hai, nghiệm âm → #NUM!.
    private func tbillEq(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let d = try twoDates(a)
        let discRate = try nm(a[2])
        let dsm = d.m - d.s
        guard d.s < d.m, discRate > 0, dsm <= 365 else { throw fail(FormulaErrors.num) }
        if dsm <= 182 {
            let res = 365 * discRate / (360 - discRate * Double(dsm))
            guard res.isFinite else { throw fail(FormulaErrors.num) }
            return .number(res)
        }
        let price = (100 - discRate * 100 * Double(dsm) / 360) / 100
        let x = Double(dsm) / 365
        let radicand = x * x - (2 * x - 1) * (1 - 1 / price)
        guard radicand >= 0 else { throw fail(FormulaErrors.num) }
        let res = (-x + radicand.squareRoot()) / (x - 0.5)
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// ACCRINTM(issue, maturity, rate, [par], [basis]): lãi tích lũy của
    /// chứng khoán trả lãi khi đáo hạn. Cần ≥ 4 đối số (golden batch 5: 3 đối
    /// số → #VALUE!); par mặc định 1000. issue ≥ maturity, rate ≤ 0 hoặc
    /// par ≤ 0 → #NUM!.
    private func accrintm(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...5)
        let d = try twoDates(a)
        let rate = try nm(a[2])
        let par = a[3] != .empty ? try nm(a[3]) : 1000
        let basis = try basisValue(a, 4)
        guard d.s < d.m, rate > 0, par > 0 else { throw fail(FormulaErrors.num) }
        let c = try dayBasis(start: d.s, end: d.m, basis: basis)
        let res = par * rate * c.days / c.year
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// PRICEMAT/YIELDMAT: Excel dùng MỘT độ dài năm cho mọi khoảng khi
    /// basis = 1: lấy theo khoảng (issue, settle); các basis khác như dayBasis.
    private func maturityDayBasis(a: Int, b: Int, issue: Int, settle: Int, basis: Int) throws -> (days: Double, year: Double) {
        if basis == 1 {
            return (Double(b - a), Self.yearLengthActual(start: issue, end: settle))
        }
        return try dayBasis(start: a, end: b, basis: basis)
    }

    /// PRICEMAT(settle, maturity, issue, rate, yld, [basis]): giá chứng
    /// khoán trả lãi khi đáo hạn (mệnh giá 100). settle ≥ maturity,
    /// issue > settle, rate < 0 hoặc yld < 0 → #NUM!.
    private func priceMat(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 5...6)
        let s = try dateArg(a[0]), m = try dateArg(a[1]), i = try dateArg(a[2])
        let rate = try nm(a[3]), yld = try nm(a[4])
        let basis = try basisValue(a, 5)
        guard s < m, i <= s, rate >= 0, yld >= 0 else { throw fail(FormulaErrors.num) }
        let im = try maturityDayBasis(a: i, b: m, issue: i, settle: s, basis: basis)
        let iss = try maturityDayBasis(a: i, b: s, issue: i, settle: s, basis: basis)
        let sm = try maturityDayBasis(a: s, b: m, issue: i, settle: s, basis: basis)
        let res = (100 + im.days / im.year * rate * 100) / (1 + sm.days / sm.year * yld) - iss.days / iss.year * rate * 100
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// YIELDMAT(settle, maturity, issue, rate, pr, [basis]): lợi suất chứng
    /// khoán trả lãi khi đáo hạn. settle ≥ maturity, issue > settle,
    /// rate < 0 hoặc pr ≤ 0 → #NUM!.
    private func yieldMat(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 5...6)
        let s = try dateArg(a[0]), m = try dateArg(a[1]), i = try dateArg(a[2])
        let rate = try nm(a[3]), pr = try nm(a[4])
        let basis = try basisValue(a, 5)
        guard s < m, i <= s, rate >= 0, pr > 0 else { throw fail(FormulaErrors.num) }
        let im = try maturityDayBasis(a: i, b: m, issue: i, settle: s, basis: basis)
        let iss = try maturityDayBasis(a: i, b: s, issue: i, settle: s, basis: basis)
        let sm = try maturityDayBasis(a: s, b: m, issue: i, settle: s, basis: basis)
        let base = pr / 100 + iss.days / iss.year * rate
        let res = ((1 + im.days / im.year * rate) - base) / base * sm.year / sm.days
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    // MARK: Ngày coupon (COUP*)

    /// Đối số chung nhóm COUP*: (settlement, maturity, frequency, basis).
    /// frequency phải nguyên trong {1, 2, 4}; basis theo basisValue (0...4,
    /// mặc định 0, không nguyên → #NUM! — quy ước như YEARFRAC của Swift,
    /// Excel thì cắt phần lẻ). settlement ≥ maturity → #NUM!.
    private func couponArgs(_ a: [FormulaExpr]) throws -> (s: Int, m: Int, freq: Int, basis: Int) {
        try need(a, 3...4)
        let s = try dateArg(a[0]), m = try dateArg(a[1])
        let fRaw = try nm(a[2])
        let freq = Int(fRaw.rounded(.towardZero))
        guard [1, 2, 4].contains(freq), fRaw == Double(freq) else { throw fail(FormulaErrors.num) }
        let basis = try basisValue(a, 3)
        guard s >= 1, m >= 1, s < m else { throw fail(FormulaErrors.num) }
        return (s, m, freq, basis)
    }

    /// Ngày coupon lùi `k` kỳ khỏi maturity (k = 0 → chính maturity).
    /// Nếu maturity là ngày cuối tháng thì mọi ngày coupon đều là cuối tháng;
    /// ngược lại giữ nguyên ngày của maturity, kẹp vào độ dài tháng đích.
    /// Quy tắc cuối-tháng này khớp golden batch 7: maturity 2012-02-29 →
    /// PCD 2010-08-31 (không phải 2010-08-28 như EDATE lặp từng bước).
    private static func couponDate(maturity: ExcelDate.Civil, monthsPerCoupon: Int, periodsBack k: Int) -> Int? {
        let total = maturity.year * 12 + (maturity.month - 1) - k * monthsPerCoupon
        let y = total >= 0 ? total / 12 : -((11 - total) / 12)
        let m = total - y * 12 + 1
        guard y >= 1900 else { return nil }
        let eom = maturity.day == ExcelDate.daysInMonth(maturity.year, maturity.month)
        let d = eom ? ExcelDate.daysInMonth(y, m) : min(maturity.day, ExcelDate.daysInMonth(y, m))
        return ExcelDate.serial(year: y, month: m, day: d)
    }

    /// (pcd, ncd, số kỳ coupon trong (settlement, maturity]).
    /// pcd = ngày coupon lớn nhất ≤ settlement; ncd = ngày coupon nhỏ nhất
    /// > settlement (settlement đúng ngày coupon → pcd = settlement,
    /// ncd = kỳ tiếp theo). count = số ngày coupon trong (s, m].
    private static func couponBounds(settlement s: Int, maturity: ExcelDate.Civil, monthsPerCoupon mp: Int) -> (pcd: Int, ncd: Int, count: Int)? {
        guard let sc = ExcelDate.civil(fromSerial: s) else { return nil }
        func date(_ k: Int) -> Int? { couponDate(maturity: maturity, monthsPerCoupon: mp, periodsBack: k) }
        // Ước lượng từ chênh tháng rồi hiệu chỉnh cục bộ (sai số ≤ 1-2 kỳ).
        var k = max(0, ((maturity.year - sc.year) * 12 + (maturity.month - sc.month)) / mp)
        while let ck = date(k), ck > s { k += 1 }
        while k > 0, let prev = date(k - 1), prev <= s { k -= 1 }
        guard k >= 1, let pcd = date(k), let ncd = date(k - 1) else { return nil }
        return (pcd, ncd, k)
    }

    private func couponBoundsChecked(_ a: [FormulaExpr]) throws -> (pcd: Int, ncd: Int, count: Int, freq: Int, basis: Int) {
        let c = try couponArgs(a)
        guard let mc = ExcelDate.civil(fromSerial: c.m),
              let b = Self.couponBounds(settlement: c.s, maturity: mc, monthsPerCoupon: 12 / c.freq) else {
            throw fail(FormulaErrors.num)
        }
        return (b.pcd, b.ncd, b.count, c.freq, c.basis)
    }

    /// COUPPCD(settlement, maturity, frequency, [basis]): ngày coupon trước
    /// settlement (bằng settlement nếu settlement đúng ngày coupon).
    private func coupPcd(_ a: [FormulaExpr]) throws -> CellValue {
        .number(Double(try couponBoundsChecked(a).pcd))
    }

    /// COUPNCD(settlement, maturity, frequency, [basis]): ngày coupon sau
    /// settlement (kỳ tiếp theo nếu settlement đúng ngày coupon).
    private func coupNcd(_ a: [FormulaExpr]) throws -> CellValue {
        .number(Double(try couponBoundsChecked(a).ncd))
    }

    /// COUPNUM(settlement, maturity, frequency, [basis]): số kỳ coupon phải
    /// trả trong (settlement, maturity].
    private func coupNum(_ a: [FormulaExpr]) throws -> CellValue {
        .number(Double(try couponBoundsChecked(a).count))
    }

    /// COUPDAYBS(settlement, maturity, frequency, [basis]): số ngày từ đầu
    /// kỳ coupon tới settlement. basis 1/2/3 = ngày thực; basis 0/4 = 30/360
    /// (Mỹ/châu Âu) từ pcd tới settlement.
    private func coupDayBs(_ a: [FormulaExpr]) throws -> CellValue {
        let c = try couponArgs(a)
        guard let mc = ExcelDate.civil(fromSerial: c.m),
              let b = Self.couponBounds(settlement: c.s, maturity: mc, monthsPerCoupon: 12 / c.freq) else {
            throw fail(FormulaErrors.num)
        }
        switch c.basis {
        case 0, 4:
            guard let ps = ExcelDate.civil(fromSerial: b.pcd), let ss = ExcelDate.civil(fromSerial: c.s) else {
                throw fail(FormulaErrors.num)
            }
            return .number(Double(Self.days360Value(start: ps, end: ss, european: c.basis == 4)))
        default:
            return .number(Double(c.s - b.pcd))
        }
    }

    /// COUPDAYS(settlement, maturity, frequency, [basis]): số ngày trong kỳ
    /// coupon chứa settlement. basis 1 = ngày thực (ncd − pcd);
    /// basis 3 = 365/frequency; basis 0/2/4 = 360/frequency.
    private func coupDays(_ a: [FormulaExpr]) throws -> CellValue {
        let b = try couponBoundsChecked(a)
        switch b.basis {
        case 1: return .number(Double(b.ncd - b.pcd))
        case 3: return .number(365 / Double(b.freq))
        default: return .number(360 / Double(b.freq))
        }
    }

    /// COUPDAYSNC(settlement, maturity, frequency, [basis]): số ngày từ
    /// settlement tới ngày coupon tiếp theo. basis 1/2/3 = ngày thực;
    /// basis 0/4 = COUPDAYS − COUPDAYBS (không phải days360 trực tiếp —
    /// golden batch 7: COUPDAYSNC(2011-02-10, 2012-02-29, 2, 0) = 20 =
    /// 180 − 160, trong khi days360(2011-02-10, 2011-02-28) = 18).
    private func coupDaysNc(_ a: [FormulaExpr]) throws -> CellValue {
        let c = try couponArgs(a)
        guard let mc = ExcelDate.civil(fromSerial: c.m),
              let b = Self.couponBounds(settlement: c.s, maturity: mc, monthsPerCoupon: 12 / c.freq) else {
            throw fail(FormulaErrors.num)
        }
        switch c.basis {
        case 0, 4:
            guard let ps = ExcelDate.civil(fromSerial: b.pcd), let ss = ExcelDate.civil(fromSerial: c.s) else {
                throw fail(FormulaErrors.num)
            }
            let dayBs = Double(Self.days360Value(start: ps, end: ss, european: c.basis == 4))
            return .number(360 / Double(c.freq) - dayBs)
        default:
            return .number(Double(b.ncd - c.s))
        }
    }

    // MARK: Trái phiếu có coupon (M7 lát 60, golden batch 7)

    /// (a, e, n) chung cho PRICE/YIELD/DURATION/MDURATION: a = COUPDAYBS,
    /// e = COUPDAYS, n = COUPNUM theo basis. DSC nội bộ = e − a (không phải
    /// COUPDAYSNC độc lập — golden batch 7 basis 2/3: PRICE dùng DSC = 88 =
    /// 180 − 92 và 90.5 = 182.5 − 92, trong khi COUPDAYSNC độc lập cho 90).
    private static func bondCouponValues(settlement s: Int, maturity m: Int, freq: Int, basis: Int) -> (a: Double, e: Double, n: Int)? {
        guard let mc = ExcelDate.civil(fromSerial: m),
              let b = Self.couponBounds(settlement: s, maturity: mc, monthsPerCoupon: 12 / freq) else {
            return nil
        }
        let a: Double
        let e: Double
        switch basis {
        case 0, 4:
            guard let ps = ExcelDate.civil(fromSerial: b.pcd), let ss = ExcelDate.civil(fromSerial: s) else { return nil }
            a = Double(Self.days360Value(start: ps, end: ss, european: basis == 4))
            e = 360 / Double(freq)
        case 1:
            a = Double(s - b.pcd)
            e = Double(b.ncd - b.pcd)
        case 2:
            a = Double(s - b.pcd)
            e = 360 / Double(freq)
        default: // 3
            a = Double(s - b.pcd)
            e = 365 / Double(freq)
        }
        return (a, e, b.count)
    }

    /// PRICE core (mệnh giá 100): chiết khấu từng coupon theo
    /// (DSC/E + k − 1) kỳ, trừ lãi tích lũy cpn × A/E.
    /// N = 1: (redemption + cpn) / (1 + y × DSC/E) − cpn × A/E.
    private static func bondPriceCore(a: Double, e: Double, n: Int, rate: Double, yld: Double, redemp: Double, freq: Int) -> Double {
        let f = Double(freq)
        let cpn = 100 * rate / f
        let y = yld / f
        let t0 = (e - a) / e
        if n == 1 {
            return (redemp + cpn) / (1 + y * t0) - cpn * (a / e)
        }
        var total = 0.0
        for k in 1...n {
            total += cpn / pow(1 + y, t0 + Double(k) - 1)
        }
        total += redemp / pow(1 + y, t0 + Double(n) - 1)
        return total - cpn * (a / e)
    }

    /// Đạo hàm của PRICE theo yld (cho Newton của YIELD).
    private static func bondPriceDeriv(a: Double, e: Double, n: Int, rate: Double, yld: Double, redemp: Double, freq: Int) -> Double {
        let f = Double(freq)
        let cpn = 100 * rate / f
        let y = yld / f
        let t0 = (e - a) / e
        if n == 1 {
            return -(redemp + cpn) * (t0 / f) / pow(1 + y * t0, 2)
        }
        var d = 0.0
        for k in 1...n {
            d += -cpn * (t0 + Double(k) - 1) / f / pow(1 + y, t0 + Double(k))
        }
        d += -redemp * (t0 + Double(n) - 1) / f / pow(1 + y, t0 + Double(n))
        return d
    }

    /// Đối số chung PRICE/YIELD: (settlement, maturity, rate, yld/pr,
    /// redemption, frequency, [basis]).
    private func bondPriceArgs(_ a: [FormulaExpr]) throws -> (s: Int, m: Int, rate: Double, y2: Double, red: Double, freq: Int, basis: Int) {
        try need(a, 6...7)
        let s = try dateArg(a[0]), m = try dateArg(a[1])
        let rate = try nm(a[2]), y2 = try nm(a[3]), red = try nm(a[4])
        let fRaw = try nm(a[5])
        let freq = Int(fRaw.rounded(.towardZero))
        guard [1, 2, 4].contains(freq), fRaw == Double(freq) else { throw fail(FormulaErrors.num) }
        let basis = try basisValue(a, 6)
        return (s, m, rate, y2, red, freq, basis)
    }

    /// PRICE(settlement, maturity, rate, yld, redemption, frequency, [basis]).
    /// settlement ≥ maturity, rate < 0, yld < 0, redemption ≤ 0 → #NUM!.
    private func bondPrice(_ a: [FormulaExpr]) throws -> CellValue {
        let b = try bondPriceArgs(a)
        guard b.s < b.m, b.rate >= 0, b.y2 >= 0, b.red > 0,
              let v = Self.bondCouponValues(settlement: b.s, maturity: b.m, freq: b.freq, basis: b.basis) else {
            throw fail(FormulaErrors.num)
        }
        let res = Self.bondPriceCore(a: v.a, e: v.e, n: v.n, rate: b.rate, yld: b.y2, redemp: b.red, freq: b.freq)
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// YIELD(settlement, maturity, rate, pr, redemption, frequency, [basis]):
    /// giải PRICE(yld) = pr bằng Newton (đạo hàm giải tích) + chia đôi dự
    /// phòng trên (−frequency, +∞), mẫu XIRR lát 56.
    /// settlement ≥ maturity, rate < 0, pr ≤ 0, redemption ≤ 0 → #NUM!.
    private func bondYield(_ a: [FormulaExpr]) throws -> CellValue {
        let b = try bondPriceArgs(a)
        let pr = b.y2
        guard b.s < b.m, b.rate >= 0, pr > 0, b.red > 0,
              let v = Self.bondCouponValues(settlement: b.s, maturity: b.m, freq: b.freq, basis: b.basis) else {
            throw fail(FormulaErrors.num)
        }
        let f = Double(b.freq)
        func fn(_ yld: Double) -> Double {
            Self.bondPriceCore(a: v.a, e: v.e, n: v.n, rate: b.rate, yld: yld, redemp: b.red, freq: b.freq) - pr
        }
        var yld = 0.1
        for _ in 0..<100 {
            let fv = fn(yld)
            guard fv.isFinite else { throw fail(FormulaErrors.num) }
            if abs(fv) < 1e-12 { return .number(yld) }
            let d = Self.bondPriceDeriv(a: v.a, e: v.e, n: v.n, rate: b.rate, yld: yld, redemp: b.red, freq: b.freq)
            guard d.isFinite, d != 0 else { break }
            let next = yld - fv / d
            guard next.isFinite, next > -f + 1e-9 else { break }
            if abs(next - yld) < 1e-13 { return .number(next) }
            yld = next
        }
        var lo = -f + 1e-9, hi = 1.0
        let flo = fn(lo)
        guard flo.isFinite, flo > 0 else { throw fail(FormulaErrors.num) }
        if flo == 0 { return .number(lo) }
        while fn(hi) > 0, hi < 1e6 { hi *= 2 }
        guard fn(hi) <= 0 else { throw fail(FormulaErrors.num) }
        for _ in 0..<200 {
            let mid = (lo + hi) / 2
            let fm = fn(mid)
            guard fm.isFinite else { throw fail(FormulaErrors.num) }
            if abs(fm) < 1e-12 || hi - lo < 1e-13 { return .number(mid) }
            if fm > 0 { lo = mid } else { hi = mid }
        }
        return .number((lo + hi) / 2)
    }

    /// Macaulay duration: thời gian tới mỗi dòng tiền = (t0 + k − 1)/freq
    /// với t0 = min(DSC/E, 1) — kỳ coupon đầu dài tối đa 1 kỳ (basis 3 năm
    /// nhuận cho DSC/E = 366/365 > 1; golden batch 7). Mẫu số là giá bẩn
    /// (tổng PV không trừ lãi tích lũy); hệ số (1+y)^t0 chung nên triệt tiêu.
    private static func bondDurationCore(a: Double, e: Double, n: Int, coupon: Double, yld: Double, freq: Int) -> Double {
        let f = Double(freq)
        let cpn = 100 * coupon / f
        let y = yld / f
        let t0 = min((e - a) / e, 1)
        var num = 0.0, den = 0.0
        for k in 1...n {
            let t = (t0 + Double(k) - 1) / f
            let pv = cpn / pow(1 + y, t0 + Double(k) - 1)
            num += t * pv
            den += pv
        }
        let tN = (t0 + Double(n) - 1) / f
        let pvN = 100 / pow(1 + y, t0 + Double(n) - 1)
        num += tN * pvN
        den += pvN
        return num / den
    }

    /// Đối số chung DURATION/MDURATION: (settlement, maturity, coupon, yld,
    /// frequency, [basis]).
    private func bondDurationArgs(_ a: [FormulaExpr]) throws -> (s: Int, m: Int, coupon: Double, yld: Double, freq: Int, basis: Int) {
        try need(a, 5...6)
        let s = try dateArg(a[0]), m = try dateArg(a[1])
        let coupon = try nm(a[2]), yld = try nm(a[3])
        let fRaw = try nm(a[4])
        let freq = Int(fRaw.rounded(.towardZero))
        guard [1, 2, 4].contains(freq), fRaw == Double(freq) else { throw fail(FormulaErrors.num) }
        let basis = try basisValue(a, 5)
        return (s, m, coupon, yld, freq, basis)
    }

    /// DURATION(settlement, maturity, coupon, yld, frequency, [basis]).
    /// settlement ≥ maturity, coupon < 0, yld < 0 → #NUM!.
    private func bondDuration(_ a: [FormulaExpr]) throws -> CellValue {
        let b = try bondDurationArgs(a)
        guard b.s < b.m, b.coupon >= 0, b.yld >= 0,
              let v = Self.bondCouponValues(settlement: b.s, maturity: b.m, freq: b.freq, basis: b.basis) else {
            throw fail(FormulaErrors.num)
        }
        let res = Self.bondDurationCore(a: v.a, e: v.e, n: v.n, coupon: b.coupon, yld: b.yld, freq: b.freq)
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// MDURATION = DURATION / (1 + yld/frequency).
    private func bondMDuration(_ a: [FormulaExpr]) throws -> CellValue {
        let b = try bondDurationArgs(a)
        guard b.s < b.m, b.coupon >= 0, b.yld >= 0,
              let v = Self.bondCouponValues(settlement: b.s, maturity: b.m, freq: b.freq, basis: b.basis) else {
            throw fail(FormulaErrors.num)
        }
        let res = Self.bondDurationCore(a: v.a, e: v.e, n: v.n, coupon: b.coupon, yld: b.yld, freq: b.freq) / (1 + b.yld / Double(b.freq))
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// 30/360 riêng cho ACCRINT: kẹp ngày về 30, không cuộn sang tháng sau
    /// như DAYS360-US (golden: ngày (2008-03-01, 2008-08-31) = 179 chứ không
    /// phải 180). Basis 0 giữ quy tắc cuối-tháng-2 → 30; basis 4 (EU) không.
    private static func days360Bond(start: ExcelDate.Civil, end: ExcelDate.Civil, european: Bool) -> Int {
        func lastDayOfFeb(_ c: ExcelDate.Civil) -> Bool {
            c.month == 2 && (c.day == ExcelDate.daysInMonth(c.year, 2) || (c.year == 1900 && c.day == 29))
        }
        var (y1, m1, d1) = (start.year, start.month, start.day)
        var (y2, m2, d2) = (end.year, end.month, end.day)
        if !european, lastDayOfFeb(start) { d1 = 30 } else if d1 == 31 { d1 = 30 }
        if !european, lastDayOfFeb(end) { d2 = 30 } else if d2 == 31 { d2 = 30 }
        return (y2 - y1) * 360 + (m2 - m1) * 30 + (d2 - d1)
    }

    /// calc_method của ACCRINT: TRUE (mặc định) = tính từ issue,
    /// FALSE = tính từ first_interest. Golden batch 7 cho thấy FALSE cho
    /// cùng kết quả với TRUE khi settlement > first_interest (58.15217 cho
    /// cả hai) nên tham số chỉ được đọc để kiểm lỗi, không ảnh hưởng kết quả.
    private func accrintCalcMethod(_ a: [FormulaExpr]) throws {
        guard a.count > 7, a[7] != .empty else { return }
        let v = try sc(a[7])
        if case .string = v {
            guard bool(v) != nil else { throw fail(FormulaErrors.value) }
        } else if let n = number(v) {
            guard n == 0 || n == 1 else { throw fail(FormulaErrors.num) }
        } else {
            throw fail(FormulaErrors.value)
        }
    }

    /// ACCRINT(issue, first_interest, settlement, rate, par, frequency,
    /// [basis], [calc_method]): lãi tích lũy = par × rate/frequency × Σ A_i/NL_i
    /// trên lưới kỳ coupon neo ở first_interest (EDATE + quy tắc cuối tháng
    /// như COUP*). Kỳ đầy đủ trong [issue, settlement] đóng góp đúng 1;
    /// kỳ lẻ (đầu/cuối) đóng góp A/NL_đầu — NL của kỳ đầu tiên, không phải
    /// của từng kỳ (golden: settlement sau first_interest, basis 1:
    /// 183/184 + 31/184 = 214/184, không phải 183/184 + 31/181).
    /// NL: basis 1 = ngày thực trong kỳ; basis 3 = 365/frequency;
    /// còn lại 360/frequency. A: basis 1/2/3 = ngày thực; basis 0/4 = 30/360
    /// kiểu bond (days360Bond). rate ≤ 0, par ≤ 0, settlement ≤ issue,
    /// first_interest ≤ issue → #NUM!.
    private func accrint(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 6...8)
        let issue = try dateArg(a[0]), first = try dateArg(a[1]), settl = try dateArg(a[2])
        let rate = try nm(a[3]), par = try nm(a[4])
        let fRaw = try nm(a[5])
        let freq = Int(fRaw.rounded(.towardZero))
        guard [1, 2, 4].contains(freq), fRaw == Double(freq) else { throw fail(FormulaErrors.num) }
        let basis = try basisValue(a, 6)
        try accrintCalcMethod(a)
        guard rate > 0, par > 0, settl > issue, first > issue,
              let fc = ExcelDate.civil(fromSerial: first) else {
            throw fail(FormulaErrors.num)
        }
        let mp = 12 / freq
        func cdate(_ j: Int) -> Int? { Self.couponDate(maturity: fc, monthsPerCoupon: mp, periodsBack: -j) }
        // Kỳ đầu tiên chứa issue (j ≤ 0, đi lùi từ first_interest).
        var j = 0
        while let d0 = cdate(j), d0 > issue { j -= 1 }
        guard cdate(j) != nil else { throw fail(FormulaErrors.num) }
        var periods: [(Int, Int)] = []
        var jj = j
        while let d0 = cdate(jj), let d1 = cdate(jj + 1) {
            if d0 >= settl { break }
            periods.append((d0, d1))
            jj += 1
            guard jj < 10000 else { throw fail(FormulaErrors.num) }
        }
        guard !periods.isEmpty else { throw fail(FormulaErrors.num) }
        func dayCount(_ x: Int, _ y: Int) -> Double {
            if basis == 1 || basis == 2 || basis == 3 { return Double(y - x) }
            guard let cx = ExcelDate.civil(fromSerial: x), let cy = ExcelDate.civil(fromSerial: y) else { return 0 }
            return Double(Self.days360Bond(start: cx, end: cy, european: basis == 4))
        }
        func periodLen(_ d0: Int, _ d1: Int) -> Double {
            if basis == 1 { return Double(d1 - d0) }
            if basis == 3 { return 365 / Double(freq) }
            return 360 / Double(freq)
        }
        let firstLen = periodLen(periods[0].0, periods[0].1)
        var total = 0.0
        for (d0, d1) in periods {
            let lo = max(issue, d0), hi = min(settl, d1)
            guard hi > lo else { continue }
            if lo == d0 && hi == d1 {
                total += 1
            } else {
                total += dayCount(lo, hi) / firstLen
            }
        }
        let res = par * rate / Double(freq) * total
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    // MARK: Khấu hao Pháp (M7 lát 61, golden batch 7)

    /// Đối số chung AMORLINC/AMORDEGRC: (cost, purchase, first, salvage,
    /// period, rate, [basis]). Theo engine JS: cost ≥ 0, 0 ≤ salvage ≤ cost,
    /// period ≥ 0 (cắt phần lẻ), rate > 0, first ≥ purchase; basis mặc định 0,
    /// nguyên trong 0...4, basis 2 → #NUM! (Excel không cho basis 2 ở đây).
    /// Basis không nguyên → #NUM! (quy ước như YEARFRAC của Swift; JS cắt lẻ).
    private func amorArgs(_ a: [FormulaExpr]) throws -> (cost: Double, purchase: Int, first: Int, salvage: Double, period: Int, rate: Double, basis: Int) {
        try need(a, 6...7)
        let cost = try nm(a[0])
        let purchase = try dateArg(a[1]), first = try dateArg(a[2])
        let salvage = try nm(a[3])
        let periodRaw = try nm(a[4])
        let rate = try nm(a[5])
        let basis = try basisValue(a, 6)
        guard cost >= 0, salvage >= 0, salvage <= cost, periodRaw >= 0, rate > 0,
              basis != 2, first >= purchase else {
            throw fail(FormulaErrors.num)
        }
        return (cost, purchase, first, salvage, Int(periodRaw.rounded(.towardZero)), rate, basis)
    }

    /// YEARFRAC nội bộ cho AMOR*: purchase ≤ first nên frac ≥ 0.
    private func amorYearFrac(purchase: Int, first: Int, basis: Int) throws -> Double {
        guard case .number(let f) = try yearfrac([.number(Double(purchase)), .number(Double(first)), .number(Double(basis))]) else {
            throw fail(FormulaErrors.num)
        }
        return f
    }

    /// AMORLINC(cost, purchase, first, salvage, period, rate, [basis]):
    /// khấu hao tuyến tính kiểu Pháp. Kỳ 0 = YEARFRAC(purchase, first, basis)
    /// × rate × cost; các kỳ đầy đủ = cost × rate; kỳ cuối lấy phần còn lại
    /// (cost − salvage − firstDep − oneRate × full); sau đó 0. Port engine JS
    /// (formula-functions-securities.js), đối chiếu golden Excel 2016 batch 7.
    private func amorLinc(_ a: [FormulaExpr]) throws -> CellValue {
        let g = try amorArgs(a)
        guard g.cost > 0 else { return .number(0) } // cost = 0 → mọi kỳ đều 0 (tránh 0/0)
        let oneRate = g.cost * g.rate
        let frac = try amorYearFrac(purchase: g.purchase, first: g.first, basis: g.basis)
        let firstDep = frac * g.rate * g.cost
        let full = Int(((g.cost - g.salvage - firstDep) / oneRate).rounded(.towardZero))
        if g.period == 0 { return .number(firstDep) }
        if g.period <= full { return .number(oneRate) }
        if g.period == full + 1 {
            return .number(g.cost - g.salvage - oneRate * Double(full) - firstDep)
        }
        return .number(0)
    }

    /// AMORDEGRC(cost, purchase, first, salvage, period, rate, [basis]):
    /// khấu hao giảm dần kiểu Pháp, làm tròn từng kỳ theo Math.round (nửa lên;
    /// mọi giá trị ≥ 0 nên .rounded() của Swift trùng JS). Hệ số theo
    /// 1/rate: < 3 → 1, < 4 → 1.5, ≤ 6 → 2, còn lại 2.5. Kỳ 0 =
    /// round(frac × rate × cost); mỗi kỳ sau round(rate × cost còn lại); khi
    /// vượt salvage: kỳ áp chót lấy round(cost × 0.5), các kỳ sau 0.
    /// Port engine JS, đối chiếu golden Excel 2016 batch 7.
    private func amorDegrc(_ a: [FormulaExpr]) throws -> CellValue {
        let g = try amorArgs(a)
        let life = 1 / g.rate
        let coeff: Double = life < 3 ? 1 : life < 4 ? 1.5 : life <= 6 ? 2 : 2.5
        let rate = g.rate * coeff
        let frac = try amorYearFrac(purchase: g.purchase, first: g.first, basis: g.basis)
        var nRate = (frac * rate * g.cost).rounded()
        if g.period == 0 { return .number(nRate) }
        var cost = g.cost - nRate
        var rest = cost - g.salvage
        for n in 0..<g.period {
            nRate = (rate * cost).rounded()
            if nRate == 0 { return .number(0) } // không khấu hao thêm được nữa; các kỳ sau cũng 0
            rest -= nRate
            if rest < 0 {
                return .number(g.period - n <= 1 ? (cost * 0.5).rounded() : 0)
            }
            cost -= nRate
        }
        return .number(nRate)
    }

    // MARK: Trái phiếu kỳ lẻ + khấu hao đường thẳng (M7 lát 62)
    // ODDFPRICE/ODDFYIELD/ODDLPRICE/ODDLYIELD + SLN: hoàn tất nhóm tài chính
    // Excel 2016. ODDF* theo công thức tài liệu Microsoft (vd ODDFPRICE
    // basis 1 = 113.59771747407883; kỳ dài: chia kỳ lẻ thành các kỳ giả
    // quasi-coupon). ODDL* port engine JS (formula-functions-securities.js),
    // đối chiếu golden Excel 2016 batch 9 (16 ca). SLN đối chiếu LibreOffice
    // 24.2.7.2. Lưu ý: LibreOffice 24.2 KHÔNG tính được ODDFPRICE/ODDFYIELD
    // (trả #VALUE! với mọi đối số hợp lệ) nên ODDF* đối chiếu bằng ví dụ
    // Microsoft + gói `formulas` 1.3.4 (29/31 ca wide; 2 ca ODDL basis 1
    // lệch do `formulas` dùng phân số năm khác Excel — golden batch 9 thắng).
    // Quy ước lỗi: yld ≤ 0 hoặc redemption ≤ 0 → #NUM! ở nhóm ODD* (theo
    // `formulas`/ODF; tài liệu Microsoft chỉ ghi yld < 0 — chờ xác nhận
    // bằng Excel thật ở #11).

    /// Số ngày theo basis: 0/4 = 30/360 (Mỹ/châu Âu), còn lại = ngày thực.
    private static func oddDayCount(start: Int, end: Int, basis: Int) -> Double {
        switch basis {
        case 0, 4:
            guard let s = ExcelDate.civil(fromSerial: start),
                  let e = ExcelDate.civil(fromSerial: end) else { return .nan }
            return Double(Self.days360Value(start: s, end: e, european: basis == 4))
        default:
            return Double(end - start)
        }
    }

    /// (pcd, ncd, số ngày coupon trong (settlement, anchor]) trên lưới neo ở
    /// `anchor` (ngày coupon), bước `monthsPerCoupon` tháng, quy tắc cuối
    /// tháng theo anchor — bản tổng quát của couponBounds (neo ở maturity).
    private static func oddGridBounds(settlement s: Int, anchor: ExcelDate.Civil, monthsPerCoupon mp: Int) -> (pcd: Int, ncd: Int, count: Int)? {
        guard let sc = ExcelDate.civil(fromSerial: s) else { return nil }
        func date(_ k: Int) -> Int? { couponDate(maturity: anchor, monthsPerCoupon: mp, periodsBack: k) }
        var k = max(0, ((anchor.year - sc.year) * 12 + (anchor.month - sc.month)) / mp)
        while let ck = date(k), ck > s { k += 1 }
        while k > 0, let prev = date(k - 1), prev <= s { k -= 1 }
        guard k >= 1, let pcd = date(k), let ncd = date(k - 1) else { return nil }
        return (pcd, ncd, k)
    }

    /// E = số ngày trong kỳ coupon chuẩn: basis 1 = ncd − pcd trên lưới neo
    /// ở first coupon; basis 0/2/4 = 360/frequency; basis 3 = 365/frequency.
    private static func oddPeriodE(settlement s: Int, firstCoupon fc: Int, freq: Int, basis: Int) -> Double {
        switch basis {
        case 1:
            guard let fcc = ExcelDate.civil(fromSerial: fc),
                  let b = Self.oddGridBounds(settlement: s, anchor: fcc, monthsPerCoupon: 12 / freq) else { return .nan }
            return Double(b.ncd - b.pcd)
        case 3:
            return 365 / Double(freq)
        default:
            return 360 / Double(freq)
        }
    }

    /// Đối số chung ODDF*: (settlement, maturity, issue, first_coupon, rate,
    /// yld/pr, redemption, frequency, [basis]).
    private func oddfArgs(_ a: [FormulaExpr]) throws -> (s: Int, m: Int, issue: Int, fc: Int, rate: Double, y2: Double, red: Double, freq: Int, basis: Int) {
        try need(a, 8...9)
        let s = try dateArg(a[0]), m = try dateArg(a[1]), issue = try dateArg(a[2]), fc = try dateArg(a[3])
        let rate = try nm(a[4]), y2 = try nm(a[5]), red = try nm(a[6])
        let fRaw = try nm(a[7])
        let freq = Int(fRaw.rounded(.towardZero))
        guard [1, 2, 4].contains(freq), fRaw == Double(freq) else { throw fail(FormulaErrors.num) }
        let basis = try basisValue(a, 8)
        return (s, m, issue, fc, rate, y2, red, freq, basis)
    }

    /// Giá ODDF kỳ đầu NGẮN (DFC < E): coupon đầu thu hẹp theo DFC/E, các
    /// coupon sau đầy đủ; chiết khấu theo (DSC/E + k − 1) kỳ, trừ lãi tích
    /// lũy cpn × A/E. A/DSC/DFC đo từ issue (đầu kỳ lẻ); E neo ở first coupon.
    private static func oddfShortValue(s: Int, m: Int, issue: Int, fc: Int, rate: Double, yld: Double, redemp: Double, freq: Int, basis: Int) -> Double {
        let f = Double(freq)
        let cpn = 100 * rate / f
        let y = yld / f
        let e = Self.oddPeriodE(settlement: s, firstCoupon: fc, freq: freq, basis: basis)
        let a = Self.oddDayCount(start: issue, end: s, basis: basis)
        let dsc = Self.oddDayCount(start: s, end: fc, basis: basis)
        let dfc = Self.oddDayCount(start: issue, end: fc, basis: basis)
        guard let mc = ExcelDate.civil(fromSerial: m),
              let n = Self.couponBounds(settlement: s, maturity: mc, monthsPerCoupon: 12 / freq)?.count else { return .nan }
        let t0 = dsc / e
        var total = redemp / pow(1 + y, Double(n - 1) + t0)
        total += cpn * (dfc / e) / pow(1 + y, t0)
        if n >= 2 {
            for k in 2...n {
                total += cpn / pow(1 + y, Double(k - 1) + t0)
            }
        }
        total -= cpn * (a / e)
        return total
    }

    /// Giá ODDF kỳ đầu DÀI (DFC ≥ E): kỳ lẻ chia thành NC kỳ giả
    /// (quasi-coupon) bước theo lưới coupon. Coupon đầu = cpn × Σ(DCi/NLi);
    /// lãi tích lũy = cpn × Σ(Ai/NLi); chiết khấu dịch thêm Nq kỳ giả
    /// nguyên giữa settlement và first coupon. N = số coupon trong
    /// (first_coupon, maturity] (không tính coupon đầu).
    private static func oddfLongValue(s: Int, m: Int, issue: Int, fc: Int, rate: Double, yld: Double, redemp: Double, freq: Int, basis: Int) -> Double {
        let mp = 12 / freq
        guard let fcc = ExcelDate.civil(fromSerial: fc),
              let mc = ExcelDate.civil(fromSerial: m) else { return .nan }
        let f = Double(freq)
        let cpn = 100 * rate / f
        let y = yld / f
        let e = Self.oddPeriodE(settlement: s, firstCoupon: fc, freq: freq, basis: basis)
        // Biên kỳ giả tăng dần: issue, các ngày lưới trong (issue, fc), fc.
        var bounds = [issue]
        var k = 1
        while let d = Self.couponDate(maturity: fcc, monthsPerCoupon: mp, periodsBack: k), d > issue {
            bounds.append(d)
            k += 1
            guard k <= 10000 else { return .nan }
        }
        bounds = [issue] + bounds.dropFirst().reversed() + [fc]
        let nc = bounds.count - 1
        // NLi của kỳ giả đầu (basis 1): độ dài đầy đủ của kỳ lưới kết thúc ở b[1].
        let nl1: Double = {
            if basis != 1 { return e }
            guard let q = Self.couponDate(maturity: fcc, monthsPerCoupon: mp, periodsBack: nc) else { return .nan }
            return Self.oddDayCount(start: q, end: bounds[1], basis: basis)
        }()
        var dcSum = 0.0, aiSum = 0.0
        for i in 1...nc {
            let nl: Double = basis == 1 ? (i == 1 ? nl1 : Self.oddDayCount(start: bounds[i - 1], end: bounds[i], basis: basis)) : e
            let actualLen: Double = i == 1
                ? max(0, Self.oddDayCount(start: issue, end: bounds[1], basis: basis))
                : Self.oddDayCount(start: bounds[i - 1], end: bounds[i], basis: basis)
            let dc: Double = i == 1 ? actualLen : nl
            dcSum += dc / nl
            let ai: Double
            if s <= bounds[i - 1] {
                ai = 0
            } else if s >= bounds[i] {
                ai = actualLen
            } else {
                ai = Self.oddDayCount(start: bounds[i - 1], end: s, basis: basis)
            }
            aiSum += ai / nl
        }
        // Nq: số kỳ giả nguyên giữa settlement và first coupon; DSC: ngày
        // settlement → ngày coupon lưới kế tiếp (quasi), theo đúng basis
        // (basis 2/3: ngày thực; còn lại: E − ngày(pcd, settlement)).
        guard let gb = Self.oddGridBounds(settlement: s, anchor: fcc, monthsPerCoupon: mp) else { return .nan }
        let nq = gb.count - 1
        let dsc: Double
        switch basis {
        case 2, 3:
            dsc = Self.oddDayCount(start: s, end: gb.ncd, basis: basis)
        default:
            dsc = e - Self.oddDayCount(start: gb.pcd, end: s, basis: basis)
        }
        guard let n = Self.couponBounds(settlement: fc, maturity: mc, monthsPerCoupon: mp)?.count else { return .nan }
        let t0 = Double(nq) + dsc / e
        var total = redemp / pow(1 + y, Double(n) + t0)
        total += cpn * dcSum / pow(1 + y, t0)
        if n >= 1 {
            for kk in 1...n {
                total += cpn / pow(1 + y, Double(kk) + t0)
            }
        }
        total -= cpn * aiSum
        return total
    }

    /// Giá ODDF chung: kỳ ngắn dùng công thức ngắn, còn lại dùng kỳ dài.
    private static func oddfPriceValue(s: Int, m: Int, issue: Int, fc: Int, rate: Double, yld: Double, redemp: Double, freq: Int, basis: Int) -> Double {
        let dfc = Self.oddDayCount(start: issue, end: fc, basis: basis)
        let e = Self.oddPeriodE(settlement: s, firstCoupon: fc, freq: freq, basis: basis)
        if dfc < e {
            return Self.oddfShortValue(s: s, m: m, issue: issue, fc: fc, rate: rate, yld: yld, redemp: redemp, freq: freq, basis: basis)
        }
        return Self.oddfLongValue(s: s, m: m, issue: issue, fc: fc, rate: rate, yld: yld, redemp: redemp, freq: freq, basis: basis)
    }

    /// ODDFPRICE(settlement, maturity, issue, first_coupon, rate, yld,
    /// redemption, frequency, [basis]). Điều kiện ngày (nghiêm ngặt):
    /// maturity > first_coupon > settlement > issue; rate < 0, yld ≤ 0
    /// hoặc redemption ≤ 0 → #NUM!.
    private func oddfPrice(_ a: [FormulaExpr]) throws -> CellValue {
        let b = try oddfArgs(a)
        guard b.m > b.fc, b.fc > b.s, b.s > b.issue, b.rate >= 0, b.y2 > 0, b.red > 0 else {
            throw fail(FormulaErrors.num)
        }
        let res = Self.oddfPriceValue(s: b.s, m: b.m, issue: b.issue, fc: b.fc, rate: b.rate, yld: b.y2, redemp: b.red, freq: b.freq, basis: b.basis)
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// ODDFYIELD(settlement, maturity, issue, first_coupon, rate, pr,
    /// redemption, frequency, [basis]): giải ODDFPRICE(yld) = pr bằng Newton
    /// (đạo hàm số) + chia đôi dự phòng trên (−frequency, +∞), mẫu YIELD.
    private func oddfYield(_ a: [FormulaExpr]) throws -> CellValue {
        let b = try oddfArgs(a)
        let pr = b.y2
        guard b.m > b.fc, b.fc > b.s, b.s > b.issue, b.rate >= 0, pr > 0, b.red > 0 else {
            throw fail(FormulaErrors.num)
        }
        let f = Double(b.freq)
        func fn(_ yld: Double) -> Double {
            Self.oddfPriceValue(s: b.s, m: b.m, issue: b.issue, fc: b.fc, rate: b.rate, yld: yld, redemp: b.red, freq: b.freq, basis: b.basis) - pr
        }
        var yld = b.rate > 0 ? b.rate : 0.05
        for _ in 0..<100 {
            let fv = fn(yld)
            guard fv.isFinite else { throw fail(FormulaErrors.num) }
            if abs(fv) < 1e-12 { return .number(yld) }
            let d = (fn(yld + 1e-7) - fv) / 1e-7
            guard d.isFinite, d != 0 else { break }
            let next = yld - fv / d
            guard next.isFinite, next > -f + 1e-9 else { break }
            if abs(next - yld) < 1e-13 { return .number(next) }
            yld = next
        }
        var lo = -f + 1e-9, hi = 1.0
        let flo = fn(lo)
        guard flo.isFinite, flo > 0 else { throw fail(FormulaErrors.num) }
        if flo == 0 { return .number(lo) }
        while fn(hi) > 0, hi < 1e6 { hi *= 2 }
        guard fn(hi) <= 0 else { throw fail(FormulaErrors.num) }
        for _ in 0..<200 {
            let mid = (lo + hi) / 2
            let fm = fn(mid)
            guard fm.isFinite else { throw fail(FormulaErrors.num) }
            if abs(fm) < 1e-12 || hi - lo < 1e-13 { return .number(mid) }
            if fm > 0 { lo = mid } else { hi = mid }
        }
        return .number((lo + hi) / 2)
    }

    /// Đối số chung ODDL*: (settlement, maturity, last_interest, rate,
    /// yld/pr, redemption, frequency, [basis]).
    private func oddlArgs(_ a: [FormulaExpr]) throws -> (s: Int, m: Int, l: Int, rate: Double, y2: Double, red: Double, freq: Int, basis: Int) {
        try need(a, 7...8)
        let s = try dateArg(a[0]), m = try dateArg(a[1]), l = try dateArg(a[2])
        let rate = try nm(a[3]), y2 = try nm(a[4]), red = try nm(a[5])
        let fRaw = try nm(a[6])
        let freq = Int(fRaw.rounded(.towardZero))
        guard [1, 2, 4].contains(freq), fRaw == Double(freq) else { throw fail(FormulaErrors.num) }
        let basis = try basisValue(a, 7)
        return (s, m, l, rate, y2, red, freq, basis)
    }

    /// Các số hạng kỳ cuối lẻ (port engine JS oddLastTerms): E = độ dài kỳ
    /// coupon chuẩn; DSM = ngày settlement → maturity; DLM = ngày last →
    /// maturity; A = ngày last → settlement (đều theo basis).
    private static func oddlTerms(s: Int, m: Int, l: Int, freq: Int, basis: Int) -> (e: Double, dsm: Double, dlm: Double, a: Double) {
        let e: Double
        switch basis {
        case 0, 4:
            e = 360 / Double(freq)
        default:
            guard let mc = ExcelDate.civil(fromSerial: m) else { return (.nan, .nan, .nan, .nan) }
            let prev = Self.couponDate(maturity: mc, monthsPerCoupon: 12 / freq, periodsBack: 1)
            guard let p = prev else { return (.nan, .nan, .nan, .nan) }
            e = Double(m - p)
        }
        return (e,
                Self.oddDayCount(start: s, end: m, basis: basis),
                Self.oddDayCount(start: l, end: m, basis: basis),
                Self.oddDayCount(start: l, end: s, basis: basis))
    }

    /// ODDLPRICE(settlement, maturity, last_interest, rate, yld, redemption,
    /// frequency, [basis]): (redemption + DLM/E × c) / (1 + DSM/E × yld/freq)
    /// − A/E × c, c = 100 × rate/frequency. Điều kiện: maturity > settlement
    /// > last_interest; rate < 0, yld ≤ 0 hoặc redemption ≤ 0 → #NUM!.
    private func oddlPrice(_ a: [FormulaExpr]) throws -> CellValue {
        let b = try oddlArgs(a)
        guard b.m > b.s, b.s > b.l, b.rate >= 0, b.y2 > 0, b.red > 0 else {
            throw fail(FormulaErrors.num)
        }
        let t = Self.oddlTerms(s: b.s, m: b.m, l: b.l, freq: b.freq, basis: b.basis)
        let c = 100 * b.rate / Double(b.freq)
        let res = (b.red + t.dlm / t.e * c) / (1 + t.dsm / t.e * b.y2 / Double(b.freq)) - t.a / t.e * c
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// ODDLYIELD(settlement, maturity, last_interest, rate, pr, redemption,
    /// frequency, [basis]): dạng đóng từ ODDLPRICE — ((redemption + DLM/E ×
    /// c) − dirty) / dirty × (E/DSM) × frequency, dirty = pr + A/E × c.
    /// pr ≤ 0 → #NUM!; dirty = 0 hoặc DSM = 0 → #DIV/0!.
    private func oddlYield(_ a: [FormulaExpr]) throws -> CellValue {
        let b = try oddlArgs(a)
        guard b.m > b.s, b.s > b.l, b.rate >= 0, b.y2 > 0, b.red > 0 else {
            throw fail(FormulaErrors.num)
        }
        let t = Self.oddlTerms(s: b.s, m: b.m, l: b.l, freq: b.freq, basis: b.basis)
        let c = 100 * b.rate / Double(b.freq)
        let dirty = b.y2 + t.a / t.e * c
        guard dirty != 0, t.dsm != 0 else { throw fail(FormulaErrors.div0) }
        let res = ((b.red + t.dlm / t.e * c) - dirty) / dirty * (t.e / t.dsm) * Double(b.freq)
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// SLN(cost, salvage, life) = (cost − salvage) / life; life = 0 →
    /// #DIV/0! (đối chiếu LibreOffice 24.2.7.2; life âm/cost âm vẫn tính
    /// số học, không cấm riêng).
    private func sln(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let cost = try nm(a[0]), salvage = try nm(a[1]), life = try nm(a[2])
        guard life != 0 else { throw fail(FormulaErrors.div0) }
        let res = (cost - salvage) / life
        guard res.isFinite else { throw fail(FormulaErrors.num) }
        return .number(res)
    }

    /// DB(cost, salvage, life, period, [month]): khấu hao số dư cố định.
    /// rate = 1 − (salvage/cost)^(1/life), làm tròn 3 chữ số thập phân.
    /// Kỳ 1 nhân month/12; kỳ cuối (life+1, khi month < 12) nhân (12−month)/12.
    /// period/month cắt phần lẻ (tài liệu Microsoft; LibreOffice 24.2.7.2
    /// đồng ý — KHÁC engine JS của repo, vốn trả #NUM! khi period/month
    /// không nguyên). cost ≤ 0, salvage < 0, salvage > cost, life ≤ 0,
    /// period < 1, period > life + (month < 12 ? 1 : 0), month < 1 hoặc
    /// > 12 → #NUM! (theo engine JS + tài liệu Microsoft; LibreOffice trả
    /// #VALUE! cho mọi lỗi đối số và trả 0 khi period > life với month = 12
    /// — chờ Excel thật #11). life lẻ dùng nguyên cho rate (LO: 6.5 → 2980).
    private func db(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 4...5)
        let cost = try nm(a[0]), salvage = try nm(a[1]), life = try nm(a[2]), periodRaw = try nm(a[3])
        let monthRaw = (a.count == 5 && a[4] != .empty) ? try nm(a[4]) : 12
        let period = Int(periodRaw.rounded(.towardZero)), month = Int(monthRaw.rounded(.towardZero))
        let finalPeriod = life + (month < 12 ? 1 : 0)
        guard cost > 0, salvage >= 0, salvage <= cost, life > 0,
              period >= 1, Double(period) <= finalPeriod,
              month >= 1, month <= 12 else { throw fail(FormulaErrors.num) }
        var rate = 1 - pow(salvage / cost, 1 / life)
        rate = (rate * 1000).rounded() / 1000
        var remaining = cost, dep = 0.0
        for i in 1...period {
            if i == 1 {
                dep = cost * rate * Double(month) / 12
            } else if Double(i) == life + 1 {
                dep = remaining * rate * Double(12 - month) / 12
            } else {
                dep = remaining * rate
            }
            remaining -= dep
        }
        guard dep.isFinite else { throw fail(FormulaErrors.num) }
        return .number(dep)
    }

    private func ifError(onlyNA: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let v = scalar(eval(a[0]))
        if case .error(let e) = v, !onlyNA || e == FormulaErrors.na { return scalar(eval(a[1])) }
        return v
    }

    private func ifs(_ a: [FormulaExpr]) throws -> CellValue {
        guard a.count >= 2, a.count % 2 == 0 else { throw fail(FormulaErrors.value) }
        var i = 0
        while i < a.count {
            if try bl(a[i]) { return scalar(eval(a[i + 1])) }
            i += 2
        }
        return .error(FormulaErrors.na)
    }

    private func switchFn(_ a: [FormulaExpr]) throws -> CellValue {
        guard a.count >= 3 else { throw fail(FormulaErrors.value) }
        let key = try sc(a[0])
        var i = 1
        while i + 1 < a.count {
            let cand = scalar(eval(a[i]))
            if case .error = cand { return cand }
            if FormulaEvaluator.compare(key, cand) == 0, FormulaEvaluator.sameKind(key, cand) { return scalar(eval(a[i + 1])) }
            i += 2
        }
        if i < a.count { return scalar(eval(a[i])) }
        return .error(FormulaErrors.na)
    }

    static func sameKind(_ a: CellValue, _ b: CellValue) -> Bool {
        func k(_ v: CellValue) -> Int {
            switch v { case .number, .empty: return 0; case .string: return 1; case .bool: return 2; case .error: return 3 }
        }
        return k(a) == k(b)
    }

    // MARK: CONVERT (M7 lát 55, INBOX-MAC #17) — đổi đơn vị đo/lượng.
    // Bảng đơn vị + tiền tố port trung thực từ engine JS của repo
    // (apps/sheet/formula-functions-engineering.js, EXCEL-E1c), đối chiếu
    // golden Excel 2016 batch 6 (49 ca). Đơn vị lạ hoặc khác nhóm → #N/A.

    /// Một đơn vị CONVERT: nhóm + hệ số về đơn vị cơ sở của nhóm.
    private struct ConvertUnit {
        let group: String
        let factor: Double
        let prefix: Bool  // cho phép tiền tố SI (vd km = k + m)
        let binary: Bool  // cho phép tiền tố nhị phân (chỉ information)
    }

    private static let convertUnits: [String: ConvertUnit] = {
        var u: [String: ConvertUnit] = [:]
        func add(_ group: String, _ name: String, _ factor: Double, _ prefix: Bool = false, _ binary: Bool = false) {
            u[name] = ConvertUnit(group: group, factor: factor, prefix: prefix, binary: binary)
        }
        // Khối lượng (g)
        add("mass", "g", 1, true); add("mass", "sg", 14593.90293720636); add("mass", "lbm", 453.59237)
        add("mass", "u", 1.66053100460465e-24, true); add("mass", "ozm", 28.349523125)
        add("mass", "grain", 0.06479891); add("mass", "cwt", 45359.237); add("mass", "shweight", 45359.237)
        add("mass", "uk_cwt", 50802.34544); add("mass", "lcwt", 50802.34544); add("mass", "hweight", 50802.34544)
        add("mass", "stone", 6350.29318); add("mass", "ton", 907184.74); add("mass", "uk_ton", 1016046.9088)
        add("mass", "LTON", 1016046.9088); add("mass", "brton", 1016046.9088)
        // Khoảng cách (m)
        add("distance", "m", 1, true); add("distance", "mi", 1609.344); add("distance", "Nmi", 1852)
        add("distance", "in", 0.0254); add("distance", "ft", 0.3048); add("distance", "yd", 0.9144)
        add("distance", "ang", 1e-10, true); add("distance", "ell", 1.143)
        add("distance", "ly", 9.4607304725808e15); add("distance", "parsec", 3.08567758128155e16)
        add("distance", "pc", 3.08567758128155e16); add("distance", "Pica", 0.0254 / 6)
        add("distance", "pica", 0.0254 / 6); add("distance", "survey_mi", 1609.3472186944373)
        // Thời gian (s)
        add("time", "yr", 31557600); add("time", "day", 86400); add("time", "d", 86400)
        add("time", "hr", 3600); add("time", "mn", 60); add("time", "min", 60)
        add("time", "sec", 1, true); add("time", "s", 1, true)
        // Áp suất (Pa)
        add("pressure", "Pa", 1, true); add("pressure", "p", 1, true)
        add("pressure", "atm", 101325, true); add("pressure", "at", 101325, true)
        add("pressure", "mmHg", 133.322, true); add("pressure", "Torr", 133.322368421053, true)
        // Thêm ngoài bảng JS (Excel có, JS thiếu): 1 psi = 1 lbf/in², tính từ
        // hai hằng đã có trong bảng (lbf, in²) — kiểm chứng bằng số học.
        add("pressure", "psi", 6894.757293168361)
        // Lực (N)
        add("force", "N", 1, true); add("force", "dyn", 1e-5, true); add("force", "dy", 1e-5, true)
        add("force", "lbf", 4.4482216152605); add("force", "pond", 0.00980665, true)
        // Năng lượng (J)
        add("energy", "J", 1, true); add("energy", "e", 1e-7, true); add("energy", "c", 4.184, true)
        add("energy", "cal", 4.1868, true); add("energy", "eV", 1.602176487e-19, true)
        add("energy", "ev", 1.602176487e-19, true); add("energy", "HPh", 2684519.5368856)
        add("energy", "hh", 2684519.5368856); add("energy", "Wh", 3600, true); add("energy", "wh", 3600, true)
        add("energy", "flb", 1.3558179483314); add("energy", "BTU", 1055.05585262); add("energy", "btu", 1055.05585262)
        // Công suất (W)
        add("power", "HP", 745.69987158227); add("power", "h", 745.69987158227); add("power", "PS", 735.49875)
        add("power", "W", 1, true); add("power", "w", 1, true)
        // Từ trường (T)
        add("magnetism", "T", 1, true); add("magnetism", "ga", 1e-4, true)
        // Thể tích (l)
        add("volume", "l", 1, true); add("volume", "L", 1, true); add("volume", "lt", 1, true)
        add("volume", "tsp", 0.00492892159375); add("volume", "tspm", 0.005); add("volume", "tbs", 0.01478676478125)
        add("volume", "oz", 0.0295735295625); add("volume", "cup", 0.2365882365); add("volume", "pt", 0.473176473)
        add("volume", "us_pt", 0.473176473); add("volume", "uk_pt", 0.56826125)
        add("volume", "qt", 0.946352946); add("volume", "uk_qt", 1.1365225); add("volume", "gal", 3.785411784)
        add("volume", "uk_gal", 4.54609); add("volume", "m3", 1000, true)
        add("volume", "mi3", 4168181825.440579584e3); add("volume", "Nmi3", 6352182208e3)
        add("volume", "in3", 0.016387064); add("volume", "ft3", 28.316846592); add("volume", "yd3", 764.554857984)
        add("volume", "ang3", 1e-27, true); add("volume", "ly3", 8.46786664623715e50)
        // Diện tích (m2)
        add("area", "m2", 1, true); add("area", "ar", 100, true); add("area", "ha", 10000)
        add("area", "in2", 0.00064516); add("area", "ft2", 0.09290304); add("area", "yd2", 0.83612736)
        add("area", "mi2", 2589988.110336); add("area", "Nmi2", 3429904)
        add("area", "uk_acre", 4046.8564224); add("area", "us_acre", 4046.87260987425)
        // Thông tin (bit)
        add("information", "bit", 1, true, true); add("information", "byte", 8, true, true)
        // Tốc độ (m/s)
        add("speed", "m/s", 1, true); add("speed", "m/sec", 1, true)
        add("speed", "m/h", 1 / 3600, true); add("speed", "m/hr", 1 / 3600, true)
        add("speed", "mph", 0.44704); add("speed", "kn", 1852 / 3600); add("speed", "admkn", 1852 / 3600)
        return u
    }()

    /// Tiền tố SI (chữ "e" = 10 như engine JS; "da" = deka).
    private static let siPrefix: [String: Double] = [
        "Y": 1e24, "Z": 1e21, "E": 1e18, "P": 1e15, "T": 1e12, "G": 1e9, "M": 1e6,
        "k": 1e3, "h": 1e2, "e": 1e1, "da": 1e1, "d": 1e-1, "c": 1e-2, "m": 1e-3,
        "u": 1e-6, "n": 1e-9, "p": 1e-12, "f": 1e-15, "a": 1e-18, "z": 1e-21, "y": 1e-24
    ]

    /// Tiền tố nhị phân (chỉ dùng cho bit/byte).
    private static let binPrefix: [String: Double] = [
        "Yi": pow(2.0, 80), "Zi": pow(2.0, 70), "Ei": pow(2.0, 60), "Pi": pow(2.0, 50),
        "Ti": pow(2.0, 40), "Gi": pow(2.0, 30), "Mi": pow(2.0, 20), "ki": pow(2.0, 10)
    ]

    /// Tên nhiệt độ chuẩn (kể cả bí danh).
    private static let tempNames: [String: String] = [
        "C": "C", "cel": "C", "F": "F", "fah": "F", "K": "K", "kel": "K", "Rank": "Rank", "Reau": "Reau"
    ]

    /// Đơn vị đã phân giải: nhóm + hệ số + hệ số tiền tố (+ tên nhiệt độ).
    private struct ResolvedUnit {
        let group: String
        let factor: Double
        let multiplier: Double
        let temp: String?
    }

    /// Phân giải tên đơn vị: khớp đúng tên trước, rồi tách tiền tố (2 ký tự
    /// trước, 1 ký tự sau) khỏi đơn vị gốc cho phép tiền tố; cuối cùng thử
    /// nhiệt độ có tiền tố (vd "mK"). Không khớp → nil.
    private func resolveUnit(_ name: String) -> ResolvedUnit? {
        if let u = Self.convertUnits[name] {
            return ResolvedUnit(group: u.group, factor: u.factor, multiplier: 1, temp: nil)
        }
        if let t = Self.tempNames[name] {
            return ResolvedUnit(group: "temperature", factor: 1, multiplier: 1, temp: t)
        }
        for len in [2, 1] {
            guard name.count > len else { continue }
            let prefix = String(name.prefix(len)), rest = String(name.dropFirst(len))
            guard let unit = Self.convertUnits[rest], unit.prefix else { continue }
            if len == 2, let b = Self.binPrefix[prefix], unit.binary {
                return ResolvedUnit(group: unit.group, factor: unit.factor, multiplier: b, temp: nil)
            }
            if let s = Self.siPrefix[prefix] {
                return ResolvedUnit(group: unit.group, factor: unit.factor, multiplier: s, temp: nil)
            }
        }
        if name.count > 1, let t = Self.tempNames[String(name.dropFirst())],
           let s = Self.siPrefix[String(name.prefix(1))] {
            return ResolvedUnit(group: "temperature", factor: 1, multiplier: s, temp: t)
        }
        return nil
    }

    private func toKelvin(_ value: Double, _ unit: String) -> Double {
        switch unit {
        case "C": return value + 273.15
        case "F": return (value - 32) * 5 / 9 + 273.15
        case "K": return value
        case "Rank": return value * 5 / 9
        case "Reau": return value * 5 / 4 + 273.15
        default: return .nan
        }
    }

    private func fromKelvin(_ kelvin: Double, _ unit: String) -> Double {
        switch unit {
        case "C": return kelvin - 273.15
        case "F": return (kelvin - 273.15) * 9 / 5 + 32
        case "K": return kelvin
        case "Rank": return kelvin * 9 / 5
        case "Reau": return (kelvin - 273.15) * 4 / 5
        default: return .nan
        }
    }

    /// Số mũ của đơn vị diện tích/thể tích (m2 → 2, m3 → 3) để lũy thừa hệ số
    /// tiền tố (vd "km2" = (1000 m)², "cm3" = (0.01 m)³). Theo engine JS.
    private func convertPower(_ name: String) -> Int {
        let letters = name.prefix(while: { $0.isASCII && $0.isLetter })
        let stripped = String(name.dropFirst(min(letters.count, 2)))
        if stripped.hasSuffix("3") || name.hasSuffix("3") { return 3 }
        if name.hasSuffix("2") { return 2 }
        return 1
    }

    /// CONVERT(number, from_unit, to_unit): đổi đơn vị. Đúng 3 đối số, nếu
    /// không → #VALUE!; đơn vị lạ hoặc khác nhóm → #N/A; nhiệt độ đổi qua K.
    private func convertFn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 3...3)
        let value = try nm(a[0])
        let fromName = try tx(a[1]), toName = try tx(a[2])
        guard let from = resolveUnit(fromName), let to = resolveUnit(toName),
              from.group == to.group else {
            throw fail(FormulaErrors.na)
        }
        if from.group == "temperature" {
            let k = from.multiplier == 1
                ? toKelvin(value, from.temp!) : toKelvin(value * from.multiplier, from.temp!)
            var out = fromKelvin(k, to.temp!)
            if to.multiplier != 1 { out /= to.multiplier }
            guard out.isFinite else { throw fail(FormulaErrors.num) }
            return .number(out)
        }
        let result: Double
        if from.group == "volume" || from.group == "area" {
            let power = convertPower(fromName), toPower = convertPower(toName)
            result = value * from.factor * pow(from.multiplier, Double(power))
                / (to.factor * pow(to.multiplier, Double(toPower)))
        } else {
            result = value * from.factor * from.multiplier / (to.factor * to.multiplier)
        }
        guard result.isFinite else { throw fail(FormulaErrors.num) }
        return .number(result)
    }

    // MARK: Web / văn bản châu Á (M7 lát 80, INBOX-MAC #17)

    /// ENCODEURL(text): mã phần trăm UTF-8 theo RFC 3986 — chỉ giữ nguyên
    /// các ký tự không dành riêng A-Z a-z 0-9 - _ . ~ ; còn lại thành %XX hoa.
    /// Chuỗi rỗng → "" (theo Excel; LibreOffice 24.2 trả #VALUE! — probe-lat80).
    private func encodeURL(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let hex: [Character] = ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "A", "B", "C", "D", "E", "F"]
        var out = ""
        for byte in try tx(a[0]).utf8 {
            switch byte {
            case 0x30...0x39, 0x41...0x5A, 0x61...0x7A, 0x2D, 0x5F, 0x2E, 0x7E:
                out.append(Character(Unicode.Scalar(byte)))
            default:
                out.append("%")
                out.append(hex[Int(byte >> 4)])
                out.append(hex[Int(byte & 0x0F)])
            }
        }
        return .string(out)
    }

    /// JIS(text): nửa chiều rộng → toàn chiều rộng (ASCII, khoảng trắng,
    /// katakana nửa chiều rộng + dấu đục ﾞ / huyền ﾟ).
    private func jisFn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        var out: [Unicode.Scalar] = []
        for scalar in try tx(a[0]).unicodeScalars {
            let v = scalar.value
            switch v {
            case 0x20:
                out.append(Unicode.Scalar(0x3000)!)
            case 0x21...0x7E:
                out.append(Unicode.Scalar(v + 0xFEE0)!)
            case 0xFF9E: // dakuten ﾞ
                if let last = out.last, let voiced = Self.jisDakuten[last.value] {
                    out[out.count - 1] = Unicode.Scalar(voiced)!
                } else {
                    out.append(Unicode.Scalar(0x309B)!)
                }
            case 0xFF9F: // handakuten ﾟ
                if let last = out.last, let semi = Self.jisHandakuten[last.value] {
                    out[out.count - 1] = Unicode.Scalar(semi)!
                } else {
                    out.append(Unicode.Scalar(0x309C)!)
                }
            case 0xFF61...0xFF9D:
                out.append(Unicode.Scalar(Self.jisHalfwidthKana[v] ?? v)!)
            default:
                out.append(scalar)
            }
        }
        return .string(str(out))
    }

    /// Katakana nửa chiều rộng → toàn chiều rộng (U+FF61–U+FF9D, trừ ﾞ/ﾟ).
    private static let jisHalfwidthKana: [UInt32: UInt32] = [
        0xFF61: 0x3002, 0xFF62: 0x300C, 0xFF63: 0x300D, 0xFF64: 0x3001, 0xFF65: 0x30FB,
        0xFF66: 0x30F2, 0xFF67: 0x30A1, 0xFF68: 0x30A3, 0xFF69: 0x30A5, 0xFF6A: 0x30A7,
        0xFF6B: 0x30A9, 0xFF6C: 0x30E3, 0xFF6D: 0x30E5, 0xFF6E: 0x30E7, 0xFF6F: 0x30C3,
        0xFF70: 0x30FC, 0xFF71: 0x30A2, 0xFF72: 0x30A4, 0xFF73: 0x30A6, 0xFF74: 0x30A8,
        0xFF75: 0x30AA, 0xFF76: 0x30AB, 0xFF77: 0x30AD, 0xFF78: 0x30AF, 0xFF79: 0x30B1,
        0xFF7A: 0x30B3, 0xFF7B: 0x30B5, 0xFF7C: 0x30B7, 0xFF7D: 0x30B9, 0xFF7E: 0x30BB,
        0xFF7F: 0x30BD, 0xFF80: 0x30BF, 0xFF81: 0x30C1, 0xFF82: 0x30C4, 0xFF83: 0x30C6,
        0xFF84: 0x30C8, 0xFF85: 0x30CA, 0xFF86: 0x30CB, 0xFF87: 0x30CC, 0xFF88: 0x30CD,
        0xFF89: 0x30CE, 0xFF8A: 0x30CF, 0xFF8B: 0x30D2, 0xFF8C: 0x30D5, 0xFF8D: 0x30D8,
        0xFF8E: 0x30DB, 0xFF8F: 0x30DE, 0xFF90: 0x30DF, 0xFF91: 0x30E0, 0xFF92: 0x30E1,
        0xFF93: 0x30E2, 0xFF94: 0x30E4, 0xFF95: 0x30E6, 0xFF96: 0x30E8, 0xFF97: 0x30E9,
        0xFF98: 0x30EA, 0xFF99: 0x30EB, 0xFF9A: 0x30EC, 0xFF9B: 0x30ED, 0xFF9C: 0x30EF,
        0xFF9D: 0x30F3,
    ]

    /// Kana + ﾞ → kana đục (voiced).
    private static let jisDakuten: [UInt32: UInt32] = [
        0x30A6: 0x30F4, 0x30AB: 0x30AC, 0x30AD: 0x30AE, 0x30AF: 0x30B0, 0x30B1: 0x30B2,
        0x30B3: 0x30B4, 0x30B5: 0x30B6, 0x30B7: 0x30B8, 0x30B9: 0x30BA, 0x30BB: 0x30BC,
        0x30BD: 0x30BE, 0x30BF: 0x30C0, 0x30C1: 0x30C2, 0x30C4: 0x30C5, 0x30C6: 0x30C7,
        0x30C8: 0x30C9, 0x30CF: 0x30D0, 0x30D2: 0x30D3, 0x30D5: 0x30D6, 0x30D8: 0x30D9,
        0x30DB: 0x30DC,
    ]

    /// Kana h + ﾟ → kana nửa đục (semi-voiced).
    private static let jisHandakuten: [UInt32: UInt32] = [
        0x30CF: 0x30D1, 0x30D2: 0x30D4, 0x30D5: 0x30D7, 0x30D8: 0x30DA, 0x30DB: 0x30DD,
    ]

    /// ASC(text): toàn chiều rộng → nửa chiều rộng (ASCII, khoảng trắng U+3000,
    /// katakana toàn chiều rộng + kana đục/nửa đục tách thành kana + ﾞ/ﾟ).
    /// Đối xứng JIS (M7 lát 80); ヰヱヸヹ không có dạng nửa chiều rộng trong
    /// JIS X 0201 nên giữ nguyên.
    private func ascFn(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        var out: [Unicode.Scalar] = []
        for scalar in try tx(a[0]).unicodeScalars {
            let v = scalar.value
            switch v {
            case 0x3000:
                out.append(Unicode.Scalar(0x20)!)
            case 0xFF01...0xFF5E:
                out.append(Unicode.Scalar(v - 0xFEE0)!)
            case 0x309B: // ゛ → ﾞ (đối xứng JIS: ﾞ đứng lẻ → U+309B)
                out.append(Unicode.Scalar(0xFF9E)!)
            case 0x309C: // ゜ → ﾟ
                out.append(Unicode.Scalar(0xFF9F)!)
            case 0x30F5: // ヵ → ｶ (JIS X 0201 không có nửa chiều rộng riêng)
                out.append(Unicode.Scalar(0xFF76)!)
            case 0x30F6: // ヶ → ｹ
                out.append(Unicode.Scalar(0xFF79)!)
            default:
                if let base = Self.ascDakuten[v] {
                    out.append(Unicode.Scalar(base)!)
                    out.append(Unicode.Scalar(0xFF9E)!)
                } else if let base = Self.ascHandakuten[v] {
                    out.append(Unicode.Scalar(base)!)
                    out.append(Unicode.Scalar(0xFF9F)!)
                } else if let half = Self.ascFullwidthKana[v] {
                    out.append(Unicode.Scalar(half)!)
                } else {
                    out.append(scalar)
                }
            }
        }
        return .string(str(out))
    }

    /// Katakana toàn chiều rộng → nửa chiều rộng (nghịch đảo jisHalfwidthKana).
    private static let ascFullwidthKana: [UInt32: UInt32] = [
        0x3002: 0xFF61, 0x300C: 0xFF62, 0x300D: 0xFF63, 0x3001: 0xFF64, 0x30FB: 0xFF65,
        0x30F2: 0xFF66, 0x30A1: 0xFF67, 0x30A3: 0xFF68, 0x30A5: 0xFF69, 0x30A7: 0xFF6A,
        0x30A9: 0xFF6B, 0x30E3: 0xFF6C, 0x30E5: 0xFF6D, 0x30E7: 0xFF6E, 0x30C3: 0xFF6F,
        0x30FC: 0xFF70, 0x30A2: 0xFF71, 0x30A4: 0xFF72, 0x30A6: 0xFF73, 0x30A8: 0xFF74,
        0x30AA: 0xFF75, 0x30AB: 0xFF76, 0x30AD: 0xFF77, 0x30AF: 0xFF78, 0x30B1: 0xFF79,
        0x30B3: 0xFF7A, 0x30B5: 0xFF7B, 0x30B7: 0xFF7C, 0x30B9: 0xFF7D, 0x30BB: 0xFF7E,
        0x30BD: 0xFF7F, 0x30BF: 0xFF80, 0x30C1: 0xFF81, 0x30C4: 0xFF82, 0x30C6: 0xFF83,
        0x30C8: 0xFF84, 0x30CA: 0xFF85, 0x30CB: 0xFF86, 0x30CC: 0xFF87, 0x30CD: 0xFF88,
        0x30CE: 0xFF89, 0x30CF: 0xFF8A, 0x30D2: 0xFF8B, 0x30D5: 0xFF8C, 0x30D8: 0xFF8D,
        0x30DB: 0xFF8E, 0x30DE: 0xFF8F, 0x30DF: 0xFF90, 0x30E0: 0xFF91, 0x30E1: 0xFF92,
        0x30E2: 0xFF93, 0x30E4: 0xFF94, 0x30E6: 0xFF95, 0x30E8: 0xFF96, 0x30E9: 0xFF97,
        0x30EA: 0xFF98, 0x30EB: 0xFF99, 0x30EC: 0xFF9A, 0x30ED: 0xFF9B, 0x30EF: 0xFF9C,
        0x30F3: 0xFF9D,
    ]

    /// Kana đục → kana gốc nửa chiều rộng (nghịch đảo jisDakuten + ヴ/ヷ/ヺ).
    private static let ascDakuten: [UInt32: UInt32] = [
        0x30F4: 0xFF73, 0x30AC: 0xFF76, 0x30AE: 0xFF77, 0x30B0: 0xFF78, 0x30B2: 0xFF79,
        0x30B4: 0xFF7A, 0x30B6: 0xFF7B, 0x30B8: 0xFF7C, 0x30BA: 0xFF7D, 0x30BC: 0xFF7E,
        0x30BE: 0xFF7F, 0x30C0: 0xFF80, 0x30C2: 0xFF81, 0x30C5: 0xFF82, 0x30C7: 0xFF83,
        0x30C9: 0xFF84, 0x30D0: 0xFF8A, 0x30D3: 0xFF8B, 0x30D6: 0xFF8C, 0x30D9: 0xFF8D,
        0x30DC: 0xFF8E, 0x30F7: 0xFF9C, 0x30FA: 0xFF66,
    ]

    /// Kana nửa đục → kana gốc nửa chiều rộng (nghịch đảo jisHandakuten).
    private static let ascHandakuten: [UInt32: UInt32] = [
        0x30D1: 0xFF8A, 0x30D4: 0xFF8B, 0x30D7: 0xFF8C, 0x30DA: 0xFF8D, 0x30DD: 0xFF8E,
    ]

    /// BAHTTEXT(number): số → chữ Thái + "บาท"/"สตางค์" ("ถ้วน" khi hết lẻ).
    /// Làm tròn nửa xa 0 tới 2 chữ số thập phân; âm thêm "ลบ";
    /// |số| ≥ 1e15 → #NUM!; không phải số → #VALUE!.
    private func bahtText(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let d = try nm(a[0])
        guard d.isFinite, abs(d) < 1e15 else { throw fail(FormulaErrors.num) }
        let negative = d < 0
        // M7 lát 394: tính satang bằng Decimal từ chuỗi thập phân 15 chữ
        // số (generalNumberString, như THAINUMSTRING) thay vì nhân Double
        // với 100 — phép nhân Double làm tròn ở vùng >2^53 nên
        // BAHTTEXT(999999999999999) ra thừa 4 satang (999999999999999*100
        // = 99999999999999904 trong Double) trong khi Excel đọc số theo
        // thập phân 15 chữ số nên hết lẻ. Decimal cũng cho nửa satang
        // tròn xa 0 theo thập phân (2.675 -> 68 satang như ROUND của
        // Excel) thay vì theo nhiễu nhị phân.
        let cents: Int64
        if var dec = Decimal(string: FormulaEvaluator.generalNumberString(abs(d))) {
            dec *= 100
            var rounded = Decimal()
            NSDecimalRound(&rounded, &dec, 0, .plain)
            cents = NSDecimalNumber(decimal: rounded).int64Value
        } else {
            cents = Int64((abs(d) * 100).rounded(.toNearestOrAwayFromZero))
        }
        let baht = cents / 100
        let satang = cents % 100
        let sign = negative ? "ลบ" : ""
        if satang == 0 {
            return .string(sign + thaiBahtWords(UInt64(baht)) + "บาทถ้วน")
        }
        if baht == 0 {
            return .string(sign + thaiBahtWords(UInt64(satang)) + "สตางค์")
        }
        return .string(sign + thaiBahtWords(UInt64(baht)) + "บาท"
            + thaiBahtWords(UInt64(satang)) + "สตางค์")
    }

    /// Chữ Thái cho số nguyên ≥ 0, nhóm 6 chữ số, mỗi nhóm trên thêm một "ล้าน".
    /// Nhóm đơn vị đúng bằng 1 mà có nhóm cao hơn → "เอ็ด" (M7 lát 296:
    /// 1000001 = "หนึ่งล้านเอ็ด", 2000001 = "สองล้านเอ็ด").
    private func thaiBahtWords(_ n: UInt64) -> String {
        if n == 0 { return "ศูนย์" }
        var parts: [String] = []
        var rest = n
        var level = 0
        while rest > 0 {
            let group = rest % 1_000_000
            if group > 0 {
                var w = thaiSixDigits(group)
                if level > 0 { w += String(repeating: "ล้าน", count: level) }
                parts.insert(w, at: 0)
            }
            rest /= 1_000_000
            level += 1
        }
        if parts.count > 1, parts.last == "หนึ่ง" { parts[parts.count - 1] = "เอ็ด" }
        return parts.joined()
    }

    /// Chữ Thái cho 0 < g < 1.000.000: แสน หมื่น พัน ร้อย สิบ + đơn vị.
    /// 1 ở chục → "สิบ", 2 ở chục → "ยี่สิบ", 1 ở đơn vị cuối của số
    /// nhiều chữ số → "เอ็ด" (quy tắc tiếng Thái — M7 lát 296: không
    /// chỉ sau chục mà sau mọi hàng cao hơn: 101, 1001, 10001).
    private func thaiSixDigits(_ g: UInt64) -> String {
        let word = ["ศูนย์", "หนึ่ง", "สอง", "สาม", "สี่", "ห้า", "หก", "เจ็ด", "แปด", "เก้า"]
        let places: [(UInt64, String)] = [
            (100_000, "แสน"), (10_000, "หมื่น"), (1_000, "พัน"), (100, "ร้อย"), (10, "สิบ"),
        ]
        var out = ""
        var rest = g
        for (value, place) in places {
            let d = rest / value
            rest %= value
            guard d > 0 else { continue }
            if place == "สิบ" {
                if d == 1 { out += "สิบ" }
                else if d == 2 { out += "ยี่สิบ" }
                else { out += word[Int(d)] + "สิบ" }
            } else {
                out += word[Int(d)] + place
            }
        }
        if rest > 0 {
            if rest == 1 && !out.isEmpty { out += "เอ็ด" } else { out += word[Int(rest)] }
        }
        return out
    }

    /// M7 lát 86: THAIDIGIT / THAINUMSOUND / THAINUMSTRING / THAISTRINGLENGTH.
    /// Mỗi hàm đúng 1 đối số theo MS-XLSX §2.2 (thừa/thiếu → #VALUE!).
    private func thaiText(_ name: String, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        switch name {
        case "THAIDIGIT": return .string(thaiDigit(try tx(a[0])))
        case "THAINUMSOUND": return try bahtText(a)
        case "THAINUMSTRING": return try thaiNumString(a)
        default: // THAISTRINGLENGTH
            return .number(Double(try tx(a[0]).count))
        }
    }

    /// THAIDIGIT(text): mỗi chữ số Ả Rập 0–9 → chữ số Thái ๐–๙ (U+0E50–U+0E59);
    /// ký tự khác giữ nguyên (kể cả dấu phẩy, dấu chấm, chữ Thái). Đối số ép
    /// thành chuỗi như LEN (số → General, TRUE → "TRUE", trống → "").
    private func thaiDigit(_ s: String) -> String {
        str(s.unicodeScalars.map { sc in
            if sc.value >= 0x30, sc.value <= 0x39 {
                return Unicode.Scalar(0x0E50 + (sc.value - 0x30))!
            }
            return sc
        })
    }

    /// THAINUMSTRING(number): số → chữ Thái, KHÔNG kèm "บาท"/"สตางค์" (khác
    /// THAINUMSOUND/BAHTTEXT). Phần nguyên đọc theo thaiBahtWords; phần thập
    /// phân đọc từng chữ số sau "จุด" (cách đọc số thập phân trong tiếng Thái);
    /// âm thêm "ลบ"; 0 → "ศูนย์". |số| ≥ 1e15 → #NUM! (cùng giới hạn BAHTTEXT);
    /// không phải số → #VALUE!.
    /// Giả định cần kiểm bằng Excel thật (COM): phần thập phân đọc "จุด" +
    /// từng chữ số; giới hạn 1e15.
    private func thaiNumString(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let d = try nm(a[0])
        guard d.isFinite, abs(d) < 1e15 else { throw fail(FormulaErrors.num) }
        if d == 0 { return .string("ศูนย์") }
        let sign = d < 0 ? "ลบ" : ""
        // generalNumberString: 15 chữ số có nghĩa, dạng thường trong giới hạn
        // 1e15 nên không có "E"; phần thập phân lấy đúng các chữ số hiện ra.
        let repr = FormulaEvaluator.generalNumberString(abs(d))
        let parts = repr.split(separator: ".", omittingEmptySubsequences: false)
        let intPart = UInt64(parts[0]) ?? 0
        var out = sign + thaiBahtWords(intPart)
        if parts.count > 1 {
            let digitWord = ["ศูนย์", "หนึ่ง", "สอง", "สาม", "สี่", "ห้า", "หก", "เจ็ด", "แปด", "เก้า"]
            var frac = ""
            for ch in parts[1] {
                guard let v = ch.wholeNumberValue else { break }
                frac += digitWord[v]
            }
            if !frac.isEmpty { out += "จุด" + frac }
        }
        return .string(out)
    }

    /// THAISTRINGLENGTH(text): số cụm chữ (extended grapheme cluster) trong
    /// chuỗi — ký tự gốc + dấu kết hợp (sara, dấu thanh) đếm là 1, trong khi
    /// LEN đếm từng Unicode scalar. Vd "ก่" = 1 (LEN = 2), "สวัสดี" = 4 (LEN = 6).
    /// Đối số ép thành chuỗi như LEN. Giả định cần kiểm bằng Excel thật (COM):
    /// Excel đếm "ký tự Thái" theo cụm chữ. Ngoại lệ đã biết: dãy "sara am"
    /// tách (ก + ํ U+0E4D + า U+0E32) đếm là 2 vì า là chữ cái độc lập (Lo);
    /// Excel có thể đếm là 1 đơn vị hiển thị — chờ kiểm COM.
    /// (Phần đếm nằm trong thaiText: `tx(a[0]).count` — String.count của Swift
    /// chính là số extended grapheme cluster theo UAX #29.)

    /// M7 lát 86: ROUNDBAHTDOWN / ROUNDBAHTUP (number) — làm tròn về đồng baht
    /// nguyên, 1 đối số theo MS-XLSX §2.2. Tương đương ROUNDDOWN/ROUNDUP với
    /// num_digits = 0: DOWN về 0, UP xa 0 (kể cả số âm: -123.99 → -123 / -124).
    /// Không phải số → #VALUE!. (Đường tính Decimal sao y roundDir ở digits = 0.)
    private func roundBaht(_ up: Bool, _ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 1...1)
        let x = try nm(a[0])
        if x == 0 { return .number(0) }
        let ax = abs(x)
        var result: Double
        if var dec = Decimal(string: String(format: "%.15g", ax)) {
            var out = Decimal()
            NSDecimalRound(&out, &dec, 0, up ? .up : .down)
            result = Double("\(out)") ?? NSDecimalNumber(decimal: out).doubleValue
        } else {
            result = up ? ax.rounded(.up) : ax.rounded(.down)
        }
        guard result.isFinite else { throw fail(FormulaErrors.num) }
        return .number(x < 0 ? -result : result)
    }

    // MARK: FILTERXML — trình phân tích XML tối thiểu + XPath con

    /// FILTERXML(xml, xpath): trả giá trị chuỗi của nút khớp đầu tiên;
    /// không khớp → #N/A; XML/XPath hỏng → #VALUE!.
    /// Hỗ trợ: / // tên * text() @tên [n] [last()] [@tên='giá trị'],
    /// không hỗ trợ hàm XPath.
    private func filterXML(_ a: [FormulaExpr]) throws -> CellValue {
        try need(a, 2...2)
        let xml = try tx(a[0])
        let xpath = try tx(a[1])
        var parser = FXParser(xml: xml)
        guard let root = parser.parse(),
              let steps = FXXPath.parse(xpath) else {
            throw fail(FormulaErrors.value)
        }
        switch FXXPath.evaluate(steps, on: root) {
        case .value(let s): return .string(s)
        case .noMatch: throw fail(FormulaErrors.na)
        case .invalid: throw fail(FormulaErrors.value)
        }
    }
}

/// Nút XML tối thiểu cho FILTERXML (tránh tên XML* của Foundation trên macOS).
/// Lớp (tham chiếu) để vị từ [n] nhóm được theo cha thật.
private final class FXNode {
    let name: String
    var attributes: [(String, String)] = []
    var parts: [FXPart] = []
    init(name: String) { self.name = name }
    var children: [FXNode] {
        parts.compactMap { if case .element(let n) = $0 { return n }; return nil }
    }
    /// Toàn bộ văn bản con cháu, theo đúng thứ tự tài liệu.
    var stringValue: String {
        parts.map { switch $0 { case .text(let t): return t; case .element(let n): return n.stringValue } }.joined()
    }
    /// Chỉ văn bản trực tiếp (cho text()).
    var directText: String {
        parts.compactMap { if case .text(let t) = $0 { return t }; return nil }.joined()
    }
    /// Có nút văn bản trực tiếp nào không (kể cả rỗng).
    var hasTextParts: Bool {
        parts.contains { if case .text = $0 { return true }; return false }
    }
}

private enum FXPart { case text(String); case element(FXNode) }

/// Kết quả đánh giá XPath: giá trị / không khớp / XPath không dùng được.
private enum FXResult { case value(String); case noMatch; case invalid }

/// Trình phân tích XML tối thiểu: phần tử, thuộc tính, văn bản, CDATA,
/// chú thích, khai báo <?...?>, DOCTYPE (bỏ qua), thực thể &amp; &lt; &gt;
/// &quot; &apos; &#...; &#x...;. XML không hợp lệ → parse() trả nil.
private struct FXParser {
    var chars: [Character]
    var i = 0

    init(xml: String) { chars = Array(xml) }

    mutating func parse() -> FXNode? {
        skipMisc()
        guard let root = parseElement() else { return nil }
        skipMisc()
        guard i == chars.count else { return nil }
        return root
    }

    private mutating func skipMisc() {
        while i < chars.count {
            skipWhitespace()
            if startsWith("<?") {
                guard skipUntil("?>") else { return }
            } else if startsWith("<!--") {
                guard skipUntil("-->") else { return }
            } else if startsWith("<!DOCTYPE") || startsWith("<!doctype") {
                guard skipDoctype() else { return }
            } else {
                return
            }
        }
    }

    private mutating func skipWhitespace() {
        while i < chars.count, chars[i] == " " || chars[i] == "\t" || chars[i] == "\n" || chars[i] == "\r" { i += 1 }
    }

    private func startsWith(_ s: String) -> Bool {
        let cs = Array(s)
        guard i + cs.count <= chars.count else { return false }
        return Array(chars[i..<(i + cs.count)]) == cs
    }

    /// Bỏ qua tới sau chuỗi kết thúc; false nếu không tìm thấy.
    private mutating func skipUntil(_ end: String) -> Bool {
        let cs = Array(end)
        var j = i
        while j + cs.count <= chars.count {
            if Array(chars[j..<(j + cs.count)]) == cs { i = j + cs.count; return true }
            j += 1
        }
        return false
    }

    private mutating func skipDoctype() -> Bool {
        // Tới '>' đầu tiên, trừ khi có '[' thì tới "]>".
        var depth = 0
        while i < chars.count {
            if chars[i] == "[" { depth += 1 }
            if chars[i] == "]" { depth -= 1 }
            if chars[i] == ">" && depth <= 0 { i += 1; return true }
            i += 1
        }
        return false
    }

    private mutating func parseName() -> String? {
        let start = i
        while i < chars.count {
            let c = chars[i]
            if c.isLetter || c.isNumber || c == "_" || c == "-" || c == "." || c == ":" { i += 1 } else { break }
        }
        guard i > start else { return nil }
        return String(chars[start..<i])
    }

    private mutating func decodeEntities(_ s: String) -> String? {
        guard s.contains("&") else { return s }
        var out = ""
        var rest = s[...]
        while let amp = rest.firstIndex(of: "&") {
            out += rest[..<amp]
            rest = rest[amp...]
            guard let semi = rest.firstIndex(of: ";") else { return nil }
            let ent = String(rest[rest.index(after: rest.startIndex)..<semi])
            switch ent {
            case "amp": out += "&"
            case "lt": out += "<"
            case "gt": out += ">"
            case "quot": out += "\""
            case "apos": out += "'"
            default:
                if ent.hasPrefix("#x") || ent.hasPrefix("#X") {
                    guard let v = UInt32(ent.dropFirst(2), radix: 16), let sc = Unicode.Scalar(v) else { return nil }
                    out.append(Character(sc))
                } else if ent.hasPrefix("#") {
                    guard let v = UInt32(ent.dropFirst()), let sc = Unicode.Scalar(v) else { return nil }
                    out.append(Character(sc))
                } else {
                    return nil
                }
            }
            rest = rest[rest.index(after: semi)...]
        }
        out += rest
        return out
    }

    private mutating func parseElement() -> FXNode? {
        guard i < chars.count, chars[i] == "<", i + 1 < chars.count, chars[i + 1] != "/", chars[i + 1] != "!",
              chars[i + 1] != "?" else { return nil }
        i += 1
        guard let name = parseName() else { return nil }
        let node = FXNode(name: name)
        // Thuộc tính.
        while true {
            skipWhitespace()
            guard i < chars.count else { return nil }
            if startsWith("/>") { i += 2; return node }
            if chars[i] == ">" { i += 1; break }
            guard let attr = parseName() else { return nil }
            skipWhitespace()
            guard i < chars.count, chars[i] == "=" else { return nil }
            i += 1
            skipWhitespace()
            guard i < chars.count, chars[i] == "\"" || chars[i] == "'" else { return nil }
            let quote = chars[i]
            i += 1
            let start = i
            while i < chars.count, chars[i] != quote { i += 1 }
            guard i < chars.count else { return nil }
            guard let value = decodeEntities(String(chars[start..<i])) else { return nil }
            node.attributes.append((attr, value))
            i += 1
        }
        // Nội dung.
        while i < chars.count {
            if startsWith("</") {
                i += 2
                guard let close = parseName(), close == name else { return nil }
                skipWhitespace()
                guard i < chars.count, chars[i] == ">" else { return nil }
                i += 1
                return node
            }
            if startsWith("<!--") {
                guard skipUntil("-->") else { return nil }
                continue
            }
            if startsWith("<![CDATA[") {
                i += 9
                let start = i
                guard skipUntil("]]>") else { return nil }
                node.parts.append(.text(String(chars[start..<(i - 3)])))
                continue
            }
            if startsWith("<?") {
                guard skipUntil("?>") else { return nil }
                continue
            }
            if chars[i] == "<" {
                guard let child = parseElement() else { return nil }
                node.parts.append(.element(child))
                continue
            }
            let start = i
            while i < chars.count, chars[i] != "<" { i += 1 }
            guard let text = decodeEntities(String(chars[start..<i])) else { return nil }
            node.parts.append(.text(text))
        }
        return nil
    }
}

/// Bước XPath con cho FILTERXML.
private enum FXPred {
    case index(Int)            // [n] / [last()] ([-1])
    case attr(String, String?) // [@tên='giá trị'] / [@tên]
}

private enum FXStep {
    case child(String, FXPred?)      // tên phần tử hoặc "*"
    case descendant(String, FXPred?) // //tên — mọi hậu duệ khớp
    case text                        // text() — chỉ ở cuối
    case attribute(String)           // @tên — chỉ ở cuối
}

/// XPath con: / // tên * text() [n] [last()] [@tên='giá trị']. Hỏng → parse() trả nil.
private enum FXXPath {
    static func parse(_ xpath: String) -> [FXStep]? {
        let s = xpath.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return nil }
        let chars = Array(s)
        var i = 0
        var steps: [FXStep] = []
        // Đường tuyệt đối phải bắt đầu bằng '/'.
        guard chars[0] == "/" else { return nil }
        while i < chars.count {
            guard chars[i] == "/" else { return nil }
            var descendant = false
            if i + 1 < chars.count, chars[i + 1] == "/" {
                descendant = true
                i += 1
            }
            i += 1
            // Đọc một đoạn tới '/' tiếp theo.
            let start = i
            while i < chars.count, chars[i] != "/" { i += 1 }
            let segment = String(chars[start..<i])
            guard !segment.isEmpty else { return nil }
            guard let parsed = parseSegment(segment, descendant: descendant) else { return nil }
            steps += parsed
        }
        guard !steps.isEmpty else { return nil }
        // text() / @attr chỉ được ở cuối.
        for step in steps.dropLast() {
            if case .text = step { return nil }
            if case .attribute = step { return nil }
        }
        return steps
    }

    private static func parseSegment(_ segment: String, descendant: Bool) -> [FXStep]? {
        var name = segment
        var pred: FXPred? = nil
        if let open = name.firstIndex(of: "[") {
            guard name.hasSuffix("]") else { return nil }
            let body = String(name[name.index(after: open)..<name.index(before: name.endIndex)])
            if body == "last()" { pred = .index(-1) }
            else if let n = Int(body), n >= 1 { pred = .index(n) }
            else if body.hasPrefix("@") {
                let inner = String(body.dropFirst())
                if let eq = inner.firstIndex(of: "=") {
                    let attr = String(inner[..<eq]).trimmingCharacters(in: .whitespaces)
                    var value = String(inner[inner.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
                    guard !attr.isEmpty, value.count >= 2,
                          (value.hasPrefix("'") && value.hasSuffix("'"))
                          || (value.hasPrefix("\"") && value.hasSuffix("\"")) else { return nil }
                    value = String(value.dropFirst().dropLast())
                    pred = .attr(attr, value)
                } else {
                    let attr = inner.trimmingCharacters(in: .whitespaces)
                    guard !attr.isEmpty, !attr.contains(" ") else { return nil }
                    pred = .attr(attr, nil)
                }
            } else { return nil }
            name = String(name[..<open])
        }
        if name == "text()" {
            guard pred == nil else { return nil }
            // "//text()": văn bản của mọi hậu duệ.
            return descendant ? [.descendant("*", nil), .text] : [.text]
        }
        if name.hasPrefix("@") {
            guard pred == nil else { return nil }
            let attr = String(name.dropFirst())
            guard !attr.isEmpty else { return nil }
            // "//@id": thuộc tính của mọi hậu duệ.
            return descendant ? [.descendant("*", nil), .attribute(attr)] : [.attribute(attr)]
        }
        guard !name.isEmpty, name != ".", name != ".." else { return nil }
        return [descendant ? .descendant(name, pred) : .child(name, pred)]
    }

    static func evaluate(_ steps: [FXStep], on root: FXNode) -> FXResult {
        // (nút, cha thật) — cha dùng để nhóm vị từ [n] theo đúng XPath.
        // Bắt đầu từ nút tài liệu (con là gốc) để "/a" khớp phần tử gốc.
        let document = FXNode(name: "")
        document.parts = [.element(root)]
        var current: [(FXNode, FXNode)] = [(document, document)]
        for step in steps {
            switch step {
            case .child(let name, let pred):
                var next: [(FXNode, FXNode)] = []
                for (node, _) in current {
                    next += node.children
                        .filter { name == "*" || matches($0.name, name) }
                        .map { ($0, node) }
                }
                current = applyPredicate(next, pred)
            case .descendant(let name, let pred):
                var next: [(FXNode, FXNode)] = []
                for (node, _) in current {
                    next += descendants(of: node)
                        .filter { name == "*" || matches($0.0.name, name) }
                }
                current = applyPredicate(next, pred)
            case .text:
                // Nút văn bản đầu tiên theo thứ tự tài liệu (nút không có
                // văn bản trực tiếp thì không đóng góp nút văn bản nào).
                for (node, _) in current where node.hasTextParts {
                    return .value(node.directText)
                }
                return .noMatch
            case .attribute(let attr):
                // Thuộc tính đầu tiên theo thứ tự tài liệu.
                for (node, _) in current {
                    if let value = node.attributes.first(where: { $0.0 == attr })?.1 {
                        return .value(value)
                    }
                }
                return .noMatch
            }
            if current.isEmpty { return .noMatch }
        }
        guard let first = current.first else { return .noMatch }
        return .value(first.0.stringValue)
    }

    /// "b" khớp "b" hoặc "ns:b" (so tên cục bộ sau ':').
    private static func matches(_ tag: String, _ name: String) -> Bool {
        if tag == name { return true }
        if let colon = tag.lastIndex(of: ":") {
            return String(tag[tag.index(after: colon)...]) == name
        }
        return false
    }

    /// [n]: phần tử thứ n trong mỗi nhóm cùng cha; [last()] ([-1]): cuối mỗi nhóm.
    /// [@tên='giá trị']: chỉ giữ nút có thuộc tính đó (bằng giá trị, hoặc chỉ
    /// tồn tại khi không cho giá trị). Giữ nguyên thứ tự tài liệu toàn cục.
    private static func applyPredicate(_ nodes: [(FXNode, FXNode)], _ pred: FXPred?) -> [(FXNode, FXNode)] {
        guard let pred = pred else { return nodes }
        switch pred {
        case .attr(let name, let value):
            return nodes.filter { node, _ in
                guard let v = node.attributes.first(where: { $0.0 == name })?.1 else { return false }
                return value.map { $0 == v } ?? true
            }
        case .index(let n):
            var counts: [ObjectIdentifier: Int] = [:]
            var totals: [ObjectIdentifier: Int] = [:]
            for (_, parent) in nodes {
                totals[ObjectIdentifier(parent), default: 0] += 1
            }
            var out: [(FXNode, FXNode)] = []
            for pair in nodes {
                let key = ObjectIdentifier(pair.1)
                counts[key, default: 0] += 1
                let idx = counts[key]!
                if n == -1 {
                    if idx == totals[key] { out.append(pair) }
                } else if idx == n {
                    out.append(pair)
                }
            }
            return out
        }
    }

    /// Mọi hậu duệ (theo thứ tự tài liệu) kèm cha thật của từng nút.
    private static func descendants(of node: FXNode) -> [(FXNode, FXNode)] {
        var out: [(FXNode, FXNode)] = []
        for child in node.children {
            out.append((child, node))
            out += descendants(of: child)
        }
        return out
    }
}
