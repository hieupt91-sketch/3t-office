# Độ mượt khi dùng bảng tính — đo được, và chỗ nghẽn thật (19/11/2026)

## Cách đo

`tests/live/cdp/claude-sheet-smoothness-probe.desktop.mjs` chạy trên **app desktop thật**
(WebView2, CDP; không SendKeys), mở tệp khách thật, rồi đo mỗi động tác hai số:

- **tSync** — thời gian hàm xử lý chạy đồng bộ, tức luồng giao diện bị chiếm: trang không
  vẽ, không nhận phím. Đây đúng là cái người dùng gọi là "đơ".
- **tVe** — tới lúc trang vẽ xong nhịp kế tiếp, tức lúc người dùng *thấy* kết quả.

Kèm `PerformanceObserver('longtask')` bắt mọi tác vụ > 50 ms, kể cả của việc nền.

Và `tests/live/cdp/claude-sheet-edit-cpuprofile.desktop.mjs` lấy CPU profile của chính
luồng giao diện (CDP Profiler, lấy mẫu 100 µs) trong lúc gõ, để không phải đoán nghi phạm.

Mỗi lần đo dùng `LOCALAPPDATA` RIÊNG, vì dùng chung thì bộ nhớ đệm WebView2 của lần trước
làm sai lệch phép so.

## Chỗ nghẽn tìm được: tính lại công thức quét cả sổ

CPU profile trên `lan01` chỉ rõ `_recalculateAllFormulas` (`sheet-grid.js`) cùng các hàm
của `formula-engine` chiếm ~60% phần việc JS mỗi lần gõ ô.

Đọc mã thì thấy: hàm này **đã có** đồ thị phụ thuộc (`_buildFormulaDependencyGraph`) và
**đã có** hàm xếp thứ tự ô cần tính lại (`_getDirtyFormulaOrder`). Nhưng danh sách đó chỉ
được dùng để HỎI "ô này có trong danh sách không" — vòng lặp vẫn chạy
`for (const [k, itm] of map.entries())` trên **mọi ô của mọi sheet**, và với từng ô lại
`JSON.stringify([sheetName, k])` chỉ để tra. Với `lan14` là **1,49 triệu lần
`JSON.stringify` cho mỗi ký tự người dùng gõ**.

Thí nghiệm xác nhận — cùng một động tác, hai tệp khách khác nhau 40 lần về số ô:

| Tệp | Số ô có dữ liệu | Gõ một ô rồi Enter |
|---|---|---|
| `lan01` | 37.598 | 36 ms |
| `lan14` | 1.490.828 | **593 ms** (lần đầu 2.414 ms) |

Thời gian nở theo **tổng số ô của cả sổ**, không theo số ô phụ thuộc. Đó là nghẽn thuật
toán, không phải máy yếu.

## Đã sửa

Đường tăng dần nay đi **thẳng** qua danh sách ô phụ thuộc, theo đúng thứ tự
`_getDirtyFormulaOrder()` đã xếp (thứ tự phụ thuộc — còn chuẩn hơn thứ tự chèn vào Map của
vòng lặp cũ). Đường tính lại toàn bộ giữ nguyên không đổi một dòng hành vi; phần việc cho
một ô được tách thành hàm dùng chung nên hai đường không thể lệch nhau.

Nhánh xử lý ô vòng tròn chỉ còn ở đường quét-hết — đúng, vì đường tăng dần theo điều kiện
cũ đã đòi `circularIds.size === 0`.

### Số đo sau khi sửa (cùng máy, cùng tệp, profile riêng)

| `lan14` (1.490.828 ô) | Trước | Sau |
|---|---|---|
| Gõ một ô (p50) | 593 ms | **170 ms** (nhanh 3,5 lần) |
| Lần gõ đầu tiên | 2.414 ms | 1.542 ms |
| Số tác vụ ≥ 200 ms trong phiên | 6 | **1** |

### Bài kiểm có chứng minh là bắt được lỗi

`tests/unit/sheet-recalc-incremental.test.js` đếm số lần cả sổ bị quét tuần tự (Map có đếm
`entries()`), nên khóa được **cả hai chiều**: có `incremental` thì không được quét, mà
tính lại toàn bộ thì vẫn phải quét. Chạy chính bài này trên mã CHƯA sửa:

> FAIL | Sửa một ô: KHÔNG quét cả sổ — đường tăng dần vẫn quét tuần tự cả sổ: `entries()` bị gọi 1 lần

Trên mã đã sửa: 4/4 PASS. `npm test`: **3952/3952 PASS, 0 FAIL**.

## Vòng 2 (20/11): tách bạch từng khâu thay vì đoán

Thay vì suy từ CPU profile, `tests/live/cdp/claude-sheet-edit-attribution.desktop.mjs`
**tắt tạm từng khâu ngay trong cùng một phiên, cùng một tài liệu**, rồi **trả lại nguyên
trạng và đo lần nữa** để kiểm chứng phép đo.

`lan14`: 1.490.828 ô, **547 quy tắc định dạng có điều kiện** trên sheet đang mở, **821 ô
đang hiện**.

| Khâu tắt dần | Trước vòng 2 | Sau vòng 2 |
|---|---|---|
| 1. Nguyên trạng | 113 ms | **56 ms** |
| 2. Tắt vẽ lại quy tắc | 17 ms | 18 ms |
| 3. Tắt thêm tính lại công thức | 3 ms | 3 ms |
| 4. Tắt thêm vẽ lại ô vừa sửa | 3 ms | 3 ms |
| 5. Trả lại nguyên trạng (kiểm chứng) | 119 ms | **51 ms** |

Hàng 2 cho biết: **96/113 ms = 85%** thời gian một lần gõ nằm ở `_refreshVisibleRuleVisuals()`
— 821 × 547 ≈ **449.000 phép kiểm vùng cho mỗi ký tự**, mỗi phép lại chuẩn hóa vùng và cấp
phát đối tượng mới. Hàng 3 cho biết việc tính lại công thức chỉ còn 14 ms (vòng 1 đã xử lý).

Ba thay đổi, đều không đổi hành vi:

1. `_rangeBoundsCached()` nhớ tạm khung số của vùng trong **đúng một lượt vẽ**. Tương đương
   tuyệt đối vì `conditionalRuleMatches()` mở đầu bằng `context.contains(rule.range, …)` cho
   **mọi** loại quy tắc (`conditional-formatting.js:163`). Bộ nhớ tạm bị xoá trong `finally`.
2. `_columnIndexInCols()` thay `this.cols.indexOf(label)` — vùng áp cho cả cột có
   `end.c = "XFD"` nên `indexOf` quét trọn 16.384 phần tử. Bảng tra O(1), giữ **đúng** ngữ
   nghĩa `indexOf` (kể cả trả `-1`). Khóa theo **cặp (danh tính mảng, độ dài)**: có một chỗ
   thêm cột bằng `this.cols.push(...)` — giữ nguyên mảng, chỉ đổi độ dài.
3. `_conditionalCellVisual()` thoát ngay khi sheet không có quy tắc nào.

### Một lần tôi kết luận sai, ghi lại để người sau không vấp

Bản sửa **đầu** của `_rangeContains` dùng `_columnNumber()` (số học) thay `indexOf`. Tôi đo
và báo rằng nó làm **cuộn chậm đi 152 → 213 ms**. Chạy lại mốc `vn-main` **không đổi gì** thì
ra **181 ms** (lần trước 152 ms) — biên độ dao động của phép đo cuộn là **±20%**, nên phần
lớn "hồi quy" đó là **nhiễu**.

Nhưng giả thuyết thì đúng: `_columnNumber()` phải `String().toUpperCase().split("")`, cấp
phát một mảng mỗi lời gọi — đắt hơn một `indexOf` chỉ đi vài bước cho cột đầu bảng (dữ liệu
thật của `lan14` nằm ở A…AW). Chỗ đắt thật là cột **cuối** của vùng. Bảng tra giải quyết cả
hai mặt.

**Quy tắc rút ra:** chỉ kết luận trên số đo **bắt cặp** trong cùng điều kiện, và không tuyên
bố những khoảng cách nhỏ hơn biên độ dao động. Bài chẩn đoán tách bạch tốt hơn hẳn vì nó có
hàng **kiểm chứng** ngay trong cùng phiên.

## Còn lại (đo rồi, chưa sửa)

1. **Còn 56 ms mỗi lần gõ trên `lan14`**, trong đó ~38 ms vẫn là bước vẽ lại quy tắc. Bước
   tiếp theo đúng hướng là **chỉ vẽ lại những ô thật sự đổi** thay vì mọi ô đang hiện —
   nhưng phải cẩn thận: các quy tắc phụ thuộc cả vùng (top 10, trùng lặp, thang màu, thanh
   dữ liệu, trên/dưới trung bình) thì sửa một ô CÓ THỂ đổi hình thức của ô khác, nên không
   được thu hẹp một cách mù quáng. Đó đúng là lý do mã hiện tại vẽ lại tất cả.
2. **Cuộn vẫn ~172–181 ms** trên `lan14`. Khoảng 3/4 thời gian đó KHÔNG phải JS: CPU profile
   chỉ thấy 37,7 ms mỗi lần cuộn, phần còn lại là layout/paint của trình duyệt. Muốn mượt
   bằng Excel thì phải giảm **số phần tử DOM phải dàn trang lại** — đổi cách vẽ lưới, việc
   lớn, chưa làm.
3. **`cols.indexOf(` còn 60 chỗ khác** trong `sheet-grid.js`. Tôi chỉ đổi đúng chỗ đã đo
   được là nằm trên đường nóng; 60 chỗ còn lại không có số nào bảo rằng chúng đắt.
2. **`_detectCircularFormulas(graph)` chạy lại mỗi lần tính lại**, dù đồ thị không đổi khi
   chỉ sửa giá trị (đồ thị đã được dựng lại đúng lúc công thức đổi — xem `sheet-grid.js`
   chỗ gán `_formulaDependencyGraph = null`). Nhớ kết quả ngay trên đối tượng đồ thị là
   sửa được, nhưng nó KHÔNG xuất hiện trong CPU profile nên tôi không sửa: chỉ sửa cái đã
   đo được.
3. **Ngưỡng 36 ms trên `lan01`** vẫn chưa bằng Excel (dưới 16 ms mới mượt hẳn).
