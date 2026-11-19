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

## Còn lại (đo rồi, chưa sửa)

1. **Vẫn còn 170 ms mỗi lần gõ trên `lan14`.** Việc tính công thức đã hết nghẽn, phần còn
   lại nằm ở bước vẽ/áp quy tắc định dạng. Bằng chứng: **cuộn gần như không đổi**
   (167 ms → 152 ms), nên còn một đường nữa cũng chạy theo tổng số ô trong khâu hiển thị.
   Đó là miếng tiếp theo, và `claude-sheet-edit-cpuprofile.desktop.mjs` chạy trên `lan14`
   sẽ chỉ ra ngay.
2. **`_detectCircularFormulas(graph)` chạy lại mỗi lần tính lại**, dù đồ thị không đổi khi
   chỉ sửa giá trị (đồ thị đã được dựng lại đúng lúc công thức đổi — xem `sheet-grid.js`
   chỗ gán `_formulaDependencyGraph = null`). Nhớ kết quả ngay trên đối tượng đồ thị là
   sửa được, nhưng nó KHÔNG xuất hiện trong CPU profile nên tôi không sửa: chỉ sửa cái đã
   đo được.
3. **Ngưỡng 36 ms trên `lan01`** vẫn chưa bằng Excel (dưới 16 ms mới mượt hẳn).
