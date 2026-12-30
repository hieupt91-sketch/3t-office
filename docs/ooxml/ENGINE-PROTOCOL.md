# ĐẶC TẢ GIAO THỨC ĐIỀU HÀNH OOXML ENGINE (VN OFFICE OOXML PROTOCOL SPECIFICATION)

> **Mã tài liệu:** `SPEC-OOXML-ENGINE-PROTOCOL`  
> **Áp dụng cho:** `ports/ios/OOXMLKit`, `platform/ooxml/engine_client.py`, `apps/sheet`, `apps/writer`, `apps/slides`  
> **Nền tảng tham chiếu:** Windows, macOS, iOS/iPadOS  
> **Trạng thái:** TÀI LIỆU CHUẨN GIAO THỨC. Khung giao thức và 34 lệnh ở §11 đã kiểm chứng bằng thực thi lệnh thật qua `ooxml-engine.exe` trên máy bàn (bản gốc tài liệu). Danh mục lệnh được đối chiếu lại với `OOXMLBridge.handle` ngày 2026-10-31 trên nền `1354d7ec` + nhánh `muse/ooxmlkit-directive-3110`: các lệnh bổ sung ở §4.8, §5.3, §6.3 được kiểm chứng bằng OOXMLBridgeTests (Linux, Swift 6.0.3), chưa chạy lại qua `ooxml-engine.exe` trên máy bàn.
> **Phiên bản:** 1.1 (31/10/2026; bản 1.0 tháng 10/2026)  

---

## 1. TỔNG QUAN KIẾN TRÚC & MỤC TIÊU GIAO THỨC

Giao thức **OOXML Engine Protocol** định nghĩa chuẩn giao tiếp hai chiều giữa tầng ứng dụng (UI JavaScript trong pywebview/WKWebView hoặc dịch vụ nền Python/Swift) và tiến trình lõi xử lý tài liệu OpenXML **`ooxml-engine`** (viết bằng Swift native, kế thừa từ thư viện lõi `OOXMLKit`).

### 1.1. Mục tiêu kỹ thuật
1. **Thay thế điểm nghẽn LibreOffice headless:** Thay vì khởi động tiến trình LibreOffice C++ nặng nề và xuất chuyển trung gian qua FODS tốn từ 10 - 45 giây ([docs/ooxml/PLAN-W3-XLSX-SAVE-LAYER.md:68-72](file:///E:/VNOffice-agy-PROTOCOL/docs/ooxml/PLAN-W3-XLSX-SAVE-LAYER.md#L68-L72)), giao thức cho phép thao tác trực tiếp trên DOM XML trong tệp ZIP chỉ mất vài mili-giây.
2. **Tiết kiệm tài nguyên bộ nhớ:** Áp dụng mô hình **Handle** ([ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift:7, 26, 123-124](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L7)) và **Lưu gia số (Delta Save)** ([ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift:75-77](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L75-L77), [docs/ooxml/PLAN-W3-XLSX-SAVE-LAYER.md:191-197](file:///E:/VNOffice-agy-PROTOCOL/docs/ooxml/PLAN-W3-XLSX-SAVE-LAYER.md#L191-L197)). Tầng giao diện không cần giữ hay truyền tải toàn bộ tài liệu (hàng chục MB XML) mà chỉ gửi danh sách thay đổi (vài KB JSON).
3. **Tuyệt đối an toàn dữ liệu người dùng:** Tuân thủ 2 nguyên tắc vàng:
   - *Ngoài phạm vi -> unsupported, không ghi tệp đích* ([ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift:215-217, 336-338, 518-520](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L518-L520)).
   - *Mở lại kiểm tra bắt buộc trước khi báo OK (Mandatory Reopen Verification)* ([ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift:269-283, 407-422, 580-609](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L580-L609)).

---

## 2. KHUNG GIAO TIẾP STDIO (JSON LINES PROTOCOL FRAME)

Tiến trình `ooxml-engine` giao tiếp qua chuẩn Standard I/O (stdio) theo cơ chế **JSON Lines**:
- Điểm vào vòng lặp xử lý: [ports/ios/OOXMLKit/Sources/ooxml-engine/main.swift:5-9](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/ooxml-engine/main.swift#L5-L9).
- Tầng điều phối logic: `OOXMLBridge.handle(_:)` tại [ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift:34-49](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L34-L49).

```mermaid
sequenceDiagram
    autonumber
    participant C as Client (Python / WebView / Swift)
    participant E as ooxml-engine (Standard I/O)
    participant B as OOXMLBridge (In-Memory DOM)

    C->>E: JSON Request (1 dòng kết thúc bằng \n: 0x0A)
    E->>B: Data(line.utf8) -> handle()
    Note over B: Phân tích JSON {id, op, args}<br/>Thực thi logic an toàn (không ném Exception)
    B-->>E: Data phản hồi JSON
    E-->>C: JSON Response + \n (0x0A)
```

### 2.1. Quy tắc khung (Framing Rules)
1. **Mỗi yêu cầu (Request)** gửi vào `stdin` phải là đúng một dòng chuỗi JSON hợp lệ, kết thúc bằng ký tự ngắt dòng `\n` (`0x0A`) ([main.swift:5](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/ooxml-engine/main.swift#L5)).
2. **Mỗi phản hồi (Response)** trả ra từ `stdout` là đúng một dòng chuỗi JSON, kết thúc bằng `\n` (`0x0A`) ([main.swift:7-8](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/ooxml-engine/main.swift#L7-L8)).
3. **Bảo toàn định danh `id`:** Trường `id` trong yêu cầu được giữ nguyên vẹn trong phản hồi (có thể là số nguyên, chuỗi, hoặc `null`) ([OOXMLBridge.swift:40](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L40)).
4. **Không bao giờ ném ngoại lệ (Exception-safe):** Mọi lỗi nội bộ, lỗi cú pháp hoặc lỗi nghiệp vụ đều được bắt lại và đóng gói vào cấu trúc JSON `{id, ok: false, error: {...}}` ([OOXMLBridge.swift:33, 44-48](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L33)). Tiến trình không bị crash hay thoát đột ngột.

### 2.2. Định dạng Cấu trúc Dữ liệu

#### Cấu trúc Yêu cầu (Request)
```json
{
  "id": 1,
  "op": "<tên_thao_tác>",
  "args": {
    "<tên_tham_số>": "<giá_trị>"
  }
}
```
*Ghi chú mã nguồn:* Yêu cầu bắt buộc phải là một đối tượng JSON dictionary ([OOXMLBridge.swift:37-38](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L37-L38)) và bắt buộc phải có thuộc tính `op` kiểu chuỗi ([OOXMLBridge.swift:41](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L41)).

#### Cấu trúc Phản hồi Thành công (Success Response)
```json
{
  "id": 1,
  "ok": true,
  "result": { ... }
}
```
*Ghi chú mã nguồn:* Tham chiếu tại [OOXMLBridge.swift:43](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L43).

#### Cấu trúc Phản hồi Thất bại / Lỗi (Error Response)
```json
{
  "id": 1,
  "ok": false,
  "error": {
    "code": "<mã_lỗi>",
    "message": "<thông_điệp_tiếng_Việt>"
  }
}
```
*Ghi chú mã nguồn:* Tham chiếu tại [OOXMLBridge.swift:45, 47](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L45) và [BridgeJSON.swift:5-12](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/BridgeJSON.swift#L5-L12).

---

## 3. CÁC LỆNH QUẢN LÝ TÀI LIỆU & VÒNG ĐỜI (LIFECYCLE OPS)

Điều phối tại [OOXMLBridge.swift:70-74](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L70-L74). Tài liệu mở được lưu trong từ điển `docs: [String: Doc]` với khóa là chuỗi định danh handle (ví dụ `"h1"`, `"h2"`) ([OOXMLBridge.swift:26-27, 123-124](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L26)).

### 3.1. Lệnh `open`
- **Mã nguồn:** [OOXMLBridge.swift:113-136](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L113-L136).
- **Mô tả:** Mở tệp DOCX, XLSX hoặc PPTX từ đường dẫn tệp cục bộ hoặc dữ liệu chuỗi base64. Tự động nhận diện loại tài liệu dựa trên cấu trúc gói OPC. Mở thành công sẽ sinh một handle mới và trả về thông tin metadata ban đầu.
- **Tham số (`args`):**
  - Cần ít nhất một trong hai:
    - `path` (chuỗi): Đường dẫn tuyệt đối tới tệp ([OOXMLBridge.swift:118](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L118)).
    - `base64` (chuỗi): Nội dung nhị phân của tệp đã mã hóa base64 ([OOXMLBridge.swift:115](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L115)).
- **Trả về (`result`):**
  - `handle` (chuỗi): Định danh phiên làm việc (ví dụ `"h1"`).
  - `kind` (chuỗi): `"xlsx"`, `"docx"`, hoặc `"pptx"`.
  - Cùng các trường metadata chi tiết (giống hàm `info` bên dưới).

#### Ví dụ Chạy Thật:
```json
// YÊU CẦU:
{"id":2,"op":"open","args":{"path":"E:\\VNOffice-agy-PROTOCOL\\ports\\ios\\OOXMLKit\\Tests\\OOXMLTestSupport\\Fixtures\\xlsx\\rich-excel.xlsx"}}

// ĐẦU RA THẬT TỪ ENGINE:
{"result":{"kind":"xlsx","handle":"h1","sheets":[{"state":"visible","kind":"worksheet","name":"Dữ liệu"},{"state":"visible","kind":"worksheet","name":"Tổng hợp"},{"state":"hidden","kind":"worksheet","name":"Ẩn"}]},"ok":true,"id":2}
```

```json
// YÊU CẦU (DOCX):
{"id":4,"op":"open","args":{"path":"E:\\VNOffice-agy-PROTOCOL\\ports\\ios\\OOXMLKit\\Tests\\OOXMLTestSupport\\Fixtures\\docx\\rich-word.docx"}}

// ĐẦU RA THẬT TỪ ENGINE:
{"ok":true,"id":4,"result":{"paragraphs":21,"kind":"docx","handle":"h2","tables":1}}
```

```json
// YÊU CẦU (PPTX):
{"id":6,"op":"open","args":{"path":"E:\\VNOffice-agy-PROTOCOL\\ports\\ios\\OOXMLKit\\Tests\\OOXMLTestSupport\\Fixtures\\pptx\\rich-deck.pptx"}}

// ĐẦU RA THẬT TỪ ENGINE:
{"ok":true,"id":6,"result":{"handle":"h3","slides":3,"kind":"pptx"}}
```

---

### 3.2. Lệnh `info`
- **Mã nguồn:** [OOXMLBridge.swift:649-664](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L649-L664).
- **Mô tả:** Lấy thông tin cấu trúc của tài liệu đang giữ trong bộ nhớ.
- **Tham số (`args`):**
  - `handle` (chuỗi, bắt buộc): Handle đã nhận từ `open`.
- **Trả về (`result`):**
  - Đối với bảng tính (`xlsx`): `{handle, kind: "xlsx", sheets: [{name, state: "visible"|"hidden", kind: "worksheet"}]}` ([OOXMLBridge.swift:656](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L656)).
  - Đối với văn bản (`docx`): `{handle, kind: "docx", paragraphs: <tổng_số_đoạn>, tables: <tổng_số_bảng>}` ([OOXMLBridge.swift:657-659](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L657-L659)).
  - Đối với trình chiếu (`pptx`): `{handle, kind: "pptx", slides: <tổng_số_slide>}` ([OOXMLBridge.swift:660-662](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L660-L662)).

#### Ví dụ Chạy Thật:
```json
// YÊU CẦU:
{"id":3,"op":"info","args":{"handle":"h1"}}

// ĐẦU RA THẬT TỪ ENGINE:
{"result":{"handle":"h1","sheets":[{"name":"Dữ liệu","kind":"worksheet","state":"visible"},{"name":"Tổng hợp","kind":"worksheet","state":"visible"},{"name":"Ẩn","kind":"worksheet","state":"hidden"}],"kind":"xlsx"},"id":3,"ok":true}
```

---

### 3.3. Lệnh `close`
- **Mã nguồn:** [OOXMLBridge.swift:72](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L72).
- **Mô tả:** Hủy tài liệu trong bộ nhớ tương ứng với `handle`, giải phóng tài nguyên.
- **Tham số (`args`):**
  - `handle` (chuỗi, bắt buộc).
- **Trả về (`result`):** `{}` (đối tượng rỗng).

#### Ví dụ Chạy Thật:
```json
// YÊU CẦU:
{"id":41,"op":"close","args":{"handle":"h1"}}

// ĐẦU RA THẬT TỪ ENGINE:
{"id":41,"ok":true,"result":{}}
```

---

### 3.4. Lệnh `save`
- **Mã nguồn:** [OOXMLBridge.swift:146-154](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L146-L154).
- **Mô tả:** Ghi toàn bộ trạng thái hiện tại của tài liệu từ bộ nhớ ra đường dẫn tệp trên đĩa.
- **Tham số (`args`):**
  - `handle` (chuỗi, bắt buộc).
  - `path` (chuỗi, bắt buộc): Đường dẫn tệp đích.
- **Trả về (`result`):** `{}`.

#### Ví dụ Chạy Thật:
```json
// YÊU CẦU:
{"id":39,"op":"save","args":{"handle":"h1","path":"C:\\Users\\3T Computer\\AppData\\Local\\Temp\\vno_proto_tmp\\saved.xlsx"}}

// ĐẦU RA THẬT TỪ ENGINE:
{"ok":true,"result":{},"id":39}
```

---

### 3.5. Lệnh `exportBytes`
- **Mã nguồn:** [OOXMLBridge.swift:73, 138-144](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L73).
- **Mô tả:** Xuất toàn bộ gói OPC tài liệu thành chuỗi nhị phân mã hóa Base64 (phục vụ chia sẻ qua AirDrop, lưu trữ đám mây hoặc truyền qua WebKit message handler).
- **Tham số (`args`):**
  - `handle` (chuỗi, bắt buộc).
- **Trả về (`result`):** `{"base64": "<chuỗi_mã_hóa_base64>"}`.

#### Ví dụ Chạy Thật:
```json
// YÊU CẦU:
{"id":40,"op":"exportBytes","args":{"handle":"h1"}}

// ĐẦU RA THẬT TỪ ENGINE (rút gọn chuỗi base64):
{"ok":true,"id":40,"result":{"base64":"UEsDBBQAAAAIAAAAIQAun6FVvwEAAB4JAAATAAAAW0NvbnRlbnRfVHlwZXNdLnhtb...[base64_data]...="}}
```

---

## 4. BỘ LỆNH TƯƠNG TÁC BẢNG TÍNH (VN SHEET INTERACTIVE OPS)

Điều phối tại [OOXMLBridge.swift:79-92](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L79-L92). Tất cả các thao tác đều yêu cầu `handle` của tài liệu kiểu `xlsx`. Có thể chỉ định sheet qua `sheet` (tên chuỗi) hoặc `sheetIndex` (số nguyên, mặc định 0) ([OOXMLBridge.swift:677-681](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L677-L681)).

### 4.1. `sheet.read`
- **Mã nguồn:** [OOXMLBridge.swift:707-726](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L707-L726).
- **Tham số:**
  - `handle` (bắt buộc).
  - `sheet` hoặc `sheetIndex` (tùy chọn).
  - `range` (chuỗi, tùy chọn, ví dụ `"A1:E2"`): Nếu có, chỉ trả về các ô nằm trong phạm vi ô này; nếu không, trả về toàn bộ các ô đã có dữ liệu trong worksheet ([OOXMLBridge.swift:719-724](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L719-L724)).
  - Từ M7 lát 301, `sheet.read` đọc qua `SheetRowReader` (không dựng DOM cả sheet — trước đó dựng cây XML cho cả sheet, tệp 10 MB khoảng 2 giây và 530 MB ở lần chạm đầu; tệp nhiều ô chỉ-có-định-dạng mất 90–130 s). Không `range`: chỉ trả ô nội dung tới cột nội dung cuối và định dạng vùng rỗng ngoài đó theo dải (`clippedAtColumn`/`styleRuns`/`styleRunsThroughColumn`, cùng ngữ nghĩa cắt cột như `sheet.readRows` ở §4.1b; `fullWidth: true` quay về đọc đủ bề rộng, `styleToColumn` đổi biên dải). `used` vẫn là hộp bao mức sheet của MỌI ô đã lưu (kể cả ô chỉ-có-định-dạng).
  - `spill` (mặc định `false`, M7 lát 131): `true` thì phủ thêm giá trị tràn của các công thức
    mảng động (cùng lớp phủ như `sheet.readRows` ở §4.1b; không `range` thì phủ toàn sheet).
    Khi bật, bridge dựng `FormulaEngine` từ workbook và tính lại toàn bộ; engine được giữ
    theo handle và tính lại khi sheet bị sửa. Neo bị chặn hiển thị `#SPILL!` (M7 lát 132);
    neo không bị chặn vẫn giữ giá trị lưu (không tính lại neo). `used` gồm cả ô tràn khi
    bật (M7 lát 133, mức sheet — không giới hạn theo `range` yêu cầu, vì ô tràn không lưu
    giá trị trong tệp nên `usedRange` theo ô đã lưu không thấy chúng); tràn bị chặn không
    mở rộng `used` (không có ô tràn nào). Mặc định tắt để giữ mục tiêu màn hình đầu
    nhanh của đường lười (M-2); phần nối vào UI thuộc P1/P3 của #18.
- **Định dạng ô trả về:**
  - `ref`: Chuỗi tham chiếu A1 (ví dụ `"A1"`).
  - `value`: Đối tượng JSON `{t: "n"|"s"|"b"|"e"|"empty", v: ...}` biểu diễn giá trị ô ([BridgeJSON.swift:67-75](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/BridgeJSON.swift#L67-L75)).
  - `style`: Chỉ số `styleIndex` (số nguyên) trong `xl/styles.xml`.
  - `formula` (nếu có): Chuỗi biểu thức công thức (không có tiền tố `=`).
  - `numberFormat` (nếu có): Định dạng số (ví dụ `"General"`, `"#,##0 ₫"`).
  - `isDate` (nếu có): `true` nếu ô có định dạng ngày tháng.
- **Trả về:** `{"used": "<vùng_đã_dùng>", "cells": [...]}`; khi KHÔNG có `range` và không đặt `fullWidth` thì có thêm `clippedAtColumn`/`styleRuns`/`styleRunsThroughColumn` như §4.1b (M7 lát 301).

#### Ví dụ Chạy Thật:
```json
// YÊU CẦU:
{"id":11,"op":"sheet.read","args":{"handle":"h1","sheet":"Dữ liệu","range":"A1:C2"}}

// ĐẦU RA THẬT TỪ ENGINE:
{"ok":true,"result":{"used":"A1:E11","cells":[{"style":1,"numberFormat":"General","ref":"A1","value":{"t":"s","v":"Mã"}},{"style":1,"numberFormat":"General","ref":"B1","value":{"t":"s","v":"Tên hàng"}},{"style":1,"numberFormat":"General","ref":"C1","value":{"t":"s","v":"Số lượng"}},{"style":0,"numberFormat":"General","ref":"A2","value":{"t":"n","v":1}},{"style":0,"numberFormat":"General","ref":"B2","value":{"t":"s","v":"Giấy A4 Double A"}},{"style":0,"numberFormat":"General","ref":"C2","value":{"t":"n","v":500}}]},"id":11}
```

---

### 4.1b. `sheet.readRows` (đọc theo cửa sổ hàng, không dựng DOM cả sheet)
- **Mã nguồn:** `sheetReadRows` trong `OOXMLBridge.swift`; lõi là `SheetRowReader` (`Sources/OOXMLSpreadsheet/SheetRowReader.swift`).
- **Dùng khi:** hiện màn hình đầu hoặc cuộn trên sheet lớn. `sheet.readRows` chỉ lập chỉ mục vị trí hàng rồi parse đúng các hàng được hỏi (cùng lõi `SheetRowReader` với `sheet.read` từ M7 lát 301).
- **Tham số:**
  - `handle` (bắt buộc); `sheet` hoặc `sheetIndex` (tùy chọn).
  - `range` (ví dụ `"A1:H50"`): chỉ trả ô trong vùng; hoặc
  - `from` (hàng đầu, mặc định 1) và `count` (số hàng, mặc định 200).
  - `spill` (mặc định `false`, M7 lát 128): `true` thì phủ thêm giá trị tràn của các công thức
    mảng động trong cửa sổ (ô tràn không lưu giá trị trong tệp nên mặc định trả rỗng/không có ô).
    Khi bật, bridge dựng `FormulaEngine` từ workbook và tính lại toàn bộ (nạp DOM mọi sheet),
    engine được giữ theo handle và tính lại khi sheet bị sửa; chỉ ô tràn nằm trong cửa sổ mới
    được thêm (ô đã có giá trị lưu khác rỗng không đụng tới; ô tràn tổng hợp có `style: 0`).
    Neo bị chặn hiển thị `#SPILL!` (M7 lát 132).
    Mặc định tắt để giữ mục tiêu màn hình đầu nhanh của đường lười (M-2); phần nối vào UI
    thuộc P1/P3 của #18. `sheet.read` cũng phủ tràn từ M7 lát 131 (cùng lớp phủ).
  - `styleToColumn` (chỉ khi KHÔNG có `range`): biên cột của phần định dạng vùng rỗng; mặc định `clippedAtColumn` + 64, `0` = không cần.
  - `fullWidth: true` (chỉ khi KHÔNG có `range`): trả MỌI ô của các hàng như trước khi có phép cắt cột. Chỉ để đối chiếu — chậm hàng chục tới hàng trăm lần trên tệp hàng rộng.
- **Trả về:** `{"cells": [...], "rowCount": <số hàng có trong tệp>, "lastRow": <số hàng lớn nhất>}`. Mỗi ô có cùng định dạng với `sheet.read`. Khi KHÔNG có `range` và không đặt `fullWidth`, có thêm:
  - `clippedAtColumn`: tới cột này thì trả theo TỪNG Ô. Đây là cột cuối có nội dung trong ĐÚNG cửa sổ hàng của lần gọi này (cửa sổ khác có thể cho số khác); cần con số bền cho cả sheet thì dùng `sheet.layout` với `contentBounds: true`.
  - `styleRunsThroughColumn`: từ `clippedAtColumn` + 1 tới cột này, định dạng ô rỗng được trả theo DẢI. Xa hơn nữa KHÔNG có thông tin trong lần gọi này — hỏi lại với `styleToColumn` lớn hơn.
  - `styleRuns`: mảng `{"r": hàng, "c1": cột đầu, "c2": cột cuối, "style": chỉ số định dạng, "numberFormat": mã, "isDate": true?}` — các ô RỖNG liền nhau cùng một định dạng, gộp thành một dải. Vắng mặt khi không có dải nào.
- **Ngữ nghĩa:** kết quả giống hệt `sheet.read` cho cùng vùng (có test so khớp trên mọi fixture). Sau khi sheet bị sửa trong phiên, lệnh đọc từ bản đã sửa (lập lại ảnh chụp mỗi lần gọi, chậm hơn); khi chưa sửa, chỉ mục được dùng lại giữa các lần gọi.
- **Hàng rộng (ô trống có định dạng trải tới cột XFD) — ĐÃ CẮT SẴN, không cần tự truyền `range`:** ô bị cắt luôn là ô RỖNG và định dạng của chúng đi theo `styleRuns`, nên không mất dữ liệu — test `testStyleOnlyRunsCoverDroppedCellsExactlyOnEveryFixture` chứng minh dải bung ra trùng khít từng ô, từng chỉ số định dạng. Đo trên tệp khách thật (28 tệp LAN, mỗi sheet `readRows(1..200)` + `layout`): **521,03 s → 19,05 s**, không tệp nào chậm đi; `lan06` 318,33 → 3,91 s, `lan01` 181,87 → 2,60 s. Truyền `range` có giới hạn cột vẫn là đường nhanh nhất khi đã biết bề rộng cần vẽ.
- **Giới hạn:** sheet có ô `<c>` thiếu thuộc tính `r` thì không gộp dải an toàn được — engine tự đọc ĐỦ BỀ RỘNG và không trả `clippedAtColumn`/`styleRuns`.
- **Mở nhanh:** kết hợp với `open` có `"lazy": true` (hoãn kiểm tra toàn gói tới lúc lưu, không dựng bảng chuỗi trong RAM). Mặc định của `open` không đổi.

```json
{"id":12,"op":"open","args":{"path":"<tệp.xlsx>","lazy":true}}
{"id":13,"op":"sheet.readRows","args":{"handle":"h1","sheetIndex":0,"from":1,"count":100}}
```

---

### 4.1c. `sheet.setValues` (ghi nhiều ô, ưu tiên đường vá không dựng DOM)
- **Mã nguồn:** `sheetSetValues` trong `OOXMLBridge.swift`; lõi là `SheetPatcher` (`Sources/OOXMLSpreadsheet/SheetPatcher.swift`).
- **Tham số:** `handle`; `sheet` hoặc `sheetIndex`; `cells`: mảng `{"ref": "A1", "value": …}` (định dạng `value` như `sheet.setValue`).
- **Trả về:** `{"path": "patch" | "dom", "count": <số ô>}`.
- **Ngữ nghĩa:** thử đường vá trước: chỉ parse các hàng bị sửa, mọi hàng khác giữ nguyên từng byte, không dựng cây XML của cả sheet. Kết quả giống `sheet.setValue` gọi lần lượt theo thứ tự ô tăng dần (có test so cấu trúc XML với đường DOM trên mọi fixture). Đường vá từ chối và lệnh tự ghi bằng đường DOM (`path: "dom"`) khi: ô đích đang có công thức, sheet có công thức mảng hoặc bảng dữ liệu, số hàng hay địa chỉ ô ngầm định, hàng không tăng dần, `<sheetData/>` tự đóng, hoặc sheet đã được nạp ở dạng DOM trong phiên (ví dụ đã gọi `sheet.read`). Khi từ chối, gói chưa bị đổi gì.
- **Dùng khi:** sửa ô trên tệp lớn mở bằng `open {lazy: true}`; kết hợp `sheet.readRows` để đọc mà không nạp DOM.

```json
{"id":14,"op":"sheet.setValues","args":{"handle":"h1","sheetIndex":0,"cells":[{"ref":"B7","value":{"t":"n","v":12.5}},{"ref":"C7","value":"ghi chú"}]}}
```

---

### 4.1d. `sheet.layout` (bố cục hiển thị, không parse dữ liệu ô)
- **Mã nguồn:** `sheetLayout` trong `OOXMLBridge.swift`; lõi là `SheetRowReader.layout(rows:)` (`SheetRowReader.swift`). Chỉ đọc phần ĐẦU và phần ĐUÔI của `sheetN.xml` (ngoài `<sheetData>`) và thuộc tính của các hàng trong cửa sổ; tệp 9,7 MB: ~130 ms lần đầu (dựng chỉ mục hàng, dùng lại cho `sheet.readRows`).
- **Tham số:** `handle`; `sheet` hoặc `sheetIndex`; tùy chọn `from` + `count` (cửa sổ hàng cần thuộc tính từng hàng; không có thì `rows` rỗng).
- **Trả về:** `columns` (`min`, `max`, `width`, `hidden`, `customWidth`, `style`), `merges` (mọi ô gộp, dạng "A1:B2"), `frozenRows`, `frozenColumns` (chỉ khi `pane` ở trạng thái đóng băng), `autoFilter`, `dimension`, `defaultColumnWidth`, `defaultRowHeight`, `showGridLines`, `rows` (chỉ hàng TRONG cửa sổ có chiều cao/ẩn/định dạng hàng/outline khác mặc định: `r`, `height`, `hidden`, `customHeight`, `style`, `outlineLevel`), `rowCount`, `lastRow`.  **`contentBounds`** (chỉ khi truyền `"contentBounds": true`; quét byte cả sheet một lần, ~0,1 s cho 4,9 triệu ô, nhớ theo handle): `{"lastRow", "lastColumn"}` = hàng và cột CUỐI thật sự có giá trị/công thức/chuỗi, bỏ qua ô chỉ có định dạng (`0, 0` nếu không có). Dùng để chọn bề rộng `range` cho `sheet.readRows`: `dimension` và `lastRow` của tệp còn tính cả vùng ô trống có định dạng (nhiều công cụ tô cả hàng tới cột XFD; `lan01` có 2,7 triệu ô như vậy). Cùng ngữ nghĩa cắt "ô chỉ-có-định-dạng sau cột dữ liệu cuối" mà đường FODS đang dùng.
  **`unsupportedViewFeatures`** (mảng chuỗi): tính năng của sheet mà màn hình đầu dựng từ `readRows` + `layout` + `workbook.styles` KHÔNG vẽ được — `conditionalFormatting`, `dataValidations`, `drawing` (hình/biểu đồ), `legacyDrawing` (ghi chú/điều khiển cũ), `tableParts` (bảng Excel), `sparklines`; gồm cả định dạng có điều kiện/validation kiểu x14 trong `extLst`. Khác rỗng ⇒ giao diện nên rơi về đường đầy đủ (LibreOffice/FODS) thay vì hiện bản thiếu.
- **Ngữ nghĩa:** kết quả khớp đường DOM (`Worksheet.mergedCells/columnWidth/rowHeight/autoFilterRange`) trên mọi fixture (test `SheetLayoutTests`). Độ rộng cột là đơn vị ký tự của Excel (như `<col width>`); cột không có trong `columns` dùng `defaultColumnWidth` (hoặc 8,43 nếu thiếu).

### 4.1f. `sheet.drawings` / `sheet.drawingImage` (ảnh, biểu đồ, hình neo trong trang tính)
- **Mã nguồn:** `sheetDrawings` / `sheetDrawingImage` trong `OOXMLBridge.swift`; lõi là `SheetDrawings.swift` (`Workbook.sheetDrawings(forSheetNamed:)`). Chỉ đọc; không dựng DOM phần dữ liệu ô — chỉ parse `xl/drawings/drawingN.xml`.
- **Dùng khi:** `sheet.layout` báo `drawing` trong `unsupportedViewFeatures`. Đo trên 28 tệp LAN thật: `drawing` chặn **78/185 sheet**, và trong 14 tệp bị chặn ở sheet ĐẦU thì **11 tệp là do nó** — đọc được phần vẽ đưa tỉ lệ sheet đầu vẽ được từ 14/28 lên **24/28**.
- **Tham số:** `handle`; `sheet` hoặc `sheetIndex`. `sheet.drawingImage` thêm `index` (lấy từ `sheet.drawings`).
- **Trả về (`sheet.drawings`):** `{"count": N, "drawings": [...]}`. Mỗi phần tử:
  - `index` — mã dùng cho `sheet.drawingImage`; `kind` — `picture` | `chart` | `graphicFrame` | `shape` | `group` | `connector` | `unknown`; `anchor` — `twoCell` | `oneCell` | `absolute`; `hidden`.
  - `from` / `to` — `{"col", "colOffEMU", "row", "rowOffEMU"}`, **cột và hàng đánh số từ 1** (tệp lưu từ 0); `to` chỉ có với neo hai ô.
  - `widthEMU` / `heightEMU` (neo một ô, neo tuyệt đối, và **mọi nhóm**), `xEMU` / `yEMU` (neo tuyệt đối), `editAs`, `name`, `description`.
  - `imagePart` + `imageContentType` (ảnh), `chartPart` (biểu đồ).
  - `parentIndex` — có với đối tượng NẰM TRONG một nhóm. Con của nhóm không có neo theo ô riêng: `xEMU`/`yEMU`/`widthEMU`/`heightEMU` của nó được tính sẵn **tương đối với khung của nhóm** (gốc 0,0 ở góc trái trên khung, kích thước khung là `widthEMU`/`heightEMU` của chính nhóm), đã ánh xạ qua `a:chOff`/`a:chExt`. Giao diện biết khung nhóm từ neo của nhóm nên đặt con được ngay, không cần bề rộng cột. Nhóm lồng nhau được bung đệ quy, toạ độ đều quy về khung nhóm NGOÀI CÙNG.
- **Trả về (`sheet.drawingImage`):** `{"found": true, "base64": "…", "contentType": "image/png", "bytes": N}` hoặc `{"found": false}`. Chỉ trả phần ảnh mà CHÍNH phần vẽ của sheet đó tham chiếu — không phải lệnh đọc phần gói bất kỳ.
- **Ngữ nghĩa:** số neo gốc và số ảnh khớp đúng XML trên mọi fixture (test `SheetDrawingsTests`) và trên 28 tệp khách thật (0 lệch). Phần vẽ hỏng được bỏ qua, không làm hỏng cả lần mở.
- **Giới hạn đã biết:** tệp thật có ảnh **WMF/EMF** (`lan02`: `xl/media/image1.wmf`). Engine trả đúng byte, nhưng trình duyệt không vẽ được hai định dạng này — giao diện phải chuyển đổi hoặc rơi về đường đầy đủ cho sheet đó.

---

### 4.1e. `workbook.styles` (chi tiết mọi định dạng ô)
- **Mã nguồn:** `workbookStyles` trong `OOXMLBridge.swift`; lõi là `Workbook.cellFormatDetails()` (`StyleDetails.swift`).
- **Tham số:** `handle`.
- **Trả về:** `{"count": N, "formats": [...]}`; phần tử thứ `s` ứng với chỉ số `style` của ô trong `sheet.readRows`. Mỗi định dạng có `numberFormatId`, `numberFormat` (mã), `font` (`name`, `size`, `bold`, `italic`, `underline`, `strike`, `color`), `fill` (`pattern`, `foreground`, `background`), `border` (`left/right/top/bottom/diagonal` = `{style, color}` hoặc null; `diagonalUp`, `diagonalDown` bool cho biết hướng nét chéo, từ 30/12/2026), `protection` (`locked`, `formulaHidden`; từ 30/12/2026), `alignment` (`horizontal`, `vertical`, `wrapText`, `indent`, `rotation`, `shrinkToFit`).
- **Màu:** `{"rgb": "RRGGBB", "theme", "tint", "indexed", "auto"}`; `rgb` đã giải từ theme + tint, indexed (kể cả bảng tùy biến) hoặc rgb gốc; không có `rgb` nghĩa là tự động/hệ thống (giao diện dùng màu mặc định). **Giới hạn đã biết:** làm tròn tint lệch Excel tối đa vài đơn vị mỗi kênh (Excel tính HLS bằng số nguyên; chưa kiểm bit-chính-xác với Excel thật).
- **Dùng khi:** gọi một lần sau `open` và cache theo `handle`; vẽ ô từ `style` của `sheet.readRows` + bảng này + `sheet.layout`, không cần đọc `styles.xml`/`sheetN.xml` ở phía Python.

---

### 4.1g. Tính lại công thức: cờ `recalculate` và `workbook.recalculate`

Tệp do phần mềm khác sinh ra thường chỉ có công thức `<f>` mà không có giá trị lưu sẵn `<v>`. Excel tự tính khi mở, còn đọc thẳng thì ô công thức ra rỗng. Có ba cách xin tính lại:

- `open {…, recalculate: true}`: tính ngay khi mở. Kết quả trả thêm `recalc: {formulas, circular, ms}`.
- `sheet.readRows` / `sheet.read` với `recalculate: true`: ô công thức trả giá trị vừa tính. Nếu handle chưa tính lần nào thì lần đọc này tự tính.
- `workbook.recalculate {handle}`: tính lại tường minh. Kết quả `{formulas, circular, ms}`.

Quy tắc:
- **Không có cờ thì hành vi không đổi:** vẫn trả giá trị lưu trong tệp.
- **Kết quả được giữ theo handle** cho các lần đọc sau. **Mọi lệnh không chỉ đọc** (sửa ô, lưu, đổi cấu trúc…) đều xóa kết quả đó, nên lần đọc kế tiếp có `recalculate: true` sẽ tính lại. Hiện tại là tính lại cả workbook, chưa tính theo đồ thị phụ thuộc.
- **Hàm chưa hỗ trợ:** nếu engine trả `#NAME?` (hàm chưa hỗ trợ hoặc cú pháp lạ) mà tệp có giá trị lưu sẵn, engine giữ giá trị lưu sẵn và thêm trường `recalcError: "#NAME?"` vào ô. Như vậy một hàm thiếu không làm mất con số Excel đã tính.
- Ô lỗi trả `{"t":"e","v":"#N/A"}`. `TODAY()`/`NOW()` tính theo đồng hồ và múi giờ của máy chạy engine.
- Chi phí: dựng mô hình đầy đủ của mọi sheet (không dùng đường lười), nên tốn nhiều hơn `sheet.readRows` thường. Với tệp lớn, chỉ bật khi tệp thật sự thiếu `<v>`.

Nghiệm thu: `tests/fixtures/ooxml/formula-no-cache-9fn/` (12 ô, 0 `<v>`) khớp toàn bộ `.expected.json` ở cả 4 tổ hợp: mở thường hoặc `lazy`, đọc bằng `sheet.readRows` hoặc `sheet.read`.

### 4.2. `sheet.setValue`
- **Mã nguồn:** [OOXMLBridge.swift:728-731](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L728-L731) và [BridgeJSON.swift:41-64](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/BridgeJSON.swift#L41-L64).
- **Tham số:** `handle`, `sheet`/`sheetIndex`, `ref` (tọa độ ô, ví dụ `"C2"`), `value` (giá trị).
- **Hỗ trợ định dạng `value`:**
  - Cấu trúc đóng gói: `{"t": "n", "v": 999}` (số), `{"t": "s", "v": "chuỗi"}` (chuỗi), `{"t": "b", "v": true}` (boolean), `{"t": "e", "v": "#N/A"}` (lỗi), `{"t": "empty"}` (rỗng).
  - Hoặc truyền trực tiếp kiểu nguyên thủy: `999`, `"chuỗi"`, `true`.

#### Ví dụ Chạy Thật:
```json
// YÊU CẦU:
{"id":12,"op":"sheet.setValue","args":{"handle":"h1","sheet":"Dữ liệu","ref":"C2","value":{"t":"n","v":999}}}

// ĐẦU RA THẬT TỪ ENGINE:
{"id":12,"result":{},"ok":true}
```

---

### 4.3. `sheet.setFormula`
- **Mã nguồn:** [OOXMLBridge.swift:732-736](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L732-L736).
- **Tham số:**
  - `handle`, `sheet`/`sheetIndex`, `ref` (chuỗi).
  - `formula` (chuỗi): Chuỗi công thức (ví dụ `"C2*2"`).
  - `cached` (tùy chọn): Giá trị tính toán sẵn điền vào thẻ XML `<v>` để Microsoft Excel hiển thị ngay mà không cần chờ tính lại.

#### Ví dụ Chạy Thật:
```json
// YÊU CẦU:
{"id":15,"op":"sheet.setFormula","args":{"handle":"h1","sheet":"Dữ liệu","ref":"G2","formula":"C2*2","cached":{"t":"n","v":1998}}}

// ĐẦU RA THẬT TỪ ENGINE:
{"ok":true,"result":{},"id":15}
```

---

### 4.4. `sheet.format`
- **Mã nguồn:** [OOXMLBridge.swift:83](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L83) và [BridgeJSON.swift:77-88](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/BridgeJSON.swift#L77-L88).
- **Tham số:** `handle`, `sheet`/`sheetIndex`, `ref`, `change` (đối tượng cấu hình định dạng).
- **Các trường trong `change`:** `numberFormat` (chuỗi), `bold` (bool), `italic` (bool), `underline` (bool), `fontColor` (chuỗi Hex AARRGGBB), `fontSize` (số thực), `fillColor` (chuỗi Hex AARRGGBB), `horizontalAlignment` (chuỗi: `"left"|"center"|"right"|"both"`), `wrapText` (bool).

#### Ví dụ Chạy Thật:
```json
// YÊU CẦU:
{"id":16,"op":"sheet.format","args":{"handle":"h1","sheet":"Dữ liệu","ref":"F2","change":{"bold":true,"fillColor":"FFFF0000","fontColor":"FFFFFFFF"}}}

// ĐẦU RA THẬT TỪ ENGINE:
{"id":16,"result":{},"ok":true}
```

---

### 4.5. `sheet.clear`, `sheet.merge`, `sheet.unmerge`
- **Mã nguồn:** [OOXMLBridge.swift:82, 84, 85](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L82).
- `sheet.clear`: Tham số `ref` (xóa ô).
- `sheet.merge`: Tham số `range` (ví dụ `"H1:I2"` - gộp ô).
- `sheet.unmerge`: Tham số `range` (hủy gộp ô).

#### Ví dụ Chạy Thật:
```json
// YÊU CẦU (clear):
{"id":17,"op":"sheet.clear","args":{"handle":"h1","sheet":"Dữ liệu","ref":"F3"}}
// ĐẦU RA THẬT:
{"id":17,"result":{},"ok":true}

// YÊU CẦU (merge):
{"id":18,"op":"sheet.merge","args":{"handle":"h1","sheet":"Dữ liệu","range":"H1:I2"}}
// ĐẦU RA THẬT:
{"ok":true,"result":{},"id":18}

// YÊU CẦU (unmerge):
{"id":19,"op":"sheet.unmerge","args":{"handle":"h1","sheet":"Dữ liệu","range":"H1:I2"}}
// ĐẦU RA THẬT:
{"ok":true,"id":19,"result":{}}
```

---

### 4.6. Chèn / Xóa Hàng & Cột (`insertRows`, `deleteRows`, `insertColumns`, `deleteColumns`)
- **Mã nguồn:** [OOXMLBridge.swift:86-89](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L86-L89).
- **Tham số:** `handle`, `sheet`/`sheetIndex`, `at` (chỉ số dòng/cột 1-based), `count` (số lượng, mặc định 1).
- **Lưu ý nghiệp vụ:** Nếu phạm vi chèn/xóa cắt ngang qua một bảng dữ liệu Table OOXML (`table1.xml`) mà tính năng thay đổi cấu trúc bảng chưa hỗ trợ, engine sẽ trả về lỗi `internal` để bảo vệ tính toàn vẹn của tệp ([OOXMLBridge.swift:47](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L47)).

#### Ví dụ Chạy Thật:
```json
// YÊU CẦU (chèn hàng ngoài bảng):
{"id":20,"op":"sheet.insertRows","args":{"handle":"h1","sheet":"Dữ liệu","at":10,"count":1}}
// ĐẦU RA THẬT:
{"id":20,"result":{},"ok":true}

// YÊU CẦU (xóa hàng ngoài bảng):
{"id":21,"op":"sheet.deleteRows","args":{"handle":"h1","sheet":"Dữ liệu","at":10,"count":1}}
// ĐẦU RA THẬT:
{"id":21,"result":{},"ok":true}

// YÊU CẦU (chèn cột trên sheet không có bảng):
{"id":23,"op":"sheet.insertColumns","args":{"handle":"h1","sheet":"SheetTam","at":2,"count":1}}
// ĐẦU RA THẬT:
{"id":23,"ok":true,"result":{}}
```

---

### 4.7. Quản lý Sheet (`sheet.add`, `sheet.rename`, `sheet.delete`)
- **Mã nguồn:** [OOXMLBridge.swift:90-92](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L90-L92).
- `sheet.add`: Tham số `name` (chuỗi).
- `sheet.rename`: Tham số `old` (chuỗi), `new` (chuỗi).
- `sheet.delete`: Tham số `name` (chuỗi).

#### Ví dụ Chạy Thật:
```json
// YÊU CẦU (thêm sheet):
{"id":22,"op":"sheet.add","args":{"handle":"h1","name":"SheetTam"}}
// ĐẦU RA THẬT:
{"id":22,"ok":true,"result":{}}

// YÊU CẦU (đổi tên sheet):
{"id":25,"op":"sheet.rename","args":{"handle":"h1","old":"SheetTam","new":"SheetDaDoiTen"}}
// ĐẦU RA THẬT:
{"ok":true,"id":25,"result":{}}

// YÊU CẦU (xóa sheet):
{"id":26,"op":"sheet.delete","args":{"handle":"h1","name":"SheetDaDoiTen"}}
// ĐẦU RA THẬT:
{"id":26,"result":{},"ok":true}
```

---

### 4.8. Cấu hình Sheet & Workbook (`sheet.setPageSetup`, cấu hình in/hiển thị/bảo vệ, `sheet.rewriteLegacyConcat`)

Bổ sung 2026-10-31, đối chiếu trực tiếp `OOXMLBridge.handle` (nhánh `muse/ooxmlkit-directive-3110` trên nền `1354d7ec`). Mọi lệnh đều nhận `handle` (xlsx) và — trừ nhóm `workbook.*` — `sheet` (tên sheet); kết quả `{}` nếu không ghi khác. Lỗi chung: `kind` (handle không phải xlsx), `args` (thiếu/sai tham số), `index` (hàng/cột ngoài phạm vi), lỗi model (ví dụ `SpreadsheetError.invalidReference`) đi qua catch-all thành `internal` kèm thông điệp gốc (xem ghi chú §9). Thay đổi chỉ có hiệu lực trên tài liệu khi gọi `save`/`exportBytes`/`xlsx.save` như mọi lệnh tương tác khác.

| `op` | Tham số (bắt buộc / tùy chọn) | Kết quả & ngữ nghĩa |
|---|---|---|
| `sheet.rewriteLegacyConcat` | — | `{"changed": n}`: viết lại các công thức nối chuỗi kiểu cũ (`CONCAT`/`&` dạng legacy) trong sheet thành dạng hiện hành; `n` = số công thức đã đổi. |
| `sheet.setAutoFilter` | `range` (chuỗi A1) | Đặt AutoFilter theo vùng. |
| `sheet.autoFilter` | — | Đọc vùng + tiêu chí AutoFilter (gói L7, STT 17): `{found, range?, columns: [{col, kind, ...}]}` — kind `values` (kèm `values`), `custom` (kèm `and`, `conditions: [{op, value}]`), `top10` (kèm `top`, `percent`, `value`), `unsupported` (cột dùng dateGroupItem/colorFilter/dynamicFilter/iconFilter — chỉ đọc). |
| `sheet.setAutoFilterCriterion` | `col`, `criterion` (object hoặc null) | Đặt/gỡ tiêu chí lọc cho cột colId `col` (0-based từ cột đầu vùng; phải đã có vùng AutoFilter). `criterion`: `{kind:"values", values:[...]}` / `{kind:"custom", and, conditions:[{op, value}]}` (toán tử equal/notEqual/greaterThan/greaterThanOrEqual/lessThan/lessThanOrEqual, 1–2 điều kiện) / `{kind:"top10", top, percent, value}`; null = gỡ tiêu chí cột. Ghi đè toàn bộ filterColumn của cột; cột khác giữ nguyên. Chỉ ghi tiêu chí — ứng dụng tự lọc khi mở tệp. Lỗi tham số → `SpreadsheetError.invalidSetting`. |
| `sheet.removeAutoFilter` | — | Gỡ AutoFilter. |
| `sheet.hyperlinks` | — | `{"hyperlinks": [{"cell", "target"}]}`. |
| `sheet.setHyperlink` | `ref`, `target` / `location`, `isExternal` (mặc định `true`) | Gắn hyperlink cho ô. |
| `sheet.removeHyperlink` | `ref` | Gỡ hyperlink của ô. |
| `sheet.setColumnWidth` | `col` (Int), `width` (Double) / `hidden` (mặc định `false`) | Đặt bề rộng cột. |
| `sheet.setColumnHidden` | `col` / `hidden` (mặc định `true`) | Ẩn/hiện cột. |
| `sheet.setRowHeight` | `row` (Int), `height` (Double) / `hidden` (mặc định `false`) | Đặt chiều cao hàng. |
| `sheet.setRowHidden` | `row` / `hidden` (mặc định `true`) | Ẩn/hiện hàng. |
| `sheet.setState` | `state` (theo `SheetState`; sai giá trị → `args`) | Đặt trạng thái hiển thị của sheet. |
| `sheet.setPageSetup` | / `orientation` (`portrait`/`landscape`, mặc định `portrait`; sai → `args`), `paperSize` (Int, mặc định 1), `margins` (`left/right/top/bottom/header/footer`, inch, mặc định 0) | Đặt thiết lập trang in. |
| `sheet.setViewOptions` | `options`: `showGridLines` (mặc định `true`), `showRowColumnHeaders` (mặc định `true`), `zoomScale` (Int, tùy chọn) | Tùy chọn hiển thị sheet. |
| `sheet.setPrintOptions` | `options`: `gridLines`, `headings`, `horizontalCentered`, `verticalCentered` (đều mặc định `false`) | Tùy chọn in. |
| `sheet.setSheetProtection` | / `password`, `options`: `sheet` (mặc định `true`), `objects/scenarios/formatCells/formatColumns/formatRows/insertColumns/insertRows/deleteColumns/deleteRows/selectLockedCells/selectUnlockedCells` (mặc định `false`) | Bảo vệ sheet theo cờ quyền. |
| `sheet.addDataValidation` | `range`, `rule`: `type` (bắt buộc; thiếu → `args`), `formula1`, `formula2`, `operator`, `allowBlank` (mặc định `false`) | Thêm quy tắc kiểm chứng dữ liệu. |
| `sheet.addConditionalFormatting` | `range`, `rule`: `type` (bắt buộc), `operator`, `formula` (chuỗi hoặc mảng chuỗi), `visual` | Thêm định dạng có điều kiện. |
| `sheet.clearConditionalFormatting` | / `range` (vắng mặt = toàn sheet) | Xóa định dạng có điều kiện. |
| `workbook.setCalculationOptions` | `calcMode` (theo `CalcMode`; sai → `args`) / `iterate` (mặc định `false`), `date1904` (mặc định `false`) | Tùy chọn tính toán của workbook. |
| `workbook.setTheme` | `preset` — snapshot hiện tại chỉ nhận `"ocean"` (khác → `args`) | Áp theme có sẵn cho workbook (tạo part theme nếu tệp chưa có). |
| `workbook.setWorkbookProtection` | / `lockStructure` (mặc định `true`), `password` | Khóa cấu trúc workbook. |

`sheet.freezePanes`, `sheet.setTabColor`, `sheet.setPrintArea` chỉ tồn tại dưới dạng thao tác **delta** bên trong `xlsx.save` (§7.2), không phải lệnh tương tác độc lập ở snapshot này.

#### Ví dụ:

```json
{"id":90,"op":"sheet.rewriteLegacyConcat","args":{"handle":"h1","sheet":"Dữ liệu"}}
{"ok":true,"id":90,"result":{"changed":2}}

{"id":91,"op":"sheet.setPageSetup","args":{"handle":"h1","sheet":"Dữ liệu","orientation":"landscape","paperSize":9,"margins":{"left":0.5,"right":0.5,"top":0.75,"bottom":0.75}}}
{"ok":true,"id":91,"result":{}}
```

---

## 5. BỘ LỆNH TƯƠNG TÁC VĂN BẢN (VN WRITER INTERACTIVE OPS)

Điều phối tại [OOXMLBridge.swift:94-98](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L94-L98). Tất cả các thao tác yêu cầu handle của tài liệu kiểu `docx`.

### 5.1. `doc.read`
- **Mã nguồn:** [OOXMLBridge.swift:740-757](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L740-L757).
- **Tham số:** `handle`, tùy chọn `from` (chỉ số đoạn bắt đầu, mặc định 0), tùy chọn `count` (số đoạn cần lấy).
- **Trả về:**
  - `total`: Tổng số đoạn trong tài liệu.
  - `paragraphs`: Danh sách các đoạn văn `[{index, text, style, alignment, runs: [{text, bold, italic, color, fontSize}]}]`.
  - `tables`: Ma trận 3 chiều biểu diễn các bảng biểu trong tài liệu: `[[[ "ô 0,0", "ô 0,1" ], [ "ô 1,0", "ô 1,1" ]]]`.

#### Ví dụ Chạy Thật:
```json
// YÊU CẦU:
{"id":27,"op":"doc.read","args":{"handle":"h2","from":0,"count":2}}

// ĐẦU RA THẬT TỪ ENGINE:
{"ok":true,"id":27,"result":{"total":21,"tables":[[["Chỉ tiêu","Giá trị"],["Doanh thu","Quý 3","12,5 tỷ"]]],"paragraphs":[{"style":"Heading1","text":"BÁO CÁO TỔNG KẾT NĂM 2026","index":0,"runs":[{"text":"BÁO CÁO TỔNG KẾT NĂM 2026","bold":false,"italic":false}]},{"runs":[{"bold":false,"italic":false,"text":"Kính gửi: Ban Giám đốc Công ty TNHH 3T"}],"text":"Kính gửi: Ban Giám đốc Công ty TNHH 3T","index":1}]}}
```

---

### 5.2. `doc.setText`, `doc.insertParagraph`, `doc.appendParagraph`, `doc.replace`
- **Mã nguồn:** [OOXMLBridge.swift:95-98, 759-771](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L95).
- `doc.setText`: Tham số `index` (số nguyên), `text` (chuỗi).
- `doc.insertParagraph`: Tham số `text`, tùy chọn `style`, tùy chọn `afterIndex`.
- `doc.appendParagraph`: Tham số `text`, tùy chọn `style`.
- `doc.replace`: Tham số `find` (chuỗi tìm kiếm), `replace` (chuỗi thay thế). Trả về `{"count": <số_lần_thay_thế>}`.

#### Ví dụ Chạy Thật:
```json
// YÊU CẦU (sửa text đoạn):
{"id":28,"op":"doc.setText","args":{"handle":"h2","index":0,"text":"TIÊU ĐỀ ĐÃ ĐỔI QUA PROTOCOL"}}
// ĐẦU RA THẬT:
{"ok":true,"id":28,"result":{}}

// YÊU CẦU (chèn đoạn):
{"id":29,"op":"doc.insertParagraph","args":{"handle":"h2","text":"Đoạn chèn mới sau tiêu đề","style":"Heading2","afterIndex":0}}
// ĐẦU RA THẬT:
{"id":29,"result":{},"ok":true}

// YÊU CẦU (thay thế văn bản toàn tài liệu):
{"id":31,"op":"doc.replace","args":{"handle":"h2","find":"Công ty TNHH 3T","replace":"Tập đoàn VN Office"}}
// ĐẦU RA THẬT:
{"id":31,"result":{"count":6},"ok":true}
```

---

### 5.3. Định dạng đoạn/run, numbering, field, section, revision (`doc.setSpacing`, `doc.setRunEffect`, `doc.setNumbering`, `doc.insertField`, `doc.sections`, `doc.setSectionLinked`, …)

Bổ sung 2026-10-31, đối chiếu `OOXMLBridge.handle`. Mọi lệnh nhận `handle` (docx); lệnh theo đoạn nhận thêm `index` (chỉ số đoạn, ngoài phạm vi → `index`). Kết quả `{}` nếu không ghi khác.

| `op` | Tham số (bắt buộc / tùy chọn) | Kết quả & ngữ nghĩa |
|---|---|---|
| `doc.setSpacing` | `index` / `before`, `after`, `line` (Int, twips/line units theo model), `lineRule` (chuỗi) | Đặt giãn cách đoạn; giá trị không hợp lệ → lỗi model `invalidSpacing` (qua catch-all: `internal` + thông điệp). |
| `doc.setRunEffect` | `index`, `run` (Int), `effect` / `on` (mặc định `true`) | Bật/tắt hiệu ứng run: `caps`, `smallCaps`, `strike`, `doubleStrike`, `outline`, `shadow` (và các effect model hỗ trợ); `run` ngoài phạm vi → `index`. |
| `doc.setStyle` | `index` / `style` (styleId; vắng mặt = gỡ style) | Đặt style cho đoạn. |
| `doc.setNumbering` | `index`, `format` (`decimal`, `bullet`, `lowerLetter`, `upperLetter`, `lowerRoman`, `upperRoman`; sai → `args`) / `level` (0…8, mặc định 0; ngoài khoảng → lỗi model) | Gắn đoạn vào danh sách. Khi tạo định nghĩa mới với `level > 0`, thư viện sinh abstractNum **đa cấp thật** (`multiLevelType=multilevel`, đủ `w:lvl` 0…level, `lvlText` tích lũy `%1.`, `%1.%2.`, …; cấp đích dùng đúng `format`, cấp cha theo decimal/lowerLetter/lowerRoman; bullet thì mọi cấp là bullet). Cùng format + cấp dùng lại cùng một `numId`. |
| `doc.removeNumbering` | `index` | Gỡ numbering của đoạn. |
| `doc.insertField` | `index`, `instruction` / `result`, `before` (tùy chọn) | Chèn field phức hợp (begin → instrText → separate → result → end). **An toàn field:** chỉ field trong allowlist mới được chèn (16 field, mở rộng theo chốt Windows 02/11/2026) — nội bộ: `PAGE`, `NUMPAGES`, `SECTION`, `SECTIONPAGES`, `DATE`, `TIME`, `AUTHOR`, `TITLE`, `SUBJECT`, `FILENAME`; đánh số/mục lục/tham chiếu/điều kiện/trộn thư: `SEQ`, `TOC`, `TOF`, `REF`, `IF`, `MERGEFIELD` (không phân biệt hoa/thường, được kèm switch/đối số an toàn như `DATE \@ "dd/MM/yyyy"`, `IF { MERGEFIELD X } >= 18 "a" "b"`). Mọi field khác bị từ chối — đặc biệt `DDE`, `DDEAUTO`, `INCLUDETEXT`, `INCLUDEPICTURE`, `LINK`, `DATABASE` ở bất kỳ vị trí nào ngoài ngoặc kép, kể cả sau prefix hợp lệ (ví dụ `SEQ INCLUDETEXT ...` vẫn bị chặn); field liên kết ngoài không thuộc allowlist như `HYPERLINK` cũng bị từ chối. Lỗi là `WordError.invalidField` (qua catch-all: `internal`) với thông điệp ổn định `field bị cấm: <TÊN>` hoặc `field không được hỗ trợ: <TÊN>`; tài liệu không bị sửa khi bị từ chối. Tham số `before` (số nguyên, gói L7 — STT mapping 171) chèn field ngay trước run thứ `before` của đoạn (0-based theo thứ tự run API nhìn thấy) thay vì ở cuối đoạn; ngoài phạm vi → lỗi `WordError.invalidField`. |
| `doc.insertImage` | `base64` (sai → `args`) / `afterIndex` (ngoài phạm vi → `index`), `description`, `widthEMU`, `heightEMU` | Chèn ảnh PNG/JPEG/GIF vào sau đoạn chỉ định (hoặc cuối tài liệu); trả về thông tin ảnh đã chèn theo helper `docInsertImage`. |
| `doc.sections` | — | `{"sections": [{"index", "headerLinked": {"default","first","even"}, "footerLinked": {"default","first","even"}, "breakType", "titlePage", "columns", + "pageWidth", "pageHeight", "orientation", "marginTop", "marginRight", "marginBottom", "marginLeft", "marginHeader", "marginFooter", "marginGutter" khi sectPr có pgSz/pgMar}]}` — trạng thái liên kết header/footer và thuộc tính trang của từng section (đơn vị twips). |
| `doc.setSectionLinked` | `index`, `kind` (`header`/`footer`; sai → `args`) / `type` (`default`/`first`/`even`, mặc định `default`), `linked` (mặc định `true`) | Bật/tắt liên kết tới section trước. Khi tắt (`linked=false`), thư viện sao chép header/footer **hiệu lực gần nhất của đúng kind + type** (tìm ngược qua các section đang kế thừa) thành part mới độc lập kèm các quan hệ phụ thuộc; không có reference hiệu lực nào trước đó thì tạo part rỗng đúng root (`w:hdr`/`w:ftr`). Section nguồn không bị sửa. |
| `doc.setSectionProperties` | `index` (ngoài phạm vi → `index`) / `pageWidth` + `pageHeight` (Int twips > 0) + `orientation` (`portrait`/`landscape`), `marginTop` + `marginRight` + `marginBottom` + `marginLeft` (Int twips ≥ 0) + `marginHeader`, `marginFooter`, `marginGutter` (vắng = giữ giá trị hiện tại), `breakType` (`nextPage`/`continuous`/`evenPage`/`oddPage`/`nextColumn`; sai → `args`), `titlePage` (Bool), `columns` (Int 1…45) | Đặt thuộc tính section: kích thước/hướng giấy (`w:pgSz`), lề (`w:pgMar`), kiểu ngắt (`w:type`; `nextPage` = bỏ phần tử), trang đầu riêng (`w:titlePg`), số cột (`w:cols/@num`). Phần tử con của sectPr được chèn đúng thứ tự schema CT_SectPr. Giá trị không hợp lệ → lỗi model `invalidSection` (qua catch-all: `internal`). |
| `doc.insertFootnote` | `index`, `text` | Chèn footnote ở cuối đoạn: thêm entry vào part footnotes (tự tạo part kèm hai entry separator chuẩn id 0/1 + quan hệ + content type khi tài liệu chưa có), id mới = max id hiện có + 1, kèm run `w:footnoteReference` (rStyle `FootnoteReference`). Trả `{"id": n}`. |
| `doc.insertEndnote` | `index`, `text` | Như `doc.insertFootnote` cho part endnotes (`w:endnoteReference`, rStyle `EndnoteReference`). Trả `{"id": n}`. |
| `doc.watermark` | — | `{"text": "…"}` nếu tài liệu có watermark, `{}` nếu không. |
| `doc.setWatermark` | `text` (rỗng → lỗi model `invalidSection`) | Đặt watermark chữ cho toàn tài liệu theo mẫu Word: shape VML textpath (id `VNOfficeWatermark`, shapetype `_x0000_t136`, xoay 315°, mờ 50%) trong từng part header mặc định hiệu lực phân biệt của các section; tài liệu chưa có header hiệu lực nào thì tạo header riêng cho section đầu. Watermark cũ trong cùng part bị thay thế. |
| `doc.removeWatermark` | — | Gỡ watermark khỏi mọi part header (cả watermark do thư viện đặt và do Word đặt với id `PowerPlusWaterMarkObject…`). |
| `doc.setRunTextEffects` | `index`, `run` (ngoài phạm vi → `index`) / `glow`: `{"color", "alpha" (0…100), "radiusPt"}` (dict rỗng = gỡ), `reflection`: `{"preset": "standard"}` hoặc `{"blurPt", "startAlpha", "startPos", "endAlpha", "endPos", "distancePt", "direction"}` (dict rỗng = gỡ), `softEdgePt` (số; `null` = gỡ), `textFill`: `{"color", "alpha"}` (đặc) hoặc `{"stops": [{"pos", "color", "alpha"}], "angle"}` (gradient; dict rỗng = gỡ) | Hiệu ứng chữ w14 trong rPr của run: `w14:glow`, `w14:reflection`, `w14:softEdge`, `w14:textFill` (solidFill/gradFill). Phần tử w14 đứng cuối rPr, trước `w:rPrChange` nếu có; part chưa khai báo w14 thì thêm `xmlns:w14` vào gốc part (+ `w14` vào `mc:Ignorable` khi có). Màu/alpha/bán kính không hợp lệ → lỗi model `invalidTextEffect` (qua catch-all: `internal`). API model tương ứng: `Run.glow`/`setGlow`, `Run.reflection`/`setReflection`, `Run.softEdgeRadiusPt`/`setSoftEdge`, `Run.textFill`/`setTextFill`. |
| `doc.acceptAllRevisions` | — | `{"count": n}`: chấp nhận toàn bộ revision. |
| `doc.rejectAllRevisions` | — | `{"count": n}`: từ chối toàn bộ revision. |

Ghi chú revision (bổ sung gói L5): `acceptAllRevisions`/`rejectAllRevisions` nay xử lý cả thay đổi định dạng `w:rPrChange`/`w:pPrChange` và tính vào `count` — chấp nhận = bỏ phần tử chụp (giữ định dạng mới); từ chối = khôi phục bản chụp vào `w:rPr`/`w:pPr`. API model ghi dấu: `Run.markFormattingChange(revision:)` / `Paragraph.markFormattingChange(revision:)` chụp thuộc tính hiện tại TRƯỚC khi sửa (đã có bản chụp thì giữ bản đầu tiên); hai API này chưa có lệnh bridge, cùng tình trạng với `setText(_:revision:)`.

#### Ví dụ:

```json
{"id":92,"op":"doc.setNumbering","args":{"handle":"h2","index":0,"format":"decimal","level":2}}
{"ok":true,"id":92,"result":{}}

{"id":93,"op":"doc.insertField","args":{"handle":"h2","index":1,"instruction":"DATE \\@ \"dd/MM/yyyy\"","result":"31/10/2026"}}
{"ok":true,"id":93,"result":{}}

{"id":94,"op":"doc.insertField","args":{"handle":"h2","index":1,"instruction":"INCLUDETEXT \"C:\\bi-mat.docx\""}}
{"ok":false,"id":94,"error":{"code":"internal","message":"field bị cấm: INCLUDETEXT"}}

{"id":95,"op":"doc.setSectionLinked","args":{"handle":"h2","index":2,"kind":"header","type":"default","linked":false}}
{"ok":true,"id":95,"result":{}}
```

---

## 6. BỘ LỆNH TƯƠNG TÁC TRÌNH CHIẾU (VN SLIDES INTERACTIVE OPS)

Điều phối tại [OOXMLBridge.swift:100-105](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L100-L105). Tất cả các thao tác yêu cầu handle của tài liệu kiểu `pptx`.

### 6.1. `slide.read`
- **Mã nguồn:** [OOXMLBridge.swift:775-787](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L775-L787).
- **Tham số:** `handle`, `index` (chỉ số slide 0-based).
- **Trả về:** `index`, tùy chọn `title`, tùy chọn `notes` (ghi chú của diễn giả), và mảng `shapes` `[{name, kind, placeholder, text, table}]`.

#### Ví dụ Chạy Thật:
```json
// YÊU CẦU:
{"id":33,"op":"slide.read","args":{"handle":"h3","index":0}}

// ĐẦU RA THẬT TỪ ENGINE:
{"ok":true,"result":{"index":0,"shapes":[{"kind":"shape","text":"Kế hoạch kinh doanh 2027","placeholder":"ctrTitle","name":"Tiêu đề 1"},{"text":"Công ty TNHH 3T\nTháng 10/2026","name":"Phụ đề 2","kind":"shape","placeholder":"subTitle"}],"notes":"Chào mừng quý vị đại biểu tham dự phiên họp.\nNội dung bài trình bày gồm 3 phần chính.","title":"Kế hoạch kinh doanh 2027"},"id":33}
```

---

### 6.2. `slide.setText`, `slide.setNotes`, `slide.replace`, `slide.move`, `slide.delete`
- **Mã nguồn:** [OOXMLBridge.swift:101-105](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L101-L105).
- `slide.setText`: Tham số `index`, tùy chọn `shape` (nếu bỏ trống sẽ tự chọn khung tiêu đề hoặc shape có chữ đầu tiên) ([OOXMLBridge.swift:697-703](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L697-L703)), `text`.
- `slide.setNotes`: Tham số `index`, `text`.
- `slide.replace`: Tham số `find`, `replace`. Trả về `{"count": <số_lần_thay_thế>}`.
- `slide.move`: Tham số `from` (vị trí cũ), `to` (vị trí mới).
- `slide.delete`: Tham số `index`.

#### Ví dụ Chạy Thật:
```json
// YÊU CẦU (sửa chữ shape tiêu đề):
{"id":34,"op":"slide.setText","args":{"handle":"h3","index":0,"shape":"Tiêu đề 1","text":"Chiến lược 2027-2030"}}
// ĐẦU RA THẬT:
{"id":34,"result":{},"ok":true}

// YÊU CẦU (đổi ghi chú):
{"id":35,"op":"slide.setNotes","args":{"handle":"h3","index":0,"text":"Ghi chú thuyết trình bản mới"}}
// ĐẦU RA THẬT:
{"ok":true,"result":{},"id":35}

// YÊU CẦU (di chuyển slide):
{"id":37,"op":"slide.move","args":{"handle":"h3","from":0,"to":1}}
// ĐẦU RA THẬT:
{"ok":true,"result":{},"id":37}

// YÊU CẦU (xóa slide):
{"id":38,"op":"slide.delete","args":{"handle":"h3","index":2}}
// ĐẦU RA THẬT:
{"ok":true,"result":{},"id":38}
```

---

### 6.3. Cài đặt trình chiếu & theme (`slide.showSettings`, `slide.setShowSettings`, `slide.theme`, …)

Bổ sung 2026-10-31, đối chiếu `OOXMLBridge.handle`. Mọi lệnh nhận `handle` (pptx).

**Ngữ nghĩa show settings (chuẩn PresentationML):** cài đặt trình chiếu nằm ở part Presentation Properties — mặc định `ppt/presProps.xml`, root `p:presentationPr`, phần tử con `p:showPr` — nối tới presentation bằng một relationship loại `…/relationships/presProps` từ `ppt/_rels/presentation.xml.rels` và content type `application/vnd.openxmlformats-officedocument.presentationml.presProps+xml`. Thư viện lần theo relationship hiện hữu (không giả định tên part); gói chưa có part thì tạo mới qua OPC relationship + content-type APIs. **Không** ghi `presentationPr`/`showSettings` vào `ppt/presentation.xml` (cấu trúc đó không tồn tại trong schema và consumer theo chuẩn không đọc). Nội dung khác trong `presProps.xml` và các con lạ của `showPr` (ví dụ `penClr`, `sldAll`) được giữ nguyên; gọi setter nhiều lần không tạo thêm part/relationship. Gói do bản thư viện cũ từng ghi nhầm vào `presentation.xml`: getter đọc nốt cấu trúc cũ, setter ghi sang presProps và dọn cấu trúc cũ đi.

| `op` | Tham số | Kết quả & ngữ nghĩa |
|---|---|---|
| `slide.showSettings` | `handle` | `{"loop", "showAnimation", "showNarration", "useTimings"}` (Bool). Chưa có part/`showPr` thì trả mặc định: `loop=false`, `showAnimation=true`, `showNarration=true`, `useTimings=true`. |
| `slide.setShowSettings` | `handle` / `loop`, `showAnimation`, `showNarration`, `useTimings` (Bool; chỉ khóa được truyền mới đổi, khóa vắng mặt giữ giá trị hiện tại) | `{}`. Ghi vào `p:showPr` của presProps như mô tả trên; lỗi gói (part/relationship hỏng) qua catch-all thành `internal`. |
| `slide.theme` | `handle` | `{"found": true, "name", "colorSchemeName", "colors": {slot: hex}, "majorFontLatin", "minorFontLatin", "part"}` (các khóa vắng giá trị trả `null`), hoặc `{"found": false}` nếu bản trình chiếu không có theme. Theme của slide đầu tiên (qua layout → slideMaster → theme); chỉ đọc. |
| `slide.setTitle` | `handle`, `index`, `text` | `{}`: đặt tiêu đề slide. |
| `slide.renameShape` | `handle`, `index`, `shape`, `new` | `{}`: đổi tên shape. |
| `slide.setTableCell` | `handle`, `index`, `shape`, `row`, `column`, `text` | `{}`: đặt chữ trong ô của shape bảng. |
| `slide.duplicate` | `handle`, `index` | `{"slides": n}`: nhân đôi slide, `n` = tổng số slide sau khi nhân đôi. |

`slide.add` chỉ tồn tại dưới dạng thao tác **delta** bên trong `pptx.save` (§7.4), không phải lệnh tương tác độc lập ở snapshot này.

#### Ví dụ:

```json
{"id":96,"op":"slide.setShowSettings","args":{"handle":"h3","loop":true,"useTimings":false}}
{"ok":true,"id":96,"result":{}}

{"id":97,"op":"slide.showSettings","args":{"handle":"h3"}}
{"ok":true,"id":97,"result":{"loop":true,"showAnimation":true,"showNarration":true,"useTimings":false}}
```

---

### 6.4. Transition & hoạt ảnh (`slide.transition`, `slide.setTransition`, `slide.animations`, `slide.animationSteps`, …) — bổ sung gói L6

Mọi lệnh nhận `handle` (pptx) và `index` (slide; ngoài phạm vi → `index`). Thay đổi chỉ có hiệu lực khi gọi `save`/`exportBytes` như các lệnh tương tác khác.

| Lệnh | Tham số | Kết quả / ghi chú |
|---|---|---|
| `slide.transition` | — | `{"found": true, "type", "speed"?, "durationMs"?}` hoặc `{"found": false}`. Đọc cả transition nằm trong AlternateContent p14 (theo thứ tự tài liệu, Choice trước). |
| `slide.setTransition` | `type` (tên hiệu ứng: `fade`, `wipe`, `push`, `split`, `cover`…; rỗng → lỗi model `invalidTransition`), `speed` (`slow`/`med`/`fast`), `durationMs` (ghi thuộc tính `dur`) | `{}`. Thay mọi transition cũ (kể cả dạng AlternateContent); hướng dùng mặc định của PowerPoint. Phần tử `p:transition` đứng sau `p:cSld`/`p:clrMapOvr` theo thứ tự schema. |
| `slide.removeTransition` | — | `{"removed": Bool}`. Gỡ cả transition trong AlternateContent và dọn AlternateContent rỗng. |
| `slide.animations` | — | `{"animations": [{"presetID", "presetClass", "shapeId"}]}` — các hiệu ứng preset trong cây `p:timing`, theo thứ tự tài liệu. |
| `slide.animationSteps` | — | `{"steps": [{"presetID", "presetClass", "shapeId", "durationMs"?, "delayMs"?}]}` — như trên, kèm thời lượng (dur của nút `anim`/`animEffect` con, không có thì dur của nút effect) và độ trễ (cond đầu của nút effect; vắng khi `indefinite`). |
| `slide.setAnimationTiming` | `shapeId` / `durationMs`, `delayMs` | `{"changed": n}`: đổi thời lượng/độ trễ của MỌI hiệu ứng nhắm tới shape đó (0 = không có hiệu ứng nào cho shape). |
| `slide.addFadeEntrance` | `shapeId` (không có → lỗi model `shapeNotFound`) / `delayMs` (mặc định 0), `durationMs` (mặc định 600) | `{}`. Thêm hiệu ứng vào mờ (presetID 10, presetClass `entr`) ở một click mới trong mainSeq: set visibility + anim opacity, đúng mẫu cây timing PowerPoint; tạo khung timing/mainSeq nếu chưa có. |
| `slide.addEntranceEffect` | `shapeId`, `presetID` (> 0, `filter` rỗng → lỗi model `invalidTiming`) / `presetSubtype`, `delayMs`, `durationMs` | `{}`. Hiệu ứng entrance thuộc họ `animEffect` (nút `p:animEffect transition="in"` + set visibility): blinds (3, "blinds"), box (4, "box"), circle (11, "circle"), checkerboard (12, "checkerboard"), dissolve in (9, "dissolve"), diamond (17, "diamond"), wedge (39, "wedge")… — presetID/filter do người gọi cấp theo bảng preset ECMA-376. |
| `slide.addAppearEntrance` | `shapeId` / `delayMs` | `{}`. Hiệu ứng xuất hiện tức thì (presetID 1): chỉ set visibility ở một click mới. |
| `slide.removeAnimations` | — | `{}`: gỡ toàn bộ `p:timing` của slide. |

Giới hạn hiện tại: chưa dựng hiệu ứng nhấn mạnh (emphasis), thoát (exit), đường chuyển động (motion path); timing của media (audio/video — STT mapping 84) chưa có API và chưa có fixture kiểm chứng; transition chưa có tham số hướng/ biến thể (dùng mặc định PowerPoint).

## 7. TẦNG LƯU DELTA VÀO STAGING (`xlsx.save`, `docx.save`, `pptx.save`)

Điều phối tại [OOXMLBridge.swift:75-77](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L75-L77). Đây là **cơ chế then chốt** phục vụ tính năng lưu không cần headless LibreOffice trên máy bàn và điện thoại.

### 7.1. Cấu trúc Tham số Chung của Lệnh Delta Save
Mọi lệnh `xlsx.save`, `docx.save`, `pptx.save` đều nhận các tham số gốc:
- `source_document_path` (hoặc `sourcePath`): Đường dẫn tệp gốc hiện có ([OOXMLBridge.swift:158, 288, 427](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L427)).
- `target_path` (hoặc `targetPath`): Đường dẫn tệp lưu tạm (staging file) trên đĩa ([OOXMLBridge.swift:159, 289, 428](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L428)).
- `delta` (JSON Object): Danh sách các thao tác gia số cần cập nhật ([OOXMLBridge.swift:165, 295, 436](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L436)).
- **Quy tắc bắt buộc:** `sourcePath != targetPath`. Không được phép ghi đè trực tiếp lên tệp nguồn khi đang xử lý staging ([OOXMLBridge.swift:164, 294, 433-435](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L433-L435)).

---

### 7.2. Đặc tả Lệnh `xlsx.save`
- **Mã nguồn:** [OOXMLBridge.swift:426-610](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L426-L610).
- **Cấu trúc `delta` hợp lệ:** Chỉ cho phép 3 khóa cấp 1: `["cells", "cleared_cells", "structural_ops"]` ([OOXMLBridge.swift:441-444](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L441-L444)).
  1. `cells`: Mảng các đối tượng ô:
     - `sheet` (chuỗi): Tên worksheet.
     - `ref` (chuỗi): Tọa độ A1.
     - Ô giá trị: `value` (bất kỳ) và `type` thuộc `["number", "string", "bool", "boolean", "error", "empty"]` ([OOXMLBridge.swift:497-501](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L497-L501)).
     - Ô công thức: `formula` (chuỗi), tùy chọn `cached`, tùy chọn `cachedType` ([OOXMLBridge.swift:502-504, 539-543](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L502-L504)).
     - Định dạng: Tùy chọn `styleIndex` (số nguyên >= 0; phải tồn tại trong styles của workbook nếu > 0) ([OOXMLBridge.swift:505-507, 526-528](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L505-L507)).
  2. `cleared_cells`: Mảng các vùng ô cần xóa: `[{"sheet": "...", "range": "A1:B10"}]` ([OOXMLBridge.swift:509-517, 549-558](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L509-L517)).
  3. `structural_ops`: Mảng các thao tác cấu trúc bảng tính ([OOXMLBridge.swift:457-489, 559-576](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L457-L489)):
     - `sheet.freezePanes`: `args: {sheet, rows, cols}` ([OOXMLBridge.swift:462, 564-565](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L462)).
     - `sheet.setTabColor`: `args: {sheet, color: "RRGGBB"|"AARRGGBB"}` ([OOXMLBridge.swift:463, 566-567](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L463)).
     - `sheet.setPrintArea`: `args: {sheet, range: "A1:H10"}` ([OOXMLBridge.swift:464, 568-573](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L464)).

#### Hai đường xử lý và khóa `path` trong kết quả (bổ sung 13/11)
Kết quả thành công có thêm khóa **`path`**: `"patch"` hoặc `"dom"`. Các khóa cũ (`ok`, `changedParts`, `unsupported`) không đổi.
- **`patch` (đường nhanh):** dùng khi delta **chỉ gồm ghi ô**: `cells` có thể chứa giá trị, công thức (`formula` + `cached`) và `styleIndex`; `cleared_cells` có thể có (xóa áp SAU mọi lần ghi, ô giữ định dạng, tối đa 5.000 hàng hiện có chạm vùng xóa mỗi sheet); `structural_ops` rỗng. Engine mở tệp nguồn ở chế độ lười, vá byte của sheet (chỉ parse các hàng bị sửa, các hàng khác giữ nguyên từng byte), lưu truyền phát, rồi mở lại tệp đích để kiểm: danh sách sheet khớp và mỗi ô đã ghi có đúng nội dung (giá trị hoặc công thức) và định dạng cuối cùng. Sai thì xóa tệp đích và trả lỗi `reopen`. Ghi công thức, hoặc ghi đè một ô đang có công thức thường, hủy `calcChain` như đường cũ.
- **`dom` (đường cũ):** mọi trường hợp còn lại, và cả khi đường vá từ chối: có `structural_ops`; vùng xóa chạm hơn 5.000 hàng; ô đích (ghi hoặc xóa) là ô CHỦ của công thức chia sẻ (ô CON vá được: chỉ bỏ `<f>` của chính nó); ô ghi hoặc vùng xóa chạm vùng công thức mảng/bảng dữ liệu (sheet có công thức mảng ở nơi khác vẫn vá được); số hàng hoặc địa chỉ ô ngầm định; hàng không tăng dần; `<sheetData/>` tự đóng. Khi đường vá từ chối, chưa có gì được ghi ra đĩa, và đường cũ chạy như trước.
- **`styleIndex` phải nằm trong `0..<số định dạng của sổ` (`cellXfs`)**, ở cả hai đường; vượt phạm vi trả `ok: false` với `unsupported` ghi "không tồn tại style N" và không ghi tệp đích. (Trước đây phép kiểm này không bắt được chỉ số vượt phạm vi và ghi `s="N"` hỏng vào ô.)
- **`styleOnly: true`** (kèm `styleIndex`, không kèm `value`/`type`/`formula`/`cached`/`cachedType`): chỉ đổi định dạng, nội dung ô giữ nguyên và được so lại sau khi ghi. Kết quả trả `styleOnly` là số ô loại này; engine cũ không biết khóa này sẽ trả `unsupported`.
- Cùng một ô xuất hiện nhiều lần trong `cells`: lần cuối thắng; bước kiểm lại chỉ so lần cuối (cả hai đường).
- `changedParts` ở hai đường cùng ý nghĩa: các phần có nội dung giải nén khác tệp nguồn. Đường `patch` tính bằng CRC/cỡ/byte nén trong thư mục trung tâm ZIP, chỉ giải nén khi cần, kết quả giống tính theo nội dung.
- Đo trên XLSX tổng hợp 9,7 MB (104.501 hàng), qua chính tiến trình `ooxml-engine` (Linux x86, 3 lần chạy mỗi ca): `patch` (giá trị, công thức hoặc định dạng) 2,1–2,8 s, 154 MB; `dom` 17,6–25,3 s (dao động theo tải máy giữa các lượt đo), 1.033 MB. Tệp 1,0 MB: `patch` 0,64–0,85 s, 65 MB; `dom` 2,3–2,5 s, 127 MB. Tái lập bằng `ports/ios/OOXMLKit/scripts/measure_xlsx_save.py`.

#### Ví dụ Chạy Thật Thành Công:
```json
// YÊU CẦU:
{
  "id": 44,
  "op": "xlsx.save",
  "args": {
    "source_document_path": "C:\\Users\\3T Computer\\AppData\\Local\\Temp\\vno_delta_tmp\\src.xlsx",
    "target_path": "C:\\Users\\3T Computer\\AppData\\Local\\Temp\\vno_delta_tmp\\staging.xlsx",
    "delta": {
      "cells": [
        {"sheet": "Dữ liệu", "ref": "A1", "type": "string", "value": "ĐÃ CẬP NHẬT"},
        {"sheet": "Dữ liệu", "ref": "G2", "formula": "C2*2", "cached": 1000},
        {"sheet": "Dữ liệu", "ref": "H2", "type": "number", "value": 99.5, "styleIndex": 1}
      ],
      "cleared_cells": [
        {"sheet": "Dữ liệu", "range": "A2"}
      ],
      "structural_ops": [
        {"op": "sheet.freezePanes", "args": {"sheet": "Dữ liệu", "rows": 1, "cols": 1}},
        {"op": "sheet.setTabColor", "args": {"sheet": "Dữ liệu", "color": "FF0000"}},
        {"op": "sheet.setPrintArea", "args": {"sheet": "Dữ liệu", "range": "A1:H10"}}
      ]
    }
  }
}

// ĐẦU RA THẬT TỪ ENGINE:
{
  "id": 44,
  "ok": true,
  "result": {
    "ok": true,
    "unsupported": [],
    "changedParts": [
      "[Content_Types].xml",
      "xl/_rels/workbook.xml.rels",
      "xl/calcChain.xml",
      "xl/sharedStrings.xml",
      "xl/workbook.xml",
      "xl/worksheets/sheet1.xml"
    ]
  }
}
```

---

### 7.3. Đặc tả Lệnh `docx.save`
- **Mã nguồn:** [OOXMLBridge.swift:157-284](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L157-L284).
- **Cấu trúc `delta` hợp lệ:** Chỉ cho phép 3 khóa cấp 1: `["paragraphs", "cells", "stories"]` ([OOXMLBridge.swift:170-174](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L170-L174)).
  1. `paragraphs`: Mảng các thao tác trên đoạn văn ([OOXMLBridge.swift:180-201, 242-255](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L180-L201)):
     - `setText`: `{op: "setText", index: <int>, text: <str>}`.
     - `replaceText`: `{op: "replaceText", index: <int>, find: <str>, replace: <str>}`.
     - `alignment`: `{op: "alignment", index: <int>, value: "left"|"center"|"right"|"both"}`.
     - `insert`: `{op: "insert", index: <int>, text: <str>, style?: <str>}` (chèn sau đoạn `index`).
     - `delete`: `{op: "delete", index: <int>}`.
     - `append`: `{op: "append", text: <str>, style?: <str>}`.
  2. `cells`: Sửa ô trong bảng biểu: `{table: <int>, row: <int>, column: <int>, text: <str>}` ([OOXMLBridge.swift:202-207, 256-258](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L202-L207)).
  3. `stories`: Sửa header hoặc footer: `{kind: "header"|"footer", story: <int>, paragraph: <int>, text: <str>}` ([OOXMLBridge.swift:208-214, 259-262](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L208-L214)).

#### Ví dụ Chạy Thật Thành Công:
```json
// YÊU CẦU:
{
  "id": 47,
  "op": "docx.save",
  "args": {
    "source_document_path": "C:\\Users\\3T Computer\\AppData\\Local\\Temp\\vno_docx_delta_tmp\\src.docx",
    "target_path": "C:\\Users\\3T Computer\\AppData\\Local\\Temp\\vno_docx_delta_tmp\\staging.docx",
    "delta": {
      "paragraphs": [
        {"op": "setText", "index": 0, "text": "BÁO CÁO Q4 - DELTA SAVE"},
        {"op": "alignment", "index": 1, "value": "center"},
        {"op": "replaceText", "index": 1, "find": "Ban Giám đốc", "replace": "Hội đồng Quản trị"},
        {"op": "insert", "index": 0, "text": "Đoạn chèn mới", "style": "Heading2"},
        {"op": "append", "text": "Đoạn cuối bổ sung"}
      ],
      "cells": [
        {"table": 0, "row": 0, "column": 0, "text": "Ô ĐẦU BẢNG ĐÃ SỬA"}
      ],
      "stories": []
    }
  }
}

// ĐẦU RA THẬT TỪ ENGINE:
{
  "ok": true,
  "id": 47,
  "result": {
    "ok": true,
    "changedParts": ["word/document.xml"],
    "unsupported": []
  }
}
```

---

### 7.4. Đặc tả Lệnh `pptx.save`
- **Mã nguồn:** [OOXMLBridge.swift:287-423](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L287-L423).
- **Cấu trúc `delta` hợp lệ:** Chỉ cho phép khóa cấp 1 là `["slides"]` ([OOXMLBridge.swift:300](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L300)).
  - Các thao tác slide được hỗ trợ ([OOXMLBridge.swift:308-335, 381-403](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L308-L335)):
    - `shape.replaceText`: `{op: "shape.replaceText", slide: <int>, shape: <str>, find: <str>, replace: <str>}`.
    - `shape.rename`: `{op: "shape.rename", slide: <int>, shape: <str>, name: <str>}`.
    - `slide.setNotes`: `{op: "slide.setNotes", slide: <int>, text: <str>}`.
    - `slide.setTitle`: `{op: "slide.setTitle", slide: <int>, text: <str>}`.
    - `slide.add`: `{op: "slide.add", layoutName: <str>, index?: <int>}`.
    - `slide.delete`: `{op: "slide.delete", slide: <int>}`.

#### Ví dụ Chạy Thật Thành Công:
```json
// YÊU CẦU:
{
  "id": 50,
  "op": "pptx.save",
  "args": {
    "source_document_path": "C:\\Users\\3T Computer\\AppData\\Local\\Temp\\vno_pptx_delta_tmp\\src.pptx",
    "target_path": "C:\\Users\\3T Computer\\AppData\\Local\\Temp\\vno_pptx_delta_tmp\\staging.pptx",
    "delta": {
      "slides": [
        {"op": "shape.replaceText", "slide": 0, "shape": "Tiêu đề 1", "find": "2027", "replace": "2030"},
        {"op": "shape.rename", "slide": 0, "shape": "Tiêu đề 1", "name": "Tiêu đề lớn"},
        {"op": "slide.setNotes", "slide": 0, "text": "Ghi chú slide 1 qua delta"},
        {"op": "slide.setTitle", "slide": 1, "text": "Mục tiêu kinh doanh 2030"},
        {"op": "slide.delete", "slide": 2},
        {"op": "slide.add", "layoutName": "Title and Content", "index": 1}
      ]
    }
  }
}

// ĐẦU RA THẬT TỪ ENGINE:
{
  "id": 50,
  "ok": true,
  "result": {
    "changedParts": [
      "[Content_Types].xml",
      "docProps/app.xml",
      "ppt/_rels/presentation.xml.rels",
      "ppt/notesSlides/notesSlide1.xml",
      "ppt/presentation.xml",
      "ppt/slides/_rels/slide3.xml.rels",
      "ppt/slides/slide1.xml",
      "ppt/slides/slide2.xml",
      "ppt/slides/slide3.xml"
    ],
    "ok": true,
    "unsupported": []
  }
}
```

---

## 8. HAI QUY TẮC BẢO VỆ DỮ LIỆU BẤT BIẾN (DATA INTEGRITY GUARANTEES)

### 8.1. Quy tắc 1: "Ngoài phạm vi -> unsupported, không ghi tệp đích"
- **Nguyên lý:** Khi người dùng thực hiện một thao tác mà OOXMLKit chưa hỗ trợ (ví dụ sửa PivotTable, vẽ Chart mới, đặt hiệu ứng Transition trong slide, hoặc chèn ảnh phức tạp), hệ thống **tuyệt đối không được phép bỏ qua một cách âm thầm hay lưu dở dang**.
- **Hiện thực mã nguồn:**
  - `xlsxSaveDelta`: [OOXMLBridge.swift:518-520](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L518-L520).
  - `docxSaveDelta`: [OOXMLBridge.swift:215-217](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L215-L217).
  - `pptxSaveDelta`: [OOXMLBridge.swift:336-338](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L336-L338).
- **Hành vi cụ thể:**
  1. Engine kiểm tra toàn bộ cấu trúc `delta` trước khi chạm vào tệp đích.
  2. Bất kỳ thao tác/trường nào nằm ngoài danh sách cho phép sẽ được ghi lại vào danh sách `unsupported`.
  3. Nếu `unsupported` không rỗng: Hàm trả về ngay lập tức với `result: {"ok": false, "changedParts": [], "unsupported": [...]}`.
  4. **Tệp tại `target_path` hoàn toàn KHÔNG được tạo ra hoặc ghi đè** ([OOXMLBridgeTests.swift:127, 278, 337](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Tests/OOXMLBridgeTests/OOXMLBridgeTests.swift#L127)). Phía gọi (Python/JS) phát hiện `unsupported` sẽ tự động chuyển hướng sang luồng dự phòng LibreOffice an toàn.

#### Ví dụ Chạy Thật Minh Chứng:
1. **XLSX khi gặp thao tác PivotTable:**
```json
// YÊU CẦU:
{"id":45,"op":"xlsx.save","args":{"source_document_path":".../src.xlsx","target_path":".../unsupported_out.xlsx","delta":{"cells":[],"cleared_cells":[],"structural_ops":[{"op":"sheet.pivotTableCreate","args":{"sheet":"Dữ liệu"}}]}}}

// ĐẦU RA THẬT TỪ ENGINE:
{"result":{"unsupported":["structural_ops[0]: sheet.pivotTableCreate"],"changedParts":[],"ok":false},"ok":true,"id":45}
// (Kiểm tra đĩa thực tế: File unsupported_out.xlsx KHÔNG HỀ TỒN TẠI)
```

2. **DOCX khi gặp thao tác chèn hình vẽ:**
```json
// YÊU CẦU:
{"id":48,"op":"docx.save","args":{"source_document_path":".../src.docx","target_path":".../unsupported_doc.docx","delta":{"paragraphs":[{"op":"insertDrawing","index":0}]}}}

// ĐẦU RA THẬT TỪ ENGINE:
{"ok":true,"id":48,"result":{"ok":false,"changedParts":[],"unsupported":["paragraphs[0]: insertDrawing"]}}
// (Kiểm tra đĩa thực tế: File unsupported_doc.docx KHÔNG HỀ TỒN TẠI)
```

3. **PPTX khi gặp thao tác chèn Audio:**
```json
// YÊU CẦU:
{"id":51,"op":"pptx.save","args":{"source_document_path":".../src.pptx","target_path":".../unsupported_deck.pptx","delta":{"slides":[{"op":"slide.addAudio","slide":0}]}}}

// ĐẦU RA THẬT TỪ ENGINE:
{"id":51,"ok":true,"result":{"unsupported":["slides[0]: slide.addAudio"],"ok":false,"changedParts":[]}}
// (Kiểm tra đĩa thực tế: File unsupported_deck.pptx KHÔNG HỀ TỒN TẠI)
```

---

### 8.2. Quy tắc 2: "Mở lại kiểm tra bắt buộc trước khi báo OK (Mandatory Reopen Verification)"
- **Nguyên lý:** Sau khi dữ liệu XML được đóng gói vào tệp zip staging, không được tin tưởng mù quáng rằng tệp đã nguyên vẹn. Engine phải tự động mở lại chính tệp staging đó, giải nén và đối chiếu với dữ liệu kỳ vọng trong bộ nhớ.
- **Hiện thực mã nguồn:**
  - `xlsxSaveDelta`: [OOXMLBridge.swift:578-608](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L578-L608). Mở lại bằng `Workbook(data: savedData)`. Kiểm tra:
    - Danh sách tên sheet phải khớp tuyệt đối ([OOXMLBridge.swift:582-584](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L582-L584)).
    - Từng ô đã sửa: Công thức, giá trị và kiểu, `styleIndex` phải khớp chính xác ([OOXMLBridge.swift:588-602](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L588-L602)).
  - `docxSaveDelta`: [OOXMLBridge.swift:267-278](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L267-L278). Mở lại bằng `WordDocument(data: savedData)`. Kiểm tra:
    - Danh sách chữ của tất cả các đoạn văn `paragraphs.map(\.text)` ([OOXMLBridge.swift:270](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L270)).
    - Toàn bộ nội dung header/footer `allStories.map(\.text)` ([OOXMLBridge.swift:271](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L271)).
    - Số lượng bảng và nội dung từng ô bảng ([OOXMLBridge.swift:272, 275-277](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L272)).
  - `pptxSaveDelta`: [OOXMLBridge.swift:405-417](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L405-L417). Mở lại bằng `Presentation(data: savedData)`. Kiểm tra:
    - Tổng số slide ([OOXMLBridge.swift:408](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L408)).
    - Từng slide: Tiêu đề `title`, ghi chú `notesText`, danh sách tên các shape `allShapes.map(\.name)`, và toàn bộ nội dung chữ `text` ([OOXMLBridge.swift:413-415](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L413-L415)).
    - Số quan hệ notesSlide của mỗi slide không vượt quá một; vi phạm trả `reopen` và xóa tệp staging.
- **Cơ chế Rollback:** Nếu bất kỳ kiểm tra nào thất bại hoặc quá trình giải nén ném ngoại lệ:
  - Khối `catch` được kích hoạt ngay: `try? FileManager.default.removeItem(at: targetURL)` ([OOXMLBridge.swift:281, 420, 607](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L607)).
  - Tệp tạm bị xóa bỏ hoàn toàn khỏi đĩa.
  - Trả về lỗi `reopen`: `{"id": ..., "ok": false, "error": {"code": "reopen", "message": "..."}}`.

---

## 9. BẢNG MÃ LỖI VÀ THÔNG ĐIỆP CHUẨN (BRIDGE ERROR CODES)

Mọi lỗi trả về qua kênh giao thức đều tuân thủ `BridgeError` ([BridgeJSON.swift:5-12](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/BridgeJSON.swift#L5-L12)). Dưới đây là danh mục toàn bộ mã lỗi:

| Mã lỗi (`code`) | Vị trí phát sinh trong mã nguồn | Ý nghĩa & Tình huống kích hoạt | Thông báo tiếng Việt mẫu (`message`) |
|---|---|---|---|
| `request` | [OOXMLBridge.swift:38, 41](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L38) | Dữ liệu gửi vào không phải JSON hợp lệ/object hoặc thiếu thuộc tính `op`. | `"JSON không hợp lệ"`, `"yêu cầu không phải JSON object"`, `"thiếu 'op'"` |
| `op` | [OOXMLBridge.swift:107](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L107) | Tên thao tác trong `op` không tồn tại trong hệ thống. | `"thao tác '...' không hỗ trợ"` |
| `args` | [BridgeJSON.swift:20, 28](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/BridgeJSON.swift#L20), [OOXMLBridge.swift:160, 290, 429](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L429) | Thiếu hoặc sai kiểu dữ liệu của tham số bắt buộc. | `"thiếu/sai tham số chuỗi '...'"`, `"cần source_document_path và target_path"` |
| `open` | [OOXMLBridge.swift:116, 121, 133](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L116) | Lỗi giải mã base64, thiếu path/base64, hoặc tệp không phải định dạng OOXML hợp lệ. | `"cần 'base64' hoặc 'path'"`, `"không nhận diện được tệp (không phải DOCX/XLSX/PPTX hợp lệ)"` |
| `handle` | [OOXMLBridge.swift:652, 669](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L652) | Handle không tồn tại trong bộ nhớ (đã bị close hoặc chưa open). | `"handle '...' không tồn tại"` |
| `kind` | [OOXMLBridge.swift:674, 683, 693](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L674) | Gọi sai lệnh so với loại tài liệu (ví dụ gọi `sheet.read` trên handle docx). | `"tài liệu không phải bảng tính"`, `"tài liệu không phải văn bản"`, `"tài liệu không phải trình chiếu"` |
| `index` | [OOXMLBridge.swift:689, 765](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L689) | Chỉ số đoạn văn, hàng, cột hoặc slide vượt quá phạm vi dữ liệu hiện có. | `"đoạn 9999 ngoài phạm vi"`, `"slide ngoài phạm vi"` |
| `shape` | [OOXMLBridge.swift:701](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L701) | Slide không có khung chữ hoặc không tìm thấy shape theo tên. | `"slide không có khung chữ"`, `"slides[i].shape không tồn tại"` |
| `path` | [OOXMLBridge.swift:164, 294, 434](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L434) | Đường dẫn tệp đích staging trùng với đường dẫn tệp nguồn. | `"đường dẫn staging phải khác đường dẫn nguồn"` |
| `delta` | [OOXMLBridge.swift:166, 224, 296, 354, 370, 437, 536, 618](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L437) | Cấu trúc delta sai, chỉ số trong delta ngoài phạm vi, hoặc xóa hết slide. | `"delta phải là JSON object"`, `"paragraphs[i].index ngoài phạm vi"`, `"bản trình chiếu phải còn ít nhất một slide"` |
| `reopen` | [OOXMLBridge.swift:273, 277, 409, 415, 583, 590, 595, 600](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L583) | Tệp sau khi lưu mở lại không khớp với dữ liệu kỳ vọng (tự động xóa tệp). | `"danh sách sheet sau khi mở lại không khớp"`, `"công thức ... không khớp sau khi mở lại"`, `"nội dung DOCX sau khi mở lại không khớp"` |
| `unsupported` | `OOXMLBridge.handle` / `OOXMLBridge.perform` | Không thể tạo notes master cần thiết để ghi ghi chú trình chiếu; ứng dụng desktop có thể chuyển thao tác sang LibreOffice. | `"không thể tạo notes master cho ghi chú"` |
| `value` | [BridgeJSON.swift:49, 57, 62](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/BridgeJSON.swift#L49) | Giá trị ô hoặc kiểu giá trị trong `sheet.setValue` không hợp lệ. | `"giá trị ô không hợp lệ"`, `"kiểu giá trị '...' không hỗ trợ"` |
| `internal` | [OOXMLBridge.swift:47](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLBridge.swift#L47) | Lỗi hệ thống, ngoại lệ Cocoa hoặc lỗi logic thư viện cấp thấp. | Thông báo chi tiết từ ngoại lệ nội bộ của hệ thống. |

> **Ghi chú đối chiếu 2026-10-31 (nhánh `muse/ooxmlkit-directive-3110`, nền `1354d7ec`):** các tham chiếu dòng trong bảng trên là của snapshot gốc (checkout `E:/VNOffice-agy-PROTOCOL`) và có thể lệch ở các commit sau; mã lỗi và thông điệp không đổi. Lỗi từ tầng model (`WordError`, `SpreadsheetError`, `PresentationError`, `PackageError`, `ZipError`, …) không phải `BridgeError` nên đi qua catch-all của `handle`/`perform` và trả về mã **`internal`** kèm thông điệp tiếng Việt gốc của model — ngoại lệ duy nhất đã map riêng: `PresentationError.noNotesMaster` → `unsupported`. Các thông điệp kiểm chứng đầu vào sau đây là ổn định và có thể dùng làm test contract: `field bị cấm: <TÊN-FIELD>` và `field không được hỗ trợ: <TÊN-FIELD>` (từ `WordError.invalidField` qua `doc.insertField`), `cấp danh sách phải trong 0...8` (từ `WordError.invalidNumbering` qua `doc.setNumbering`), `section đầu tiên không liên kết tới section trước` (từ `WordError.invalidSection` qua `doc.setSectionLinked`).

#### Ví dụ Chạy Thật Minh Chứng Lỗi:
```json
// 1. Gọi sai kind (sheet.read trên docx):
// REQ: {"id":8,"op":"sheet.read","args":{"handle":"h2"}}
// RESP:
{"ok":false,"error":{"message":"tài liệu không phải bảng tính","code":"kind"},"id":8}

// 2. Chỉ số đoạn văn ngoài phạm vi:
// REQ: {"id":32,"op":"doc.setText","args":{"handle":"h2","index":9999,"text":"loi"}}
// RESP:
{"id":32,"error":{"message":"đoạn 9999 ngoài phạm vi","code":"index"},"ok":false}

// 3. Đường dẫn staging trùng tệp nguồn:
// REQ: {"id":46,"op":"xlsx.save","args":{"source_document_path":".../src.xlsx","target_path":".../src.xlsx","delta":{...}}}
// RESP:
{"error":{"code":"path","message":"đường dẫn staging phải khác đường dẫn nguồn"},"id":46,"ok":false}

// 4. Xóa hết slide trong bản trình chiếu:
// REQ: {"id":53,"op":"pptx.save","args":{"source_document_path":".../src.pptx","target_path":".../del_all.pptx","delta":{"slides":[{"op":"slide.delete","slide":0},{"op":"slide.delete","slide":1},{"op":"slide.delete","slide":2}]}}}
// RESP:
{"ok":false,"id":53,"error":{"message":"bản trình chiếu phải còn ít nhất một slide","code":"delta"}}
```

---

## 10. HƯỚNG DẪN TÍCH HỢP ĐA NỀN TẢNG (INTEGRATION GUIDE)

### 10.1. Tích hợp Python trên Desktop (`platform/ooxml/engine_client.py`)
Phía Python (`main.py`) quản lý tiến trình `ooxml-engine` thông qua lớp `EngineClient` ([platform/ooxml/engine_client.py:56-200](file:///E:/VNOffice-agy-PROTOCOL/platform/ooxml/engine_client.py#L56-L200)):
1. **Tìm đường dẫn thực thi tự động:** `find_engine_path()` tìm `ooxml-engine.exe` tại thư mục đóng gói `bin/` hoặc output của SPM `ports/ios/OOXMLKit/.build/...` ([platform/ooxml/engine_client.py:20-40](file:///E:/VNOffice-agy-PROTOCOL/platform/ooxml/engine_client.py#L20-L40)).
2. **Khởi động tiến trình lười (Lazy Start):** Chỉ khi phát sinh lệnh đầu tiên `request()`, tiến trình mới được `_popen()` kèm luồng đọc background daemon ([platform/ooxml/engine_client.py:81-110](file:///E:/VNOffice-agy-PROTOCOL/platform/ooxml/engine_client.py#L81-L110)).
3. **Bắt lỗi Unsupported để Fallback:**
   ```python
   try:
       res = engine_client.xlsx_save(source_path=src, target_path=staging, delta=delta)
       if res.get("ok"):
           _atomic_replace_file(staging, target_file)
   except OOXMLUnsupportedError as exc:
       logger.info("Thao tác ngoài phạm vi engine: %s. Chuyển sang LibreOffice.", exc.unsupported)
       _save_document_via_libreoffice_headless(...)
   ```

### 10.2. Tích hợp iOS/iPadOS (`ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLWebViewBridge.swift`)
Trên iOS, cầu nối được liên kết trực tiếp trong cùng một tiến trình (in-process) qua WebKit:
- **Kênh gọi:** Sử dụng `WKScriptMessageHandlerWithReply` (iOS 14+) ([docs/ios/SPEC-MOBILE-BRIDGE.md:9](file:///E:/VNOffice-agy-PROTOCOL/docs/ios/SPEC-MOBILE-BRIDGE.md#L9)).
- **Triển khai:** `OOXMLWebViewBridge` nhận `message.body` (JSON string/dictionary), gọi thẳng `bridge.handle(data)` và trả về Promise JS trong web view ([ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLWebViewBridge.swift:34-45](file:///E:/VNOffice-agy-PROTOCOL/ports/ios/OOXMLKit/Sources/OOXMLBridge/OOXMLWebViewBridge.swift#L34-L45)).
- **Quyền tệp:** Xử lý qua Security-Scoped Bookmarks, không để lộ đường dẫn tệp thật cho môi trường web sandbox ([docs/ios/SPEC-MOBILE-BRIDGE.md:33-35](file:///E:/VNOffice-agy-PROTOCOL/docs/ios/SPEC-MOBILE-BRIDGE.md#L33-L35)).

### 10.3. Tích hợp macOS (`ports/macos`)
- macOS có thể nhúng trực tiếp Swift Package `OOXMLKit` vào app native Cocoa mà không cần đóng gói thành tiến trình stdio riêng lẻ, hoặc có thể chạy song song `ooxml-engine` nhị phân Mach-O chuẩn POSIX stdio tương thích 100% với phiên bản Windows.

---

## 11. BẢNG TỔNG HỢP KIỂM CHỨNG LỆNH THỰC TẾ (VERIFICATION MATRIX)

Dưới đây là bảng đối chiếu kết quả kiểm thử thực thi thực tế 100% của toàn bộ 34 lệnh giao thức được thực hiện trên môi trường máy bàn với `ooxml-engine.exe` và bộ test fixture chuẩn (`rich-excel.xlsx`, `rich-word.docx`, `rich-deck.pptx`):

> **Bổ sung 2026-10-31:** danh mục lệnh đã đối chiếu lại với `OOXMLBridge.handle` trên nền `1354d7ec` + nhánh `muse/ooxmlkit-directive-3110`. Các lệnh mới mô tả ở §4.8, §5.3, §6.3 được kiểm chứng bằng **OOXMLBridgeTests** trong bộ `swift test` của OOXMLKit (Linux, Swift 6.0.3) — tức kiểm chứng ở tầng thư viện/bridge, **chưa** chạy qua `ooxml-engine.exe` trên máy bàn, nên không được đánh dấu "ĐÃ CHẠY" trong bảng này. Bảng 34 lệnh dưới đây giữ nguyên trạng thái kiểm chứng gốc.

> **Bổ sung 2026-11-02 (gói L4 — engine công thức, nhánh `muse/l4-formulas-0211`):** gói này KHÔNG thêm lệnh giao thức nào; nó mở rộng khả năng của engine công thức phía sau `sheet.setFormula`/`sheet.read`: hàm mới SUMPRODUCT, XLOOKUP (match_mode 0/−1/1/2, search_mode 1/−1; chế độ nhị phân 2/−2 tính tuyến tính, cùng kết quả trên dữ liệu đã sắp), LET (biến cục bộ, không phân biệt hoa thường); cú pháp mới: tham số bỏ trống (`SUM(1,,2)`), tham chiếu cả cột/hàng (`A:A`, `$A:$A`, `1:1`, có tiền tố sheet), hằng mảng `{1,2;3,4}` và công thức mảng CSE (đăng ký theo vùng qua `FormulaEngine.setArrayFormula`, giao ngầm theo vị trí ô; bridge tự nạp từ `Worksheet.arrayFormulas` khi mở workbook). TEXT nay tôn trọng thẻ locale trong định dạng: `[$-vi-VN]`/`[$-042A]` cho ngăn nghìn `.`, thập phân `,`, tên tháng/thứ tiếng Việt (tháng 1…, thứ hai…), SA/CH; `[$₫-vi-VN]` in kèm ký hiệu tiền tệ. Giới hạn còn lại: XLOOKUP yêu cầu return_array là vector 1 chiều cùng hướng (chưa spill cả hàng/cột kiểu dynamic array); vùng CSE trên 100.000 ô chỉ đăng ký ô chủ; định dạng số mũ khoa học trong TEXT chưa hỗ trợ (có từ trước). Kiểm chứng bằng bộ `swift test` của OOXMLKit (Linux, Swift 6.0.3, chạy cô lập): **253/253 PASS** — tức kiểm chứng tầng thư viện/engine, **chưa** qua `ooxml-engine.exe` trên máy bàn và chưa đối chiếu Excel thật.

> **Bổ sung 2026-11-02 (gói L5 — DOCX, nhánh `muse/l5-docx-0211`):** thêm 7 lệnh ở §5.3 (`doc.setSectionProperties`, `doc.insertFootnote`, `doc.insertEndnote`, `doc.watermark`, `doc.setWatermark`, `doc.removeWatermark`, `doc.setRunTextEffects`) và mở rộng payload `doc.sections` (thuộc tính trang). Ở tầng model: thuộc tính section đầy đủ (STT mapping 181/184/185), chèn footnote/endnote (phần còn thiếu của STT 189), watermark (STT 198), hiệu ứng chữ w14 (phần còn thiếu của STT 202/209) và markup thay đổi định dạng rPrChange/pPrChange kèm xử lý chấp nhận/từ chối (phần còn thiếu của STT 199). PHẦN FIELD (SEQ/TOC/TOF/MERGEFIELD/IF/REF — STT 170/173/174/192/193) CHƯA làm: allowlist của directive 31/10 §2.4 vẫn khóa ở 10 field, chờ quyết định của Windows/chủ repo. Kiểm chứng bằng bộ `swift test` của OOXMLKit (Linux, Swift 6.0.3, chạy cô lập, hai lượt tuần tự): **260/260 PASS, 0 cảnh báo** — kiểm chứng tầng thư viện, chưa qua `ooxml-engine.exe` và chưa đối chiếu Word thật (COM).

> **Bổ sung 2026-11-02 (gói L6 — PPTX, nhánh `muse/l6-pptx-0211`):** thêm §6.4 với 10 lệnh transition/hoạt ảnh (nền tảng từ các nhánh đợt thiếu 28/10 `muse/ooxmlkit-pptx-anim-2510` + `muse/ooxmlkit-timing-2510` + `muse/ooxmlkit-bridge-timing-2510` được cherry-pick nguyên vẹn lên nền hiện tại, cộng thêm bộ dựng hiệu ứng entrance tổng quát `slide.addEntranceEffect`/`slide.addAppearEntrance` và việc đọc/ghi thời lượng cho nút `animEffect`). Đối chiếu mapping: STT 90/91 (transition) và phần đọc/sửa timing của STT 80/83/85 đã có API; STT 84 (media timing) vẫn chưa có — thiếu fixture media để kiểm chứng. Kiểm chứng bằng bộ `swift test` của OOXMLKit (Linux, Swift 6.0.3, chạy cô lập, hai lượt tuần tự): **267/267 PASS, 0 cảnh báo** — kiểm chứng tầng thư viện, chưa qua `ooxml-engine.exe` và chưa đối chiếu PowerPoint thật (COM).

| Nhóm | Tên Lệnh (`op`) | Tham số kiểm thử | Trạng thái Chạy Thật | Kết quả / Bằng chứng thực thi |
|---|---|---|:---:|---|
| Khung STDIO | *(cú pháp lỗi)* | Chuỗi không phải JSON | **ĐÃ CHẠY** | Bắt lỗi `request` / `internal`, tiến trình an toàn |
| Khung STDIO | *(thiếu op)* | `{"id": 10, "args": {}}` | **ĐÃ CHẠY** | Trả về `code: "request"`, `message: "thiếu 'op'"` |
| Khung STDIO | `khong_ton_tai` | Op bất kỳ | **ĐÃ CHẠY** | Trả về `code: "op"`, `message: "thao tác ... không hỗ trợ"` |
| Quản lý File | `open` | `path: "rich-excel.xlsx"` | **ĐÃ CHẠY** | Trả về `handle: "h1"`, `kind: "xlsx"`, 3 sheets |
| Quản lý File | `open` | `path: "rich-word.docx"` | **ĐÃ CHẠY** | Trả về `handle: "h2"`, `kind: "docx"`, 21 đoạn, 1 bảng |
| Quản lý File | `open` | `path: "rich-deck.pptx"` | **ĐÃ CHẠY** | Trả về `handle: "h3"`, `kind: "pptx"`, 3 slide |
| Quản lý File | `info` | `handle: "h1"` | **ĐÃ CHẠY** | Trả về đầy đủ danh sách tên và trạng thái sheet |
| Quản lý File | `save` | `handle: "h1", path: "..."` | **ĐÃ CHẠY** | Ghi thành công ra đĩa, trả về `result: {}` |
| Quản lý File | `exportBytes` | `handle: "h1"` | **ĐÃ CHẠY** | Trả về chuỗi `base64` chuẩn gói OPC zip |
| Quản lý File | `close` | `handle: "h1"` | **ĐÃ CHẠY** | Handle bị hủy; gọi lại trả `code: "handle"` |
| Tương tác Sheet | `sheet.read` | `sheet: "Dữ liệu", range: "A1:C2"` | **ĐÃ CHẠY** | Trả về mảng 6 ô, đầy đủ `ref`, `value`, `style` |
| Tương tác Sheet | `sheet.setValue` | `ref: "C2", value: {"t":"n","v":999}` | **ĐÃ CHẠY** | Ô C2 được cập nhật thành công |
| Tương tác Sheet | `sheet.setFormula` | `ref: "G2", formula: "C2*2", cached: 1998` | **ĐÃ CHẠY** | Công thức và cached value ghi chuẩn vào XML |
| Tương tác Sheet | `sheet.format` | `ref: "F2", change: {bold, fillColor}` | **ĐÃ CHẠY** | Sinh style mới trong styles.xml |
| Tương tác Sheet | `sheet.clear` | `ref: "F3"` | **ĐÃ CHẠY** | Dữ liệu ô được làm sạch |
| Tương tác Sheet | `sheet.merge` | `range: "H1:I2"` | **ĐÃ CHẠY** | Vùng ô được gộp thành công |
| Tương tác Sheet | `sheet.unmerge` | `range: "H1:I2"` | **ĐÃ CHẠY** | Hủy gộp thành công |
| Tương tác Sheet | `sheet.insertRows` | `at: 10, count: 1` | **ĐÃ CHẠY** | Dòng 10 được chèn, các dòng dưới dịch chuyển |
| Tương tác Sheet | `sheet.deleteRows` | `at: 10, count: 1` | **ĐÃ CHẠY** | Dòng 10 bị xóa nguyên tử |
| Tương tác Sheet | `sheet.add` | `name: "SheetTam"` | **ĐÃ CHẠY** | Thêm worksheet mới vào workbook |
| Tương tác Sheet | `sheet.insertColumns` | `sheet: "SheetTam", at: 2, count: 1` | **ĐÃ CHẠY** | Chèn cột mới thành công |
| Tương tác Sheet | `sheet.deleteColumns` | `sheet: "SheetTam", at: 2, count: 1` | **ĐÃ CHẠY** | Xóa cột thành công |
| Tương tác Sheet | `sheet.rename` | `old: "SheetTam", new: "BC"` | **ĐÃ CHẠY** | Đổi tên sheet và cập nhật quan hệ rels |
| Tương tác Sheet | `sheet.delete` | `name: "BC"` | **ĐÃ CHẠY** | Xóa sheet và dọn dẹp entry XML |
| Tương tác Doc | `doc.read` | `from: 0, count: 2` | **ĐÃ CHẠY** | Trả về 2 đoạn văn và ma trận 1 bảng biểu |
| Tương tác Doc | `doc.setText` | `index: 0, text: "..."` | **ĐÃ CHẠY** | Cập nhật nội dung tiêu đề đoạn 0 |
| Tương tác Doc | `doc.insertParagraph`| `afterIndex: 0, style: "Heading2"` | **ĐÃ CHẠY** | Đoạn mới được chèn ngay sau tiêu đề |
| Tương tác Doc | `doc.appendParagraph`| `text: "..."` | **ĐÃ CHẠY** | Đoạn văn được nối vào cuối tài liệu |
| Tương tác Doc | `doc.replace` | `find: "...", replace: "..."` | **ĐÃ CHẠY** | Trả về `count: 6` lần thay thế thành công |
| Tương tác Slide | `slide.read` | `index: 0` | **ĐÃ CHẠY** | Trả về tiêu đề, phụ đề và ghi chú diễn giả |
| Tương tác Slide | `slide.setText` | `index: 0, shape: "Tiêu đề 1"` | **ĐÃ CHẠY** | Chữ trong shape được thay thế |
| Tương tác Slide | `slide.setNotes` | `index: 0, text: "..."` | **ĐÃ CHẠY** | Ghi chú notesSlide1.xml được cập nhật |
| Tương tác Slide | `slide.move` | `from: 0, to: 1` | **ĐÃ CHẠY** | Thứ tự slide được đảo an toàn |
| Tương tác Slide | `slide.delete` | `index: 2` | **ĐÃ CHẠY** | Slide 2 bị xóa và rels được căn chỉnh lại |
| Delta Save | `xlsx.save` | Batch cells, cleared, structural | **ĐÃ CHẠY** | Mở lại kiểm tra thành công, `changedParts` gồm 6 tệp XML |
| Delta Save (Gate) | `xlsx.save` | Kèm `sheet.pivotTableCreate` | **ĐÃ CHẠY** | Trả về `unsupported`, **tệp đích không được ghi** |
| Delta Save | `docx.save` | Batch paragraphs, cells, stories | **ĐÃ CHẠY** | Mở lại kiểm tra thành công, chỉ sửa `word/document.xml` |
| Delta Save (Gate) | `docx.save` | Kèm `insertDrawing` | **ĐÃ CHẠY** | Trả về `unsupported`, **tệp đích không được ghi** |
| Delta Save | `pptx.save` | Batch slides replace, add, del | **ĐÃ CHẠY** | Mở lại kiểm tra thành công, đổi slide & notes |
| Delta Save (Gate) | `pptx.save` | Kèm `slide.addAudio` | **ĐÃ CHẠY** | Trả về `unsupported`, **tệp đích không được ghi** |
> **Bổ sung 2026-11-02 (gói L7 — làm nốt mapping, nhánh `muse/l7-mapping-gaps-0211`):** đóng các hàng "một phần/chưa có" còn lại của bản đối chiếu §6/§7 sau L4/L5/L6. (1) STT 171 (DOCX): `Paragraph.insertField(instruction:result:beforeRunIndex:)` + tham số `before` cho `doc.insertField` — chèn field tại vị trí run, cùng allowlist/kiểm tra như appendField (commit field của gói L5 được cherry-pick nguyên văn vào nhánh này để tầng field đầy đủ). (2) STT 17 (XLSX): đọc/ghi tiêu chí AutoFilter theo cột — `Worksheet.autoFilterRange`, `autoFilterColumns`, `setAutoFilterCriterion(column:_:)` (values/custom/top10; cột chưa mô hình hoá đọc là `.unsupported`) + bridge `sheet.autoFilter`, `sheet.setAutoFilterCriterion`. (3) Các hàng PPTX 80/83/85 xác nhận ĐÃ CÓ ở gói L6 (giữ nguyên p:timing khi không sửa, `animationSteps` đọc spec, `setAnimationTiming` ghi thời lượng/trễ) — chi tiết §7 của PATCH-TO-OOXMLKIT-MAPPING; riêng STT 84 (media) vẫn chờ fixture Q76. Kiểm chứng bằng bộ `swift test` của OOXMLKit trên HEAD gói (Linux, Swift 6.0.3, chạy cô lập, hai lượt tuần tự): **269/269 PASS, 0 cảnh báo** — kiểm chứng tầng thư viện, chưa qua `ooxml-engine.exe` và chưa đối chiếu Office thật (COM).

> **Bổ sung 2026-11-02 (gói L8 — độ bền mobile, nhánh `muse/l8-hardening-0211`):** (1) **Giới hạn độ sâu XML 512 tầng** ở tầng phân tích (`XParser.maxElementDepth`): vượt → lỗi có mã `XMLError.tooDeep(limit:)`; tệp thật lồng < ~100 tầng nên không ảnh hưởng tài liệu hợp lệ, nhưng chặn cây lồng cực sâu làm tràn ngăn xếp ở các bước đệ quy phía sau (ghi XML, sao chép cây, duyệt cây). (2) **Độ trung thực của lỗi mở tệp**: `WordDocument`/`Presentation` nay truyền thẳng lỗi có mã của part chính (qua `PackageError.invalidPart` — part + lý do) khi part tồn tại mà XML hỏng/quá sâu, thay vì gộp thành `notAWordDocument`/`notAPresentation` — nhất quán với `Workbook` vốn đã làm vậy; hai lỗi notA… vẫn dùng khi thiếu part chính hoặc sai phần tử gốc. (3) Test độ bền mới (HardeningTests + WordHardeningTests): độ sâu đúng biên 512/513, DOCX lồng 2.000 tầng bị từ chối có mã, vòng quan hệ a↔b kết thúc đúng, đích quan hệ `..` bị kẹp ở gốc gói, fuzz XML 300 đột biến không crash — bổ sung cho tầng ZIP đã có từ L1 (giới hạn bom, tên không an toàn, fuzz lưu trữ). (4) **Đo tệp lớn** (ooxml-bench, bản release, VM x86 — mốc tham chiếu, không phải số đo iPhone): DOCX ~200 trang (12.000 đoạn) mở 0,11 s / đỉnh 30 MB, lưu 0,23 s / 32 MB; PPTX 100 slide có ảnh mở 0,08 s / 23 MB; XLSX 100.000 dòng × 6 cột (3,4 MB) mở lazy 2,4 s / 188 MB, mở eager 4,5 s / 358 MB, **lưu sau khi sửa 1 ô: tổng 11,7 s / đỉnh ~805 MB — điểm nghẽn bộ nhớ khi lưu bảng tính rất lớn, xem INBOX-WIN #38**. Khuyến nghị mobile: mở lazy mặc định; DOCX/PPTX ở quy mô trên hoàn toàn trong ngưỡng; XLSX ≥ 100k dòng cần lưu ở nền và được coi là mục tối ưu tiếp theo (serializer truyền phát). Kiểm chứng: bộ `swift test` đầy đủ trên HEAD gói (Linux, Swift 6.0.3, chạy cô lập, hai lượt tuần tự): **275/275 PASS, 0 cảnh báo**; chưa đối chiếu Office thật (COM).

> **Bổ sung 2026-11-03 (gói L9 — serializer truyền phát khi lưu, M2/issue #10, nhánh `muse/l9-streaming-save-0211`):** gói này KHÔNG thêm lệnh giao thức và KHÔNG đổi mặc định; nó thêm đường lưu opt-in ở tầng thư viện: (1) `ZipStreamingWriter` (OOXMLZip) ghi từng mục ZIP thẳng ra `FileHandle` theo lát 512 KiB — local header + dữ liệu nén viết ngay, central directory tích lũy theo SỐ mục; định dạng bám đúng `ZipArchive.serialize()` (cờ, ZIP64, thứ tự) nên ở cùng trạng thái gói, tệp ra của đường truyền phát **khớp từng byte** với đường thường (test `StreamingSaveTests` canh trên toàn bộ fixture docx/xlsx/pptx/real + test tầng ZIP riêng). (2) `OPCPackage.saveStreaming(to:verify:)`: dùng chung bước flush thay đổi với `save()`; hợp đồng an toàn giữ nguyên (tệp tạm → kiểm chứng → thay nguyên tử bằng hoán đổi tên trong cùng thư mục); khi kiểm chứng bật, baseline và bản ra đều qua `PackageValidator.validateLight`. (3) `PackageValidator.validateLight(domParseLimit: 4 MiB)`: cùng các kiểm tra cấu trúc như `validate` (kiểu nội dung, đích quan hệ, Override mồ côi, officeDocument) và mọi phần vẫn giải nén + kiểm CRC qua tầng ZIP; chỉ khác là phần XML vượt ngưỡng không parse DOM kiểm tra well-formed (tính well-formed của chúng do serializer xuất phát từ DOM hợp lệ + bộ test round-trip bảo đảm). (4) `Workbook.saveStreaming(to:)` là điểm vào cho XLSX. **Đo lại (ooxml-bench, release, VM x86, fixture XLSX 100.000 dòng × 6 cột của gói L8):** đường cũ (mở lazy + sửa 1 ô + `save(to:)`) đỉnh **793–805 MB**, pha sửa+lưu 8,7–19,8 s; đường truyền phát đỉnh **538 MB**, pha sửa+lưu **5,0–5,3 s** — tức pha lưu chỉ còn cộng ~25 MB trên sàn mô hình thay vì ~290 MB. **Giới hạn trung thực:** sàn mô hình DOM (mở workbook + truy cập sheet, CHƯA lưu) đã là **513 MB** trên fixture này (DOM sheet ≈ 330 MB cho 22 MB XML, DOM sharedStrings ≈ 160 MB cho 15,9 MB XML) — tiêu chí "< 300 MB tổng tiến trình" của issue #10 không thể đạt bằng riêng đường lưu; cần gói mô hình lười (cửa sổ dòng cho sheet + chỉ mục offset cho sharedStrings) đã đề xuất trong issue #10 chờ Windows chốt. Kiểm chứng: bộ `swift test` đầy đủ trên HEAD gói (Linux, Swift 6.0.3, chạy cô lập, hai lượt tuần tự): **284/284 PASS, 0 cảnh báo** (275 của L8 + 9 test mới); chưa đối chiếu Office thật (COM).
