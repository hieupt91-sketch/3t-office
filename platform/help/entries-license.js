/** Vietnamese instructions for the shared account and license dialog in all three apps. */

const apps = ["writer", "sheet", "slides"];
const names = { writer: "Doc", sheet: "Sheet", slides: "Slide" };

export const LICENSE_HELP_ENTRIES = apps.map((app) => ({
  id: `${app}.file.licenseAccount`,
  app,
  commandIds: ["common.file.backstage"],
  title: "Tài khoản và bản quyền: lấy key miễn phí qua email",
  summary: `3T Office MIỄN PHÍ và đầy đủ mọi tính năng. Key chỉ để ghi danh, lấy miễn phí qua email ngay trong ứng dụng. ${names[app]} không bao giờ khóa tính năng, không hết hạn và không tự tắt khi máy mất Internet; đăng ký key là tùy chọn, có thể để sau.`,
  ribbon: { tab: "Tệp", tabId: "file", group: "Tài khoản và bản quyền" },
  keywords: ["bản quyền", "mã kích hoạt", "key", "kích hoạt", "miễn phí", "email", "đăng ký", "ngoại tuyến", "gỡ kích hoạt", "tài khoản", "license"],
  steps: [
    "Mở tab Tệp (hoặc nhấn Alt+F) rồi chọn Tài khoản và bản quyền ở cuối cột bên trái. Hộp hiện tình trạng: Chưa đăng ký hoặc Đã kích hoạt. Dù ở trạng thái nào, mọi tính năng vẫn dùng được đầy đủ.",
    "Để lấy key miễn phí: gõ email của bạn vào ô Email nhận key rồi nhấn Nhận key miễn phí qua email (hoặc Enter). Hệ thống gửi key thẳng vào hộp thư của bạn — không hiển thị key trên màn hình này. Mỗi máy nhận một key.",
    "Mở email vừa nhận, sao chép mã key (dạng 3TO-XXXXX-XXXXX-XXXXX-XXXXX), rồi dán vào ô Mã kích hoạt. Ứng dụng tự chèn dấu gạch và tự kiểm tra lỗi gõ ngay trên máy, không cần mạng. Khi mã hợp lệ, nhấn Kích hoạt (hoặc Enter).",
    "Cần Internet đúng một lần khi kích hoạt. Sau đó 3T Office chạy hoàn toàn ngoại tuyến, vĩnh viễn, KHÔNG phải xác nhận lại định kỳ với key miễn phí. Nếu màn hình chào hiện lúc khởi động, bạn có thể làm ngay hoặc nhấn Để sau — ứng dụng vẫn mở bình thường.",
    "Máy không có Internet: mở mục Kích hoạt ngoại tuyến trong cùng hộp, nhấn Sao chép để lấy mã thiết bị và gửi cùng key cho bộ phận hỗ trợ 3T. Khi nhận lại mã kích hoạt ngoại tuyến, dán vào ô tương ứng và nhấn Áp dụng.",
    "Khi đã kích hoạt, có thể nhấn Gỡ kích hoạt khỏi máy này (có hỏi xác nhận) để chuyển key sang máy khác; thao tác này cần Internet. Dùng chung một key cho nhiều thiết bị dành cho doanh nghiệp có giấy chứng nhận (giai đoạn sau).",
    "Email và key chỉ dùng để ghi danh; ứng dụng chỉ lưu dấu vân tay máy và chữ ký bản quyền trên máy bạn. Nội dung tài liệu không bao giờ được gửi đi trong quá trình này."
  ]
}));
