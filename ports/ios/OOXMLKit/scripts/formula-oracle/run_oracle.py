#!/usr/bin/env python3
"""Đối chiếu engine công thức của OOXMLKit với LibreOffice Calc trên cùng một tệp XLSX.

  python3 -I scripts/formula-oracle/run_oracle.py [--bench PATH] [--out DIR] [--cases FILE]

Quy trình: sinh XLSX (sheet D = dữ liệu, sheet Cases = công thức, KHÔNG có giá trị đệm) →
LibreOffice headless mở, tính, lưu lại → đọc giá trị LibreOffice tính được → chạy
`ooxml-bench eval` trên CHÍNH tệp gốc → so từng ô.

LibreOffice chỉ là oracle tham khảo (không chép mã, không phải Microsoft Excel). Hàm mà bản
LibreOffice đang cài không biết (trả #NAME?) được xếp riêng, không tính là engine sai.
Chỉ dùng thư viện chuẩn của Python.
"""
import json, math, os, re, shutil, subprocess, sys, tempfile, zipfile
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
PKG = os.path.abspath(os.path.join(HERE, "..", ".."))
NS = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
RNS = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"

# Hàm ra đời sau Excel 2007: trong tệp phải mang tiền tố _xlfn. (mảng động: _xlfn._xlws.).
# Ngoại lệ đã kiểm (M7 lát 78): LibreOffice 24.2.7.2 KHÔNG phân giải
# _xlfn.NETWORKDAYS.INTL / _xlfn.WORKDAY.INTL khi nhập XLSX (trả #NAME?) dù
# tài liệu LO ghi có hai hàm này từ 4.3 (không gian tên COM.MICROSOFT.*);
# ghi tên trần thì LO tính đúng. Vì vậy 30 ca INTL trong cases.txt được xếp
# "oracle không hỗ trợ" ở lượt chạy chuẩn; đối chứng bằng probe tên trần
# (xem lat78-probe-bare.log): 30/30 khớp, 0 lệch. Engine đọc đúng cả hai dạng.
# M7 lát 79: LibreOffice 24.2.7.2 KHÔNG có ISO.CEILING (trả #NAME? dù ghi
# _xlfn.ISO.CEILING); engine trả đúng giá trị Excel (ISO.CEILING(4.2)=5).
# Hai ca ISO.CEILING trong cases.txt được xếp "oracle không hỗ trợ".
# M7 lát 102: LibreOffice 24.2.7.2 phân giải `Sheet!Tên` CHỈ trong phạm vi
# cục bộ của sheet đó, KHÔNG rơi về tên workbook (probe-lat102: `Data!Tong`,
# `Data!Gia`, `Data!TyLe`, `TongHop!Dyn` đều #NAME? dù tên workbook tồn tại;
# Excel rơi về workbook — engine theo Excel). Tên động (OFFSET) thì LO khớp:
# SUM(Dyn)=6, ROWS(Dyn)=3, INDEX(Dyn,2)=2. `Tên#` chưa kiểm được bằng LO
# 24.2 vì LO chưa có SEQUENCE (ô neo #NAME? nên Neo# → #VALUE!).
# M7 lát 103: tham chiếu có cấu trúc của bảng (ListObject) — LibreOffice 24.2.7.2
# hiểu hầu hết dạng (probe-lat103, 23 ca) nhưng lệch Excel ở 4 điểm; engine theo
# Excel: (1) cột lạ `Bang1[KhongCo]` → LO #NAME?, Excel #REF!; (2) bảng lạ
# `BangX[Gia]` → LO #VALUE!, Excel #REF!; (3) nhiều cột `Bang1[[Gia],[Ten]]`
# → LO #N/A, Excel hợp lệ (vùng gộp); (4) `@Gia` viết tắt → LO #NAME?, Excel
# hợp lệ (chỉ `[[#This Row],[Gia]]` chạy trên LO). Tên bảng trần `SUM(Bang1)`
# = 120 (toàn bảng kể cả hàng tổng) — theo LO, chưa kiểm bằng Excel thật (#11).
# M7 lát 111: #SPILL! KHÔNG đối chiếu được bằng LO 24.2.7.2 (probe-lat111.py,
# probe-lat111b.py): LO không có SEQUENCE/SORT (trả #NAME? dù ghi _xlfn.),
# hằng mảng {1;2;3} và TRANSPOSE({1,2,3}) không tràn khi chuyển đổi XLSX
# (chỉ giữ góc trên-trái, ô tràn không xuất hiện) nên không lộ #SPILL! khi
# chặn. Engine theo tài liệu Microsoft: vùng tràn bị chặn (ô có nội dung,
# kể cả công thức trả "") hoặc tràn khỏi biên sheet → #SPILL! ở ô neo.
# M7 lát 112: INDIRECT("D1#") KHÔNG đối chiếu được bằng LO 24.2.7.2
# (probe-lat112.py): LO không có SEQUENCE (neo luôn #NAME?) và INDIRECT("...#")
# nào LO cũng trả #REF! — không phân biệt neo tràn được hay không. Engine theo
# Excel 365: "D1#" → vùng tràn của neo; neo không tràn → #REF!; "#" sau
# vùng/hàng/cột → #REF!; neo bị chặn tràn → #SPILL! lan qua.
# M7 lát 113: OFFSET trên vùng tràn KHÔNG đối chiếu được bằng LO 24.2.7.2
# (probe-lat113.py): LO không có SEQUENCE (neo luôn #NAME?) nên OFFSET(D1#...)
# nào LO cũng trả #VALUE! — kể cả ca neo hằng (trùng #VALUE! của Excel) và
# OFFSET(D61#,-1,0) (LO #VALUE!, Excel #REF!). Engine theo Microsoft Support
# "OFFSET function": vùng tràn là tham chiếu hợp lệ; ngoài lưới tràn đọc ô
# thật; vượt lưới đệm ô trống; cao/rộng ≤ 0 → #VALUE!; dịch khỏi bảng → #REF!.
XLFN = ["CONCAT", "TEXTJOIN", "IFS", "SWITCH", "IFNA", "STDEV.S", "STDEV.P", "VAR.S", "VAR.P", "MODE.SNGL",
        "PERCENTILE.INC", "PERCENTILE.EXC", "QUARTILE.INC", "QUARTILE.EXC", "PERCENTRANK.INC", "PERCENTRANK.EXC",
        "RANK.EQ", "RANK.AVG", "COVARIANCE.P", "COVARIANCE.S", "FORECAST.LINEAR", "NORM.DIST", "NORM.S.DIST",
        "NORM.INV", "NORM.S.INV", "SKEW.P", "XLOOKUP", "XMATCH", "SEQUENCE", "UNIQUE", "TAKE", "DROP", "XOR",
        "SHEET", "SHEETS", "NETWORKDAYS.INTL", "WORKDAY.INTL",
        # M7 lát 79: hàm 2010+ trong nhóm tương thích cũ / làm tròn chính xác.
        "CEILING.PRECISE", "FLOOR.PRECISE", "ISO.CEILING", "GAMMALN.PRECISE",
        # M7 lát 80: web / văn bản châu Á.
        "ENCODEURL", "BAHTTEXT", "FILTERXML",
        # M7 lát 87: ISOMITTED (Excel 365, lưu dạng _xlfn.ISOMITTED).
        "ISOMITTED",
        # M7 lát 88: REGEX* (Microsoft 365, lưu dạng _xlfn.REGEX…).
        "REGEXTEST", "REGEXEXTRACT", "REGEXREPLACE",
        # M7 lát 101: TRIMRANGE (Excel 365, cắt rìa trống) + TRANSLATE /
        # DETECTLANGUAGE (dịch vụ trực tuyến, ngoài phạm vi engine).
        "TRIMRANGE", "TRANSLATE", "DETECTLANGUAGE"]
XLWS = ["FILTER", "SORT"]

# Chỗ LibreOffice 24.2 cho kết quả khác hành vi Excel được ghi trong tài liệu của Microsoft. Engine theo Excel.
# CHƯA kiểm bằng Excel thật trong môi trường này — cần xác nhận ở bước đối chiếu Office (issue #11).
LO_ERR = "LibreOffice xuất mã lỗi nội bộ (Err:502/504…) thành #VALUE!; Excel trả #NUM!"
KNOWN_ORACLE_DIFFERENCES = {
    # Lỗi và đối số sai: LibreOffice gom nhiều mã lỗi về #VALUE! khi xuất XLSX.
    "SQRT(-1)": "Excel trả #NUM!; LibreOffice ghi #VALUE! khi xuất XLSX",
    "LN(0)": LO_ERR, "LOG(0)": LO_ERR,
    "LARGE(D!A1:A10,11)": LO_ERR, "SMALL(D!A1:A10,0)": LO_ERR,
    "PERCENTILE(D!A1:A10,1.1)": LO_ERR, "QUARTILE(D!A1:A10,5)": LO_ERR,
    "NORM.INV(0,0,1)": LO_ERR, "NORM.INV(1.5,0,1)": LO_ERR,
    # M7 lát 79: tên tương thích cũ — lỗi miền: Excel #NUM!, LibreOffice #VALUE!.
    "GAMMALN(0)": LO_ERR, "TDIST(2,10,3)": LO_ERR, "NORMDIST(0,0,0,TRUE)": LO_ERR,
    # CHIDIST/BETADIST ngoài miền: LibreOffice kẹp về CDF = 1 thay vì báo lỗi.
    "CHIDIST(-1,2)": "x < 0: Excel #NUM!; LibreOffice kẹp về CDF = 1",
    "BETADIST(2,2,3)": "x ngoài [0,1]: Excel #NUM!; LibreOffice kẹp về CDF = 1",
    "CORREL(D!A1:A3,D!D1:D2)": "Hai vùng khác kích thước: Excel #N/A; LibreOffice #VALUE!",
    "MODE(D!A1:A3)": "Không có giá trị lặp: Excel #N/A; LibreOffice #VALUE!",
    "IRR(D!N2:N5)": "Dòng tiền toàn dương: Excel #NUM!; LibreOffice #N/A",
    "DATEDIF(D!C3,D!C1,\"D\")": "Ngày đầu sau ngày cuối: Excel #NUM!; LibreOffice #VALUE!",
    "DATEDIF(D!C1,D!C3,\"X\")": "Đơn vị không hợp lệ: Excel #NUM!; LibreOffice #VALUE!",
    "VLOOKUP(7,D!H1:I8,3,FALSE)": "Cột trả về vượt vùng: Excel #REF!; LibreOffice #VALUE!",
    "EXACT(TRUE,\"TRUE\")": "Excel ép logic thành văn bản (\"TRUE\") nên khớp; LibreOffice so kiểu nghiêm ngặt → FALSE",
    "SERIESSUM(0,0,1,1)": "0^0: Excel #NUM! (như POWER(0,0)); LibreOffice #VALUE!",
    "HLOOKUP(\"b\",D!K1:M2,3,FALSE)": "Hàng trả về vượt vùng: Excel #REF!; LibreOffice #VALUE!",
    "POWER(0,0)": "Excel #NUM!; LibreOffice trả 1",
    "POWER(-8,1/3)": "Cơ số âm, mũ phân số: Excel #NUM!; LibreOffice trả -2",
    "POWER(0,-1)": "Excel #DIV/0!; LibreOffice #NUM!",
    # M7 lát 90: toán tử ^ — Excel phân biệt ^ với POWER() (căn lẻ được
    # phép); LibreOffice theo POWER() cho 0^-1 và 0^0.
    "0^-1": "Excel #DIV/0!; LibreOffice #NUM!",
    "0^0": "Excel #NUM!; LibreOffice trả 1",
    # M7 lát 90: mã cuối tuần số không hợp lệ — Excel #NUM!, LibreOffice #VALUE!.
    "NETWORKDAYS.INTL(DATE(2024,1,1),DATE(2024,1,7),20)": LO_ERR,
    "COUNT(D!A1:E10)": "Excel bỏ qua TRUE/FALSE nằm trong vùng tham chiếu; LibreOffice đếm cả",
    "SUM(D!E1:E2)": "Excel bỏ qua TRUE/FALSE trong vùng tham chiếu (=0); LibreOffice cộng (=1)",
    "AVERAGE(D!E1:E2)": "Excel bỏ qua TRUE/FALSE trong vùng tham chiếu (#DIV/0!); LibreOffice tính",
    "MAX(D!E1:E2)": "Excel bỏ qua TRUE/FALSE trong vùng tham chiếu (=0); LibreOffice trả TRUE",
    # Văn bản viết thẳng làm đối số số: Excel ép sang số, LibreOffice (cấu hình mặc định) báo lỗi.
    'SUM("3",4)': "Đối số chuỗi số viết thẳng: Excel ép thành 3 (=7); LibreOffice #VALUE!",
    'AVERAGE(1,"3",TRUE)': "Excel ép chuỗi số và TRUE khi viết thẳng làm đối số; LibreOffice #VALUE!",
    'MAX(D!A1:A10,"5")': "Excel ép chuỗi số viết thẳng; LibreOffice #VALUE!",
    "TRUE>5": "Excel xếp logic lớn hơn số (TRUE); LibreOffice so TRUE như 1",
    "PERCENTRANK(D!A1:A10,20.5)": "Excel cắt cụt về 3 chữ số; LibreOffice làm tròn",
    "PERCENTRANK.INC(D!A1:A10,15)": "Excel cắt cụt về 3 chữ số; LibreOffice làm tròn",
    'TEXTJOIN("|",FALSE,D!E1:E5)': "Excel nối bool thành TRUE/FALSE; LibreOffice ghi 1/0",
    'FIND("","abc")': "Chuỗi tìm rỗng: Excel trả 1; LibreOffice #VALUE!",
    "LEN(TRUE)": "Excel đếm chữ của \"TRUE\" (=4); LibreOffice đếm 1",
    "CONCATENATE(1,2,TRUE)": "Excel nối bool thành \"TRUE\"; LibreOffice ghi 1",
    "VALUE(TRUE)": "Excel #VALUE!; LibreOffice trả 1",
    "TYPE(TRUE)": "Excel: TYPE(TRUE)=4 (logic); LibreOffice coi logic là số (=1)",
    'TEXT(-0.4,"0")': "Excel trả \"-0\" (hành vi đã biết); LibreOffice trả \"0\"",
    # M7 lát 89: A/P — Excel in hoa, LibreOffice in thường.
    'TEXT(45356.75,"hh:mm A/P")': 'A/P: Excel in "06:00 P"; LibreOffice in thường "06:00 p" — engine theo Excel',
    'TEXT(-0.0001,"0.00")': "Excel giữ dấu âm khi làm tròn về 0 (\"-0.00\"); LibreOffice trả \"0.00\"",
    'TEXT(0,"#.##")': "Excel in dấu chấm lẻ loi (\".\") khi mẫu chỉ có # và giá trị 0; LibreOffice trả chuỗi rỗng",
    'TEXT(TRUE,"0")': "Excel: TEXT không ép logic thành số, trả \"TRUE\"; LibreOffice trả \"1\"",
    "DATE(1900,1,1)": "Excel: 1 (gốc 1900-01-00); LibreOffice lệch 1 cho ngày trước 1900-03-01",
    "DATE(1900,2,29)": "Excel giữ ngày 29/2/1900 không có thật (=60); LibreOffice =61",
    "YEAR(1)": "Excel: 1900; LibreOffice: 1899 (khác gốc ngày trước 1900-03-01)",
    "SUM(FILTER(D!A1:A10,D!A1:A10>10))": "LibreOffice 24.2 chưa có FILTER (trả #VALUE! thay vì #NAME?)",
    # M7 lát 77: ma trận + thông tin — mã lỗi và giá trị phụ thuộc môi trường/ứng dụng.
    "MINVERSE({1,2;2,4})": "Ma trận suy biến: Excel #NUM!; LibreOffice ghi #VALUE! khi xuất XLSX",
    'SHEET("Nope")': "Tên sheet không có: Excel #REF!; LibreOffice #VALUE!",
    'CELL("address",D!B2)': "LibreOffice viết địa chỉ dạng $D.$B$2 (dấu .); Excel viết D!$B$2 (dấu !)",
    'CELL("filename",D!A1)': "LibreOffice trả đường dẫn tệp đang mở; engine trong bộ nhớ không giữ đường dẫn nên trả \"\"",
    'CELL("width",D!A1)': "Rộng cột mặc định: Excel 8,43; LibreOffice 9 (mặc định khác nhau)",
    'CELL("format",D!A1)': "Mã định dạng: Excel trả G cho General; LibreOffice trả F0",
    'INFO("release")': "Excel trả 16.0; LibreOffice trả số phiên bản của nó",
    'INFO("system")': "Phụ thuộc hệ điều hành: Excel trả mac/pcdos theo máy; LibreOffice trên Linux trả LINUX; engine trả mac (đích macOS/iOS)",
    'INFO("numfile")': "Excel đếm số sheet đang mở (2); LibreOffice đếm số tài liệu đang mở (1)",
    'INFO("origin")': "Excel trả $A$1; LibreOffice headless (không có cửa sổ) trả #N/A",
    'INFO("directory")': "Excel trả thư mục của tệp; LibreOffice headless trả #N/A; engine trong bộ nhớ trả \"\"",
    'INFO("osversion")': "Chuỗi hệ điều hành phụ thuộc máy; Excel/LO/engine trả khác nhau",
    # M7 lát 80: ENCODEURL / JIS / BAHTTEXT / FILTERXML.
    'ENCODEURL("")': 'Chuỗi rỗng: engine trả "" (theo Excel); LibreOffice trả #VALUE!',
    'ENCODEURL("abc-_.~123")': "'.' và '~': engine giữ nguyên theo RFC 3986; LibreOffice mã thành %2E %7E",
    'ENCODEURL("https://example.com/a b?x=1&y=2")': "'.': engine giữ nguyên theo RFC 3986; LibreOffice mã thành %2E",
    'JIS("Hello, World!")': "Khoảng trắng: engine → U+3000 (theo Excel, đối xứng ASC); LibreOffice giữ U+0020",
    'JIS("ABC xyz 09")': "Khoảng trắng: engine → U+3000 (theo Excel, đối xứng ASC); LibreOffice giữ U+0020",
    # M7 lát 297: BAHTTEXT — số 1 cuối của số nhiều chữ số đọc "เอ็ด"
    # theo quy tắc tiếng Thái (lát 296 đã sửa engine); LibreOffice trả
    # "หนึ่ง" (lỗi LO, chờ xác nhận bằng Excel thật qua #11).
    "BAHTTEXT(101)": "Số 1 cuối số nhiều chữ số: engine \"เอ็ด\" theo quy tắc Thái; LibreOffice trả \"หนึ่ง\"",
    "BAHTTEXT(1000001)": "Số 1 cuối số nhiều chữ số: engine \"เอ็ด\" theo quy tắc Thái; LibreOffice trả \"หนึ่ง\"",
    # M7 lát 81: ASC — đối xứng JIS.
    'ASC("Ｈｅｌｌｏ，　Ｗｏｒｌｄ！")': "Khoảng trắng toàn chiều rộng U+3000: engine → U+0020 (theo Excel); LibreOffice giữ U+3000",
    'ASC("ＡＢＣ　ｘｙｚ　０９")': "Khoảng trắng toàn chiều rộng U+3000: engine → U+0020 (theo Excel); LibreOffice giữ U+3000",
    'ASC("ヵヶ")': "ヵヶ: engine → ｶｹ (bảng đổi nửa chiều rộng JIS X 0201, như StrConv vbNarrow); LibreOffice giữ nguyên",
    # M7 lát 83/84: khác biệt *B / AREAS đã biết từ bản tích lũy (lát 88
    # đồng bộ vào map chuẩn để run_oracle.py --strict bao phủ như bản xlsx).
    'REPLACEB("abc",5,1,"X")': 'Vị trí bắt đầu vượt chuỗi: Excel nối chuỗi mới vào cuối (như REPLACE); LibreOffice #VALUE!',
    'LENB("ｱｲ")': 'LO đếm katakana nửa chiều rộng 2 byte; Excel đếm 1 byte (Shift-JIS) — engine theo Excel',
    'LENB("😀")': 'LO đếm 4 byte (UTF-8); engine đếm 2 byte (1 ký tự ngoài BMP = 2 byte theo mô hình DBCS)',
    'LENB(TRUE)': 'Excel đếm chữ của "TRUE" (=4); LibreOffice đếm 1 (như LEN đã biết)',
    'LEFTB("あいう",3)': 'LO đệm khoảng trắng khi vị trí byte cắt dở ký tự rộng ("あ "); engine bỏ ký tự bị cắt dở theo Excel',
    'RIGHTB("あいう",3)': 'LO đệm khoảng trắng ở đầu (" う"); engine bỏ ký tự bị cắt dở theo Excel',
    'MIDB("あいう",2,2)': 'LO đệm khoảng trắng ("  "); engine trả rỗng (ký tự không nằm gọn trong vùng byte)',
    'MIDB("ｱｲｳ",1,2)': 'LO đếm katakana nửa chiều rộng 2 byte ("ｱ"); engine đếm 1 byte ("ｱｲ") theo Excel',
    'LEFTB("ｱｲｳ",2)': 'LO đếm katakana nửa chiều rộng 2 byte ("ｱ"); engine đếm 1 byte ("ｱｲ") theo Excel',
    'REPLACEB("あいう",2,2,"X")': 'LO đệm khoảng trắng cho nửa ký tự bị cắt (" X う"); engine thay cả ký tự giao với vùng byte ("Xう"). Hành vi Excel thật với vùng byte cắt dở chưa kiểm được — cần #11',
    'REPLACEB("ｱｲｳ",1,2,"X")': 'LO đếm katakana nửa chiều rộng 2 byte; engine đếm 1 byte theo Excel',
    'FINDB("","abc")': 'Chuỗi tìm rỗng: Excel trả vị trí bắt đầu (=1); LibreOffice #VALUE! (như FIND đã biết)',
    'AREAS((A1:B2,(C3,D4)))': 'LibreOffice không hỗ trợ hợp nhất lồng nhau (#VALUE!); engine chấp nhận vì toán tử hợp nhất có tính kết hợp — hành vi Excel thật chưa kiểm được, cần #11',
    'AREAS((1,2))': 'Lỗi cú pháp trong ngoặc: engine ánh xạ mọi lỗi phân tích thành #NAME! (quy ước chung của engine); LibreOffice trả #VALUE!. Hành vi Excel thật với công thức lỗi cú pháp trong tệp chưa kiểm được — cần #11',
    'SUM((A1:B2,(C3,D4)))': 'LibreOffice không hỗ trợ hợp nhất lồng nhau (#VALUE!); engine chấp nhận vì toán tử hợp nhất có tính kết hợp — hành vi Excel thật chưa kiểm được, cần #11',
    # M7 lát 97: HYPERLINK trên mảng — LibreOffice 24.2 không có mảng động,
    # không tính HYPERLINK theo từng phần tử (trả liên kết đầu, bỏ tên hiển
    # thị); Excel 365 tràn {"A","B"} nên INDEX(...,2)="B" — engine theo Excel.
    'INDEX(HYPERLINK({"https://a.example","https://b.example"},{"A","B"}),2)': 'LibreOffice trả liên kết đầu "https://a.example"; Excel 365 trả tên hiển thị "B" — engine theo Excel',
    # M7 lát 98: BESSELK của LibreOffice mất chính xác ~3e-9 với x nhỏ
    # (K0(1): LO 0.421024441682191, K1(1): LO 0.601907227223457) — đã thấy
    # trong probe lát 73 (7 lệch, gồm BESSELK(1,0)/(1,1)); engine khớp
    # scipy (K0(1) = 0.42102443824070834, giá trị toán học đúng). Kiểm bằng
    # Excel thật chờ #11.
    'INDEX(BESSELK({1,2},0),1)': 'BESSELK của LibreOffice mất chính xác ~3.4e-9 với x nhỏ (K0(1): LO 0.421024441682191); engine 0.42102443824070834 khớp scipy',
    # M7 lát 100: triangulation_precision < 3 — Excel #NUM! theo tài liệu
    # Microsoft; LibreOffice trả #VALUE!.
    'EUROCONVERT(100,"DEM","FRF",FALSE,2)': "triangulation < 3: Excel #NUM!; LibreOffice #VALUE!",
    # M7 lát 122: `Sheet!A1:Sheet!B2` — LibreOffice 24.2.7.2 đọc tên sheet
    # MỘT CHỮ CÁI ở đầu phải của `:` thành tên cột: sheet dữ liệu của oracle
    # tên "D" nên `D!A1:D!A3` thành A1:D1 (= 44939.1), `D!A3:D!A1` thành
    # A3:D3 (= 45353.2), `D!F1:D!G2` thành D1:F1 (= 3.1, LO cộng cả TRUE).
    # Engine theo Excel (27.5 / 27.5 / 30.5 / 90255.5 / 300). Probe riêng
    # probe_lat122.py với sheet tên nhiều chữ (Data/Other/Third) thì LO khớp
    # engine 11/13 ca (2 ca còn lại: 3D đảo thứ tự LO chuẩn hóa, sheet lạ LO
    # bỏ qua — đều theo Excel, xem lát 106).
    'SUM(D!A1:D!A3)': 'Tên sheet "D" một chữ cái: LO đọc `D!` sau `:` thành cột D (A1:D1 = 44939.1); engine theo Excel = 27.5',
    'SUM(D!A3:D!A1)': 'Tên sheet "D" một chữ cái: LO đọc `D!` sau `:` thành cột D (A3:D3 = 45353.2); engine theo Excel = 27.5',
    'SUM(D!A1:D!B2)': 'Tên sheet "D" một chữ cái: LO đọc `D!` sau `:` thành cột D (A1:D1 = 44939.1); engine theo Excel = 30.5',
    'SUM(D!A1:D!D2)': 'Tên sheet "D" một chữ cái: LO đọc `D!` sau `:` thành cột D (A1:D1 = 44939.1); engine theo Excel = 90255.5',
    'SUM(D!F1:D!G2)': 'Tên sheet "D" một chữ cái: LO đọc `D!` sau `:` thành cột D (D1:F1 = 3.1, LO cộng cả TRUE); engine theo Excel = 300',
}

# Ca em chưa chắc Excel thật trả gì: KHÔNG gán đúng/sai cho engine, chờ đối chiếu Excel (issue #11).
UNVERIFIED_VS_EXCEL = {
    "LOG(10,1)": "Cơ số 1: Excel trả #DIV/0! theo 4 nguồn công khai độc lập (excelmojo, exceldemy x2, tutorialspoint, educba) + log(x)/log(1); engine đã sửa #NUM! -> #DIV/0! ở M7 lát 260; LO trả #VALUE! (artefact xuất Err nội bộ). Chưa đo bằng Excel thật — Windows xác nhận giúp qua #11 khi có dịp",
    "MAKEARRAY(2,2,LAMBDA(r,c,SEQUENCE(1,2)))": "LAMBDA tra ve mang nhieu o: Exceljet noi Excel tra #CALC! (quy tac chung: khong ho tro mang trong mang); engine tra #VALUE! (singleCellValue nil, cung quy uoc voi MAP/BYROW/SCAN/REDUCE khoa tu lat 28). Chi 1 nguon truc tiep + tai lieu Microsoft im lang — KHONG doi source o lat 261, khoa hanh vi hien tai bang test; Windows xac nhan bang Excel that qua #11 khi co dip",
    "MAP(MAP(LamRow(G4#),LAMBDA(x,1/x)),LAMBDA(y,y+1))": "O loi trong dau vao MAP: engine sap ca ket qua ve loi dau tien (lat 28, testMapErrorElementPropagates + chu thich trong mapArray); loi do than lambda tra ve van o lai dung o. Excel theo mo hinh moi o mot ket qua (Exceljet: MAP tra mot ket qua cho moi gia tri, cung hinh dang) co the giu loi theo tung o — KHONG doi source o lat 262, khoa hanh vi hien tai bang test; Windows xac nhan bang Excel that qua #11 khi co dip",
    "SUMIFS(C1:C3,D1:D3,\">1\")": "O loi trong vung TIEU CHI cua ho IFS: engine cho hang do truot khop, hang con lai van cong (lat 270: SUMIFS tren cua so D1#=[5,#DIV/0!,#DIV/0!] voi tieu chi '>1' = 10 — theo Bitsfolio: loi trong criteria range lam hang do khong khop, khong tra loi ca ham). Nhung co nguon (ExcelTool, COUNTIF) noi loi trong vung dem LAN ca ham; hai hanh vi xung dot giua COUNTIF don va SUMIFS — KHONG doi source o lat 270, khoa hanh vi hien tai bang test; Windows xac nhan bang Excel that qua #11 khi co dip",
    "COUNTIFS(A1:A3,#SPILL!)": "Tieu chi la gia tri loi #SPILL! (cua so bi chan lam tieu chi): engine dem o loi bang no -> 0 (lat 270, theo COUNTIF(A:A,NA()) dem o #N/A tren ExcelForum + hanh vi tieu chi loi da khoa lat 175). Rieng #SPILL! lam tieu chi chua co nguon truc tiep — Windows xac nhan bang Excel that qua #11 khi co dip",
    "AGGREGATE(9,6,A1#)": "Cua so bi chan (#SPILL!) lam doi so AGGREGATE voi option 6 (bo loi): engine bo ca loi #SPILL! cua cua so -> 0 gia tri -> SUM 0 (lat 276; option 0 van lan #SPILL!). Excel co the tra #SPILL! thay vi bo qua vi loi nam o chinh tham chieu tran chu khong phai trong vung — chua co nguon truc tiep — Windows xac nhan bang Excel that qua #11 khi co dip",
    "TAKE(A1:C4,A1#)": "So luong/chi so la cua so tran (lat 279): engine nang theo tung phan tu roi XEP CHONG DOC cac khoi (khep hon dem #N/A ben phai nhu VSTACK); phan tu loi/0/vuot gioi han -> loi do cho CA LAN GOI. Tai lieu cong khai (MS Support/ablebits/Keikai) chi chot quy tac nang tung phan tu cua o vo huong, khong chot cach Excel gop cac khoi ket qua cua TAKE/DROP/CHOOSEROWS/CHOOSECOLS (co the xep chong doc nhu engine, hoac #VALUE! cho doi so mang) — Windows xac nhan bang Excel that qua #11 khi co dip",
    "SEQUENCE(A1#,2)": "So luong (hang/cot/so goi) la cua so tran (lat 280): engine nang theo tung phan tu roi XEP CHONG DOC cac khoi nhu TAKE/DROP lat 279 (khep hon dem #N/A ben phai); phan tu loi/0/vuot gioi han -> loi do cho CA LAN GOI. Cung ly do nhu TAKE lat 279: tai lieu cong khai chi chot quy tac nang tung phan tu, khong chot cach Excel gop cac khoi ket qua cua SEQUENCE/WRAPROWS/WRAPCOLS/EXPAND — Windows xac nhan bang Excel that qua #11 khi co dip",
    "OFFSET(C1,0,0,A1#,1)": "Chieu cao/rong la cua so tran (lat 281): engine nang theo tung phan tu roi XEP CHONG DOC cac khoi nhu TAKE/DROP lat 279 va SEQUENCE lat 280 (khep hon dem #N/A ben phai); phan tu loi/0/am -> loi do cho CA LAN GOI; hang/cot dich cung la cua so thi ghep theo tung phan tu. Cung ly do nhu TAKE lat 279: tai lieu cong khai chi chot quy tac nang tung phan tu cua o vo huong, khong chot cach Excel gop cac khoi ket qua cua OFFSET — Windows xac nhan bang Excel that qua #11 khi co dip",
}


def esc(s):
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace('"', "&quot;")


def file_formula(f):
    """Dạng công thức ghi vào tệp: thêm tiền tố cho hàm mới, như Excel ghi."""
    for name in XLWS:
        f = re.sub(r"(?<![A-Za-z0-9_.])" + re.escape(name) + r"\(", "_xlfn._xlws." + name + "(", f)
    for name in XLFN:
        f = re.sub(r"(?<![A-Za-z0-9_.])" + re.escape(name) + r"\(", "_xlfn." + name + "(", f)
    return f


def col(n):
    s = ""
    while n:
        n, r = divmod(n - 1, 26)
        s = chr(65 + r) + s
    return s


def data_cells():
    """Dữ liệu sheet D: {(cột, hàng): giá trị}. Số, chuỗi, bool."""
    d = {}
    A = [10, 20.5, -3, 0, 7, 15, 42, 8, 100, 3.25]
    B = ["apple", "Banana", "cherry", "date", "Elderberry", "fig", "grape", "Honey", "  pad  ", "Việt Nam"]
    C = [44927, 45292, 45350]  # 2023-01-01, 2024-01-01, 2024-02-28
    Dv = [2.1, 3.9, 6.2, 7.8, 10.1, 12.2, 13.8, 16.1, 18.0, 20.2]
    for i in range(10):
        d[(1, i + 1)] = A[i]
        d[(2, i + 1)] = B[i]
        d[(4, i + 1)] = Dv[i]
    for i, v in enumerate(C):
        d[(3, i + 1)] = v
    d[(5, 1)] = True
    d[(5, 2)] = False
    d[(5, 4)] = "text"
    d[(5, 5)] = 0
    for i, k in enumerate(["k1", "k2", "k3", "k4", "k5"]):
        d[(6, i + 1)] = k
        d[(7, i + 1)] = (i + 1) * 100
    for i, v in enumerate([1, 3, 5, 7, 7, 9, 11, 13]):
        d[(8, i + 1)] = v
    for i, v in enumerate([0.1, 0.2, 0.3, 0.4, 50, 60, 70, 80]):
        d[(9, i + 1)] = v
    for i, (k, v) in enumerate([("a", 10), ("b", 20), ("c", 30)]):
        d[(11 + i, 1)] = k
        d[(11 + i, 2)] = v
    for i, v in enumerate([-1000, 300, 400, 400, 300]):
        d[(14, i + 1)] = v
    return d


def cell_xml(c, r, v):
    ref = f"{col(c)}{r}"
    if isinstance(v, bool):
        return f'<c r="{ref}" t="b"><v>{int(v)}</v></c>'
    if isinstance(v, (int, float)):
        return f'<c r="{ref}"><v>{v!r}</v></c>'
    return f'<c r="{ref}" t="inlineStr"><is><t xml:space="preserve">{esc(v)}</t></is></c>'


def build_xlsx(path, cases):
    d = data_cells()
    rows = {}
    for (c, r), v in d.items():
        rows.setdefault(r, []).append((c, v))
    sheet_d = "".join(f'<row r="{r}">' + "".join(cell_xml(c, r, v) for c, v in sorted(cs)) + "</row>"
                      for r, cs in sorted(rows.items()))
    sheet_c = "".join(
        f'<row r="{i}"><c r="A{i}" t="inlineStr"><is><t xml:space="preserve">{esc(f)}</t></is></c>'
        f'<c r="B{i}"><f>{esc(file_formula(f))}</f></c></row>' for i, f in enumerate(cases, 1))
    head = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    ct = ("application/vnd.openxmlformats-officedocument.spreadsheetml.")
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("[Content_Types].xml", head +
                   '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
                   '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
                   '<Default Extension="xml" ContentType="application/xml"/>'
                   f'<Override PartName="/xl/workbook.xml" ContentType="{ct}sheet.main+xml"/>'
                   f'<Override PartName="/xl/worksheets/sheet1.xml" ContentType="{ct}worksheet+xml"/>'
                   f'<Override PartName="/xl/worksheets/sheet2.xml" ContentType="{ct}worksheet+xml"/></Types>')
        z.writestr("_rels/.rels", head +
                   '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
                   f'<Relationship Id="rId1" Type="{RNS}/officeDocument" Target="xl/workbook.xml"/></Relationships>')
        z.writestr("xl/workbook.xml", head +
                   f'<workbook xmlns="{NS}" xmlns:r="{RNS}"><sheets><sheet name="D" sheetId="1" r:id="rId1"/>'
                   '<sheet name="Cases" sheetId="2" r:id="rId2"/></sheets><calcPr fullCalcOnLoad="1"/></workbook>')
        z.writestr("xl/_rels/workbook.xml.rels", head +
                   '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
                   f'<Relationship Id="rId1" Type="{RNS}/worksheet" Target="worksheets/sheet1.xml"/>'
                   f'<Relationship Id="rId2" Type="{RNS}/worksheet" Target="worksheets/sheet2.xml"/></Relationships>')
        z.writestr("xl/worksheets/sheet1.xml", head + f'<worksheet xmlns="{NS}"><sheetData>{sheet_d}</sheetData></worksheet>')
        z.writestr("xl/worksheets/sheet2.xml", head + f'<worksheet xmlns="{NS}"><sheetData>{sheet_c}</sheetData></worksheet>')


def run_libreoffice(src, outdir):
    soffice = shutil.which("soffice") or shutil.which("libreoffice")
    if not soffice:
        return None, "không tìm thấy soffice"
    profile = tempfile.mkdtemp(prefix="lo-profile-")
    try:
        r = subprocess.run([soffice, f"-env:UserInstallation=file://{profile}", "--headless", "--norestore",
                            "--convert-to", "xlsx:Calc MS Excel 2007 XML", "--outdir", outdir, src],
                           capture_output=True, text=True, timeout=300)
    finally:
        shutil.rmtree(profile, ignore_errors=True)
    out = os.path.join(outdir, os.path.basename(src))
    if not os.path.exists(out):
        return None, f"LibreOffice không tạo được tệp: {r.stderr.strip()[:300]}"
    ver = subprocess.run([soffice, "--version"], capture_output=True, text=True).stdout.strip()
    return out, ver


def read_cases_sheet(path):
    """Giá trị cột B của sheet Cases trong tệp LibreOffice lưu: {hàng: (loại, giá trị)}."""
    with zipfile.ZipFile(path) as z:
        wb = ET.fromstring(z.read("xl/workbook.xml"))
        rels = ET.fromstring(z.read("xl/_rels/workbook.xml.rels"))
        rid = next(s.get(f"{{{RNS}}}id") for s in wb.iter(f"{{{NS}}}sheet") if s.get("name") == "Cases")
        target = next(r.get("Target") for r in rels if r.get("Id") == rid)
        target = target.lstrip("/") if target.startswith("/") else "xl/" + target
        shared = []
        if "xl/sharedStrings.xml" in z.namelist():
            for si in ET.fromstring(z.read("xl/sharedStrings.xml")).iter(f"{{{NS}}}si"):
                shared.append("".join(t.text or "" for t in si.iter(f"{{{NS}}}t")))
        out = {}
        for c in ET.fromstring(z.read(target)).iter(f"{{{NS}}}c"):
            ref = c.get("r", "")
            if not ref.startswith("B"):
                continue
            row = int(ref[1:])
            t = c.get("t")
            v = c.find(f"{{{NS}}}v")
            text = v.text if v is not None and v.text is not None else None
            if t == "e":
                out[row] = ("e", text or "")
            elif t == "b":
                out[row] = ("b", "1" if text == "1" else "0")
            elif t == "s":
                out[row] = ("s", shared[int(text)] if text is not None else "")
            elif t in ("str", "inlineStr"):
                if t == "inlineStr":
                    text = "".join(x.text or "" for x in c.iter(f"{{{NS}}}t"))
                out[row] = ("s", text or "")
            elif text is None:
                out[row] = ("empty", "")
            else:
                out[row] = ("n", text)
        return out


def run_engine(bench, src):
    r = subprocess.run([bench, "eval", src, "Cases"], capture_output=True, text=True, timeout=300)
    if r.returncode != 0:
        raise SystemExit(f"ooxml-bench eval lỗi: {r.stdout}{r.stderr}")
    out = {}
    for line in r.stdout.splitlines():
        ref, kind, value = (line.split("\t") + ["", ""])[:3]
        value = value.replace("\\n", "\n").replace("\\t", "\t").replace("\\\\", "\\")
        out[int(ref[1:])] = (kind, value)
    return out


def compare(lo, en):
    """Trả (nhóm, ghi chú). Nhóm: match | oracle-unsupported | error-code | mismatch."""
    lk, lv = lo
    ek, ev = en
    if lk == "e" and lv == "#NAME?":
        # M7 lát 88: LO trả #NAME? cả khi hàm có nhưng tên trong công thức
        # không tồn tại (vd. AREAS(KhongCo)) — engine đồng ý #NAME? thì vẫn
        # là khớp, chỉ xếp unsupported khi engine tính được giá trị khác.
        if ek == "e" and ev == "#NAME?":
            return "match", ""
        return "oracle-unsupported", "LibreOffice không biết hàm này"
    if lk == "e" or ek == "e":
        if lk == ek:
            return ("match", "") if lv == ev else ("error-code", f"mã lỗi khác: LO {lv} / engine {ev}")
        return "mismatch", "một bên lỗi, một bên có giá trị"
    if lk == "n" and ek == "n":
        a, b = float(lv), float(ev)
        ok = a == b or abs(a - b) <= 1e-9 * max(abs(a), abs(b)) or abs(a - b) <= 1e-12
        return ("match", "") if ok else ("mismatch", f"lệch {abs(a - b):.3g}")
    # bool của LibreOffice đôi khi được ghi thành số 0/1
    if {lk, ek} == {"n", "b"}:
        return ("match", "") if float(lv) == float(ev) else ("mismatch", "bool khác")
    if lk == ek:
        return ("match", "") if lv == ev else ("mismatch", "giá trị khác")
    return "mismatch", f"khác loại ({lk} / {ek})"


def main(argv):
    def opt(k, default=None):
        return argv[argv.index(k) + 1] if k in argv else default
    bench = opt("--bench", os.path.join(PKG, ".build", "release", "ooxml-bench"))
    outdir = opt("--out", os.path.join(PKG, ".build", "formula-oracle"))
    cases_path = opt("--cases", os.path.join(HERE, "cases.txt"))
    os.makedirs(outdir, exist_ok=True)
    cases = [l.strip() for l in open(cases_path, encoding="utf-8") if l.strip() and not l.lstrip().startswith("#")]
    src = os.path.join(outdir, "oracle-cases.xlsx")
    build_xlsx(src, cases)
    if not os.path.exists(bench):
        raise SystemExit(f"chưa có {bench}: chạy `swift build -c release --product ooxml-bench`")
    engine = run_engine(bench, src)
    lodir = os.path.join(outdir, "lo")
    os.makedirs(lodir, exist_ok=True)
    lofile, lover = run_libreoffice(src, lodir)
    if lofile is None:
        print(f"BLOCKED: {lover}")
        return 2
    lo = read_cases_sheet(lofile)
    rows, counts = [], {}
    for i, f in enumerate(cases, 1):
        l, e = lo.get(i, ("empty", "")), engine.get(i, ("empty", ""))
        group, note = compare(l, e)
        if group in ("mismatch", "error-code") and f in KNOWN_ORACLE_DIFFERENCES:
            group, note = "known-oracle-difference", KNOWN_ORACLE_DIFFERENCES[f]
        elif group in ("mismatch", "error-code") and f in UNVERIFIED_VS_EXCEL:
            group, note = "unverified-vs-excel", UNVERIFIED_VS_EXCEL[f]
        counts[group] = counts.get(group, 0) + 1
        rows.append({"row": i, "formula": f, "libreoffice": l, "engine": e, "group": group, "note": note})
    result = {"oracle": lover, "cases": len(cases), "counts": counts, "rows": rows}
    json.dump(result, open(os.path.join(outdir, "oracle-result.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    compared = (len(cases) - counts.get("oracle-unsupported", 0) - counts.get("known-oracle-difference", 0)
                - counts.get("unverified-vs-excel", 0))
    print(f"Oracle: {lover}")
    print(f"Tổng {len(cases)} công thức; so được {compared}; khớp {counts.get('match', 0)}; "
          f"khác mã lỗi {counts.get('error-code', 0)}; LỆCH {counts.get('mismatch', 0)}; "
          f"oracle không hỗ trợ {counts.get('oracle-unsupported', 0)}; "
          f"khác biệt đã biết của oracle {counts.get('known-oracle-difference', 0)}; "
          f"chưa kiểm được với Excel {counts.get('unverified-vs-excel', 0)}")
    for r in rows:
        if r["group"] in ("mismatch", "error-code"):
            print(f"  [{r['group']}] {r['formula']}\n      LO={r['libreoffice']}  engine={r['engine']}  ({r['note']})")
    for r in rows:
        if r["group"] == "known-oracle-difference":
            print(f"  [đã biết] {r['formula']}: {r['note']}")
    for r in rows:
        if r["group"] == "unverified-vs-excel":
            print(f"  [chưa kiểm] {r['formula']}: {r['note']}")
    bad = counts.get("mismatch", 0) + counts.get("error-code", 0)
    return 1 if bad and "--strict" in argv else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
