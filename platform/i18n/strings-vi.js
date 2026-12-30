/**
 * 3T Office Platform — Vietnamese Strings Catalog (ESM)
 */

export const viStrings = {
  printDialog: {
    title: "In tài liệu", untitled: "Tài liệu chưa đặt tên", sheetScopeLegend: "Phạm vi sổ làm việc",
    sheetActive: "In trang tính hiện hoạt", sheetWorkbook: "In toàn bộ sổ làm việc", sheetSelection: "In vùng chọn",
    sheetSelectionHelp: "Hãy bôi đen vùng ô cần in trước khi mở hộp thoại.", pageRangeLegend: "Phạm vi trang",
    writerScopeLegend: "Phạm vi in", writerScopeAll: "Tất cả tài liệu", writerScopeCurrent: "Trang hiện tại",
    writerScopeSelection: "Vùng chọn (văn bản đang bôi đen)", writerScopeSelectionHelp: "Hãy bôi đen văn bản cần in trước khi mở hộp thoại.",
    slidesScopeLegend: "Phạm vi slide", slidesScopeAll: "In tất cả slide", slidesScopeCurrent: "Slide hiện tại",
    slidesScopeSelection: "Slide đã chọn", slidesScopeHidden: "Slide ẩn", slidesScopeSelectionHelp: "Chưa thể in riêng slide đã chọn hoặc slide ẩn trong hộp thoại này.",
    allPages: "Tất cả ({count} trang)", currentPage: "Trang hiện tại ({page})", customPages: "Trang từ–đến",
    rangePlaceholder: "Ví dụ: 1-3,5", rangeLabel: "Nhập trang cần in", rangeHelp: "Dùng dấu phẩy để chọn nhiều khoảng, ví dụ 1-3,5."
  },
  documentPassword: {
    setTitle: "Mã hóa bằng mật khẩu",
    openTitle: "Nhập mật khẩu để mở tệp",
    password: "Mật khẩu",
    confirm: "Nhập lại mật khẩu",
    warning: "Nếu quên mật khẩu, bạn sẽ không thể khôi phục tệp. Mật khẩu chỉ được giữ trong bộ nhớ của ứng dụng.",
    mismatch: "Hai mật khẩu chưa khớp. Hãy nhập lại.",
    invalid: "Mật khẩu không hợp lệ.",
    wrongPassword: "Mật khẩu không đúng. Hãy thử lại.",
    cancel: "Hủy",
    apply: "Áp dụng",
    open: "Mở tệp",
    action: "Mã hóa bằng mật khẩu",
    enabled: "Tệp sẽ được mã hóa khi bạn lưu. Để trống cả hai ô rồi áp dụng để gỡ mật khẩu.",
    removed: "Đã gỡ mật khẩu cho những lần lưu tiếp theo.",
    hint: "Tệp được mã hóa khi bạn lưu và phải nhập mật khẩu mới mở được. Quên mật khẩu thì không khôi phục được tệp.",
    unavailable: "Không đặt được mật khẩu cho tài liệu này. Hãy thử lưu tài liệu trước rồi đặt lại."
  },
  legacyFileFormat: {
    docWarning: "Tệp định dạng cũ (.doc): một số định dạng có thể thay đổi khi lưu. Nên Lưu thành .docx.",
    saveDocx: "Lưu thành .docx",
    xlsWarning: "Tệp định dạng cũ (.xls): một số định dạng hoặc công thức có thể thay đổi khi lưu. Nên Lưu thành .xlsx.",
    saveXlsx: "Lưu thành .xlsx"
  },
  writerTableProperties: {
    table: "Bảng", row: "Hàng", column: "Cột", cell: "Ô", columnWidth: "Chiều rộng cột đang chọn",
    setColumnWidth: "Đặt chiều rộng cột:", cm: "cm", verticalAlign: "Căn dọc nội dung ô",
    top: "Trên", center: "Giữa", bottom: "Dưới", marginScope: "Áp dụng lề cho:", wholeTable: "Toàn bộ bảng",
    selectedCells: "Ô đang chọn", marginTop: "Trên (cm):", marginBottom: "Dưới (cm):",
    marginLeft: "Trái (cm):", marginRight: "Phải (cm):"
  },
  app: {
    suiteName: "3T Office",
    writer: "Doc (Soạn thảo)",
    sheet: "Sheet (Bảng tính)",
    slides: "Slide (Trình chiếu)"
  },
  updater: {
    checkButton: "Kiểm tra bản cập nhật",
    updateAvailableTitle: "Đã có bản cập nhật",
    updateAvailableMessage: "Đã có bản cập nhật {version}. Bạn muốn cập nhật ngay?",
    updateNow: "Cập nhật ngay",
    postpone: "Tạm hoãn",
    upToDateTitle: "Đã kiểm tra bản cập nhật",
    upToDateMessage: "Bạn đang dùng phiên bản mới nhất ({version}).",
    sourceUnavailableTitle: "Chưa thể kiểm tra bản cập nhật",
    sourceNotConfigured: "Nguồn cập nhật chưa được cấu hình.",
    sourceUnavailable: "Không thể kết nối tới nguồn cập nhật đã cấu hình.",
    checkFailedMessage: "Không thể kiểm tra bản cập nhật: {error}",
    bridgeUnavailable: "Cầu nối cập nhật chưa sẵn sàng. Hãy thử lại sau.",
    checkTimeout: "Kiểm tra bản cập nhật mất quá nhiều thời gian. Ứng dụng vẫn hoạt động bình thường."
  },
  writerArrange: {
    wrapTitle: "Ngắt dòng văn bản", positionTitle: "Vị trí", choosePosition: "Chọn vị trí…",
    alignTitle: "Căn chỉnh", chooseAlign: "Chọn căn…", height: "Cao (px)", width: "Rộng (px)",
    forward: "Đưa lên", backward: "Đưa xuống", group: "Sắp xếp & Kích thước",
    wrap: { inline: "Cùng dòng với văn bản", square: "Vuông", tight: "Khít", behind: "Phía sau văn bản", front: "Phía trước văn bản", topBottom: "Trên và dưới" },
    position: { topLeft: "Trên trái", topCenter: "Trên giữa", topRight: "Trên phải", middleLeft: "Giữa trái", center: "Chính giữa", middleRight: "Giữa phải", bottomLeft: "Dưới trái", bottomCenter: "Dưới giữa", bottomRight: "Dưới phải" },
    align: { left: "Trái", center: "Giữa ngang", right: "Phải", top: "Trên", middle: "Giữa dọc", bottom: "Dưới" }
  },
  writerPicture: {
    adjustGroup: "Điều chỉnh",
    cropGroup: "Cắt ảnh",
    change: "Đổi ảnh…",
    reset: "Đặt lại ảnh",
    compress: "Nén ảnh",
    corrections: "Độ sáng / Tương phản…",
    crop: "Cắt ảnh…"
  },
  writerTrackChanges: {
    showMarkup: "Hiển thị đánh dấu",
    balloons: "Bong bóng",
    balloonsRevisions: "Hiện bản sửa trong bong bóng",
    balloonsInline: "Hiện tất cả bản sửa trong dòng",
    balloonsCommentsOnly: "Chỉ hiện chú thích và định dạng trong bong bóng"
  },
  writerStyles: {
    paneTitle: "Kiểu", paneHint: "Chọn một kiểu để áp dụng cho đoạn hiện tại.", empty: "Tài liệu chưa có kiểu đoạn văn.", create: "Tạo kiểu mới…", createTitle: "Tạo kiểu mới từ vùng chọn", createApply: "Tạo và áp dụng", duplicate: "Đã có kiểu cùng tên. Hãy chọn tên khác.",
    name: "Tên", basedOn: "Dựa trên", next: "Kiểu đoạn kế tiếp", font: "Phông", size: "Cỡ (pt)", bold: "Đậm", italic: "Nghiêng", color: "Màu chữ", alignment: "Căn lề", left: "Trái", center: "Giữa", right: "Phải", justify: "Đều hai bên", spaceAfter: "Sau đoạn (pt)", lineSpacing: "Giãn dòng", leftIndent: "Thụt lề trái (pt)", firstLineIndent: "Thụt dòng đầu (pt)", normal: "Thường", characterStyle: "Kiểu ký tự"
  },
  writerDocumentProperties: {
    backstage: "Thông tin",
    dialogTitle: "Thuộc tính tài liệu",
    title: "Tiêu đề",
    creator: "Tác giả",
    author: "Tác giả",
    subject: "Chủ đề",
    keywords: "Từ khóa",
    keywordsHint: "Phân tách nhiều từ khóa bằng dấu phẩy hoặc dấu chấm phẩy.",
    description: "Ghi chú",
    saved: "Đã cập nhật thuộc tính tài liệu. Nhấn Ctrl+S để lưu vào tệp.",
    size: "Kích thước",
    modified: "Ngày sửa đổi",
    created: "Ngày tạo",
    pages: "Số trang",
    words: "Số từ",
    protectDocument: "Bảo vệ tài liệu",
    protectDesc: "Kiểm soát loại thay đổi mà người khác có thể thực hiện đối với tài liệu này.",
    markAsFinal: "Đánh dấu là cuối cùng",
    unmarkFinal: "Gỡ đánh dấu cuối cùng",
    statusFinal: "ĐÃ ĐÁNH DẤU LÀ CUỐI CÙNG",
    statusEditable: "Cho phép chỉnh sửa",
    finalDescActive: "Tác giả đã đánh dấu tài liệu này là bản hoàn chỉnh để ngăn chặn việc chỉnh sửa vô ý. Tài liệu đang ở chế độ chỉ đọc mềm.",
    finalDescInactive: "Cho người đọc biết tài liệu đã hoàn tất và đặt chế độ chỉ đọc để ngăn chặn chỉnh sửa vô ý trước khi chia sẻ.",
    markAsFinalDesc: "Cho người đọc biết tài liệu đã hoàn thiện và ngăn chặn việc vô tình chỉnh sửa.",
    isFinalStatus: "Đã đánh dấu là cuối cùng",
    editAnyway: "Vẫn chỉnh sửa",
    finalBanner: "ĐÃ ĐÁNH DẤU LÀ CUỐI CÙNG — Tác giả đã đánh dấu tài liệu này là cuối cùng để ngăn chặn chỉnh sửa.",
    inspectTitle: "Kiểm tra tài liệu",
    inspectBtn: "Kiểm tra tài liệu…",
    propertiesTitle: "Thuộc tính",
    editPropertiesBtn: "Chỉnh sửa…",
    editProperties: "Chỉnh sửa thuộc tính chi tiết…"
  },
  slidesDocumentProperties: {
    backstage: "Thông tin", dialogTitle: "Thuộc tính bản trình bày", title: "Tiêu đề", subject: "Chủ đề", author: "Tác giả", creator: "Tác giả", manager: "Quản lý", company: "Công ty", keywords: "Thẻ", keywordsHint: "Các từ khóa cách nhau bằng dấu phẩy", comments: "Ghi chú", description: "Ghi chú"
  },
  slidesInspector: {
    title: "Kiểm tra bản trình bày", description: "Tìm thông tin cần xem lại trước khi chia sẻ. Chọn mục rồi xóa riêng từng loại.", items: "mục", remove: "Xóa mục", personalInfo: "Thông tin cá nhân", comments: "Nhận xét", speakerNotes: "Ghi chú người thuyết trình", hiddenSlides: "Trang chiếu ẩn", externalContent: "Nội dung có liên kết ngoài"
  },
  sheetDocumentProperties: {
    backstage: "Thông tin",
    dialogTitle: "Thuộc tính sổ làm việc",
    commandProperties: "Thuộc tính sổ làm việc",
    title: "Tiêu đề",
    creator: "Tác giả",
    author: "Tác giả",
    subject: "Chủ đề",
    manager: "Quản lý",
    company: "Công ty",
    keywords: "Thẻ",
    keywordsHint: "Các từ khóa cách nhau bằng dấu phẩy",
    description: "Ghi chú",
    comments: "Ghi chú",
    sheets: "Số trang tính",
    saved: "Đã cập nhật thuộc tính sổ làm việc. Nhấn Ctrl+S để lưu vào tệp.",
    size: "Kích thước",
    modified: "Ngày sửa đổi",
    created: "Ngày tạo",
    protectWorkbook: "Bảo vệ sổ làm việc",
    markAsFinal: "Đánh dấu là cuối cùng",
    unmarkFinal: "Gỡ đánh dấu cuối cùng",
    statusFinal: "ĐÃ ĐÁNH DẤU LÀ CUỐI CÙNG",
    statusEditable: "Cho phép chỉnh sửa",
    finalDescActive: "Tác giả đã đánh dấu sổ làm việc này là bản hoàn chỉnh để ngăn chặn việc chỉnh sửa vô ý. Bảng tính đang ở chế độ chỉ đọc mềm.",
    finalDescInactive: "Cho người đọc biết sổ làm việc đã hoàn tất và đặt chế độ chỉ đọc để ngăn chặn chỉnh sửa vô ý trước khi chia sẻ.",
    editAnyway: "Vẫn chỉnh sửa",
    finalBanner: "ĐÃ ĐÁNH DẤU LÀ CUỐI CÙNG — Tác giả đã đánh dấu sổ làm việc này là cuối cùng để ngăn chặn chỉnh sửa.",
    finalReadOnlyToast: "Sổ làm việc đã được đánh dấu là cuối cùng để ngăn chỉnh sửa vô ý.",
    finalReadOnlyTooltip: "Sổ làm việc đã được đánh dấu là cuối cùng (chỉ đọc).",
    finalTitle: "Đã đánh dấu là cuối cùng",
    propertiesTitle: "Thuộc tính",
    editPropertiesBtn: "Chỉnh sửa…"
  },
  writerReview: {
    protectCommand: "Hạn chế chỉnh sửa",
    unprotectCommand: "Bỏ hạn chế chỉnh sửa",
    protectTitle: "Hạn chế chỉnh sửa",
    unprotectTitle: "Bỏ hạn chế chỉnh sửa",
    restrictionMode: "Kiểu hạn chế",
    trackOnly: "Chỉ cho phép chỉnh sửa có theo dõi thay đổi",
    readOnly: "Chỉ đọc",
    password: "Mật khẩu",
    passwordConfirm: "Nhập lại mật khẩu",
    passwordRequired: "Hãy nhập mật khẩu bỏ bảo vệ.",
    passwordMismatch: "Hai mật khẩu không khớp.",
    passwordWrong: "Mật khẩu không đúng hoặc kiểu mật khẩu của tệp chưa được hỗ trợ.",
    unprotectHint: "Nhập mật khẩu đã đặt để cho phép chỉnh sửa bình thường.",
    noOpenPassword: "Mật khẩu này chỉ dùng để bỏ hạn chế chỉnh sửa; không mã hóa và không tạo mật khẩu mở tệp.",
    trackRequired: "Tài liệu đang buộc theo dõi mọi thay đổi. Hãy bỏ hạn chế chỉnh sửa trước khi tắt theo dõi.",
    readOnlyBlocked: "Tài liệu đang ở chế độ chỉ đọc. Hãy bỏ hạn chế chỉnh sửa để thay đổi nội dung.",
    trackedCommandBlocked: "Tài liệu chỉ cho phép thay đổi văn bản có đánh dấu. Hãy bỏ hạn chế để dùng lệnh định dạng hoặc chèn đối tượng.",
    protected: "Đã bật hạn chế chỉnh sửa. Nhấn Ctrl+S để lưu vào DOCX.",
    unprotected: "Đã bỏ hạn chế chỉnh sửa. Nhấn Ctrl+S để lưu thay đổi.",
    protectFailedTitle: "Không thể bật hạn chế chỉnh sửa",
    protectFailed: "Không tạo được bộ xác minh mật khẩu cục bộ.",
    cryptoUnavailable: "Máy này không cung cấp bộ băm mật khẩu cục bộ.",
    compareFailedTitle: "Không thể đọc tài liệu tham chiếu",
    compareFailed: "Hãy kiểm tra tệp và thử lại.",
    compareTooLarge: "Hai tài liệu có quá nhiều đoạn để so sánh an toàn trong phiên này.",
    noDifferencesTitle: "Không có khác biệt",
    noDifferences: "Hai tài liệu có cùng nội dung theo từng đoạn; không tạo tài liệu kết quả.",
    compareComplete: "Đã tạo tài liệu kết quả: {insertions} đoạn chèn, {deletions} đoạn xóa."
  },
  writerAutoCorrect: {
    optionsTitle: "Tự sửa lỗi gõ",
    enabled: "Bật Tự sửa lỗi gõ trong Doc",
    replaceText: "Thay văn bản khi gõ",
    capitalizeSentences: "Tự viết hoa chữ đầu câu",
    smartQuotes: "Đổi ngoặc kép và nháy đơn thành dạng thông minh",
    smartDashes: "Đổi hai gạch nối (--) thành gạch ngang (–)",
    fractions: "Đổi 1/2 thành ký tự phân số (½)",
    replace: "Thay",
    with: "Bằng",
    add: "Thêm dòng",
    remove: "Xóa dòng thay thế",
    reset: "Khôi phục mặc định",
    imeHint: "Tự sửa chỉ xử lý từ đã gõ xong; chuỗi đang được bộ gõ tiếng Việt đặt dấu không bị thay đổi.",
    incompleteRow: "Mỗi dòng thay thế phải có đủ nội dung ở cả ô Thay và Bằng.",
    replacementRequired: "Hãy giữ ít nhất một dòng thay thế hoặc bỏ chọn Thay văn bản khi gõ.",
    storageFailed: "Không lưu được tùy chọn Tự sửa lỗi gõ. Hãy kiểm tra quyền lưu dữ liệu ứng dụng."
  },
  quickAccess: {
    menuLabel: "Thanh công cụ truy nhanh",
    customize: "Tùy biến Thanh công cụ truy nhanh",
    addTo: "Thêm vào Thanh công cụ truy nhanh",
    removeFrom: "Xóa khỏi Thanh công cụ truy nhanh",
    reset: "Đặt lại mặc định"
  },
  common: {
    save: "Lưu tài liệu",
    undo: "Hoàn tác",
    redo: "Làm lại",
    print: "In tài liệu",
    exportPdf: "Xuất tệp PDF",
    ready: "Sẵn sàng",
    interfaceLocale: "Tiếng Việt (Việt Nam)",
    characterEncoding: "Bảng mã: Unicode dựng sẵn (NFC)",
    ok: "Đồng ý",
    cancel: "Hủy bỏ",
    close: "Đóng",
    fileMenu: "Tệp",
    switchLanguage: "Ngôn ngữ",
    toggleTheme: "Chế độ Tối / Sáng",
    customizeTheme: "Tùy biến giao diện (Theme)",
    appAppearance: "Giao diện ứng dụng",
    documentAppearance: "Giao diện tài liệu",
    themeSystem: "Theo hệ thống",
    themeApply: "Áp dụng",
    themeCancel: "Hủy",
    themeAccent: "Màu nhấn ứng dụng",
    themeAccentHint: "Chữ trên màu nhấn tự đổi để đạt tương phản tối thiểu 4,5:1.",
    themeHeaderArea: "Màu thanh tiêu đề",
    themeImageArea: "Ảnh nền thanh tiêu đề",
    themeImageTooLarge: "Ảnh sau khi tối ưu vẫn quá lớn để lưu (giới hạn 800.000 ký tự). Hãy chọn ảnh nhỏ hơn.",
    themeHelpSearch: "giao diện ứng dụng màu thanh tiêu đề",
    headerDefault: "Mặc định (theo chế độ)",
    headerSolid: "Một màu",
    headerImage: "Hình ảnh",
    customColor: "Màu khác",
    chooseImage: "Chọn hình…",
    noImageChosen: "Chưa chọn hình",
    headerPosition: "Vị trí cắt (trên ⇄ dưới)",
    headerDim: "Độ phủ tối (giúp chữ dễ đọc)",
    themeReset: "Đặt lại mặc định",
    imageSelected: "Đã chọn hình mới",
    imageSaved: "Đang dùng hình đã lưu",
    imageReadError: "Không dùng được hình này.",
    headerFileType: "Tệp không phải hình ảnh PNG, JPG, WEBP, GIF hoặc BMP.",
    headerFileTooLarge: "Hình ảnh gốc quá lớn (tối đa 25 MB). Hãy chọn ảnh nhỏ hơn.",
    themeDark: "Giao diện Tối",
    themeLight: "Giao diện Sáng",
    notice: "Thông báo",
    confirm: "Đồng ý",
    promptRequired: "Vui lòng nhập nội dung trước khi tiếp tục.",
    featurePendingNotice: "Tính năng này đang được hoàn thiện và sẽ có trong bản cập nhật tới."
  },
  help: {
    panelTitle: "Trợ giúp",
    searchPlaceholder: "Tìm tính năng, ví dụ: Đếm từ",
    topicList: "Danh sách chủ đề",
    noResults: "Không tìm thấy hướng dẫn phù hợp.",
    pickTopic: "Chọn một tính năng ở danh sách trên để xem hướng dẫn.",
    location: "Vị trí",
    stepsHeading: "Cách dùng"
  },
  saveConflict: {
    title: "Tệp đã bị thay đổi",
    message: "Tệp «{fileName}» đã được thay đổi bên ngoài 3T Office kể từ lần bạn mở hoặc lưu gần nhất, có thể do người khác trên mạng. Nếu ghi đè, các thay đổi đó sẽ mất. Bạn muốn làm gì?",
    saveCopy: "Lưu bản sao",
    overwrite: "Ghi đè",
    cancel: "Hủy"
  },
  autoRecover: {
    settingsTitle: "Tùy chọn · Tự động khôi phục",
    enabled: "Bật lưu khôi phục tự động",
    saveEvery: "Lưu mỗi",
    minuteRange: "phút (1–60)",
    showSaved: "Xem bản khôi phục",
    dialogTitle: "Khôi phục tài liệu chưa lưu",
    dialogDescription: "3T Office tìm thấy bản lưu tự động từ phiên làm việc trước chưa đóng bình thường.",
    recover: "Khôi phục",
    discard: "Bỏ",
    later: "Để sau",
    empty: "Không còn bản khôi phục nào."
  },
  performance: {
    optionsTitle: "Tùy chọn",
    logToggle: "Ghi nhật ký hiệu năng (không gửi đi)",
    localOnly: "Nhật ký chỉ lưu trên thiết bị này; mặc định đang tắt.",
    openFolder: "Mở thư mục nhật ký",
    enabledStatus: "Đang ghi nhật ký hiệu năng trên thiết bị này.",
    disabledStatus: "Đã tắt ghi nhật ký hiệu năng.",
    folderOpened: "Đã mở thư mục nhật ký.",
    desktopOnly: "Tùy chọn này khả dụng trong ứng dụng 3T Office Desktop."
  },
  aiAssistant: {
    title: "Trợ lý 3T AI", provider: "Nhà cung cấp AI", local: "Cục bộ (mặc định)",
    activeProvider: "Đang dùng thực tế", configureKey: "Cấu hình API key", apiKey: "API key",
    showKey: "Hiện key", hideKey: "Ẩn key", saveConsent: "Đồng ý & Lưu key", removeKey: "Xóa key",
    send: "Gửi", stop: "Dừng", analyzing: "Đang phân tích...", stopped: "Đã dừng yêu cầu.",
    keySaved: "Đã lưu key trên máy này.", keyRemoved: "Đã xóa key khỏi máy này.",
    disclosureOpenai: "Khi dùng chế độ này, dữ liệu tài liệu sẽ được gửi tới máy chủ OpenAI. Key chỉ lưu trên máy này và không được gửi tới nơi nào khác.",
    disclosureGemini: "Khi dùng chế độ này, dữ liệu tài liệu sẽ được gửi tới máy chủ Google. Key chỉ lưu trên máy này và không được gửi tới nơi nào khác.",
    disclosureClaude: "Khi dùng chế độ này, dữ liệu tài liệu sẽ được gửi tới máy chủ Anthropic. Key chỉ lưu trên máy này và không được gửi tới nơi nào khác.",
    translateTitle: "Dịch thuật",
    translateMessage: "Chọn ngôn ngữ đích để dịch đoạn văn bản được chọn (hoặc toàn bộ tài liệu nếu không chọn gì).",
    translateResult: "Kết quả dịch thuật",
    translateReplace: "Thay thế vùng chọn",
    translateInsertBelow: "Chèn bên dưới",
    draftTitle: "AI Viết nháp",
    draftMessage: "Mô tả nội dung bạn muốn AI soạn thảo (ví dụ: \"soạn thư mời họp giao ban tuần\", \"soạn hợp đồng thuê nhà cơ bản\").",
    draftPlaceholder: "Mô tả yêu cầu viết nháp...",
    draftWarning: "Bản nháp do AI tạo — vui lòng tự kiểm tra lại nội dung trước khi sử dụng, đặc biệt với hợp đồng/văn bản có giá trị pháp lý.",
    explainFormulaTitle: "Giải thích công thức",
    explainFormulaNoFormula: "Ô đang chọn không chứa công thức.",
    formulaFromDescTitle: "Tạo công thức từ mô tả",
    formulaFromDescMessage: "Mô tả công thức bạn muốn tạo bằng ngôn ngữ tự nhiên (ví dụ: \"tính tổng cột B khi cột A lớn hơn 100\").",
    formulaFromDescPlaceholder: "Mô tả công thức cần tạo...",
    formulaFromDescPreview: "Xem trước công thức",
    formulaFromDescApply: "Áp dụng vào ô đang chọn",
    formulaFromDescInvalid: "Công thức tạo ra không tương thích với Sheet. Vui lòng thử lại với mô tả khác.",
    formulaFromDescUnsupported: "Công thức chứa hàm Sheet chưa hỗ trợ:"
  },
  backstage: {
    home: "Trang chủ",
    new: "Mới (Ctrl+N)",
    open: "Mở (Ctrl+O)",
    save: "Lưu (Ctrl+S)",
    saveAs: "Lưu thành (F12)",
    print: "In (Ctrl+P)",
    printNow: "In ngay",
    exportPdf: "Xuất PDF",
    recent: "Tệp gần đây",
    close: "Đóng (Ctrl+W)",
    options: "Tùy chọn",
    account: "Tài khoản và bản quyền",
    about: "Giới thiệu 3T Office",
    templateTitle: "Mẫu văn bản tiêu chuẩn Việt Nam",
    templateSubtitle: "Khởi tạo tài liệu mới nhanh chóng theo mẫu quy chuẩn hành chính và doanh nghiệp",
    recentTitle: "Tài liệu mở gần đây",
    recentColName: "TÊN TÀI LIỆU",
    recentColFormat: "VỊ TRÍ / ĐỊNH DẠNG",
    clearRecent: "Xóa lịch sử",
    removeRecent: "Gỡ khỏi danh sách",
    removeRecentTooltip: "Gỡ tệp này khỏi danh sách gần đây",
    fileNotFoundTitle: "Không tìm thấy tệp",
    fileNotFoundMessage: "Tệp \"{name}\" không còn tồn tại tại vị trí cũ hoặc đã bị xóa. Bạn có muốn gỡ tệp này khỏi danh sách gần đây không?",
    emptyRecentTitle: "Chưa có tài liệu gần đây",
    emptyRecentDesc: "Các tài liệu bạn vừa khởi tạo hoặc chỉnh sửa sẽ tự động xuất hiện tại đây để truy cập nhanh.",
    exportConvert: "Xuất và chuyển đổi",
    exportConvertTitle: "Xuất và chuyển đổi định dạng tệp",
    exportConvertSubtitle: "Xuất tài liệu sang PDF hoặc chuyển đổi sang các định dạng tệp khác tương thích cao với Office.",
    officeCompatGroup: "Tùy chọn tương thích",
    officeCompat: "Tương thích Office",
    officeCompatDesc: "Tối ưu hóa bố cục, bảng mã và định dạng để mở trọn vẹn trong các bộ ứng dụng Office.",
    exportPdfSection: "Xuất bản tài liệu PDF",
    exportConvertSection: "Chuyển đổi sang định dạng khác",
    exportBtn: "Xuất tệp...",
    exporting: "Đang xuất...",
    exportingStatus: "Đang xuất tài liệu sang định dạng được chọn...",
    exportSuccess: "Xuất tệp thành công",
    exportSuccessMsg: "Tệp đã được xuất và lưu thành công tại:",
    openFolder: "Mở thư mục chứa tệp",
    openFolderTitle: "Mở thư mục chứa tệp",
    openFolderFallback: "Đường dẫn tệp:",
    openFolderNotSupported: "(Nền tảng desktop hiện tại chưa hỗ trợ tự động mở trình quản lý tệp trực tiếp.)",
    exportErrorTitle: "Không thể xuất tệp",
    exportErrorGeneric: "Đã xảy ra lỗi trong quá trình xuất tệp. Vui lòng kiểm tra quyền ghi và thử lại.",
    exportFormatUnsupported: "Định dạng xuất không được hỗ trợ:",
    exportFormatInvalid: "Định dạng xuất không hợp lệ.",
    exportNoContent: "Không thể lấy nội dung tài liệu để xuất.",
    exportSuccessStatus: "Đã xuất tệp thành công:",
    exportCancelled: "Đã hủy xuất tệp.",
    formatPdfTitle: "Tài liệu PDF (.pdf)",
    formatPdfDesc: "Giữ nguyên tuyệt đối bố cục, kiểu chữ tiếng Việt, hình ảnh và trang in trên mọi thiết bị; không thể chỉnh sửa trực tiếp nội dung.",
    formatXlsxTitle: "Bảng tính Office (.xlsx)",
    formatXlsxDesc: "Giữ nguyên tối đa dữ liệu, công thức tính toán, định dạng ô, bảng biểu và nhiều trang tính tương thích với Office.",
    formatXlsTitle: "Bảng tính Office 97-2003 (.xls)",
    formatXlsDesc: "Tương thích với các phiên bản Office cũ; giới hạn tối đa 65.536 hàng và 256 cột, có thể lược bớt một số định dạng mới.",
    formatOdsTitle: "Bảng tính OpenDocument (.ods)",
    formatOdsDesc: "Định dạng bảng tính mở tiêu chuẩn quốc tế; lưu giữ đầy đủ cấu trúc ô, dữ liệu số và công thức.",
    formatCsvTitle: "Văn bản phân tách dấu phẩy UTF-8 (.csv)",
    formatCsvDesc: "Chỉ lưu dữ liệu thô dạng văn bản của trang tính hiện tại theo bảng mã UTF-8; không giữ định dạng, màu sắc hay công thức.",
    formatDocxTitle: "Tài liệu Office (.docx)",
    formatDocxDesc: "Giữ nguyên tối đa bố cục trang, phông chữ, bảng biểu, hình vẽ và định dạng văn bản khi mở bằng Office.",
    formatDocTitle: "Văn bản Office 97-2003 (.doc)",
    formatDocDesc: "Tương thích với các phiên bản Office cũ; giữ cấu trúc văn bản cơ bản nhưng có thể chuyển đổi một số định dạng nâng cao.",
    formatOdtTitle: "Văn bản OpenDocument (.odt)",
    formatOdtDesc: "Định dạng văn bản mở tiêu chuẩn quốc tế; bảo toàn cấu trúc nội dung, kiểu dáng và bảng biểu.",
    formatRtfTitle: "Định dạng Rich Text (.rtf)",
    formatRtfDesc: "Giữ định dạng văn bản và bảng cơ bản; tương thích rộng rãi với hầu hết các trình xử lý văn bản.",
    formatTxtTitle: "Văn bản thuần (.txt)",
    formatTxtDesc: "Chỉ lưu nội dung chữ thuần túy mã hóa UTF-8; loại bỏ hoàn toàn mọi kiểu chữ, hình ảnh, bảng biểu và bố cục trang.",
    formatPptxTitle: "Bản trình chiếu Office (.pptx)",
    formatPptxDesc: "Giữ nguyên bố cục trang chiếu, hình khối, màu sắc, hiệu ứng hoạt họa và ghi chú khi mở bằng Office.",
    formatPptTitle: "Bản trình chiếu Office 97-2003 (.ppt)",
    formatPptDesc: "Tương thích với các phiên bản Office cũ; một số hình vẽ mới hoặc hiệu ứng có thể được chuyển đổi đơn giản hơn.",
    formatOdpTitle: "Bản trình chiếu OpenDocument (.odp)",
    formatOdpDesc: "Định dạng trình chiếu mở tiêu chuẩn quốc tế; lưu giữ các trang chiếu, hình khối và nội dung trình bày."
  },
  dialog: {
    notice: "Thông báo",
    confirm: "Xác nhận",
    input: "Nhập dữ liệu",
    findReplace: "Tìm kiếm và Thay thế"
  },
  findReplace: {
    dialogTitle: "Tìm kiếm và Thay thế",
    tabFind: "Tìm",
    tabReplace: "Thay thế",
    findWhat: "Tìm gì:",
    findPlaceholder: "Nhập từ hoặc cụm từ cần tìm...",
    replaceWith: "Thay bằng:",
    replacePlaceholder: "Nhập nội dung thay thế...",
    matchCase: "Khớp chữ hoa/thường",
    wholeWord: "Chỉ toàn bộ từ",
    matchCell: "Khớp toàn bộ nội dung ô",
    ignoreDiacritics: "Bỏ qua dấu",
    within: "Tìm trong:",
    scopeSheet: "Trang tính",
    scopeWorkbook: "Sổ làm việc",
    searchBy: "Tìm theo:",
    byRows: "Hàng",
    byColumns: "Cột",
    lookIn: "Tìm trong:",
    lookInValues: "Giá trị",
    lookInFormulas: "Công thức",
    btnFindPrev: "Tìm trước",
    btnFindNext: "Tìm tiếp",
    btnReplace: "Thay thế",
    btnReplaceAll: "Thay thế tất cả",
    btnClose: "Đóng",
    notFound: "Không tìm thấy nội dung cần tìm.",
    notFoundReplace: "Không tìm thấy nội dung để thay thế.",
    emptyInput: "Vui lòng nhập từ hoặc cụm từ cần tìm.",
    replacedCount: "Đã hoàn tất tìm kiếm và thực hiện {count} thay thế.",
    foundNext: "Đã tìm thấy kết quả kế tiếp.",
    foundPrev: "Đã tìm thấy kết quả liền trước.",
    replacedOne: "Đã thay thế 1 lần.",
    useWildcards: "Dùng ký tự đại diện (*, ?)",
    btnFormat: "Định dạng…",
    btnSpecial: "Đặc biệt ▼",
    clearFormat: "Xóa định dạng",
    fmtBold: "Đậm",
    fmtItalic: "Nghiêng",
    fmtFont: "Phông:",
    fmtColor: "Màu:",
    specParagraph: "Dấu ngắt đoạn (^p)",
    specTab: "Ký tự Tab (^t)",
    specAnyChar: "Bất kỳ ký tự nào (^?)",
    specWhitespace: "Khoảng trắng (^w)",
    specCaret: "Dấu mũ (^^)",
    specFindWhat: "Nội dung tìm được (^&)"
  },
  sheetRibbon: {
    whatIfAnalysis: "Phân tích What-If",
    tab: { home: "Trang đầu", formulas: "Công thức", data: "Dữ liệu", insert: "Chèn", pageLayout: "Bố trí trang", review: "Xem xét", view: "Chế độ xem", help: "Trợ giúp", ai: "Trợ lý 3T AI", tableDesign: "Thiết kế Bảng" },
    group: { themes: "Chủ đề", clipboard: "Bảng nhớ tạm", font: "Phông chữ", alignment: "Căn chỉnh", number: "Định dạng số", styles: "Kiểu ô", cells: "Ô", quickAnalysis: "Tính toán & Dữ liệu", editing: "Chỉnh sửa", functionLibrary: "Hàm tính toán", definedNames: "Tên đã xác định", formulaAuditing: "Kiểm tra công thức", calculation: "Tính toán", connections: "Kết nối", sortFilter: "Sắp xếp & Lọc", dataTools: "Công cụ dữ liệu", outline: "Dàn bài", pivotTable: "Bảng tổng hợp", tables: "Bảng", illustrations: "Minh họa", charts: "Biểu đồ", sparklines: "Biểu đồ thu nhỏ", links: "Liên kết", text: "Văn bản", printArea: "Vùng in", pageBreaks: "Ngắt trang", pageSetup: "Thiết lập trang", scaleToFit: "Vừa trang", sheetOptions: "Tùy chọn trang tính", proofing: "Kiểm lỗi", comments: "Ghi chú", protection: "Bảo vệ", workbookViews: "Chế độ xem bảng tính", show: "Hiển thị", zoom: "Thu phóng", window: "Cửa sổ", macro: "Macro", appearance: "Giao diện", help: "Trợ giúp", aiAnalysis: "Phân tích dữ liệu AI", properties: "Thuộc tính bảng", tableStyleOptions: "Tùy chọn kiểu bảng", tableStyles: "Kiểu Bảng", filters: "Bộ lọc", tools: "Công cụ", arrange: "Sắp xếp" },
    refreshAllSuccess: "Đã làm mới tất cả các liên kết và dữ liệu ngoài.",
    editing: { fill: "Điền", clear: "Xóa" },
    cells: { format: "Định dạng" },
    alignment: { orientation: "Hướng chữ" },
    page: { themes: "Chủ đề", themeColors: "Màu", themeFonts: "Phông chữ", margins: "Căn lề", orientation: "Hướng giấy", size: "Khổ giấy", fitWidth: "Chiều rộng", fitHeight: "Chiều cao", marginNormal: "Thường (Normal)", marginWide: "Rộng (Wide)", marginNarrow: "Hẹp (Narrow)", marginCustom: "Căn lề tùy chỉnh…", portrait: "Dọc", landscape: "Ngang", moreSizes: "Thêm khổ giấy…", fitAuto: "Tự động", fitPages1: "1 trang", fitPages2: "2 trang", fitPages3: "3 trang", fitPages4: "4 trang", fitPages5: "5 trang", fitMore: "Thêm trang…" },
    arrange: { bringForward: "Đưa lên trên", sendBackward: "Đưa xuống dưới", align: "Căn chỉnh", group: "Nhóm", rotate: "Xoay" },
    window: { freezePanes: "Cố định ô", split: "Chia" }
  },
  sheetThemes: {
    theme: {
      office: "Office",
      facet: "Góc cạnh (Facet)",
      integral: "Tích phân (Integral)",
      ion: "Ion",
      organic: "Hữu cơ (Organic)",
      retrospect: "Hồi tưởng (Retrospect)",
      slice: "Lát cắt (Slice)",
      wisp: "Thoang thoảng (Wisp)"
    },
    palette: {
      office: "Office",
      office2007: "Office 2007 - 2010",
      grayscale: "Thang xám (Grayscale)",
      facet: "Góc cạnh (Facet)",
      integral: "Tích phân (Integral)",
      ion: "Ion",
      organic: "Hữu cơ (Organic)",
      retrospect: "Hồi tưởng (Retrospect)",
      slice: "Lát cắt (Slice)",
      wisp: "Thoang thoảng (Wisp)",
      blue: "Xanh dương (Blue)",
      green: "Xanh lá (Green)",
      red: "Đỏ (Red)",
      violet: "Tím (Violet)",
      orange: "Cam (Orange)"
    },
    font: {
      office: "Office (Calibri Light / Calibri)",
      calibri: "Calibri",
      centuryGothic: "Century Gothic",
      garamond: "Garamond",
      bookman: "Bookman Old Style",
      arial: "Arial",
      timesNewRoman: "Times New Roman",
      georgia: "Georgia",
      trebuchet: "Trebuchet MS",
      corbel: "Corbel",
      candara: "Candara"
    }
  },
  sheetFormulaEntry: {
    status: { enter: "Nhập", edit: "Sửa", point: "Trỏ" },
    referenceHint: "Chọn hoặc kéo qua ô để chèn tham chiếu; F2 chuyển giữa Sửa và Trỏ.",
    formulaBarLabel: "Thanh công thức Sheet",
    legacyFunctionWarningOne: "Hàm {function} chỉ có từ phiên bản 2019/365; ứng dụng bảng tính phiên bản cũ có thể hiện #NAME?.",
    legacyFunctionWarning: "Các hàm {functions} chỉ có từ phiên bản 2019/365; ứng dụng bảng tính phiên bản cũ có thể hiện #NAME?.",
    formulaBarPlaceholder: "Nhập giá trị hoặc công thức (ví dụ: =SUM(F4:F7), =AVERAGE(E4:E7)...)",
    statusStatCount: "Đếm số", statusStatCountShort: "ĐẾM",
    statusStatCounta: "Đếm ô có dữ liệu", statusStatCountaShort: "ĐẾM Ô",
    statusStatMin: "Nhỏ nhất", statusStatMinShort: "NHỎ NHẤT",
    statusStatMax: "Lớn nhất", statusStatMaxShort: "LỚN NHẤT",
    statusStatAverage: "Trung bình", statusStatAverageShort: "TRUNG BÌNH",
    statusStatSum: "Tổng cộng", statusStatSumShort: "TỔNG CỘNG",
    statusReady: "SẴN SÀNG",
    statusCell: "Ô: {coord}",
    disableLegacyFunctionWarning: "Tắt cảnh báo trong phiên này"
  },
  sheetTableStyles: {
    catLight: "Sáng",
    catMedium: "Trung bình",
    catDark: "Tối",
    blue: "Bảng Xanh Lam (Blue)",
    green: "Bảng Xanh Lá (Green)",
    dark: "Bảng Xám Đậm (Dark Slate)",
    orange: "Bảng Cam Ấm (Warm Orange)",
    purple: "Bảng Tím Hiện Đại (Purple)",
    tablestylelight1: "Sáng 1 (Xám)",
    tablestylelight2: "Sáng 2 (Xanh lam)",
    tablestylelight3: "Sáng 3 (Xanh ngọc)",
    tablestylelight4: "Sáng 4 (Xanh ô-liu)",
    tablestylelight5: "Sáng 5 (Tím)",
    tablestylelight6: "Sáng 6 (Lam nhạt)",
    tablestylelight7: "Sáng 7 (Cam)",
    tablestylemedium1: "Trung bình 1 (Xám)",
    tablestylemedium2: "Trung bình 2 (Xanh lam)",
    tablestylemedium3: "Trung bình 3 (Cam)",
    tablestylemedium4: "Trung bình 4 (Xanh lá)",
    tablestylemedium5: "Trung bình 5 (Xanh ngọc)",
    tablestylemedium6: "Trung bình 6 (Lam đậm)",
    tablestylemedium7: "Trung bình 7 (Xanh mạ)",
    tablestyledark1: "Tối 1 (Đen)",
    tablestyledark2: "Tối 2 (Xanh lam)",
    tablestyledark3: "Tối 3 (Cam)",
    tablestyledark4: "Tối 4 (Xanh lá)",
    tablestyledark5: "Tối 5 (Xanh ngọc)",
    tablestyledark6: "Tối 6 (Tím)",
    tablestyledark7: "Tối 7 (Xám)"
  },
  sheetSlicer: { selectTable: "Hãy chọn một ô trong bảng trước khi chèn bộ lọc trực quan.", layer: "Bộ lọc trực quan", aria: "Bộ lọc", multi: "Chọn nhiều", clear: "Xóa bộ lọc", close: "Xóa bộ lọc trực quan" },
  slidesRibbon: {
    animationOptions: "Tùy chọn hiệu ứng",
    pasteSpecial: "Dán đặc biệt", action: "Tác vụ", hyperlinkShortcut: "Liên kết (Ctrl+K)",
    tab: { home: "Trang đầu", insert: "Chèn", design: "Thiết kế", transitions: "Chuyển tiếp", animations: "Hoạt hình", slideshow: "Trình chiếu", review: "Đánh giá", view: "Chế độ xem", help: "Trợ giúp", ai: "Trợ lý 3T AI", mediaPlayback: "Phát lại", chartDesign: "Thiết kế biểu đồ", tableLayout: "Bố cục bảng", tableDesign: "Thiết kế bảng", shapeFormat: "Định dạng hình", pictureFormat: "Định dạng ảnh" },
    group: { pictureSize: "Kích thước", pictureArrange: "Sắp xếp", designVariants: "Biến thể", animPreview: "Xem trước", animEffects: "Hoạt hình", animTiming: "Thời gian", transitionGallery: "Chuyển đến trang này", transitionTiming: "Thời gian", shapeStyles: "Kiểu hình", shapeArrange: "Sắp xếp", shapeSize: "Kích thước", mediaOptions: "Tùy chọn phát", chartType: "Kiểu biểu đồ", chartData: "Dữ liệu", tableCellSize: "Kích thước ô", tableAlignment: "Căn chỉnh", tableStyleOptions: "Tùy chọn kiểu bảng", tableStyles: "Kiểu bảng", tableRowsCols: "Hàng và cột", tableMerge: "Gộp", slides: "Trang chiếu", clipboard: "Bảng nhớ tạm", font: "Phông chữ", paragraph: "Đoạn văn", drawing: "Đối tượng vẽ", editing: "Chỉnh sửa", imagesObjects: "Hình ảnh & Đối tượng", images: "Hình ảnh", illustrations: "Minh họa", tables: "Bảng", text: "Văn bản", links: "Liên kết", symbols: "Ký hiệu", media: "Đa phương tiện", themes: "Chủ đề", master: "Mẫu chủ đạo", customize: "Tùy chỉnh", transitions: "Hiệu ứng chuyển trang", animations: "Hiệu ứng đối tượng", startSlideshow: "Khởi động chiếu", presenter: "Người thuyết trình", setup: "Thiết lập", comments: "Nhận xét", proofing: "Hiệu đính", presentationViews: "Dạng xem bản trình chiếu", show: "Hiển thị", zoom: "Thu phóng", window: "Cửa sổ", macro: "Macro", appearance: "Giao diện", help: "Trợ giúp", aiContent: "Tạo nội dung thuyết trình" },
    editing: { select: "Chọn" },
    drawing: { arrange: "Sắp xếp" },
    section: "Phần"
  },
  sheetArrayFormula: {
    editTitle: "Công thức mảng",
    editPartError: "Không thể thay đổi một phần của mảng. Hãy chọn toàn bộ vùng mảng rồi nhập lại bằng Ctrl+Shift+Enter."
  },
  sheetDialogs: {
    slicer: { title: "Chèn bộ lọc trực quan", hint: "Chọn một hoặc nhiều cột của bảng để tạo bộ lọc nổi.", columns: "Cột của bảng", chooseColumn: "Hãy chọn ít nhất một cột." },
    editLinks: {
      title: "Chỉnh sửa liên kết",
      colSource: "Nguồn",
      colType: "Loại",
      colUpdate: "Cập nhật",
      colStatus: "Trạng thái",
      updateValues: "Cập nhật giá trị",
      changeSource: "Đổi nguồn...",
      openSource: "Mở nguồn",
      breakLink: "Ngắt liên kết",
      checkStatus: "Kiểm tra trạng thái",
      startupPrompt: "Lời nhắc khởi động...",
      location: "Vị trí:",
      updateLabel: "Cập nhật:",
      modeAuto: "Tự động",
      modeManual: "Thủ công",
      empty: "Sổ làm việc này không chứa liên kết nào tới các sổ làm việc khác.",
      noSelection: "Không có liên kết",
      typeWorksheet: "Bảng tính",
      statusUnknown: "Chưa xác định",
      statusOk: "Khả dụng",
      statusOpen: "Nguồn đang mở",
      statusNotFound: "Lỗi: Không tìm thấy nguồn",
      updatedMsg: "Đã cập nhật giá trị cho liên kết: {source}",
      promptNewSource: "Nhập đường dẫn hoặc tên tệp nguồn mới:",
      openNotice: "Đang mở tệp nguồn: {source}",
      breakConfirm: "Ngắt liên kết sẽ chuyển đổi vĩnh viễn các công thức tham chiếu nguồn này thành giá trị hiện tại của chúng. Bạn có muốn tiếp tục ngắt liên kết không?",
      startupNotice: "Tùy chọn lời nhắc khi mở sổ làm việc: Mặc định ứng dụng không tự động cập nhật liên kết ngoài để đảm bảo an toàn bảo mật ngoại tuyến.",
      openingSource: "Đang mở tệp nguồn: {source}"
    },
    fillSeriesTitle: "Chuỗi", fillSeriesIn: "Chuỗi theo", fillSeriesRows: "Hàng", fillSeriesColumns: "Cột", fillSeriesType: "Loại", fillSeriesLinear: "Tuyến tính", fillSeriesGrowth: "Tăng trưởng", fillSeriesDate: "Ngày", fillSeriesDateUnit: "Đơn vị ngày", fillSeriesUnitDay: "Ngày", fillSeriesUnitWeekday: "Ngày làm việc", fillSeriesUnitMonth: "Tháng", fillSeriesUnitYear: "Năm", fillSeriesStep: "Bước nhảy", fillSeriesStop: "Giá trị dừng", fillSeriesBadStep: "Bước nhảy phải là một số.", fillSeriesBadStart: "Ô đầu của vùng chọn phải chứa số (hoặc ngày dạng dd/mm/yyyy khi chọn loại Ngày).", fillSeriesNothing: "Không có ô nào để điền. Hãy chọn vùng gồm ô bắt đầu và các ô cần điền, hoặc nhập Giá trị dừng khi chỉ chọn một ô.", fillSeriesFailed: "Không điền được chuỗi.", fillSeriesDone: "Đã điền {{count}} ô.",
    fillJustifyTitle: "Căn đều", fillJustifyOverflow: "Chữ sẽ tràn xuống dưới vùng chọn.", fillJustifyNoNumbers: "Không thể căn đều ô chứa số hoặc công thức.",
    calcOptions: {
      title: "Tùy chọn công thức và tính toán",
      calcGroup: "Tính toán sổ làm việc",
      modeAuto: "Tự động",
      modeAutoNoTable: "Tự động ngoại trừ bảng dữ liệu",
      modeManual: "Thủ công",
      recalcBeforeSave: "Tính toán lại sổ làm việc trước khi lưu",
      iterGroup: "Tính toán lặp",
      enableIteration: "Bật tính toán lặp (giải quyết tham chiếu vòng)",
      maxIterations: "Số lần lặp tối đa:",
      maxChange: "Độ lệch tối đa:",
      formulaGroup: "Làm việc với công thức",
      r1c1Style: "Kiểu tham chiếu R1C1 (hàng và cột đều hiển thị số)",
      workbookGroup: "Tùy chọn cho sổ làm việc này",
      precisionAsDisplayed: "Đặt độ chính xác như hiển thị",
      precisionDesc: "Làm tròn vĩnh viễn các giá trị số và kết quả công thức theo định dạng hiển thị của ô.",
      date1904: "Sử dụng hệ thống ngày 1904",
      date1904Desc: "Bắt đầu tính số sê-ri ngày từ ngày 01/01/1904 thay vì 01/01/1900.",
      precisionWarning: "Dữ liệu số sẽ bị mất độ chính xác vĩnh viễn theo định dạng ô hiển thị. Bạn có chắc chắn muốn tiếp tục?"
    },
    hideSheetMenu: "Ẩn trang tính", unhideSheetMenu: "Hiện trang tính...", unhideSheetTitle: "Hiện trang tính", unhideSheetChoose: "Chọn trang tính cần hiện:", unhideSheetAction: "Hiện", cannotHideLastSheet: "Không thể ẩn trang tính cuối cùng đang hiển thị.", noHiddenSheets: "Không có trang tính nào đang ẩn.",
    close: "Đóng", cancel: "Hủy", cancelLong: "Hủy bỏ", apply: "Áp dụng", range: "Phạm vi", rangeLabel: "Vùng:", value: "Giá trị", save: "Lưu",
    pasteSpecialTitle: "Dán đặc biệt", pasteSpecialGroup: "Dán", pasteSpecialSource: "Giữ định dạng nguồn", pasteSpecialKeepSource: "Giữ định dạng nguồn", pasteSpecialText: "Chỉ giữ văn bản", pasteSpecialAll: "Tất cả", pasteSpecialValues: "Chỉ giá trị", pasteSpecialFormulas: "Chỉ công thức", pasteSpecialFormats: "Chỉ định dạng", pasteSpecialComments: "Ghi chú", pasteSpecialAllExceptBorders: "Tất cả trừ đường viền", pasteSpecialValidation: "Quy tắc nhập liệu", pasteSpecialColumnWidths: "Độ rộng cột", pasteSpecialTranspose: "Chuyển vị (đổi hàng/cột)", pasteSpecialOperationGroup: "Thao tác", pasteSpecialOpNone: "Không", pasteSpecialOpAdd: "Cộng", pasteSpecialOpSubtract: "Trừ", pasteSpecialOpMultiply: "Nhân", pasteSpecialOpDivide: "Chia", pasteSpecialSkipBlanks: "Bỏ qua ô trống",
    mergeConfirmTitle: "Trộn ô", mergeConfirmMessage: "Vùng chọn có nhiều ô chứa dữ liệu. Chỉ dữ liệu ở ô trên cùng bên trái của mỗi vùng gộp được giữ lại.", mergeConfirmOk: "Tiếp tục gộp",
    functionTitle: "Chèn Hàm (Insert Function fx)", functionCategory: "Danh mục hàm:", allCategory: "Tất cả", allFunctions: "Tất cả các hàm", mathFunctions: "Toán học & Lượng giác", statsFunctions: "Thống kê (AVERAGE, COUNT...)", logicFunctions: "Logic (IF, AND, OR...)", textFunctions: "Văn bản (CONCAT, LEN...)", dateFunctions: "Ngày & Giờ (TODAY, NOW...)", financialFunctions: "Tài chính (PMT, FV, PV...)", lookupFunctions: "Tra cứu & Tham chiếu (VLOOKUP, INDEX...)", searchFunction: "Tìm kiếm hàm:", searchPlaceholder: "Gõ tên hàm hoặc mô tả để tìm kiếm...", insertFunction: "Chèn hàm vào ô",
    errorCheckingTitle: "Kiểm tra lỗi công thức (Error Checking)", noErrorsFound: "Kiểm tra hoàn tất. Không tìm thấy ô nào có giá trị lỗi trong trang tính.", errorsFoundPrompt: "Phát hiện <strong>{count}</strong> ô có lỗi công thức trong trang tính hiện tại:", errorColCell: "Ô", errorColCode: "Mã lỗi", errorColFormula: "Công thức", errorColReason: "Nguyên nhân", calcError: "Lỗi tính toán", divZero: "Chia cho số 0 hoặc ô trống", invalidRef: "Tham chiếu ô không hợp lệ", wrongType: "Sai kiểu dữ liệu (số vs chữ)", naError: "Giá trị không tồn tại", nameError: "Tên hàm/vùng không xác định", numError: "Giá trị số ngoài phạm vi",
    watchWindowTitle: "Cửa sổ theo dõi (Watch Window)", addWatch: "Thêm ô theo dõi", deleteWatch: "Xóa theo dõi", watchWindowColBook: "Sổ làm việc", watchWindowColSheet: "Trang tính", watchWindowColName: "Tên", watchWindowColCell: "Ô", watchWindowColValue: "Giá trị", watchWindowColFormula: "Công thức", watchWindowEmpty: "Chưa có ô theo dõi nào.", addWatchTitle: "Thêm ô theo dõi", addWatchPrompt: "Chọn ô bạn muốn theo dõi giá trị:", addWatchBtn: "Thêm", deleteWatchConfirm: "Hãy chọn một hàng trong bảng để xóa theo dõi.", watchWindowCountSuffix: "ô theo dõi", watchWindowKeyboardHint: "Phím tắt: Delete để xóa, Enter để chuyển đến ô, Esc để đóng", watchWindowInvalidCoord: "Địa chỉ ô không hợp lệ.", defineNameTitle: "Đặt tên vùng (Define Name)", nameLabel: "Tên:", refersTo: "Tham chiếu đến:", useInFormulaTitle: "Dùng tên trong công thức", namePlaceholder: "Ví dụ: BangLuong, DonGia", scopeLabel: "Phạm vi:", scopeWorkbook: "Workbook (Toàn bảng tính)", invalidName: "Tên không hợp lệ hoặc đã tồn tại.", useInFormulaPrompt: "Chọn một tên để chèn vào công thức:",
    nameManagerTitle: "Trình quản lý tên", nameNew: "Thêm mới", nameEdit: "Sửa", nameDelete: "Xóa", noNamedRanges: "Chưa có vùng được đặt tên.", invalidNameOrRef: "Tên hoặc vùng tham chiếu không hợp lệ/trùng lặp.",
    newComment: "Ghi chú mới {coord}", editComment: "Sửa ghi chú {coord}", commentContent: "Nội dung ghi chú", commentPlaceholder: "Nhập ghi chú cho {coord}", author: "Tác giả", defaultAuthor: "Người dùng 3T Office", saveChanges: "Lưu thay đổi", addComment: "Thêm ghi chú", deleteComment: "Xóa ghi chú", emptyComment: "Nội dung ghi chú không được để trống.",
    spellcheckTitle: "Chính tả", spellcheckNotInDictionary: "Không có trong từ điển:", spellcheckCell: "Ô", spellcheckContext: "Nội dung ô", spellcheckSuggestions: "Gợi ý:", spellcheckNoSuggestions: "(Không có gợi ý gần)", spellcheckIgnore: "Bỏ qua", spellcheckIgnoreAll: "Bỏ qua tất cả", spellcheckAdd: "Thêm vào từ điển", spellcheckReplace: "Thay thế", spellcheckReplaceAll: "Thay thế tất cả", spellcheckClose: "Đóng", spellcheckStatus: "Lỗi {current} / {total}", spellcheckComplete: "Đã kiểm tra xong toàn bộ trang tính. Không tìm thấy lỗi chính tả.", spellcheckCompleteRemaining: "Đã kiểm tra xong. Không còn lỗi chính tả.",
    conditionalFormatting: "Định dạng có điều kiện", cfCurrentRules: "Quản lý quy tắc (trên xuống dưới là thứ tự ưu tiên)", cfNoRules: "Chưa có quy tắc nào trong trang tính này.", cfRemoveRule: "Xóa", cfAddRule: "Thêm quy tắc", cfNewRule: "Quy tắc mới", cfSaveRule: "Lưu thay đổi", cfRuleEditor: "Thiết lập quy tắc", rule: "Quy tắc", cfHighlightCells: "Tô sáng ô", cfTopBottom: "Trên, dưới và trung bình", cfVisual: "Hiển thị trực quan", cfAdvanced: "Nâng cao", greaterThan: "Giá trị lớn hơn", lessThan: "Giá trị nhỏ hơn", between: "Giá trị nằm giữa", equalTo: "Giá trị bằng", blankCell: "Ô trống", textContains: "Văn bản chứa", dateOccurs: "Ngày xảy ra", duplicateValues: "Giá trị trùng lặp", topN: "N giá trị cao nhất", bottomN: "N giá trị thấp nhất", topPercent: "Phần trăm giá trị cao nhất", bottomPercent: "Phần trăm giá trị thấp nhất", aboveAverage: "Trên trung bình", belowAverage: "Dưới trung bình", dataBar: "Thanh dữ liệu", colorScale2: "Thang 2 màu", colorScale3: "Thang 3 màu", iconSet: "Bộ biểu tượng", formulaRule: "Dùng công thức xác định ô", textValue: "Văn bản cần tìm", datePeriod: "Khoảng ngày", rankCount: "Số lượng N", rankPercent: "Tỷ lệ (%)", formula: "Công thức", fillColor: "Màu nền", minimumColor: "Màu thấp nhất", midpointColor: "Màu trung điểm", maximumColor: "Màu cao nhất", iconStyle: "Kiểu biểu tượng", iconTrafficLights: "3 đèn tín hiệu", iconArrows3: "3 mũi tên", iconSymbols3: "3 ký hiệu", iconArrows4: "4 mũi tên", iconRating4: "4 mức đánh giá", iconArrows5: "5 mũi tên", iconRating5: "5 mức đánh giá", reverseIconOrder: "Đảo thứ tự biểu tượng", yesterday: "Hôm qua", today: "Hôm nay", tomorrow: "Ngày mai", last7Days: "7 ngày gần đây", lastWeek: "Tuần trước", thisWeek: "Tuần này", nextWeek: "Tuần sau", lastMonth: "Tháng trước", thisMonth: "Tháng này", nextMonth: "Tháng sau", moveRuleUp: "Tăng mức ưu tiên", moveRuleDown: "Giảm mức ưu tiên", invalidConditionalRule: "Vùng hoặc tham số của quy tắc chưa hợp lệ.", invalidNumber: "Vui lòng nhập một giá trị số hợp lệ.",
    dataValidation: "Kiểm tra dữ liệu", allow: "Cho phép", list: "Danh sách lựa chọn", numberRange: "Số trong khoảng", listValues: "Các giá trị (cách nhau bằng dấu phẩy) hoặc vùng ô nguồn", listPlaceholder: "Đạt, Chưa đạt hoặc =$A$1:$A$5", minimum: "Tối thiểu", maximum: "Tối đa", invalidValidation: "Thông tin kiểm tra dữ liệu chưa hợp lệ.", resolveErrorToContinue: "Sửa lỗi trước khi áp dụng.", inputRequired: "Trường này không được để trống.", inputInvalidFormat: "Nhập giá trị đúng định dạng.", inputOutOfRange: "Giá trị nằm ngoài phạm vi cho phép.", chooseOption: "-- Chọn --", selectCellValue: "Chọn giá trị cho ô {col}{row}",
    validationSettings: "Thiết đặt", wholeNumber: "Số nguyên", decimal: "Số thập phân", date: "Ngày", time: "Giờ", textLength: "Độ dài văn bản", customFormula: "Tùy chỉnh (công thức)", operator: "Toán tử", between: "giữa", notBetween: "không giữa", equal: "bằng", notEqual: "khác", greaterThan: "lớn hơn", lessThan: "nhỏ hơn", greaterThanOrEqual: "lớn hơn hoặc bằng", lessThanOrEqual: "nhỏ hơn hoặc bằng", formula: "Công thức", allowBlank: "Bỏ qua ô trống", inputMessage: "Thông báo nhập", showInputMessage: "Hiện thông báo khi chọn ô", title: "Tiêu đề", message: "Nội dung", errorAlert: "Cảnh báo lỗi", showErrorAlert: "Hiện cảnh báo khi nhập dữ liệu sai", style: "Kiểu", stop: "Dừng", warning: "Cảnh báo", information: "Thông tin", circleInvalid: "Khoanh vòng dữ liệu sai", clearValidation: "Xóa tất cả", invalidCircled: "Đã khoanh các ô không thỏa quy tắc kiểm tra dữ liệu.", noValidationToClear: "Vùng chọn không có quy tắc để xóa.",
    removeDuplicatesTitle: "Xóa trùng lặp", myHeaderRow: "Dữ liệu có hàng tiêu đề", columnsToCompare: "Cột dùng để xét trùng", selectAtLeastOneColumn: "Hãy chọn ít nhất một cột.", duplicatesRemovedResult: "Đã xóa {removed} hàng trùng lặp; còn {remaining} hàng dữ liệu.",
    customSortTitle: "Sắp xếp", customSortNeedsRange: "Sắp xếp tùy chỉnh cần vùng có ít nhất hai hàng. Hãy chọn một ô trong vùng dữ liệu hoặc chọn nhiều ô trước khi mở lệnh.", createNamesNeedsRange: "Tạo từ vùng chọn cần ít nhất hai hàng: hàng đầu làm tiêu đề, các hàng bên dưới là dữ liệu. Hãy chọn cả tiêu đề và dữ liệu rồi thử lại.", createNamesNoHeaders: "Không tìm thấy tiêu đề hợp lệ để tạo tên vùng. Hãy kiểm tra hàng tiêu đề trong vùng đã chọn.", addLevel: "Thêm cấp", removeLevel: "Xóa cấp", sortBy: "Sắp xếp theo", thenBy: "Sau đó theo", sortByColumn: "Cột sắp xếp", sortOrder: "Thứ tự", sortAtoZ: "A → Z", sortZtoA: "Z → A",
    printPreview: {
      title: "Xem trước khi in",
      printBtn: "In tài liệu",
      prevPage: "◀ Trang trước",
      nextPage: "Trang sau ▶",
      pagePrefix: "Trang ",
      closeTooltip: "Đóng xem trước (Esc)"
    },
    subtotalTitle: "Tổng phụ", subtotalHint: "Vùng đã chọn phải có tiêu đề và được sắp xếp theo cột nhóm.", atEachChangeIn: "Mỗi khi thay đổi ở", useFunction: "Hàm", addToSubtotal: "Cộng tổng vào", selectRangeAndCol: "Hãy chọn vùng và ít nhất một cột giá trị.", subtotalResult: "Đã chèn {groups} nhóm tổng phụ và hàng tổng cộng.",
    textToColumnsTitle: "Tách văn bản thành cột", ttcMode: "Kiểu tách", ttcDelimited: "Dấu phân cách", ttcFixedWidth: "Độ rộng cố định", ttcComma: "Dấu phẩy", ttcSemicolon: "Dấu chấm phẩy", ttcSpace: "Khoảng trắng", ttcCustom: "Tùy chọn", ttcCustomChar: "Ký tự tùy chọn", ttcWidths: "Độ rộng (cách nhau bằng dấu phẩy)", ttcPreview: "Xem trước: ", selectSingleCol: "Chỉ chọn dữ liệu trong một cột.",
    resultTitle: "Kết quả", flashFillSuccess: "Flash Fill đã điền {filled} ô ({pattern}).", flashFillFailure: "Không nhận diện được mẫu. Hãy nhập 1–2 ví dụ ở cột kết quả kế bên dữ liệu nguồn.",
    pivotChartTitle: "Biểu đồ Pivot", pivotChartNeedsPivot: "Hãy chọn một trang Pivot hoặc tạo Pivot Table trước.",
    dataTableTitle: "Bảng dữ liệu", dataTableRange: "Vùng đã chọn", dataTableHint: "Đặt công thức gốc ở ô góc trên-trái; giá trị thay thế ở hàng trên và/hoặc cột trái.", rowInputCell: "Ô đầu vào theo hàng", columnInputCell: "Ô đầu vào theo cột", dataTableNeedsInput: "Hãy chọn ô đầu vào theo hàng hoặc theo cột.", dataTableDistinctInputs: "Hai ô đầu vào phải khác nhau.", dataTableRangeSize: "Vùng Bảng dữ liệu phải có ít nhất 2 hàng và 2 cột.", dataTableFormulaCorner: "Ô góc trên bên trái phải chứa công thức gốc.", scenarioManagerTitle: "Trình quản lý kịch bản", scenarios: "Kịch bản", scenarioName: "Tên kịch bản", changingCells: "Các ô thay đổi", scenarioValues: "Các giá trị (cách nhau bằng dấu phẩy)", scenarioNameExists: "Tên kịch bản đã tồn tại.", showScenario: "Hiển thị", selectScenario: "Hãy chọn một kịch bản.", add: "Thêm", edit: "Sửa", delete: "Xóa", scenarioComment: "Ghi chú", scenarioCommentPlaceholder: "Nhập ghi chú cho kịch bản...", scenarioMerge: "Gộp...", scenarioMergeTitle: "Gộp kịch bản", selectSourceSheet: "Chọn trang tính nguồn chứa kịch bản cần gộp:", merge: "Gộp", mergedCountSuccess: "Đã gộp thành công {count} kịch bản.", noScenariosFoundOnSheet: "Trang tính này không có kịch bản nào.", noOtherSheetsForMerge: "Không có trang tính khác để gộp kịch bản.", scenarioSummary: "Tóm tắt...", scenarioSummaryTitle: "Tóm tắt kịch bản", scenarioSummaryDialogTitle: "Tóm tắt kịch bản", reportType: "Kiểu báo cáo", scenarioSummaryType: "Tóm tắt kịch bản (Scenario summary)", resultCells: "Các ô kết quả", createdDate: "Thời gian tạo", currentValues: "Giá trị hiện tại", changingCellsHeader: "Các ô thay đổi:", resultCellsHeader: "Các ô kết quả:", summaryNotes: "Ghi chú: Cột Giá trị hiện tại thể hiện giá trị của các ô thay đổi tại thời điểm báo cáo Tóm tắt kịch bản được tạo. Các ô thay đổi cho mỗi kịch bản được tô đậm.", noScenariosForSummary: "Không có kịch bản nào để tạo tóm tắt.", scenarioUpdated: "Đã cập nhật kịch bản thành công.", scenarioAdded: "Đã thêm kịch bản mới thành công.", scenarioDeleted: "Đã xóa kịch bản.", scenarioApplied: "Đã hiển thị kịch bản «{name}» lên trang tính.", mergedFrom: "Gộp từ", sheetNotFound: "Trang tính nguồn không tồn tại.",
    goalSeekTitle: "Dò tìm mục tiêu", goalSeekSetCell: "Ô đặt", goalSeekToValue: "Đến giá trị", goalSeekByChangingCell: "Bằng cách đổi ô", goalSeekFind: "Tìm kết quả", goalSeekResult: "Đã tìm thấy {cell} = {value} (sai số {residual}). Chọn Đồng ý để áp dụng.",
    sparklineColumn: "Biểu đồ mini dạng cột", sparklineLine: "Biểu đồ mini dạng đường", sparklineWinLoss: "Biểu đồ mini thắng-thua",
    hfPresetLabel: "Mẫu dùng sẵn", hfPresetCustom: "Tùy chỉnh", hfPresetPage: "Trang X", hfPresetSheet: "Tên trang tính", hfPresetDate: "Ngày", hfPresetNone: "Không có", hfPresetPageVal: "Trang &P", hfPresetSheetVal: "Tên trang tính: &A", hfPresetDateVal: "Ngày: &D", hfLeft: "Trái", hfCenter: "Giữa", hfRight: "Phải", headerFooterTitle: "Tiêu đề Đầu/Cuối trang", headerTitle: "Đầu trang", footerTitle: "Cuối trang", hfDynamicCodesHint: "Mã động: &P số trang, &N tổng số trang, &D ngày, &T giờ, &F tên tệp, &A tên trang tính.",
    pivotTitle: "Tạo Bảng tổng hợp", pivotSource: "Vùng dữ liệu nguồn (hàng đầu là tiêu đề)", loadFields: "Đọc tên cột", chooseFields: "Chọn cách bố trí trường:", pivotRows: "Hàng", pivotColumns: "Cột", pivotValues: "Giá trị", pivotFilters: "Bộ lọc", pivotFilterValues: "Chọn giá trị cần giữ:", aggregateFor: "Phép tổng hợp cho {field}", sourceRangeFormat: "Vùng nguồn phải có dạng A1:D20.", sourceRangeTooSmall: "Vùng nguồn cần ít nhất 2 hàng và 1 cột.", sourceNeedsHeaders: "Hàng đầu tiên của vùng nguồn phải có tiêu đề.", uniqueHeaders: "Tiêu đề cột trong vùng nguồn phải là duy nhất.", selectValue: "Hãy chọn ít nhất một trường Giá trị.", columnNotFound: "Không tìm thấy cột {field}.", sourceSheetNotFound: "Không tìm thấy sheet dữ liệu nguồn.", createPivotBtn: "Tạo Bảng tổng hợp",
    changeDataSourceTitle: "Đổi nguồn dữ liệu Bảng tổng hợp", changeDataSourceRange: "Bảng/Vùng dữ liệu nguồn:", pivotNotActive: "Trang tính hiện tại không phải Bảng tổng hợp.",
    pivotGroupTitle: "Nhóm dữ liệu Bảng tổng hợp", pivotGroupField: "Trường cần nhóm:", pivotGroupType: "Kiểu nhóm:", pivotGroupNumber: "Nhóm theo số", pivotGroupDate: "Nhóm theo ngày", pivotGroupStart: "Bắt đầu:", pivotGroupEnd: "Kết thúc:", pivotGroupBy: "Bước nhảy:", pivotGroupDays: "Ngày", pivotGroupMonths: "Tháng", pivotGroupQuarters: "Quý", pivotGroupYears: "Năm", pivotUngroupBtn: "Bỏ nhóm",
    pivotCalcFieldTitle: "Chèn trường tính toán", pivotCalcFieldName: "Tên trường:", pivotCalcFieldFormula: "Công thức:", pivotCalcFieldFields: "Các trường khả dụng:", pivotCalcExisting: "Trường tính toán hiện có:", pivotCalcFieldAdd: "Thêm / Sửa", pivotCalcFieldModify: "Sửa", pivotCalcFieldDelete: "Xóa",
    chartDefaultTitle: "Biểu đồ dữ liệu", chartUnsupported: "Kiểu biểu đồ không được hỗ trợ: {type}", chartItem: "Mục {number}", chartSeries: "Chuỗi {number}", chartNoNumericData: "Vùng đã chọn không có dữ liệu số", chartPiePositive: "Biểu đồ tròn cần giá trị dương", chartInsertFrom: "Chèn biểu đồ từ {range}", selectedRange: "vùng đã chọn", chartType: "Kiểu biểu đồ", chartColumn: "Cột", chartBarHorizontal: "Thanh ngang", chartColumnStacked: "Cột chồng", chartColumnStacked100: "Cột chồng 100%", chartLine: "Đường", chartPie: "Tròn", chartArea: "Miền", chartScatter: "Phân tán", chartCombo: "Kết hợp", chartRadar: "Radar", chartBubble: "Bong bóng", insertIntoSheet: "Chèn vào bảng tính", chartTitle: "Tiêu đề biểu đồ", chartTitlePlaceholder: "Ví dụ: Doanh thu theo tháng", chartAxisTitles: "Tiêu đề biểu đồ và trục", chartAxisTitlesEdit: "Sửa tiêu đề trục", chartHorizontalAxis: "Trục ngang (X)", chartVerticalAxis: "Trục dọc (Y)", chartAxisHorizontalPlaceholder: "Ví dụ: Tháng", chartAxisVerticalPlaceholder: "Ví dụ: Doanh thu", chartAxisApply: "Áp dụng", chartDataLabels: "Hiện hoặc ẩn nhãn dữ liệu", chartDataLabelsShort: "Nhãn", chartSwitchRowsColumns: "Chuyển hàng/cột", chartSwitchShort: "Hàng/cột", chartTrendline: "Thêm hoặc bỏ đường xu hướng tuyến tính", chartTrendlineShort: "Xu hướng", chartDelete: "Xóa biểu đồ", splitVerticalSeparator: "Vạch chia dọc cửa sổ", splitHorizontalSeparator: "Vạch chia ngang cửa sổ", insertedImageAlt: "Ảnh được chèn trong trang tính", deleteImage: "Xóa ảnh", imageFormatUnsupported: "Định dạng ảnh không được hỗ trợ",
    sheetTab: "Trang tính", printGridlines: "In đường lưới", printHeadings: "In tiêu đề hàng và cột", printComments: "In ghi chú:", commentsNone: "(Không)", commentsAtEnd: "Ở cuối trang tính", commentsAsDisplayed: "Như hiển thị trên trang tính", cellErrors: "Lỗi ô hiển thị:", errorsDisplayed: "Như hiển thị", errorsBlank: "<trống>", errorsDash: "--", errorsNa: "#N/A", pageOrder: "Thứ tự trang:", orderDownThenOver: "Xuống rồi sang", orderOverThenDown: "Sang rồi xuống",
    pageSetup: {
      title: "Thiết lập trang", tabPage: "Trang", tabMargins: "Lề", tabHeaderFooter: "Đầu-Chân trang", tabSheet: "Trang tính",
      orientation: "Hướng giấy", portrait: "Dọc", landscape: "Ngang", scaling: "Co giãn", adjustTo: "Điều chỉnh theo", fitTo: "Vừa", pagesWideBy: "trang rộng ×", pagesTall: "trang cao", autoDimensionHint: "Nhập 0 cho chiều muốn để tự động.",
      paperSize: "Khổ giấy", printQuality: "Chất lượng in", firstPageNumber: "Số trang đầu", automatic: "Tự động",
      marginTop: "Trên (cm)", marginBottom: "Dưới (cm)", marginLeft: "Trái (cm)", marginRight: "Phải (cm)", marginHeader: "Đầu trang (cm)", marginFooter: "Chân trang (cm)", centerOnPage: "Căn giữa trên trang", horizontally: "Theo chiều ngang", vertically: "Theo chiều dọc",
      header: "Đầu trang", footer: "Chân trang", customHeader: "Tùy chỉnh đầu trang...", customFooter: "Tùy chỉnh chân trang...", left: "Trái", center: "Giữa", right: "Phải", dynamicCodesHint: "Mã động: &P số trang, &N tổng số trang, &D ngày, &T giờ, &F tên tệp, &A tên trang tính.",
      presetCustom: "Tùy chỉnh", presetNone: "Không có", presetPage: "Trang X", presetPages: "Trang X / Y", presetSheet: "Tên trang tính", presetFile: "Tên tệp", presetDate: "Ngày", presetPageValue: "Trang &P", presetPagesValue: "Trang &P / &N", presetSheetValue: "Trang tính &A", presetFileValue: "Tệp &F", presetDateValue: "Ngày &D",
      differentOddEven: "Trang chẵn và lẻ khác nhau", differentFirst: "Trang đầu khác", scaleWithDocument: "Co giãn cùng tài liệu", alignWithMargins: "Căn theo lề trang",
      printAreaAndTitles: "Vùng in và tiêu đề in", printArea: "Vùng in", rowsToRepeat: "Hàng lặp lại ở trên", colsToRepeat: "Cột lặp lại bên trái", pickPrintArea: "Chọn vùng in trên lưới", pickRows: "Chọn hàng lặp lại trên lưới", pickCols: "Chọn cột lặp lại trên lưới", print: "In", blackAndWhite: "Đen trắng", draftQuality: "Chất lượng nháp",
      selectPrintArea: "Chọn VÙNG IN", selectRows: "Chọn HÀNG lặp lại trên mỗi trang", selectCols: "Chọn CỘT lặp lại ở bên trái", selectAreaHint: "Bôi vùng ô cần in, rồi chọn Quay lại hộp thoại.", selectTitlesHint: "Nhấp đầu hàng/cột; giữ Shift để mở rộng.", backToDialog: "Quay lại hộp thoại",
      invalidValue: "Có giá trị thiết lập trang không hợp lệ.", invalidMargins: "Lề phải là số từ 0 đến 25 cm.", invalidOrientation: "Hướng giấy không hợp lệ.", invalidPaperSize: "Khổ giấy không được hỗ trợ.", invalidRows: "Hàng lặp lại phải có dạng 1 hoặc 1:2.", invalidCols: "Cột lặp lại phải có dạng A hoặc A:B.", invalidScale: "Chọn một chế độ co giãn hợp lệ.", invalidScalePercent: "Tỷ lệ phải là số nguyên từ 10 đến 400%.", invalidFitPages: "Số trang rộng/cao phải là số nguyên từ 0 đến 1000.", invalidPrintQuality: "Chất lượng in phải từ 72 đến 2400 dpi.", invalidFirstPage: "Số trang đầu phải là Tự động hoặc số nguyên từ 1 đến 32767.", invalidPrintArea: "Vùng in phải có dạng A1 hoặc A1:H40."
    },
    cellStylesTitle: "Thư viện kiểu ô (Cell Styles)", cellStylesHint: "Chọn một kiểu để áp dụng ngay lập tức cho các ô đang chọn:",
    formatAsTableTitle: "Định dạng thành Bảng", formatAsTableHint: "Tạo bảng có tên, tiêu đề, nút lọc và hàng màu xen kẽ; các hàng nhập kề sẽ tự mở rộng.",
    formatTableRange: "Vùng dữ liệu", formatTableHeaders: "Bảng có tiêu đề", formatTableNameLabel: "Tên bảng", formatTableCreate: "Tạo bảng", formatTableRenameLabel: "Tên mới", formatTableRename: "Đổi tên bảng", formatTableConvert: "Chuyển thành vùng", formatTableInvalid: "Vùng hoặc tên bảng không hợp lệ, hoặc vùng đang chồng lấp với bảng khác.",
    resizeTableTitle: "Đổi kích cỡ bảng", resizeTableHint: "Chọn vùng dữ liệu mới cho bảng của bạn (phải chứa cùng hàng tiêu đề):", resizeTableInvalid: "Vùng dữ liệu mới không hợp lệ hoặc không khớp với tiêu đề bảng hiện tại.",
    rowHeightTitle: "Chiều cao hàng", rowHeightMessage: "Chiều cao hàng (pixel):",
    colWidthTitle: "Độ rộng cột", colWidthMessage: "Độ rộng cột (pixel):",
    invalidRowColSize: "Vui lòng nhập một số hợp lệ trong khoảng cho phép.",
    renameSheetTitle: "Đổi tên trang tính", renameSheetMenu: "Đổi tên trang tính...", renameSheetMessage: "Tên trang tính:",
    renameSheetHint: "Tối đa 31 ký tự. Không trùng tên trang khác và không chứa / \\ ? * [ ] :",
    sheetNameEmpty: "Tên trang tính không được để trống.",
    sheetNameTooLong: "Tên trang tính tối đa {max} ký tự.",
    sheetNameInvalidChars: "Tên không được chứa các ký tự / \\ ? * [ ] : hoặc dấu nháy đơn.",
    sheetNameDuplicate: "Đã có trang tính cùng tên trong workbook này.",
    moveCopyTitle: "Di chuyển hoặc Sao chép", moveCopyMenu: "Di chuyển hoặc Sao chép trang tính...",
    moveCopyIntro: "Chọn vị trí chèn cho trang tính «{name}».",
    moveCopyBefore: "Chèn trước trang tính:",
    moveCopyToEnd: "(chuyển đến cuối)",
    moveCopyCreateCopy: "Tạo một bản sao",
    protectSheet: "Bảo vệ trang tính...", unprotectSheet: "Bỏ bảo vệ trang tính...",
    protectSheetTitle: "Bảo vệ trang tính",
    protectSheetCheckbox: "Bảo vệ trang tính và nội dung các ô bị khóa",
    protectSheetHint: "Khi bật: không sửa nội dung ô, không đổi định dạng, không chèn/xóa hàng hoặc cột. Đây là khóa giao diện, mật khẩu lưu dạng chữ thường trong phiên làm việc — không phải bảo mật thật.",
    protectSheetTooltip: "Khóa sửa ô, định dạng và xóa hàng/cột trên trang tính hiện tại (khóa giao diện, không phải bảo mật thật)",
    deleteSheetMenu: "Xóa trang tính", deleteSheetConfirm: "Xóa trang tính này?", cannotDeleteLastSheet: "Không thể xóa trang tính cuối cùng.",
    tabColorMenu: "Màu tab", noTabColor: "Không màu",
    unprotectSheetTooltip: "Tắt khóa giao diện của trang tính hiện tại",
    protectPassword: "Mật khẩu (tùy chọn)",
    protectPasswordConfirm: "Nhập lại mật khẩu",
    protectPasswordMismatch: "Hai mật khẩu không khớp.",
    unprotectPasswordMessage: "Nhập mật khẩu để bỏ bảo vệ trang tính (khóa giao diện, không phải bảo mật thật).",
    unprotectPasswordWrong: "Mật khẩu không đúng.",
    sheetProtectedEdit: "Trang tính đang được bảo vệ. Không thể sửa nội dung ô, định dạng, hay xóa hàng/cột. Chọn Bỏ bảo vệ trang tính để mở khóa (chỉ là khóa giao diện, không phải bảo mật thật).",
    sheetTabProtectedTitle: "{name} (đã bảo vệ)",
    sheetTabProtectedAria: "{name}, đã bảo vệ",
    addSheet: "Thêm trang tính mới",
    protectWorkbook: "Bảo vệ sổ làm việc...", unprotectWorkbook: "Bỏ bảo vệ sổ làm việc...",
    protectWorkbookTitle: "Bảo vệ sổ làm việc",
    protectWorkbookCheckbox: "Bảo vệ cấu trúc sổ làm việc (trang tính)",
    protectWorkbookHint: "Khi bật: không thêm, xóa, đổi tên, di chuyển hay sao chép trang tính. Nội dung ô vẫn sửa được — khác Bảo vệ trang tính. Đây là khóa giao diện, mật khẩu lưu dạng chữ thường trong phiên làm việc — không phải bảo mật thật.",
    protectWorkbookTooltip: "Khóa cấu trúc sổ làm việc: không thêm, xóa, đổi tên, di chuyển hay sao chép trang tính. Không khóa nội dung ô (khóa giao diện, không phải bảo mật thật)",
    unprotectWorkbookTooltip: "Tắt khóa cấu trúc sổ làm việc (thêm/xóa/đổi tên/di chuyển/sao chép trang tính)",
    unprotectWorkbookPasswordMessage: "Nhập mật khẩu để bỏ bảo vệ cấu trúc sổ làm việc (khóa giao diện, không phải bảo mật thật).",
    workbookProtectedStructure: "Sổ làm việc đang được bảo vệ cấu trúc. Không thể thêm, xóa, đổi tên, di chuyển hoặc sao chép trang tính. Nội dung ô vẫn sửa được. Chọn Bỏ bảo vệ sổ làm việc để mở khóa (chỉ là khóa giao diện, không phải bảo mật thật).",
    evaluateFormulaTitle: "Ước lượng công thức",
    evaluateFormulaRef: "Tham chiếu: {sheet}!{coord}",
    evaluateFormulaHint: "Phần được gạch chân và in nghiêng sẽ được tính ở bước tiếp theo.",
    evaluateFormulaEvaluate: "Ước lượng",
    evaluateFormulaStepIn: "Bước vào",
    evaluateFormulaStepOut: "Bước ra",
    evaluateFormulaRestart: "Khởi động lại",
    evaluateFormulaClose: "Đóng",
    evaluateFormulaNoFormula: "Ô đang chọn không chứa công thức. Hãy chọn một ô bắt đầu bằng dấu = rồi mở lại Ước lượng công thức.",
    evaluateFormulaStepResult: "Giá trị vừa tính: {value}",
    evaluateFormulaCellValue: "Giá trị hiện tại của ô: {value}",
    evaluateFormulaDone: "Đã ước lượng xong. Kết quả cuối: {value}",
    evaluateFormulaDoneMatch: "Kết quả khớp giá trị ô.",
    evaluateFormulaDoneMismatch: "Kết quả bước ước lượng khác giá trị ô hiện tại ({value}).",
    consolidateTitle: "Hợp nhất dữ liệu",
    consolidateHint: "Gộp nhiều vùng (có thể từ các trang tính khác nhau) thành một bảng tại ô đang chọn. Kết quả là giá trị tĩnh; hoàn tác bằng Ctrl+Z.",
    consolidateDest: "Ô đích: {sheet}!{coord}",
    consolidateFunction: "Hàm",
    consolidateReference: "Tham chiếu",
    consolidateAllRefs: "Tất cả tham chiếu",
    consolidateAdd: "Thêm",
    consolidateDelete: "Xóa",
    consolidateBrowse: "Duyệt",
    consolidateTopRow: "Nhãn ở hàng trên",
    consolidateLeftCol: "Nhãn ở cột trái",
    consolidatePickLabel: "Chọn vùng trên lưới",
    consolidatePickOk: "Chọn",
    consolidateNeedRefs: "Hãy thêm ít nhất một tham chiếu nguồn.",
    consolidateBadRef: "Tham chiếu không hợp lệ. Dùng dạng TênTrang!A1:B10 và bảo đảm trang tính tồn tại.",
    consolidateDuplicateRef: "Tham chiếu này đã có trong danh sách.",
    consolidateSizeMismatch: "Khi gộp theo vị trí, mọi vùng nguồn phải cùng số hàng và số cột.",
    consolidateSizeMismatchRows: "Khi chỉ dùng nhãn hàng trên, các vùng phải có cùng số hàng dữ liệu.",
    consolidateSizeMismatchCols: "Khi chỉ dùng nhãn cột trái, các vùng phải có cùng số cột dữ liệu.",
    consolidateNoData: "Không đọc được dữ liệu số sau hàng/cột nhãn. Kiểm tra vùng nguồn.",
    consolidateBadFunction: "Chọn hàm SUM, AVERAGE, COUNT, MAX hoặc MIN.",
    consolidateNoOutput: "Không ghi được kết quả vào lưới. Chọn ô đích còn chỗ trống trong trang.",
    consolidateFailed: "Không hợp nhất được dữ liệu."
  },
  slidesDialogs: {
    morphNoticeTitle: "Hiệu ứng Morph",
    morphUnsupported: "Hiệu ứng Morph chưa được hỗ trợ đầy đủ; hãy dùng hiệu ứng chuyển trang khác.",
    animationDirection: "Hướng hiệu ứng", transitionDirection: "Hướng chuyển tiếp", directionBottom: "Từ dưới", directionLeft: "Từ trái", directionRight: "Từ phải", directionTop: "Từ trên", transPush: "Đẩy", transFan: "Quạt",
    pasteSpecialTitle: "Dán đặc biệt", pasteSource: "Giữ định dạng nguồn", pasteTheme: "Dùng chủ đề đích", pasteImage: "Hình ảnh (PNG)", pasteText: "Chỉ văn bản",
    actionTitle: "Tác vụ khi nhấp", actionType: "Khi nhấp đối tượng này", actionNone: "Không", actionNext: "Trang kế tiếp", actionPrevious: "Trang trước", actionFirst: "Trang đầu", actionLast: "Trang cuối", actionSpecific: "Trang cụ thể", actionWeb: "Mở địa chỉ web", actionSlide: "Chọn trang chiếu", actionUrl: "Địa chỉ web",
    close: "Đóng", cancel: "Hủy bỏ", apply: "Áp dụng", preview: "Xem thử", delete: "Xóa",
    zoomInvalid: "Vui lòng nhập số nguyên từ {min} đến {max}.",
    canvasRegion: "Vùng trình chiếu",
    removeSectionKeepSlides: "Xóa Phần (giữ trang chiếu)",
    totalPrintSlides: "Tổng số trang chiếu in",
    printPreview: {
      title: "Xem trước khi in",
      printBtn: "In tài liệu",
      prevPage: "◀ Trang trước",
      nextPage: "Trang sau ▶",
      pagePrefix: "Trang ",
      closeTooltip: "Đóng xem trước (Esc)",
      slideUnit: "trang chiếu",
      slideCount: "{count} trang chiếu"
    },
    printModeLegend: "Bố trí trang chiếu",
    printModeSlides: "Trang chiếu",
    printModeHandout: "Bản phát tay",
    printModeNotes: "Trang ghi chú",
    printSlidesPerPage: "Số trang chiếu mỗi tờ",
    masterTitle: "Mẫu Slide Master", themeGalleryTitle: "Thư viện Chủ đề", themeGalleryHint: "Chọn một chủ đề để áp dụng ngay cho toàn bộ bản trình chiếu.", themePreviewTitle: "Tiêu đề bản trình chiếu", themeCorporateBlue: "Xanh Doanh Nghiệp", themeWarmTerracotta: "Terracotta Ấm Áp", themeMinimalMonochrome: "Đơn Sắc Tối Giản", themeNaturalGreen: "Xanh Lá Thiên Nhiên", themeModernCharcoal: "Than Chì Hiện Đại", themeEnergeticOrange: "Cam Năng Động", slideSizeTitle: "Kích thước trang chiếu", slideSizeHint: "Chọn tỷ lệ mới. Mọi hình và đối tượng hiện có sẽ được co giãn theo khung.", slideSizeWide: "Màn hình rộng", slideSizeStandard: "Tiêu chuẩn", slideSizeCustom: "Tùy chỉnh", slideSizeWidthCm: "Chiều rộng (cm)", slideSizeHeightCm: "Chiều cao (cm)", slideSizeApply: "Áp dụng", slideSizeRangeError: "Mỗi cạnh phải từ 2,54 cm đến 142,24 cm.", slideSizeFormatError: "Hãy nhập số, ví dụ 25,4 hoặc 19.05.", layoutTitle: "Chọn Bố Cục Trang Chiếu", transitionTitle: "Hiệu Ứng Chuyển Trang", animationTitle: "Hiệu Ứng Đối Tượng (Object Animations)",
    applyMaster: "Áp dụng mẫu", applyLayout: "Áp dụng bố cục", applyTransition: "Áp dụng chuyển tiếp", applyAnimation: "Áp dụng hiệu ứng", removeTransition: "Xóa chuyển tiếp", removeAnimation: "Xóa hiệu ứng", previewTransition: "▶ Xem thử chuyển tiếp", previewAnimation: "▶ Xem thử hiệu ứng", previewObject: "Đối tượng xem thử",
    layoutHint: "Chọn một bố cục chuẩn để định hình lại cấu trúc nội dung trang chiếu hiện tại:", applyLayoutAll: "Áp dụng cho tất cả", applyLayoutCurrent: "Áp dụng",
    masterHint: "Chọn một mẫu phong cách để đồng bộ màu sắc, phông chữ và logo cho tất cả các trang chiếu:", masterLogoLabel: "Tên đơn vị / Logo chữ góc trang:", masterLogoAria: "Tên đơn vị hoặc logo chữ góc trang",
    transitionTypeLabel: "Kiểu chuyển trang:", transFade: "Mờ dần (Fade)", transSlide: "Trượt ngang (Slide)", transWipe: "Quét", transSplit: "Chia", transCover: "Che phủ", transZoom: "Thu phóng (Zoom)", transFlip: "Lật trang 3D (Flip)", durationFast: "Nhanh (0.3 giây)", durationNormal: "Tiêu chuẩn (0.5 giây)", durationSlow: "Chậm (0.8 giây)", durationVerySlow: "Rất chậm (1.0 giây)", sampleSlide: "Trang Chiếu Mẫu", applyTransitionCurrent: "Áp dụng", applyTransitionAll: "Áp dụng cho tất cả", transCustomKeep: "Giữ nguyên hiệu ứng gốc của tệp", transAdvanceLegend: "Chuyển trang", transAdvanceClick: "Khi nhấp chuột", transAdvanceAfter: "Tự động sau", transAdvanceAfterSeconds: "Số giây tự chuyển trang", transSecondsUnit: "giây",
    animationTarget: "Đối tượng áp dụng:", animationType: "Kiểu hiệu ứng xuất hiện (Entrance):", animationDuration: "Thời gian hiệu ứng:", animationDelay: "Độ trễ xuất hiện:", noAnimation: "Không có hiệu ứng", immediate: "Ngay lập tức (0s)",
    targetTitle: "Tiêu đề", targetCol1: "Nội dung cột 1", targetCol2: "Nội dung cột 2", targetBody: "Nội dung",     shapeFormatTitle: "Định dạng hình", shapeFormatMenu: "Định dạng hình…", shapeFill: "Màu nền", shapeFillColor: "Màu nền {color}", shapeOutline: "Viền", shapeOutlineColor: "Màu viền {color}", shapeNoOutline: "Không viền", shapeLineWidth: "Viền {width} px", shapeWidth: "Chiều rộng (px)", shapeHeight: "Chiều cao (px)", shapeRotation: "Góc xoay (độ)", applyShapeFormat: "Áp dụng định dạng", shapeFormatInvalid: "Nhập kích thước trong phạm vi 24 px đến khổ trang chiếu và góc xoay từ -360° đến 360°.",
    shapeImage: "Hình ảnh", shapeEllipse: "Hình elip", shapeRectangle: "Hình chữ nhật", animFadeIn: "Mờ dần xuất hiện (Fade In)", animFlyIn: "Bay từ dưới lên (Fly In)", animZoomIn: "Thu phóng xuất hiện (Zoom In)", animBounceIn: "Nảy nhẹ xuất hiện (Bounce In)", animSlideLeft: "Trượt từ trái sang (Slide Left)", animSpin: "Xoay tròn (nhấn mạnh)", animGrowShrink: "Phóng to / thu nhỏ (nhấn mạnh)", animFadeOut: "Mờ dần ra (thoát)", animFlyOut: "Bay ra (thoát)", animZoomOut: "Thu nhỏ ra (thoát)", animDisappear: "Biến mất (thoát)", animGroupEntrance: "Vào", animGroupEmphasis: "Nhấn mạnh", animGroupExit: "Thoát", durationVeryFast: "Rất nhanh (0.3s)", duration1s: "1.0 giây", delay200: "Sau 0.2s", delay500: "Sau 0.5s", delay1000: "Sau 1.0s",
    presenterTitle: "Chế độ người thuyết trình", presenterHeader: "CHẾ ĐỘ NGƯỜI THUYẾT TRÌNH (PRESENTER VIEW)", elapsedTime: "Thời gian thuyết trình", elapsedLabel: "ĐÃ THUYẾT TRÌNH:", actualClock: "Đồng hồ thực tế", clockLabel: "ĐỒNG HỒ:", presenterExit: "✕ Thoát (Esc)", prevSlide: "◄ Trang trước", nextSlide: "Trang tiếp ►", slideCounter: "Trang {current} / {total}", speakerNotesTitle: "📝 Ghi chú thuyết trình", speakerNotesPlaceholder: "Nhập ghi chú dành riêng cho người thuyết trình (chỉ hiển thị trong chế độ người thuyết trình, không hiện với khán giả khi trình chiếu)...", notesFontDec: "Thu nhỏ cỡ chữ ghi chú", notesFontInc: "Phóng to cỡ chữ ghi chú", nextSlideTitle: "⏭ Trang tiếp theo", noNotes: "(Chưa có ghi chú cho trang chiếu này. Bạn có thể nhập ghi chú ở bảng Ghi chú dưới canvas khi biên tập).", endOfShow: "Đây là trang chiếu cuối cùng.",
    readingViewTitle: "Dạng xem Đọc (Reading View)", readingToolbar: "Thanh điều hướng Đọc", prevSlideShort: "Trang trước", nextSlideShort: "Trang tiếp", readingClose: "Thoát chế độ đọc",
    rehearseTitle: "Tập dượt thời gian trình chiếu", slideshowTitle: "Trình chiếu trang chiếu", rehearseClockAria: "Đồng hồ tập dượt thời gian", slideshowHint: "Phím Space hoặc Click để tiếp tục | Esc để thoát",
    allHiddenTitle: "Không có trang chiếu để trình chiếu", allHiddenMessage: "Tất cả trang chiếu đang bị ẩn. Hiện ít nhất một trang trong Slide Sorter hoặc tab Trình chiếu rồi thử lại.", hiddenSlideAria: "Trang chiếu ẩn", hiddenSlideBadge: "Ẩn",
    sectionAddTitle: "Thêm phần", sectionAddMessage: "Tên phần", sectionAddConfirm: "Thêm",
    sectionRenameTitle: "Đổi tên phần", sectionRenameMessage: "Tên mới", sectionRenameConfirm: "Đổi tên",
    sectionCollapse: "Thu gọn phần", sectionExpand: "Mở rộng phần",
    slideElapsed: "Trang", totalElapsed: "Tổng", footerDoc: "Tài liệu thuyết trình 3T Office",
    prevSlideTitle: "Trang trước (←)", nextSlideTitle: "Trang tiếp (Space hoặc →)",
    prevSlideReadingTitle: "Trang trước (Mũi tên trái)", nextSlideReadingTitle: "Trang tiếp (Mũi tên phải)",
    exitReadingTitle: "Thoát chế độ đọc (Esc)", notesFontDecTitle: "Thu nhỏ chữ", notesFontIncTitle: "Phóng to chữ",
    exitPresenterAria: "Thoát chế độ người thuyết trình (Esc)",
    commentsLabel: "Nhận xét trang chiếu", newComment: "Nhận xét mới", commentPlaceholder: "Nhập nội dung nhận xét...", addComment: "Thêm nhận xét", rehearsalConfirm: "Tổng thời gian trình chiếu: {time}.\nLưu thời gian tập dượt cho từng trang?",
    tableSizeInputError: "Nhập số hàng và số cột nguyên từ 1 đến 12.", diagramTitle: "Chèn sơ đồ", diagramHint: "Chọn kiểu sơ đồ và số lượng hộp. Bạn có thể sửa chữ trực tiếp sau khi chèn.", diagramNodeCount: "Số lượng hộp", diagramInsert: "Chèn sơ đồ", diagramProcess: "Danh sách theo bước", diagramCycle: "Quy trình theo chu kỳ", diagramHierarchy: "Phân cấp tổ chức", diagramList: "Danh sách phân cấp", diagramStep: "Bước {number}", diagramItem: "Mục {number}", diagramRoot: "Lãnh đạo", diagramChild: "Bộ phận {number}",
    formatBackgroundTitle: "Định dạng nền", formatBackgroundHint: "Đổi nền trang chiếu hiện tại. Không thay chủ đề toàn bài.", formatBackgroundSolid: "Màu đơn", formatBackgroundGradient: "Gradient 2 màu", formatBackgroundPicture: "Ảnh nền", formatBackgroundColor: "Màu nền", formatBackgroundFrom: "Màu 1", formatBackgroundTo: "Màu 2", formatBackgroundDirection: "Hướng", formatBackgroundHorizontal: "Ngang", formatBackgroundVertical: "Dọc", formatBackgroundChoosePicture: "Chọn ảnh…", formatBackgroundApplyCurrent: "Áp dụng trang này", formatBackgroundApplyAll: "Áp dụng tất cả trang", formatBackgroundClear: "Xóa nền tùy chỉnh",
    spellcheckTitle: "Chính tả", spellcheckNotInDictionary: "Không có trong từ điển:", spellcheckLocation: "Vị trí", spellcheckContext: "Nội dung", spellcheckSuggestions: "Gợi ý:", spellcheckNoSuggestions: "(Không có gợi ý gần)", spellcheckIgnore: "Bỏ qua", spellcheckIgnoreAll: "Bỏ qua tất cả", spellcheckAdd: "Thêm vào từ điển", spellcheckReplace: "Thay thế", spellcheckReplaceAll: "Thay thế tất cả", spellcheckClose: "Đóng", spellcheckStatus: "Lỗi {current} / {total}", spellcheckComplete: "Đã kiểm tra xong trang chiếu hiện tại. Không tìm thấy lỗi chính tả.", spellcheckCompleteRemaining: "Đã kiểm tra xong. Không còn lỗi chính tả.", spellcheckFieldTitle: "Tiêu đề", spellcheckFieldBody: "Nội dung", spellcheckFieldBody2: "Nội dung cột 2", spellcheckFieldShape: "Hình",
    animationPaneTitle: "Ngăn hoạt hình", animationPaneHint: "Danh sách hiệu ứng trên trang đang chọn. Đổi thứ tự bằng nút lên/xuống, chọn cách bắt đầu, hoặc xóa hiệu ứng (không xóa đối tượng).", animationPaneEmpty: "Trang này chưa có hiệu ứng. Dùng Hiệu ứng đối tượng trên tab Hoạt hình để gắn hiệu ứng, rồi mở lại ngăn này để sắp xếp.", animStartLabel: "Bắt đầu", animStartOnClick: "Khi click", animStartWithPrevious: "Cùng với trước đó", animStartAfterPrevious: "Sau trước đó", animMoveUp: "Đưa lên", animMoveDown: "Đưa xuống", animMoveUpShort: "↑", animMoveDownShort: "↓", animRemove: "Xóa hiệu ứng", animRemoveShort: "Xóa", shapeWordArt: "Chữ nghệ thuật", shapeChart: "Biểu đồ", shapeTable: "Bảng", shapeTextBox: "Hộp văn bản",
    setupShowTitle: "Thiết lập trình chiếu", setupShowHint: "Tùy chọn trình chiếu cho bản này. Lặp liên tục áp dụng ngay khi F5. Màu bút vẽ và con trỏ laser mặc định khi trình chiếu (bật bằng Ctrl+P, Ctrl+L).", setupShowLoop: "Lặp lại liên tục cho đến khi nhấn Esc", setupShowUseTimings: "Dùng thời gian đã đặt để tự chuyển trang", setupShowNoNarration: "Trình chiếu không có thuyết minh", setupShowNoNarrationHint: "Chưa có thuyết minh/audio narration trong Slide — tùy chọn này chỉ lưu cờ, chưa ẩn hay tắt âm thanh nào.", setupShowPointerColor: "Màu con trỏ bút / laser",
    selectionPaneRename: "Đổi tên (nhấp đúp hoặc F2)", selectionPaneHide: "Ẩn đối tượng", selectionPaneShow: "Hiện đối tượng", keepInkTitle: "Slide", keepInkPrompt: "Bạn có muốn giữ lại các chú thích bằng nét vẽ không?", keepInkKeep: "Giữ", keepInkDiscard: "Bỏ",
    slideshowNext: "Tiếp theo", slideshowPrev: "Quay lại", slideshowPointerOptions: "Tùy chọn con trỏ", slideshowArrow: "Mũi tên", slideshowPen: "Bút vẽ", slideshowLaser: "Con trỏ laser", slideshowPenColor: "Màu bút", slideshowEraseInk: "Xóa nét vẽ trên trang", slideshowEndShow: "Thoát trình chiếu",
    showControls: "Điều khiển trình chiếu", showPrevious: "Trang trước (←)", showNext: "Trang tiếp (Space hoặc →)", showPen: "Bút vẽ (Ctrl+P)", showLaser: "Con trỏ laser (Ctrl+L)", showPenShort: "Bút", showLaserShort: "Laser", showExit: "Kết thúc (Esc)", showExitShort: "Kết thúc",
    colorRed: "Đỏ", colorBlue: "Xanh lam", colorYellow: "Vàng", colorGreen: "Xanh lá", colorBlack: "Đen"
  },
  commands: {
    "writer.file.properties": { label: "Thuộc tính tài liệu", tooltip: "Xem và sửa tiêu đề, tác giả, chủ đề, từ khóa và ghi chú" },
    "writer.file.inspectDocument": { label: "Kiểm tra tài liệu", tooltip: "Kiểm tra và loại bỏ nhận xét, thay đổi theo dõi, văn bản ẩn và thông tin cá nhân" },
    "writer.file.options": { label: "Tùy chọn", tooltip: "Mở Tùy chọn: giao diện, tự sửa lỗi gõ và ký tự thông minh" },
    "writer.edit.select": { label: "Chọn", tooltip: "Chọn văn bản hoặc đối tượng" },
    "writer.edit.goTo": { label: "Đi đến", tooltip: "Chuyển nhanh con trỏ tới trang, dòng, đề mục, dấu trang hoặc chú thích (Ctrl+G, F5)" },
    "writer.edit.pasteSpecial": { label: "Dán đặc biệt", tooltip: "Dán kèm tùy chọn nâng cao (giữ định dạng nguồn, chỉ giữ văn bản) (Ctrl+Alt+V)" },
    "writer.para.lineSpacing": { label: "Giãn dòng", tooltip: "Khoảng cách giữa các dòng trong đoạn văn" },
    "writer.layout.breaks": { label: "Ngắt", tooltip: "Chèn ngắt trang hoặc ngắt mục" },
    "writer.layout.sectionOptions": { label: "Tùy chọn mục", tooltip: "Sửa đầu trang, chân trang và số trang cho mục này" },
    "writer.para.lineSpacingLayout": { label: "Giãn dòng", tooltip: "Khoảng cách dòng và đoạn văn" },
    "sheet-what-if-analysis": { label: "Phân tích What-If", tooltip: "Dò tìm mục tiêu, bảng dữ liệu và quản lý kịch bản" },
    "sheet.view.freezePanesMenu": { label: "Cố định ô", tooltip: "Cố định hàng hoặc cột khi cuộn trang tính" },
    "sheet.cells.format": { label: "Định dạng ô", tooltip: "Đổi kích thước hàng cột, ẩn hiện và bảo vệ trang tính" },
    "sheet.edit.fill": { label: "Điền", tooltip: "Điền dữ liệu theo hướng xuống, sang phải" },
    "sheet.edit.clear": { label: "Xóa", tooltip: "Xóa toàn bộ, xóa định dạng hoặc xóa nội dung ô" },
    "slides.edit.select": { label: "Chọn", tooltip: "Chọn đối tượng hoặc văn bản trên trang chiếu" },
    "slides.section.menu": { label: "Phần", tooltip: "Quản lý các phần trong bài trình chiếu" },
    "slides.drawing.arrange": { label: "Sắp xếp", tooltip: "Sắp xếp thứ tự hiển thị và căn lề các đối tượng vẽ" },
    "slides.text.vAlign": { label: "Căn lề dọc", tooltip: "Căn văn bản lên trên, ở giữa hoặc xuống dưới khung chữ" },
    "slides.text.direction": { label: "Hướng chữ", tooltip: "Đổi hướng văn bản trong khung chữ" },
    "sheet.page.themes": { label: "Chủ đề", tooltip: "Thay đổi giao diện tổng thể của toàn bộ sổ làm việc bao gồm màu sắc và phông chữ" },
    "sheet.page.themeColors": { label: "Màu", tooltip: "Thay đổi bảng màu sắc dùng cho các kiểu ô và biểu đồ trong sổ làm việc" },
    "sheet.page.themeFonts": { label: "Phông chữ", tooltip: "Thay đổi bộ phông chữ tiêu đề và nội dung cho toàn bộ sổ làm việc" },
    "sheet.page.margins": { label: "Căn lề", tooltip: "Thiết lập khoảng cách lề trang tính" },
    "sheet.page.orientation": { label: "Hướng giấy", tooltip: "Chọn hướng trang tính dọc hoặc ngang" },
    "sheet.page.size": { label: "Khổ giấy", tooltip: "Chọn kích thước trang in (A4, Letter, Legal)" }
, "sheet.page.fitWidth": { label: "Chiều rộng", tooltip: "Thu nhỏ bản in cho vừa số trang theo chiều ngang (Tự động, 1–5 trang)" }, "sheet.page.fitHeight": { label: "Chiều cao", tooltip: "Thu nhỏ bản in cho vừa số trang theo chiều dọc (Tự động, 1–5 trang)" },
    "sheet.page.printTitles": { label: "Tiêu đề in", tooltip: "Chọn hàng và cột lặp lại trên mỗi trang in" },
    "sheet.page.scale": { label: "Tỷ lệ vừa trang", tooltip: "Thu phóng nội dung in theo phần trăm hoặc số trang" },
    "sheet.page.headerFooter": { label: "Tiêu đề Đầu/Cuối trang", tooltip: "Đặt đầu trang và cuối trang khi in" },
    "sheet.help.open": { label: "Trợ giúp", tooltip: "Mở hướng dẫn sử dụng (F1)" },
    "writer.nav.docStart": { label: "Đầu tài liệu", tooltip: "Đến đầu tài liệu (Ctrl+Home)" },
    "writer.nav.docEnd": { label: "Cuối tài liệu", tooltip: "Đến cuối tài liệu (Ctrl+End)" },
    "sheet.nav.home": { label: "Ô đầu tiên", tooltip: "Đến ô A1 (Ctrl+Home)" },
    "sheet.nav.end": { label: "Ô cuối có dữ liệu", tooltip: "Đến ô cuối cùng có dữ liệu (Ctrl+End)" },
    "sheet.insert.sparklineLine": { label: "Đường", tooltip: "Chèn biểu đồ mini dạng đường từ vùng đã chọn; lưu bảng tính để giữ thay đổi" },
    "sheet.insert.sparklineWinLoss": { label: "Thắng-thua", tooltip: "Chèn biểu đồ mini thắng-thua: giá trị dương thành cột lên, giá trị âm thành cột xuống" },
    "sheet.insert.sparklineColumn": { label: "Cột", tooltip: "Chèn biểu đồ mini dạng cột từ vùng đã chọn; lưu bảng tính để giữ thay đổi" },
    "sheet.insert.hyperlink": { label: "Liên kết", tooltip: "Chèn liên kết vào ô hiện tại (Ctrl+K)" },
    "sheet.insert.textbox": { label: "Hộp văn bản", tooltip: "Chèn hộp văn bản nổi" },
    "sheet.insert.symbol": { label: "Ký hiệu", tooltip: "Chèn ký tự đặc biệt (Symbol)" },
    "common.file.new": { label: "Tạo mới", tooltip: "Tạo tài liệu mới (Ctrl+N)" },
    "common.file.open": { label: "Mở tệp", tooltip: "Mở tài liệu có sẵn (Ctrl+O)" },
    "common.file.save": { label: "Lưu", tooltip: "Lưu tài liệu hiện tại (Ctrl+S)" },
    "common.file.saveAs": { label: "Lưu bản sao", tooltip: "Lưu tài liệu dưới tên khác (F12)" },
    "common.file.passwordProtection": { label: "Mã hóa bằng mật khẩu", tooltip: "Đặt hoặc gỡ mật khẩu mở tệp trong Tệp > Thông tin" },
    "common.file.exportPdf": { label: "Xuất PDF", tooltip: "Xuất nội dung sang định dạng PDF tiêu chuẩn" },
    "common.file.exportConvert": { label: "Xuất và chuyển đổi", tooltip: "Xuất tài liệu sang PDF hoặc các định dạng tệp khác" },
    "common.file.print": { label: "In tài liệu", tooltip: "In tài liệu (Ctrl+P)" },
    "common.file.close": { label: "Đóng", tooltip: "Đóng tài liệu (Ctrl+W)" },
    "common.help.checkUpdate": { label: "Kiểm tra bản cập nhật", tooltip: "Kiểm tra xem có phiên bản 3T Office mới hơn không" },
    "common.help.about": { label: "Giới thiệu 3T Office", tooltip: "Xem thông tin phiên bản, bản quyền và giấy phép nguồn mở 3T Office" },
    "common.macro.recordToggle": { label: "Ghi Macro", tooltip: "Bắt đầu/Dừng ghi lại thao tác thành Macro (Ctrl+Shift+R)" },
    "common.macro.manager": { label: "Xem Macro", tooltip: "Xem, chạy, đổi tên hoặc xóa các Macro đã ghi (Alt+F8)" },
    "common.edit.undo": { label: "Hoàn tác", tooltip: "Hoàn tác thao tác vừa thực hiện (Ctrl+Z)" },
    "common.edit.redo": { label: "Làm lại", tooltip: "Làm lại thao tác vừa hoàn tác (Ctrl+Y)" },
    "common.edit.repeat": { label: "Lặp lại", tooltip: "Lặp lại thao tác cuối (F4)" },
    "common.edit.cut": { label: "Cắt", tooltip: "Cắt văn bản hoặc đối tượng đang chọn vào bộ nhớ tạm (Ctrl+X)" },
    "common.edit.copy": { label: "Sao chép", tooltip: "Sao chép văn bản hoặc đối tượng đang chọn vào bộ nhớ tạm (Ctrl+C)" },
    "common.edit.paste": { label: "Dán", tooltip: "Dán nội dung clipboard vào vùng đang chọn hoặc trang chiếu hiện tại (Ctrl+V)" },
    "common.edit.pastePlain": { label: "Dán văn bản thuần", tooltip: "Dán văn bản không giữ định dạng (Ctrl+Shift+V)" },
    "sheet.edit.pasteSpecial": { label: "Dán đặc biệt", tooltip: "Chọn cách dán giá trị, công thức, định dạng hoặc chuyển vị (Ctrl+Alt+V)" },
    "sheet.edit.formatPainter": { label: "Sao chép định dạng", tooltip: "Sao chép định dạng ô nguồn sang ô hoặc vùng đích. Nhấp đúp để khóa và áp dụng nhiều lần. Esc để hủy." },
    "common.edit.formatPainter": { label: "Sao chép định dạng", tooltip: "Sao chép định dạng (Ctrl+Shift+C)" },
    "common.edit.selectAll": { label: "Chọn tất cả", tooltip: "Chọn toàn bộ nội dung (Ctrl+A)" },
    "common.edit.find": { label: "Tìm kiếm", tooltip: "Tìm kiếm văn bản (Ctrl+F)" },
    "common.edit.replace": { label: "Thay thế", tooltip: "Tìm và thay thế văn bản (Ctrl+H)" },
    "common.edit.hyperlink": { label: "Liên kết", tooltip: "Chèn siêu liên kết (Ctrl+K)" },
    "common.view.ribbonToggle": { label: "Thu gọn Ribbon", tooltip: "Thu gọn hoặc mở rộng thanh Ribbon (Ctrl+F1)" },
    "common.view.zoomIn": { label: "Phóng to", tooltip: "Tăng tỉ lệ hiển thị (Ctrl++)" },
    "common.view.zoomOut": { label: "Thu nhỏ", tooltip: "Giảm tỉ lệ hiển thị (Ctrl+-)" },
    "common.view.fullScreen": { label: "Toàn màn hình", tooltip: "Bật/tắt chế độ toàn màn hình (F11)" },
    "ai.assistant.toggle": { label: "Trợ lý 3T AI", tooltip: "Mở bảng trợ lý 3T AI (Alt+J)" },
    "ai.assistant.summarize": { label: "Tóm tắt nhanh", tooltip: "Tóm tắt nội dung vùng chọn bằng AI" },
    "ai.assistant.rewrite": { label: "Viết lại", tooltip: "Viết lại câu từ chuẩn văn phong tiếng Việt" },
    "ai.assistant.grammarCheck": { label: "Soát lỗi chính tả", tooltip: "Kiểm tra chính tả và ngữ pháp tiếng Việt (F7)" }
    ,"sheet.cell.edit": { label: "Chỉnh sửa ô", tooltip: "Chỉnh sửa ô đang chọn (F2)" }
    ,"sheet.select.column": { label: "Chọn cột", tooltip: "Chọn toàn bộ cột hiện tại (Ctrl+Space)" }
    ,"sheet.select.row": { label: "Chọn hàng", tooltip: "Chọn toàn bộ hàng hiện tại (Shift+Space)" }
    ,"sheet.cell.bold": { label: "Đậm", tooltip: "Chữ đậm (Ctrl+B)" }
    ,"sheet.font.family": { label: "Phông chữ", tooltip: "Chọn phông chữ cho ô" }
    ,"sheet.font.size": { label: "Cỡ chữ", tooltip: "Chọn cỡ chữ cho ô" }
    ,"sheet.font.grow": { label: "Tăng cỡ chữ", tooltip: "Tăng cỡ chữ theo nấc chuẩn" }
    ,"sheet.font.shrink": { label: "Giảm cỡ chữ", tooltip: "Giảm cỡ chữ theo nấc chuẩn" }
    ,"sheet.cell.alignTop": { label: "Căn trên", tooltip: "Căn nội dung lên trên ô" }
    ,"sheet.cell.alignMiddle": { label: "Căn giữa dọc", tooltip: "Căn nội dung vào giữa ô theo chiều dọc" }
    ,"sheet.cell.alignBottom": { label: "Căn dưới", tooltip: "Căn nội dung xuống dưới ô" }
    ,"sheet.cell.wrapText": { label: "Ngắt dòng tự động", tooltip: "Tự động xuống dòng theo độ rộng cột" }
    ,"sheet.cell.insertLineBreak": { label: "Xuống dòng trong ô", tooltip: "Ngắt dòng trong cùng một ô (Alt+Enter)" }
    ,"sheet.cell.orientation": { label: "Hướng chữ", tooltip: "Xoay chữ trong ô: 0°, 45°, -45°, 90°, -90° hoặc dọc từ dưới lên" }
    ,"sheet.cell.indentIncrease": { label: "Tăng thụt lề", tooltip: "Tăng thụt lề nội dung ô" }
    ,"sheet.cell.indentDecrease": { label: "Giảm thụt lề", tooltip: "Giảm thụt lề nội dung ô" }
    ,"sheet.format.quickCategory": { label: "Định dạng số", tooltip: "Chọn nhanh loại định dạng số" }
    ,"sheet.format.increaseDecimal": { label: "Tăng số thập phân", tooltip: "Hiển thị thêm một chữ số thập phân" }
    ,"sheet.format.decreaseDecimal": { label: "Giảm số thập phân", tooltip: "Hiển thị bớt một chữ số thập phân" }
    ,"sheet.cell.italic": { label: "Nghiêng", tooltip: "Chữ nghiêng (Ctrl+I)" }
    ,"sheet.cell.underline": { label: "Gạch chân", tooltip: "Gạch chân (Ctrl+U)" }
    ,"sheet.cell.alignLeft": { label: "Căn trái", tooltip: "Căn lề trái" }
    ,"sheet.cell.alignCenter": { label: "Căn giữa", tooltip: "Căn lề giữa" }
    ,"sheet.cell.alignRight": { label: "Căn phải", tooltip: "Căn lề phải" }
    ,"sheet.cell.merge": { label: "Trộn ô", tooltip: "Trộn các ô đã chọn và căn giữa" }
    ,"sheet.cell.mergeCenter": { label: "Trộn & căn giữa", tooltip: "Trộn vùng chọn thành một ô và căn giữa" }
    ,"sheet.cell.mergeAcross": { label: "Trộn theo hàng", tooltip: "Trộn riêng từng hàng trong vùng chọn" }
    ,"sheet.cell.mergeCells": { label: "Trộn ô", tooltip: "Trộn vùng chọn và giữ căn chỉnh hiện tại" }
    ,"sheet.cell.unmerge": { label: "Tách ô", tooltip: "Tách các ô đã trộn" }
    ,"sheet.cell.borders": { label: "Viền ô", tooltip: "Kẻ đường viền khung ô" }
    ,"sheet.cell.fillColor": { label: "Màu nền", tooltip: "Tô màu nền ô tính" }
    ,"sheet.cell.textColor": { label: "Màu chữ", tooltip: "Đổi màu chữ trong ô" }
    ,"sheet.format.cellsDialog": { label: "Định dạng ô...", tooltip: "Mở hộp thoại định dạng ô (Ctrl+1)" }
    ,"sheet.format.alignmentDialog": { label: "Căn chỉnh ô...", tooltip: "Mở hộp thoại Định dạng ô - thẻ Căn chỉnh" }
    ,"sheet.format.currencyVND": { label: "Tiền tệ VNĐ", tooltip: "Định dạng tiền tệ VNĐ (Ctrl+Shift+4 hoặc Ctrl+Shift+$)" }
    ,"sheet.format.percent": { label: "Phần trăm", tooltip: "Định dạng phần trăm % (Ctrl+Shift+5)" }
    ,"sheet.format.standard": { label: "Phân cách hàng nghìn", tooltip: "Dấu phẩy phân cách hàng nghìn (Ctrl+Shift+1)" }
    ,"sheet.insert.date": { label: "Chèn ngày hiện tại", tooltip: "Chèn ngày hôm nay (Ctrl+;)" }
    ,"sheet.insert.time": { label: "Chèn giờ hiện tại", tooltip: "Chèn giờ hiện tại dạng giá trị số có thể tính toán (Ctrl+Shift+;)" }
    ,"sheet.formula.insertFunction": { label: "Chèn hàm", tooltip: "Mở hộp thoại Chèn hàm fx (Shift+F3)" }
    ,"sheet.formula.sum": { label: "AutoSum", tooltip: "Hàm tính tổng tự động AutoSum (Alt+=)" }
    ,"sheet.formula.average": { label: "Trung bình", tooltip: "Hàm tính trung bình cộng (AVERAGE)" }
    ,"sheet.formula.countNumbers": { label: "Đếm số", tooltip: "Hàm đếm các ô chứa số (COUNT)" }
    ,"sheet.formula.max": { label: "Lớn nhất", tooltip: "Hàm tìm giá trị lớn nhất (MAX)" }
    ,"sheet.formula.min": { label: "Nhỏ nhất", tooltip: "Hàm tìm giá trị nhỏ nhất (MIN)" }
    ,"sheet.formula.categoryFinancial": { label: "Tài chính", tooltip: "Duyệt các hàm tài chính (PMT, FV, PV, NPV, IRR...)" }
    ,"sheet.formula.categoryLogical": { label: "Logic", tooltip: "Duyệt các hàm logic (IF, AND, OR...)" }
    ,"sheet.formula.categoryText": { label: "Văn bản", tooltip: "Duyệt các hàm xử lý văn bản (CONCAT, LEN, MID...)" }
    ,"sheet.formula.categoryDateTime": { label: "Ngày & Giờ", tooltip: "Duyệt các hàm ngày tháng (TODAY, NOW, DATE...)" }
    ,"sheet.formula.categoryLookup": { label: "Tra cứu & Tham chiếu", tooltip: "Duyệt các hàm tra cứu (VLOOKUP, INDEX, MATCH...)" }
    ,"sheet.formula.categoryMath": { label: "Toán & Lượng giác", tooltip: "Duyệt các hàm toán học (ROUND, SUMPRODUCT...)" }
    ,"sheet.formula.categoryMore": { label: "Thêm hàm", tooltip: "Duyệt các hàm thống kê và nâng cao khác" }
    ,"sheet.formula.nameManager": { label: "Quản lý tên", tooltip: "Tạo, sửa và xóa vùng được đặt tên" }
    ,"sheet.formula.defineName": { label: "Đặt tên vùng", tooltip: "Đặt tên cho ô hoặc vùng ô đang chọn" }
    ,"sheet.formula.useInFormula": { label: "Dùng trong công thức", tooltip: "Chèn tên đã đặt vào công thức đang soạn" }
    ,"sheet.formula.createFromSelection": { label: "Tạo từ vùng chọn", tooltip: "Tự động tạo tên từ tiêu đề hàng hoặc cột (Ctrl+Shift+F3)" }
    ,"sheet.formula.tracePrecedents": { label: "Tìm ô tiền lệ", tooltip: "Vẽ mũi tên chỉ đến các ô cung cấp giá trị cho công thức này" }
    ,"sheet.formula.traceDependents": { label: "Tìm ô phụ thuộc", tooltip: "Vẽ mũi tên chỉ đến các ô phụ thuộc vào giá trị ô này" }
    ,"sheet.formula.removeArrows": { label: "Xóa mũi tên", tooltip: "Xóa toàn bộ mũi tên kiểm tra công thức" }
    ,"sheet.formula.showFormulas": { label: "Hiện công thức", tooltip: "Hiển thị công thức thay vì kết quả trong toàn bộ sheet (Ctrl+`)" }
    ,"sheet.formula.errorChecking": { label: "Kiểm tra lỗi", tooltip: "Quét và kiểm tra các ô có công thức bị lỗi trong bảng tính" }
    ,"sheet.formula.watchWindow": { label: "Cửa sổ theo dõi", tooltip: "Mở cửa sổ theo dõi giá trị các ô quan trọng khi cuộn bảng tính" }
    ,"sheet.formula.evaluateFormula": { label: "Ước lượng công thức", tooltip: "Ước lượng từng phần của công thức đang chọn để xem giá trị trung gian" }
    ,"sheet.calc.calculationOptions": { label: "Tùy chọn tính toán", tooltip: "Chọn chế độ tính toán tự động hoặc thủ công" }
    ,"sheet.calc.modeAutomatic": { label: "Tự động", tooltip: "Tự động tính lại công thức khi dữ liệu thay đổi" }
    ,"sheet.calc.modeAutoNoTable": { label: "Tự động trừ bảng dữ liệu", tooltip: "Tự động tính lại mọi công thức ngoại trừ bảng dữ liệu (Data Tables)" }
    ,"sheet.calc.modeManual": { label: "Thủ công", tooltip: "Chỉ tính lại công thức khi nhấn Tính lại (F9)" }
    ,"sheet.calc.optionsDialog": { label: "Tùy chọn công thức và tính toán", tooltip: "Mở hộp thoại thiết lập tùy chọn tính toán và công thức" }
    ,"sheet.calc.calculateSheet": { label: "Tính trang hiện tại", tooltip: "Tính lại công thức trong trang tính hiện tại (Shift+F9)" }
    ,"sheet.calc.calculateNow": { label: "Tính lại ngay", tooltip: "Tính lại toàn bộ sổ làm việc ngay lập tức (F9)" }
    ,"sheet.calc.toggleR1C1": { label: "Kiểu tham chiếu R1C1", tooltip: "Chuyển đổi giữa kiểu tham chiếu A1 và R1C1" }
    ,"sheet.calc.toggleIterative": { label: "Tính toán lặp", tooltip: "Bật hoặc tắt tính toán lặp cho các công thức vòng lặp" }
    ,"sheet.calc.togglePrecisionAsDisplayed": { label: "Độ chính xác như hiển thị", tooltip: "Làm tròn vĩnh viễn giá trị theo định dạng hiển thị của ô" }
    ,"sheet.calc.toggleDate1904": { label: "Hệ thống ngày 1904", tooltip: "Chuyển đổi sang hệ thống ngày bắt đầu từ năm 1904" }
    ,"sheet.formula.arrayEnter": { label: "Nhập công thức mảng", tooltip: "Nhập công thức mảng cho vùng đã chọn (Ctrl+Shift+Enter)" }
    ,"sheet.formula.recalculate": { label: "Tính lại toàn bộ", tooltip: "Tính lại toàn bộ công thức bảng tính (F9)" }
    ,"sheet.data.sortAsc": { label: "Sắp xếp A-Z", tooltip: "Sắp xếp dữ liệu tăng dần" }
    ,"sheet.data.sortDesc": { label: "Sắp xếp Z-A", tooltip: "Sắp xếp dữ liệu giảm dần" }
    ,"sheet.data.filter": { label: "Bộ lọc", tooltip: "Bật/tắt chế độ lọc AutoFilter (Ctrl+Shift+L)" }
    ,"sheet.data.customSort": { label: "Sắp xếp tùy chỉnh", tooltip: "Sắp xếp theo nhiều cột (Sort by Column, Then by Column...)" }
    ,"sheet.format.conditional": { label: "Định dạng có điều kiện", tooltip: "Tô nổi bật các ô theo giá trị hoặc trạng thái trống" }
    ,"sheet.data.validation": { label: "Kiểm tra dữ liệu", tooltip: "Tạo danh sách lựa chọn hoặc giới hạn số trong khoảng" }
    ,"sheet.data.textToColumns": { label: "Tách văn bản", tooltip: "Tách một cột theo dấu phân cách hoặc độ rộng cố định" }
    ,"sheet.data.flashFill": { label: "Điền nhanh", tooltip: "Điền theo mẫu từ ví dụ ở cột kế bên" }
    ,"sheet.data.removeDuplicates": { label: "Xóa trùng lặp", tooltip: "Xóa hàng trùng theo các cột được chọn" }
    ,"sheet.data.consolidate": { label: "Hợp nhất dữ liệu", tooltip: "Gộp dữ liệu từ nhiều vùng hoặc trang tính thành một bảng tổng hợp" }
    ,"sheet.data.group": { label: "Nhóm", tooltip: "Nhóm các hàng hoặc cột liên tiếp đang chọn" }
    ,"sheet.data.ungroup": { label: "Bỏ nhóm", tooltip: "Bỏ nhóm hàng hoặc cột đang chọn" }
    ,"sheet.data.subtotal": { label: "Tổng phụ", tooltip: "Chèn tổng phụ theo nhóm và tổng cộng cuối bảng" }
    ,"sheet.data.goalSeek": { label: "Dò tìm mục tiêu", tooltip: "Tìm giá trị đầu vào để công thức đạt kết quả mong muốn (Goal Seek)" }
    ,"sheet.data.dataTable": { label: "Bảng dữ liệu", tooltip: "Tính công thức với một hoặc hai dãy giá trị đầu vào thay thế" }
    ,"sheet.data.scenarioManager": { label: "Trình quản lý kịch bản", tooltip: "Lưu và chuyển đổi nhiều bộ giá trị giả định có tên" }
    ,"sheet.data.pivotTable": { label: "Bảng tổng hợp", tooltip: "Tạo Pivot Table từ vùng dữ liệu đang chọn" }
    ,"sheet.data.pivotRefresh": { label: "Làm mới Pivot", tooltip: "Tính lại Pivot Table từ dữ liệu nguồn" }
    ,"sheet.data.pivotChangeDataSource": { label: "Đổi nguồn", tooltip: "Đổi vùng dữ liệu hoặc bảng nguồn cho Bảng tổng hợp" }
    ,"sheet.data.pivotGroup": { label: "Nhóm", tooltip: "Nhóm các trường số hoặc ngày trong Bảng tổng hợp" }
    ,"sheet.data.pivotUngroup": { label: "Bỏ nhóm", tooltip: "Bỏ nhóm các trường đã nhóm trong Bảng tổng hợp" }
    ,"sheet.data.pivotCalculatedField": { label: "Trường tính toán", tooltip: "Thêm, sửa hoặc xóa trường tính toán cho Bảng tổng hợp" }
    ,"sheet.data.refreshAll": { label: "Làm mới tất cả", tooltip: "Cập nhật tất cả các liên kết và nguồn dữ liệu ngoài (Ctrl+Alt+F5)" }
    ,"sheet.data.editLinks": { label: "Chỉnh sửa liên kết", tooltip: "Xem và quản lý tất cả các liên kết tới sổ làm việc hoặc tệp ngoài" }
    ,"sheet.view.normal": { label: "Bình thường", tooltip: "Xem bảng tính ở chế độ bình thường" }
    ,"sheet.view.pageBreakPreview": { label: "Xem ngắt trang", tooltip: "Hiển thị vị trí các ngắt trang và vùng in" }
    ,"sheet.view.pageLayout": { label: "Bố trí trang", tooltip: "Xem bảng tính như khi in ra giấy kèm đầu/chân trang" }
    ,"sheet.format.clearRulesSelection": { label: "Xóa quy tắc ở ô đã chọn", tooltip: "Xóa các quy tắc định dạng có điều kiện khỏi những ô đang chọn (phần ngoài vùng chọn vẫn giữ quy tắc)" }
    ,"sheet.format.clearRulesSheet": { label: "Xóa quy tắc cả trang tính", tooltip: "Xóa mọi quy tắc định dạng có điều kiện của trang tính hiện tại" }
    ,"sheet.insert.shapes": { label: "Hình dạng", tooltip: "Chèn hình dựng sẵn (chữ nhật, elip, tam giác, mũi tên, sao…) vào ô đang chọn" }
    ,"sheet.view.expandFormulaBar": { label: "Mở rộng thanh công thức", tooltip: "Mở rộng hoặc thu gọn thanh công thức để xem công thức dài nhiều dòng (Ctrl+Shift+U)" }
    ,"sheet.view.formulaBar": { label: "Thanh công thức", tooltip: "Ẩn hoặc hiện thanh công thức" }
    ,"sheet.view.toggleFormulas": { label: "Hiện công thức", tooltip: "Hiển thị công thức thay vì kết quả (Ctrl+`)" }
    ,"sheet.view.freezePanes": { label: "Cố định ô", tooltip: "Cố định các hàng phía trên và cột bên trái Ô đang chọn khi cuộn (Freeze Panes)" }
    ,"sheet.view.freezeTopRow": { label: "Cố định hàng trên cùng", tooltip: "Chỉ cố định hàng 1 khi cuộn dọc (Freeze Top Row)" }
    ,"sheet.view.freezeFirstColumn": { label: "Cố định cột đầu tiên", tooltip: "Chỉ cố định cột A khi cuộn ngang (Freeze First Column)" }
    ,"sheet.view.split": { label: "Chia", tooltip: "Chia cửa sổ tại ô hiện tại; các ngăn không bị đóng băng" }
    ,"sheet.view.zoomIn": { label: "Phóng to", tooltip: "Tăng tỉ lệ hiển thị bảng tính" }
    ,"sheet.view.zoomOut": { label: "Thu nhỏ", tooltip: "Giảm tỉ lệ hiển thị bảng tính" }
    ,"sheet.view.zoomReset": { label: "100%", tooltip: "Đặt lại tỉ lệ hiển thị 100%" }
    ,"sheet.view.zoomToSelection": { label: "Thu phóng vùng chọn", tooltip: "Thu phóng bảng tính để vừa khít vùng ô đang chọn" }
    ,"sheet.view.newWindow": { label: "Cửa sổ mới", tooltip: "Mở tài liệu bảng tính trong một cửa sổ trình duyệt mới" }
    ,"sheet.view.gridlines": { label: "Đường lưới", tooltip: "Ẩn hoặc hiện đường viền ô" }
    ,"sheet.view.headings": { label: "Tiêu đề", tooltip: "Ẩn hoặc hiện tiêu đề hàng và cột" }
    ,"sheet.review.spellCheck": { label: "Chính tả", tooltip: "Kiểm tra chính tả tiếng Việt trên các ô văn bản của trang tính hiện tại (F7)" }
    ,"sheet.review.toggleSpellCheck": { label: "Kiểm tra chính tả", tooltip: "Bật hoặc tắt gạch đỏ kiểm tra chính tả tiếng Việt" }
    ,"sheet.review.commentInsert": { label: "Ghi chú mới", tooltip: "Thêm, sửa hoặc xóa ghi chú của ô đang chọn" }
    ,"sheet.review.commentPrevious": { label: "Nhận xét trước", tooltip: "Nhảy tới nhận xét trước đó" }
    ,"sheet.review.commentNext": { label: "Nhận xét sau", tooltip: "Nhảy tới nhận xét tiếp theo" }
    ,"sheet.review.commentDelete": { label: "Xóa nhận xét", tooltip: "Xóa nhận xét đang chọn" }
    ,"sheet.review.commentToggleVisible": { label: "Hiện/Ẩn ghi chú", tooltip: "Bật hoặc tắt hiển thị cố định khung ghi chú của ô đang chọn" }
    ,"sheet.review.commentShowAll": { label: "Hiện tất cả ghi chú", tooltip: "Hiện hoặc ẩn tất cả ghi chú trong toàn bộ trang tính" }
    ,"sheet.review.commentResolve": { label: "Đã xử lý", tooltip: "Đánh dấu hoặc mở lại nhận xét đang chọn" }
    ,"sheet.file.properties": { label: "Thuộc tính sổ làm việc", tooltip: "Xem và sửa tiêu đề, chủ đề, tác giả, quản lý, công ty, thẻ và ghi chú" }
    ,"sheet.file.markAsFinal": { label: "Đánh dấu là cuối cùng", tooltip: "Đánh dấu sổ làm việc là bản cuối cùng và chuyển sang chế độ chỉ đọc để ngăn chỉnh sửa vô ý" }
    ,"sheet.file.printPreview": { label: "Xem trước khi in", tooltip: "Xem trước khi in (Ctrl+F2)" }
    ,"sheet.page.setPrintArea": { label: "Đặt vùng in", tooltip: "Đặt vùng đang chọn làm vùng in" }
    ,"sheet.page.clearPrintArea": { label: "Xóa vùng in", tooltip: "Xóa vùng in của trang tính hiện tại" }
    ,"sheet.page.insertPageBreak": { label: "Chèn ngắt trang", tooltip: "Chèn ngắt hàng và cột tại ô đang chọn" }
    ,"sheet.page.removePageBreak": { label: "Xóa ngắt trang", tooltip: "Xóa ngắt hàng và cột tại ô đang chọn" }
    ,"sheet.arrange.bringToFront": { label: "Đưa lên trên cùng", tooltip: "Đưa đối tượng đang chọn lên trên tất cả đối tượng khác" }
    ,"sheet.arrange.bringForward": { label: "Đưa lên một lớp", tooltip: "Đưa đối tượng đang chọn lên trên một lớp" }
    ,"sheet.arrange.sendBackward": { label: "Lùi một lớp", tooltip: "Đưa đối tượng đang chọn xuống dưới một lớp" }
    ,"sheet.arrange.sendToBack": { label: "Xuống dưới cùng", tooltip: "Đưa đối tượng đang chọn xuống dưới tất cả đối tượng khác" }
    ,"sheet.arrange.alignLeft": { label: "Căn trái", tooltip: "Căn các đối tượng đang chọn theo mép trái" }
    ,"sheet.arrange.alignCenter": { label: "Căn giữa (ngang)", tooltip: "Căn các đối tượng đang chọn giữa theo chiều ngang" }
    ,"sheet.arrange.alignRight": { label: "Căn phải", tooltip: "Căn các đối tượng đang chọn theo mép phải" }
    ,"sheet.arrange.alignTop": { label: "Căn trên", tooltip: "Căn các đối tượng đang chọn theo mép trên" }
    ,"sheet.arrange.alignMiddle": { label: "Căn giữa (dọc)", tooltip: "Căn các đối tượng đang chọn giữa theo chiều dọc" }
    ,"sheet.arrange.alignBottom": { label: "Căn dưới", tooltip: "Căn các đối tượng đang chọn theo mép dưới" }
    ,"sheet.arrange.distributeHorizontal": { label: "Phân bố đều ngang", tooltip: "Chia đều khoảng cách ngang giữa các đối tượng (từ 3 đối tượng trở lên)" }
    ,"sheet.arrange.distributeVertical": { label: "Phân bố đều dọc", tooltip: "Chia đều khoảng cách dọc giữa các đối tượng (từ 3 đối tượng trở lên)" }
    ,"sheet.arrange.bringForwardMenu": { label: "Đưa lên một lớp", tooltip: "Tùy chọn đưa đối tượng lên trên" }
    ,"sheet.arrange.sendBackwardMenu": { label: "Lùi một lớp", tooltip: "Tùy chọn lùi đối tượng xuống dưới" }
    ,"sheet.arrange.alignMenu": { label: "Căn chỉnh", tooltip: "Căn chỉnh các đối tượng đang chọn" }
    ,"sheet.arrange.groupMenu": { label: "Nhóm", tooltip: "Nhóm hoặc bỏ nhóm các đối tượng đang chọn" }
    ,"sheet.arrange.rotateMenu": { label: "Xoay", tooltip: "Xoay hoặc lật đối tượng đang chọn" }
    ,"sheet.arrange.group": { label: "Nhóm", tooltip: "Nhóm các đối tượng đang chọn thành một khối" }
    ,"sheet.arrange.ungroup": { label: "Bỏ nhóm", tooltip: "Tách nhóm đối tượng đang chọn" }
    ,"sheet.arrange.rotateRight90": { label: "Xoay phải 90°", tooltip: "Xoay đối tượng đang chọn sang phải 90 độ" }
    ,"sheet.arrange.rotateLeft90": { label: "Xoay trái 90°", tooltip: "Xoay đối tượng đang chọn sang trái 90 độ" }
    ,"sheet.arrange.flipHorizontal": { label: "Lật ngang", tooltip: "Lật đối tượng đang chọn theo chiều ngang" }
    ,"sheet.arrange.flipVertical": { label: "Lật dọc", tooltip: "Lật đối tượng đang chọn theo chiều dọc" }
    ,"sheet.view.selectionPane": { label: "Ngăn chọn", tooltip: "Bật hoặc tắt ngăn chọn đối tượng trên trang tính" }
    ,"sheet.insert.cells": { label: "Chèn ô/hàng/cột...", tooltip: "Chèn ô, hàng hoặc cột (Ctrl+Shift++)" }
    ,"sheet.sheet.insertBefore": { label: "Chèn trang tính mới", tooltip: "Chèn trang tính mới trước trang hiện tại (Shift+F11)" }
    ,"sheet.row.insert": { label: "Chèn hàng", tooltip: "Chèn thêm hàng mới (Ctrl+Shift+=)" }
    ,"sheet.col.insert": { label: "Chèn cột", tooltip: "Chèn thêm cột mới" }
    ,"sheet.row.delete": { label: "Xóa hàng", tooltip: "Xóa hàng chứa ô đang chọn" }
    ,"sheet.col.delete": { label: "Xóa cột", tooltip: "Xóa cột chứa ô đang chọn" }
    ,"sheet.row.height": { label: "Chiều cao hàng...", tooltip: "Đặt chiều cao (pixel) cho các hàng đang chọn" }
    ,"sheet.row.autoFit": { label: "Tự động vừa chiều cao hàng", tooltip: "Tự động vừa chiều cao theo nội dung các hàng đang chọn" }
    ,"sheet.col.width": { label: "Độ rộng cột...", tooltip: "Đặt độ rộng (pixel) cho các cột đang chọn" }
    ,"sheet.col.autoFit": { label: "Tự động vừa độ rộng cột", tooltip: "Tự động vừa độ rộng theo nội dung các cột đang chọn" }
    ,"sheet.row.hide": { label: "Ẩn hàng", tooltip: "Ẩn các hàng đang chọn" }
    ,"sheet.row.unhide": { label: "Hiện hàng", tooltip: "Hiện các hàng đã ẩn trong vùng chọn" }
    ,"sheet.col.hide": { label: "Ẩn cột", tooltip: "Ẩn các cột đang chọn" }
    ,"sheet.col.unhide": { label: "Hiện cột", tooltip: "Hiện các cột đã ẩn trong vùng chọn" }
    ,"sheet.sheet.rename": { label: "Đổi tên trang tính...", tooltip: "Đổi tên trang tính hiện tại (cùng hộp thoại với nhấp đúp tab dưới lưới)" }
    ,"sheet.sheet.moveOrCopy": { label: "Di chuyển hoặc Sao chép trang tính...", tooltip: "Đổi thứ tự tab hoặc tạo bản sao trang tính (dữ liệu, định dạng, Page Setup)" }
    ,"sheet.sheet.hide": { label: "Ẩn trang tính", tooltip: "Ẩn tab trang tính hiện tại" }
    ,"sheet.sheet.unhide": { label: "Hiện trang tính...", tooltip: "Chọn trang tính đang ẩn để hiện lại" }
    ,"sheet.sheet.protect": { label: "Bảo vệ trang tính...", tooltip: "Khóa sửa ô, định dạng và xóa hàng/cột trên trang tính hiện tại (khóa giao diện, không phải bảo mật thật)" }
    ,"sheet.workbook.protect": { label: "Bảo vệ sổ làm việc...", tooltip: "Khóa cấu trúc sổ làm việc: không thêm, xóa, đổi tên, di chuyển hay sao chép trang tính. Không khóa nội dung ô (khóa giao diện, không phải bảo mật thật)" }
    ,"sheet.chart.insert": { label: "Biểu đồ", tooltip: "Chèn biểu đồ phân tích dữ liệu" }
    ,"sheet.chart.pivotChart": { label: "Biểu đồ Pivot", tooltip: "Chèn biểu đồ Cột hoặc Tròn liên kết với dữ liệu Pivot đã tổng hợp" }
    ,"sheet.insert.image": { label: "Chèn ảnh", tooltip: "Chèn ảnh vào ô đang chọn" }
    ,"sheet.style.formatAsTable": { label: "Định dạng bảng", tooltip: "Định dạng vùng chọn theo kiểu bảng có màu xen kẽ" }
    ,"sheet.table.resize": { label: "Đổi kích cỡ bảng", tooltip: "Thay đổi vùng dữ liệu của bảng" }
    ,"sheet.table.toggleHeaderRow": { label: "Hàng tiêu đề", tooltip: "Bật hoặc tắt hàng tiêu đề của bảng" }
    ,"sheet.table.toggleTotalRow": { label: "Hàng tổng", tooltip: "Bật hoặc tắt hàng tính tổng ở cuối bảng" }
    ,"sheet.table.toggleBandedRows": { label: "Hàng sọc", tooltip: "Hiển thị màu nền xen kẽ cho các hàng trong bảng" }
    ,"sheet.table.toggleFirstColumn": { label: "Cột đầu", tooltip: "Áp dụng định dạng đặc biệt cho cột đầu tiên của bảng" }
    ,"sheet.table.toggleLastColumn": { label: "Cột cuối", tooltip: "Áp dụng định dạng đặc biệt cho cột cuối cùng của bảng" }
    ,"sheet.table.toggleBandedColumns": { label: "Cột sọc", tooltip: "Hiển thị màu nền xen kẽ cho các cột trong bảng" }
    ,"sheet.table.toggleFilterButton": { label: "Nút lọc", tooltip: "Bật hoặc tắt nút lọc mũi tên trong hàng tiêu đề" }
    ,"sheet.table.styles": { label: "Kiểu Bảng", tooltip: "Chọn kiểu định dạng bảng với màu sắc và viền định sẵn" }
    ,"sheet.table.insertSlicer": { label: "Chèn bộ lọc trực quan", tooltip: "Lọc nhanh bảng bằng các nút giá trị nổi" }
    ,"sheet.table.convertToRange": { label: "Chuyển thành vùng", tooltip: "Chuyển bảng thành vùng ô thông thường giữ nguyên định dạng" }
    ,"sheet.style.cellStyles": { label: "Kiểu ô", tooltip: "Mở thư viện kiểu ô định sẵn (Normal, Good, Bad, Neutral...)" }
    ,"sheet.edit.goTo": { label: "Đến...", tooltip: "Chuyển nhanh tới ô, vùng hoặc tên đã xác định (F5 hoặc Ctrl+G)" }
    ,"sheet.edit.goToSpecial": { label: "Đến đặc biệt...", tooltip: "Chọn nhanh các ô theo loại: ghi chú, công thức, ô trống, vùng hiện tại..." }
    ,"sheet.edit.fillDown": { label: "Điền xuống", tooltip: "Sao chép giá trị và công thức ô trên xuống các ô dưới (Ctrl+D)" }
    ,"sheet.edit.fillRight": { label: "Điền phải", tooltip: "Sao chép giá trị và công thức ô bên trái sang phải (Ctrl+R)" }
  ,"sheet.edit.fillUp": { label: "Điền lên", tooltip: "Sao chép ô dưới cùng của vùng chọn lên các ô phía trên" }
  ,"sheet.edit.fillLeft": { label: "Điền trái", tooltip: "Sao chép cột phải nhất của vùng chọn sang các cột bên trái" }
  ,"sheet.edit.fillSeries": { label: "Chuỗi...", tooltip: "Điền chuỗi số hoặc ngày: tuyến tính, tăng trưởng, ngày/tháng/năm" }
    ,"sheet.edit.clearAll": { label: "Xóa tất cả", tooltip: "Xóa toàn bộ nội dung, công thức và định dạng của các ô đã chọn" }
    ,"sheet.edit.clearFormats": { label: "Xóa định dạng", tooltip: "Xóa định dạng ô và đưa về mặc định nhưng giữ nguyên nội dung" }
  ,"sheet.data.clearFilter": { label: "Xóa bộ lọc", tooltip: "Xóa mọi bộ lọc của trang tính để hiện lại tất cả các dòng" }
  ,"sheet.data.reapplyFilter": { label: "Áp dụng lại", tooltip: "Lọc lại danh sách theo các điều kiện hiện có (dùng khi dữ liệu đã thay đổi)" }
  ,"sheet.data.advancedFilter": { label: "Nâng cao", tooltip: "Lọc bằng vùng điều kiện (nhiều điều kiện VÀ/HOẶC), lọc tại chỗ hoặc sao chép kết quả sang nơi khác" }
  ,"sheet.edit.fillAcrossSheets": { label: "Trên các trang...", tooltip: "Chép vùng ô đang chọn sang các trang tính đã nhóm (giữ Ctrl và nhấp các thẻ trang tính để nhóm)" }
  ,"sheet.edit.fillJustify": { label: "Căn đều", tooltip: "Xếp lại các dòng văn bản trong vùng chọn vừa khít độ rộng cột" }
  ,"sheet.edit.clearComments": { label: "Xóa ghi chú", tooltip: "Xóa ghi chú (comment) trong các ô đang chọn, giữ nguyên nội dung ô" }
  ,"sheet.edit.clearHyperlinks": { label: "Xóa siêu liên kết", tooltip: "Gỡ siêu liên kết trong các ô đang chọn nhưng giữ nguyên văn bản" }
    ,"sheet.edit.clearContents": { label: "Xóa nội dung", tooltip: "Xóa nội dung và công thức của ô nhưng giữ nguyên định dạng" }
    ,"slides.review.toggleComments": { label: "Hiện nhận xét", tooltip: "Hiện hoặc ẩn ngăn nhận xét của trang chiếu hiện tại" }
    ,"slides.review.commentInsert": { label: "Nhận xét mới", tooltip: "Thêm nhận xét cho trang chiếu hiện tại" }
    ,"slides.review.commentPrevious": { label: "Nhận xét trước", tooltip: "Nhảy tới nhận xét trước đó" }
    ,"slides.review.commentNext": { label: "Nhận xét sau", tooltip: "Nhảy tới nhận xét tiếp theo" }
    ,"slides.review.commentDelete": { label: "Xóa nhận xét", tooltip: "Xóa nhận xét đang chọn" }
    ,"slides.review.commentResolve": { label: "Đã xử lý", tooltip: "Đánh dấu hoặc mở lại nhận xét đang chọn" }
    ,"slides.review.spellCheck": { label: "Chính tả", tooltip: "Kiểm tra chính tả tiếng Việt trên trang chiếu hiện tại (F7)" }
    ,"slides.review.toggleSpellCheck": { label: "Kiểm tra chính tả", tooltip: "Bật hoặc tắt gạch đỏ kiểm tra chính tả tiếng Việt" }
    ,"slides.edit.formatPainter": { label: "Sao chép định dạng", tooltip: "Sao chép định dạng chữ hoặc hình đang chọn sang đối tượng khác. Nhấp đúp để khóa và áp dụng nhiều lần. Esc để hủy." }
    ,"slides.edit.selectAll": { label: "Chọn tất cả", tooltip: "Chọn tất cả hình trên trang chiếu hiện tại" }
    ,"slides.edit.selectObjects": { label: "Chọn đối tượng", tooltip: "Chọn các đối tượng vẽ trên trang chiếu hiện tại (không gồm đường nối)" }
    ,"slides.slide.new": { label: "Trang mới", tooltip: "Chèn trang chiếu mới (Ctrl+M)" }
    ,"slides.layout.apply": { label: "Bố cục", tooltip: "Thay đổi bố cục trang chiếu (Tiêu đề, Nội dung, Hai cột, Trống)" }
    ,"slides.layout.select": { label: "Chọn bố cục", tooltip: "Mở hộp thoại chọn bố cục trang chiếu" }
    ,"slides.layout.reset": { label: "Đặt lại", tooltip: "Dựng lại các khung giữ chỗ theo bố cục hiện tại, giữ nguyên nội dung" }
    ,"slides.slide.duplicate": { label: "Nhân đôi", tooltip: "Nhân đôi trang chiếu đang chọn (Ctrl+D)" }
    ,"slides.slide.delete": { label: "Xóa trang", tooltip: "Xóa trang chiếu đang chọn (Delete)" }
    ,"slides.slide.toggleHidden": { label: "Ẩn trang chiếu", tooltip: "Ẩn hoặc hiện trang chiếu đang chọn khi trình chiếu F5. Trang vẫn còn trong tệp và Slide Sorter." }
    ,"slides.context.copy": { label: "Sao chép trang chiếu", tooltip: "Chép trang này vào bộ nhớ tạm của ứng dụng" }
    ,"slides.context.cut": { label: "Cắt trang chiếu", tooltip: "Chuyển trang này vào bộ nhớ tạm của ứng dụng" }
    ,"slides.context.paste": { label: "Dán trang chiếu", tooltip: "Chèn bản sao trang đã chép ngay sau trang này" }
    ,"slides.context.hide": { label: "Ẩn trang chiếu", tooltip: "Ẩn hoặc hiện trang này khi trình chiếu" }
    ,"slides.context.moveUp": { label: "Chuyển lên", tooltip: "Đưa trang này lên trước một vị trí" }
    ,"slides.context.moveDown": { label: "Chuyển xuống", tooltip: "Đưa trang này xuống sau một vị trí" }
    ,"slides.context.sort": { label: "Bộ sắp xếp trang chiếu", tooltip: "Mở lưới để xem và sắp xếp lại các trang" }
    ,"slides.context.layout": { label: "Bố cục", tooltip: "Thay đổi bố cục của trang này" }
    ,"slides.section.add": { label: "Thêm phần", tooltip: "Thêm phần bắt đầu từ trang đang chọn để nhóm các trang chiếu liên tiếp" }
    ,"slides.section.rename": { label: "Đổi tên phần", tooltip: "Đổi tên phần chứa trang chiếu đang chọn" }
    ,"slides.section.remove": { label: "Xóa phần", tooltip: "Bỏ nhóm phần — không xóa các trang chiếu bên trong" }
    ,"slides.section.moveUp": { label: "Chuyển phần lên", tooltip: "Di chuyển cả nhóm trang của phần lên trên phần kề trước, giữ thứ tự trang bên trong" }
    ,"slides.section.moveDown": { label: "Chuyển phần xuống", tooltip: "Di chuyển cả nhóm trang của phần xuống dưới phần kề sau, giữ thứ tự trang bên trong" }
    ,"slides.text.insert": { label: "Hộp văn bản", tooltip: "Chèn khung văn bản mới" }
    ,"slides.shape.insert": { label: "Hình khối", tooltip: "Chèn hình chữ nhật, tròn, mũi tên" }
    ,"slides.diagram.insert": { label: "Sơ đồ", tooltip: "Chèn sơ đồ quy trình, chu kỳ hoặc phân cấp" }
    ,"slides.image.insert": { label: "Hình ảnh", tooltip: "Chèn ảnh minh họa từ máy tính" }
    ,"slides.media.insertVideo": { label: "Video", tooltip: "Chèn video từ máy tính" }
    ,"slides.media.insertAudio": { label: "Âm thanh", tooltip: "Chèn âm thanh từ máy tính" }
    ,"slides.insert.table": { label: "Bảng", tooltip: "Chèn bảng vào trang chiếu, kéo-thả và đổi kích thước được" }
  ,"slides.table.insertRowAbove": { label: "Chèn hàng phía trên", tooltip: "Chèn một hàng trống phía trên hàng chứa con trỏ" }
  ,"slides.table.insertRowBelow": { label: "Chèn hàng phía dưới", tooltip: "Chèn một hàng trống phía dưới hàng chứa con trỏ" }
  ,"slides.table.insertColLeft": { label: "Chèn cột bên trái", tooltip: "Chèn một cột trống bên trái cột chứa con trỏ" }
  ,"slides.table.insertColRight": { label: "Chèn cột bên phải", tooltip: "Chèn một cột trống bên phải cột chứa con trỏ" }
  ,"slides.table.deleteRow": { label: "Xóa hàng", tooltip: "Xóa hàng chứa con trỏ" }
  ,"slides.table.deleteCol": { label: "Xóa cột", tooltip: "Xóa cột chứa con trỏ" }
  ,"slides.table.deleteTable": { label: "Xóa bảng", tooltip: "Xóa toàn bộ bảng đang chọn" }
  ,"slides.table.mergeCells": { label: "Gộp ô", tooltip: "Gộp các ô đang chọn (nhấp ô đầu, giữ Shift và nhấp ô cuối) thành một ô" }
  ,"slides.table.splitCell": { label: "Tách ô", tooltip: "Tách ô đã gộp trở lại các ô ban đầu" }
    ,"slides.insert.chart": { label: "Biểu đồ", tooltip: "Chèn biểu đồ vào trang chiếu" }
    ,"slides.insert.headerFooter": { label: "Đầu trang & Chân trang", tooltip: "Bật/tắt ngày tháng, số trang và chân trang" }
    ,"slides.insert.dateTime": { label: "Ngày & Giờ", tooltip: "Chèn placeholder ngày giờ tự cập nhật" }
    ,"slides.insert.slideNumber": { label: "Số trang chiếu", tooltip: "Chèn placeholder số trang chiếu tự cập nhật" }
    ,"slides.insert.symbol": { label: "Ký hiệu", tooltip: "Chèn ký tự đặc biệt vào khung văn bản đang chọn" }
    ,"slides.insert.hyperlink": { label: "Liên kết", tooltip: "Chèn siêu liên kết (Ctrl+K)" }
    ,"slides.edit.pasteSpecial": { label: "Dán đặc biệt", tooltip: "Chọn cách dán nội dung từ bộ nhớ tạm (Ctrl+Alt+V)" }
    ,"slides.insert.action": { label: "Tác vụ", tooltip: "Đặt hành động chạy khi nhấp đối tượng trong trình chiếu" }
    ,"slides.animation.effectOptions": { label: "Tùy chọn hiệu ứng", tooltip: "Chọn hướng chạy cho hiệu ứng đang chọn" }
    ,"slides.insert.wordart": { label: "Chữ nghệ thuật", tooltip: "Chèn chữ nghệ thuật với viền, đổ bóng hoặc gradient" }
    ,"slides.master.apply": { label: "Mẫu Slide Master", tooltip: "Áp dụng mẫu Slide Master đồng bộ font, màu, logo cho toàn bộ trang chiếu" }
    ,"slides.design.themeGallery": { label: "Chủ đề", tooltip: "Chọn chủ đề thiết kế cho toàn bộ bản trình chiếu" }
    ,"slides.design.slideSize": { label: "Cỡ trang chiếu", tooltip: "Chọn tỷ lệ 16:9, 4:3 hoặc nhập kích thước tùy chỉnh (cm)" }
    ,"slides.design.formatBackground": { label: "Định dạng nền", tooltip: "Đổi nền trang chiếu hiện tại hoặc tất cả trang: màu đơn, gradient 2 màu, hoặc ảnh" }
    ,"slides.transition.gallery": { label: "Hiệu ứng chuyển trang", tooltip: "Chọn hiệu ứng chuyển sang trang này (Không, Mờ dần, Trượt ngang, Thu phóng, Lật 3D, Morph)" }
    ,"slides.transition.set": { label: "Hiệu ứng", tooltip: "Đặt hiệu ứng chuyển trang cho trang đang chọn" }
    ,"slides.transition.durationMenu": { label: "Thời lượng", tooltip: "Đặt thời gian chạy hiệu ứng chuyển trang" }
    ,"slides.transition.duration": { label: "Thời lượng hiệu ứng", tooltip: "Chọn 0,3 / 0,5 / 0,8 / 1 / 2 giây cho hiệu ứng chuyển trang" }
    ,"slides.transition.advanceMenu": { label: "Chuyển trang", tooltip: "Cho phép hoặc tắt chuyển trang khi nhấp chuột" }
    ,"slides.transition.advanceClick": { label: "Khi nhấp chuột", tooltip: "Bật hoặc tắt chuyển trang khi nhấp chuột lúc trình chiếu" }
    ,"slides.transition.afterMenu": { label: "Tự động sau", tooltip: "Tự chuyển sang trang kế tiếp sau một số giây" }
    ,"slides.transition.advanceAfter": { label: "Tự chuyển trang sau", tooltip: "Đặt số giây trang tự chuyển (hoặc tắt)" }
    ,"slides.transition.applyAll": { label: "Áp dụng cho tất cả", tooltip: "Dùng cùng hiệu ứng, thời lượng và cách chuyển trang của trang này cho mọi trang" }
    ,"slides.transition.preview": { label: "Xem trước", tooltip: "Chạy thử hiệu ứng chuyển trang của trang đang chọn" }
    ,"slides.font.dialog": { label: "Phông chữ…", tooltip: "Mở hộp thoại Phông chữ: phông, kiểu, cỡ, màu, gạch chân, hiệu ứng, khoảng cách ký tự (Ctrl+T)" }
    ,"slides.font.spacing": { label: "Khoảng cách ký tự", tooltip: "Giãn hoặc nén khoảng cách giữa các ký tự của chữ đang chọn" }
    ,"slides.font.setSpacing": { label: "Mức khoảng cách", tooltip: "Chọn mức khoảng cách ký tự: rất sát, sát, bình thường, thưa, rất thưa" }
    ,"slides.shape.galleryInsert": { label: "Hình", tooltip: "Chọn một hình dựng sẵn để chèn vào trang chiếu (tab Chèn)" }
    ,"slides.shape.gallery": { label: "Hình", tooltip: "Chọn một hình dựng sẵn (chữ nhật, tam giác, sao, mũi tên, tim...) để chèn vào trang chiếu" }
    ,"slides.shape.insertPreset": { label: "Chèn hình", tooltip: "Chèn hình dựng sẵn đã chọn vào trang chiếu" }
    ,"slides.shape.changeType": { label: "Đổi hình dạng", tooltip: "Đổi hình đang chọn sang hình dạng khác nhưng giữ vị trí, kích thước và màu" }
    ,"slides.shape.setType": { label: "Hình dạng mới", tooltip: "Áp hình dạng đã chọn cho hình đang chọn" }
    ,"slides.text.changeCase": { label: "Đổi chữ hoa/thường", tooltip: "Đổi chữ hoa / thường cho chữ đang chọn (Shift+F3 xoay vòng)" }
    ,"slides.text.changeCaseMode": { label: "Kiểu chữ hoa/thường", tooltip: "Chọn kiểu: đầu câu, chữ thường, CHỮ HOA, Viết Hoa Mỗi Từ, đảo hoa thường" }
    ,"slides.design.themeColors": { label: "Màu chủ đề", tooltip: "Đổi bảng màu của chủ đề cho toàn bài (tiêu đề, nội dung, màu nhấn, nền)" }
    ,"slides.design.setThemeColors": { label: "Bảng màu", tooltip: "Áp dụng bảng màu đã chọn cho toàn bài" }
    ,"slides.design.themeFonts": { label: "Phông chủ đề", tooltip: "Đổi phông chữ của chủ đề cho toàn bài" }
    ,"slides.design.setThemeFonts": { label: "Bộ phông", tooltip: "Áp dụng phông đã chọn cho toàn bài" }
    ,"slides.picture.crop": { label: "Cắt ảnh", tooltip: "Cắt ảnh đang chọn theo tỉ lệ khung hoặc nhập số đo cắt từng cạnh" }
    ,"slides.picture.cropDrag": { label: "Cắt bằng cách kéo cạnh", tooltip: "Bật chế độ cắt: kéo tay cầm ở cạnh hoặc góc ảnh để cắt bỏ phần ngoài (Esc hoặc Enter để xong)" }
    ,"slides.picture.cropRatio": { label: "Cắt theo tỉ lệ", tooltip: "Cắt ảnh đang chọn về tỉ lệ khung đã chọn (giữa ảnh), hoặc đặt lại cắt xén" }
    ,"slides.picture.cropDialog": { label: "Cắt xén…", tooltip: "Nhập phần trăm cắt ở cạnh trái, phải, trên, dưới của ảnh" }
    ,"slides.view.notesPage": { label: "Trang ghi chú", tooltip: "Xem từng trang chiếu kèm phần ghi chú của người thuyết trình ở dạng trang in" }
    ,"slides.view.outline": { label: "Dàn bài", tooltip: "Xem và sửa tiêu đề, nội dung của mọi trang chiếu dưới dạng dàn bài" }
    ,"slides.design.hideBackground": { label: "Ẩn đồ họa nền", tooltip: "Ẩn các hình/logo của bản cái trên trang đang chọn (bật/tắt)" }
    ,"slides.edit.selectionPane": { label: "Ngăn chọn", tooltip: "Mở ngăn liệt kê mọi đối tượng trên trang để chọn nhanh và đổi thứ tự lớp (Alt+F10)" }
    ,"slides.transition.apply": { label: "Chuyển tiếp", tooltip: "Hiệu ứng chuyển trang chiếu (Fade, Slide, Zoom, Flip)" }
    ,"slides.animation.preview": { label: "Xem trước", tooltip: "Chạy thử các hiệu ứng của trang đang chọn ngay trên trang" }
    ,"slides.animation.gallery": { label: "Hiệu ứng", tooltip: "Chọn hiệu ứng vào, nhấn mạnh hoặc thoát cho đối tượng đang chọn" }
    ,"slides.animation.add": { label: "Thêm hoạt ảnh", tooltip: "Thêm một hiệu ứng nữa cho đối tượng đang chọn (ví dụ vào rồi thoát)" }
    ,"slides.animation.addEffect": { label: "Thêm hiệu ứng", tooltip: "Thêm hiệu ứng đã chọn vào cuối chuỗi hoạt ảnh của đối tượng" }
    ,"slides.animation.trigger": { label: "Kích hoạt", tooltip: "Chọn hình mà khi bấm vào lúc trình chiếu thì hiệu ứng này mới chạy" }
    ,"slides.table.style": { label: "Kiểu bảng", tooltip: "Chọn bảng màu cho bảng: màu tiêu đề và hàng sọc xen kẽ" }
    ,"slides.table.setStyle": { label: "Chọn kiểu bảng", tooltip: "Áp dụng kiểu bảng đã chọn cho bảng đang chọn" }
    ,"slides.table.shading": { label: "Tô màu nền", tooltip: "Tô màu nền cho ô, vùng ô đang chọn hoặc cả bảng" }
    ,"slides.table.shadingColor": { label: "Màu nền ô", tooltip: "Áp dụng màu nền đã chọn cho ô hoặc vùng ô đang chọn" }
    ,"slides.table.optHeaderRow": { label: "Hàng tiêu đề", tooltip: "Bật/tắt hàng tiêu đề: chữ đậm và tô màu theo kiểu bảng" }
    ,"slides.table.optTotalRow": { label: "Hàng tổng cộng", tooltip: "Bật/tắt hàng cuối làm hàng tổng cộng" }
    ,"slides.table.optBandedRows": { label: "Hàng sọc", tooltip: "Tô xen kẽ màu nhạt cho các hàng" }
    ,"slides.table.optFirstCol": { label: "Cột đầu tiên", tooltip: "Nhấn mạnh cột đầu tiên: chữ đậm và tô màu" }
    ,"slides.table.optLastCol": { label: "Cột cuối cùng", tooltip: "Nhấn mạnh cột cuối cùng: chữ đậm và tô màu" }
    ,"slides.table.optBandedCols": { label: "Cột sọc", tooltip: "Tô xen kẽ màu nhạt cho các cột" }
    ,"slides.table.alignLeft": { label: "Căn trái", tooltip: "Căn chữ trong ô sang trái" }
    ,"slides.table.alignCenter": { label: "Căn giữa", tooltip: "Căn chữ trong ô vào giữa theo chiều ngang" }
    ,"slides.table.alignRight": { label: "Căn phải", tooltip: "Căn chữ trong ô sang phải" }
    ,"slides.table.alignTop": { label: "Căn trên", tooltip: "Đưa chữ trong ô lên mép trên" }
    ,"slides.table.alignMiddle": { label: "Căn giữa dọc", tooltip: "Đưa chữ trong ô vào giữa theo chiều dọc" }
    ,"slides.table.alignBottom": { label: "Căn dưới", tooltip: "Đưa chữ trong ô xuống mép dưới" }
    ,"slides.table.borders": { label: "Viền bảng", tooltip: "Kẻ hoặc xóa viền cho vùng ô đang chọn hoặc cả bảng" }
    ,"slides.table.bordersAll": { label: "Tất cả đường viền", tooltip: "Kẻ viền quanh mọi ô của vùng chọn (không chọn ô nào thì cả bảng)" }
    ,"slides.table.bordersOutside": { label: "Viền ngoài", tooltip: "Chỉ kẻ khung ngoài của vùng chọn hoặc của cả bảng" }
    ,"slides.table.bordersInside": { label: "Viền trong", tooltip: "Chỉ kẻ các đường ngăn bên trong vùng chọn hoặc cả bảng" }
    ,"slides.table.bordersNone": { label: "Không viền", tooltip: "Xóa đường viền của vùng chọn hoặc của cả bảng" }
    ,"slides.table.distributeRows": { label: "Phân phối đều hàng", tooltip: "Làm các hàng của bảng (hoặc vùng chọn) cao bằng nhau" }
    ,"slides.table.distributeCols": { label: "Phân phối đều cột", tooltip: "Làm các cột của bảng (hoặc vùng chọn) rộng bằng nhau" }
    ,"slides.table.cellSize": { label: "Kích thước ô…", tooltip: "Đặt chiều cao hàng và bề rộng cột của ô đang chọn (cm)" }
    ,"slides.media.autoplay": { label: "Tự động phát", tooltip: "Video hoặc âm thanh tự phát khi trang chiếu hiện ra, không cần bấm" }
    ,"slides.media.loop": { label: "Lặp lại cho đến khi dừng", tooltip: "Phát lại video hoặc âm thanh liên tục cho đến khi dừng hoặc chuyển trang" }
    ,"slides.chart.type": { label: "Đổi kiểu biểu đồ", tooltip: "Đổi biểu đồ đang chọn sang cột, đường, tròn hoặc miền mà vẫn giữ dữ liệu" }
    ,"slides.chart.setType": { label: "Chọn kiểu biểu đồ", tooltip: "Áp dụng kiểu biểu đồ đã chọn cho biểu đồ đang chọn" }
    ,"slides.chart.editData": { label: "Sửa dữ liệu…", tooltip: "Mở hộp thoại sửa tiêu đề, nhãn và giá trị của biểu đồ đang chọn" }
    ,"slides.animation.setType": { label: "Kiểu hiệu ứng", tooltip: "Gán kiểu hiệu ứng cho đối tượng đang chọn" }
    ,"slides.animation.startMenu": { label: "Bắt đầu", tooltip: "Chọn thời điểm bắt đầu: khi nhấp chuột, cùng lúc với hiệu ứng trước hoặc sau hiệu ứng trước" }
    ,"slides.animation.setStart": { label: "Thời điểm bắt đầu", tooltip: "Đặt thời điểm bắt đầu hiệu ứng của đối tượng đang chọn" }
    ,"slides.animation.durationMenu": { label: "Thời lượng", tooltip: "Đặt thời gian chạy hiệu ứng của đối tượng đang chọn" }
    ,"slides.animation.setDuration": { label: "Thời lượng hiệu ứng", tooltip: "Chọn thời lượng chạy hiệu ứng" }
    ,"slides.animation.delayMenu": { label: "Trễ", tooltip: "Đặt thời gian chờ trước khi hiệu ứng bắt đầu" }
    ,"slides.animation.setDelay": { label: "Thời gian trễ", tooltip: "Chọn thời gian chờ trước khi hiệu ứng chạy" }
    ,"slides.animation.painter": { label: "Sao chép hoạt ảnh", tooltip: "Lấy hiệu ứng của đối tượng đang chọn rồi áp cho đối tượng khác (nhấn lần 1 để lấy, chọn đối tượng đích, nhấn lần 2 để dán)" }
    ,"slides.animation.apply": { label: "Hiệu ứng đối tượng", tooltip: "Thiết lập hiệu ứng xuất hiện (Fade In, Fly In, Zoom In) cho đối tượng" }
    ,"slides.animation.pane": { label: "Ngăn hoạt hình", tooltip: "Hiện danh sách mọi hiệu ứng trên trang đang chọn, đổi thứ tự, cách bắt đầu hoặc xóa hiệu ứng" }
    ,"slides.view.normal": { label: "Bình thường", tooltip: "Dạng xem bình thường để chỉnh sửa từng trang chiếu" }
    ,"slides.view.slideSorter": { label: "Bộ sắp xếp trang", tooltip: "Xem toàn bộ trang chiếu dạng lưới và kéo thả để sắp xếp" }
    ,"slides.notes.toggle": { label: "Ghi chú thuyết trình", tooltip: "Bật/tắt khung ghi chú người thuyết trình dưới trang chiếu" }
    ,"slides.view.reading": { label: "Chế độ đọc", tooltip: "Xem toàn bộ trang chiếu để đọc thuận tiện; nhấn Esc để thoát" }
    ,"slides.view.ruler": { label: "Thước", tooltip: "Ẩn hoặc hiện thước căn chỉnh trang chiếu" }
    ,"slides.view.gridlines": { label: "Đường lưới", tooltip: "Ẩn hoặc hiện đường lưới căn chỉnh" }
    ,"slides.view.guides": { label: "Đường hướng dẫn", tooltip: "Ẩn hoặc hiện các đường hướng dẫn căn chỉnh shape kéo được" }
    ,"slides.view.zoomIn": { label: "Phóng to", tooltip: "Tăng tỉ lệ hiển thị trang chiếu" }
    ,"slides.view.zoomOut": { label: "Thu nhỏ", tooltip: "Giảm tỉ lệ hiển thị trang chiếu" }
    ,"slides.view.zoomReset": { label: "100%", tooltip: "Đặt lại tỉ lệ hiển thị 100%" }
    ,"slides.view.fitToWindow": { label: "Vừa cửa sổ", tooltip: "Thu phóng trang chiếu vừa khít cửa sổ làm việc" }
    ,"slides.view.zoomDialog": { label: "Thu phóng…", tooltip: "Đặt phần trăm thu phóng chính xác (50–200%) hoặc vừa cửa sổ" }
    ,"slides.view.newWindow": { label: "Cửa sổ mới", tooltip: "Mở tài liệu trình chiếu trong cửa sổ mới" }
    ,"slides.show.startFromBegin": { label: "Từ đầu", tooltip: "Bắt đầu trình chiếu từ trang đầu tiên (F5)" }
    ,"slides.show.startFromCurrent": { label: "Từ trang này", tooltip: "Trình chiếu từ trang hiện tại (Shift+F5)" }
    ,"slides.show.presenterMode": { label: "Chế độ Presenter", tooltip: "Trình chiếu chế độ Người thuyết trình kèm ghi chú và đồng hồ (Alt+F5)" }
    ,"slides.show.rehearseTimings": { label: "Tập dượt hẹn giờ", tooltip: "Trình chiếu và đo thời gian thật ở mỗi trang, có thể lưu lại làm mốc thời gian" }
    ,"slides.show.setupShow": { label: "Thiết lập trình chiếu", tooltip: "Lặp liên tục đến Esc, trình chiếu không thuyết minh, màu bút/laser" }
    ,"slides.file.printPreview": { label: "Xem trước khi in", tooltip: "Xem trước khi in (Ctrl+F2)" }
    ,"slides.shape.group": { label: "Nhóm đối tượng", tooltip: "Nhóm các đối tượng đang chọn thành một khối (Ctrl+G)" }
    ,"slides.shape.ungroup": { label: "Bỏ nhóm", tooltip: "Tách nhóm đối tượng đang chọn (Ctrl+Shift+G)" }
    ,"slides.arrange.bringToFront": { label: "Đưa lên trên cùng", tooltip: "Đưa đối tượng đang chọn lên trên tất cả đối tượng khác" }
    ,"slides.arrange.bringForward": { label: "Đưa lên trên một lớp", tooltip: "Đưa đối tượng đang chọn lên trên một lớp" }
    ,"slides.arrange.sendBackward": { label: "Đưa xuống dưới một lớp", tooltip: "Đưa đối tượng đang chọn xuống dưới một lớp" }
    ,"slides.arrange.sendToBack": { label: "Đưa xuống dưới cùng", tooltip: "Đưa đối tượng đang chọn xuống dưới tất cả đối tượng khác" }
    ,"slides.arrange.alignLeft": { label: "Căn trái", tooltip: "Căn các đối tượng đang chọn theo mép trái" }
  ,"slides.shape.fill": { label: "Tô màu hình", tooltip: "Tô màu nền cho hình đang chọn" }
  ,"slides.shape.fillColor": { label: "Tô màu", tooltip: "Tô màu nền hình đang chọn (chọn một màu, Không tô màu hoặc Màu khác…)" }
  ,"slides.shape.outline": { label: "Viền hình", tooltip: "Đổi màu, độ dày và kiểu nét viền của hình đang chọn" }
  ,"slides.shape.outlineColor": { label: "Màu viền", tooltip: "Đổi màu viền hình đang chọn" }
  ,"slides.shape.outlineWeight": { label: "Độ dày viền", tooltip: "Đổi độ dày nét viền hình đang chọn (pt)" }
  ,"slides.shape.outlineDash": { label: "Kiểu nét viền", tooltip: "Chọn nét liền, gạch, chấm hoặc gạch chấm cho viền hình" }
  ,"slides.shape.effects": { label: "Hiệu ứng hình", tooltip: "Thêm hoặc bỏ đổ bóng cho hình đang chọn" }
  ,"slides.shape.shadow": { label: "Đổ bóng", tooltip: "Đổ bóng cho hình đang chọn theo hướng đã chọn" }
  ,"slides.shape.sizeDialog": { label: "Kích thước và vị trí…", tooltip: "Mở hộp thoại đặt chiều rộng, chiều cao và góc xoay chính xác của hình" }
  ,"slides.arrange.rotate": { label: "Xoay", tooltip: "Xoay hoặc lật hình đang chọn" }
  ,"slides.arrange.rotateRight90": { label: "Xoay phải 90°", tooltip: "Xoay hình đang chọn 90° theo chiều kim đồng hồ" }
  ,"slides.arrange.rotateLeft90": { label: "Xoay trái 90°", tooltip: "Xoay hình đang chọn 90° ngược chiều kim đồng hồ" }
  ,"slides.arrange.flipHorizontal": { label: "Lật ngang", tooltip: "Lật hình đang chọn theo chiều ngang" }
  ,"slides.arrange.flipVertical": { label: "Lật dọc", tooltip: "Lật hình đang chọn theo chiều dọc" }
    ,"slides.arrange.alignCenter": { label: "Căn giữa (ngang)", tooltip: "Căn các đối tượng đang chọn giữa theo chiều ngang" }
    ,"slides.arrange.alignRight": { label: "Căn phải", tooltip: "Căn các đối tượng đang chọn theo mép phải" }
    ,"slides.arrange.alignTop": { label: "Căn trên", tooltip: "Căn các đối tượng đang chọn theo mép trên" }
    ,"slides.arrange.alignMiddle": { label: "Căn giữa (dọc)", tooltip: "Căn các đối tượng đang chọn giữa theo chiều dọc" }
    ,"slides.arrange.alignBottom": { label: "Căn dưới", tooltip: "Căn các đối tượng đang chọn theo mép dưới" }
    ,"slides.arrange.distributeHorizontal": { label: "Phân phối đều ngang", tooltip: "Chia đều khoảng cách ngang giữa các đối tượng (từ 3 đối tượng trở lên)" }
    ,"slides.arrange.distributeVertical": { label: "Phân phối đều dọc", tooltip: "Chia đều khoảng cách dọc giữa các đối tượng (từ 3 đối tượng trở lên)" }
    ,"slides.arrange.alignToSlide": { label: "Căn theo trang chiếu", tooltip: "Bật: căn theo toàn bộ khung trang chiếu. Tắt: căn theo khung các đối tượng đang chọn" }
    ,"slides.text.vAlignTop": { label: "Căn lề trên", tooltip: "Căn văn bản lên đầu khung chữ" }
    ,"slides.text.vAlignMiddle": { label: "Căn giữa (dọc)", tooltip: "Căn văn bản giữa khung chữ theo chiều dọc" }
    ,"slides.text.vAlignBottom": { label: "Căn lề dưới", tooltip: "Căn văn bản xuống đáy khung chữ" }
    ,"slides.text.directionHorizontal": { label: "Ngang", tooltip: "Văn bản nằm ngang (mặc định)" }
    ,"slides.text.directionVertical": { label: "Xoay chữ 90°", tooltip: "Xoay toàn bộ văn bản 90°" }
    ,"slides.text.directionVertical270": { label: "Xoay chữ 270°", tooltip: "Xoay toàn bộ văn bản 270°" }
    ,"slides.text.directionStacked": { label: "Xếp chồng", tooltip: "Xếp chồng từng ký tự theo chiều dọc, không xoay" }
    ,"slides.nav.firstSlide": { label: "Trang đầu tiên", tooltip: "Về trang chiếu đầu tiên (Ctrl+Home)" }
    ,"slides.nav.lastSlide": { label: "Trang cuối cùng", tooltip: "Đến trang chiếu cuối cùng (Ctrl+End)" }
    ,"slides.nav.prevSlide": { label: "Trang trước", tooltip: "Về trang chiếu trước (Page Up)" }
    ,"slides.nav.nextSlide": { label: "Trang sau", tooltip: "Đến trang chiếu sau (Page Down)" }
    ,"slides.text.bold": { label: "Đậm", tooltip: "Chữ đậm (Ctrl+B)" }
    ,"slides.text.italic": { label: "Nghiêng", tooltip: "Chữ nghiêng (Ctrl+I)" }
    ,"slides.text.underline": { label: "Gạch chân", tooltip: "Gạch chân chữ (Ctrl+U)" }
    ,"slides.text.strike": { label: "Gạch ngang", tooltip: "Gạch ngang chữ" }
  ,"slides.text.shadow": { label: "Đổ bóng chữ", tooltip: "Đổ bóng cho chữ đang chọn (bật/tắt)" }
  ,"slides.text.columns": { label: "Cột", tooltip: "Chia văn bản trong khung chữ thành 1, 2 hoặc 3 cột" }
  ,"slides.text.columnsOne": { label: "Một cột", tooltip: "Văn bản chạy một cột (mặc định)" }
  ,"slides.text.columnsTwo": { label: "Hai cột", tooltip: "Chia văn bản trong khung chữ thành hai cột" }
  ,"slides.text.columnsThree": { label: "Ba cột", tooltip: "Chia văn bản trong khung chữ thành ba cột" }
    ,"slides.text.clearFormat": { label: "Xóa định dạng", tooltip: "Xóa định dạng chữ, giữ nguyên nội dung" }
    ,"slides.font.family": { label: "Phông chữ", tooltip: "Chọn phông chữ" }
    ,"slides.font.size": { label: "Cỡ chữ", tooltip: "Chọn cỡ chữ" }
    ,"slides.font.grow": { label: "Tăng cỡ chữ", tooltip: "Tăng cỡ chữ" }
    ,"slides.font.shrink": { label: "Giảm cỡ chữ", tooltip: "Giảm cỡ chữ" }
    ,"slides.color.text": { label: "Màu chữ", tooltip: "Đổi màu chữ" }
    ,"slides.color.highlight": { label: "Màu nền chữ", tooltip: "Tô màu nền văn bản" }
    ,"slides.list.bullet": { label: "Dấu đầu dòng", tooltip: "Tạo danh sách dấu đầu dòng" }
    ,"slides.list.numbered": { label: "Đánh số", tooltip: "Tạo danh sách đánh số thứ tự" }
    ,"slides.para.alignLeft": { label: "Căn trái", tooltip: "Căn lề trái (Ctrl+L)" }
    ,"slides.para.alignCenter": { label: "Căn giữa", tooltip: "Căn lề giữa (Ctrl+E)" }
    ,"slides.para.alignRight": { label: "Căn phải", tooltip: "Căn lề phải (Ctrl+R)" }
    ,"slides.para.justify": { label: "Căn đều", tooltip: "Căn đều hai bên (Ctrl+J)" }
    ,"slides.para.indentInc": { label: "Thụt lề", tooltip: "Tăng thụt lề đoạn văn" }
    ,"slides.para.indentDec": { label: "Giảm thụt lề", tooltip: "Giảm thụt lề đoạn văn" }
    ,"slides.para.lineSpacing": { label: "Giãn dòng", tooltip: "Chọn khoảng cách dòng 1.0 / 1.5 / 2.0" }
    ,"slides.help.open": { label: "Trợ giúp", tooltip: "Mở hướng dẫn sử dụng (F1)" }

    ,// 3T Doc Commands
    "writer.text.bold": { label: "Đậm", tooltip: "Chữ đậm (Ctrl+B)" },
    "writer.text.italic": { label: "Nghiêng", tooltip: "Chữ nghiêng (Ctrl+I)" },
    "writer.text.underline": { label: "Gạch chân", tooltip: "Gạch chân chữ (Ctrl+U)" },
    "writer.text.strike": { label: "Gạch ngang", tooltip: "Gạch ngang chữ" },
    "writer.font.grow": { label: "Tăng cỡ chữ", tooltip: "Tăng cỡ chữ nhanh (Ctrl+Shift+>)" },
    "writer.font.shrink": { label: "Giảm cỡ chữ", tooltip: "Giảm cỡ chữ nhanh (Ctrl+Shift+<)" },
    "writer.font.grow1pt": { label: "Tăng cỡ chữ 1 điểm", tooltip: "Tăng cỡ chữ thêm 1 điểm (Ctrl+])" },
    "writer.font.shrink1pt": { label: "Giảm cỡ chữ 1 điểm", tooltip: "Giảm cỡ chữ đi 1 điểm (Ctrl+[)" },
    "writer.text.subscript": { label: "Chỉ số dưới", tooltip: "Chỉ số dưới X₂ (Ctrl+=)" },
    "writer.text.superscript": { label: "Chỉ số trên", tooltip: "Chỉ số trên X² (Ctrl+Shift++)" },
    "writer.text.clearFormat": { label: "Xóa định dạng", tooltip: "Xóa toàn bộ định dạng về mặc định (Ctrl+Space)" },
    "writer.font.family": { label: "Phông chữ", tooltip: "Chọn phông chữ" },
    "writer.format.fontDialog": { label: "Hộp thoại Phông chữ", tooltip: "Mở hộp thoại Phông chữ (Ctrl+D)" },
    "writer.font.size": { label: "Cỡ chữ", tooltip: "Chọn cỡ chữ (Ctrl+Shift+P)" },
    "writer.style.apply": { label: "Kiểu dáng", tooltip: "Áp dụng kiểu đoạn văn (Bình thường, Tiêu đề 1, 2, 3, Trích dẫn, Nhấn mạnh)" },
    "writer.style.gallery": { label: "Thư viện kiểu", tooltip: "Mở thư viện kiểu định dạng trực quan (Styles Gallery)" },
    "writer.styles.pane": { label: "Ngăn Kiểu", tooltip: "Mở hoặc đóng ngăn Kiểu (Ctrl+Alt+Shift+S)" },
    "writer.styles.create": { label: "Tạo kiểu mới", tooltip: "Tạo kiểu đoạn văn từ vùng chọn hiện tại" },
    "writer.design.themeGallery": { label: "Chủ đề tài liệu", tooltip: "Chọn phối màu và phông chữ cho nội dung tài liệu; không đổi giao diện ứng dụng" },
    "writer.color.text": { label: "Màu chữ", tooltip: "Đổi màu phông chữ" },
    "writer.color.highlight": { label: "Màu nền chữ", tooltip: "Tô màu nền văn bản (Ctrl+Alt+H)" },
    "writer.format.textEffects": { label: "Hiệu ứng chữ", tooltip: "Thêm hiệu ứng viền chữ, bóng đổ và phát sáng" },
    "writer.format.textOutline": { label: "Viền chữ", tooltip: "Bật hoặc tùy chỉnh viền chữ" },
    "writer.format.textShadow": { label: "Bóng đổ", tooltip: "Bật hoặc tùy chỉnh bóng đổ" },
    "writer.format.textGlow": { label: "Phát sáng", tooltip: "Bật hoặc tùy chỉnh hiệu ứng phát sáng" },
    "writer.format.clearTextEffects": { label: "Xóa hiệu ứng chữ", tooltip: "Xóa toàn bộ hiệu ứng viền, bóng và phát sáng" },
    "writer.para.alignLeft": { label: "Căn trái", tooltip: "Căn lề trái (Ctrl+L)" },
    "writer.para.alignCenter": { label: "Căn giữa", tooltip: "Căn lề giữa (Ctrl+E)" },
    "writer.para.alignRight": { label: "Căn phải", tooltip: "Căn lề phải (Ctrl+R)" },
    "writer.para.justify": { label: "Căn đều", tooltip: "Căn đều hai bên (Ctrl+J)" },
    "writer.para.spacing1": { label: "Giãn dòng 1.0", tooltip: "Khoảng cách dòng 1.0 (Ctrl+1)" },
    "writer.para.spacing15": { label: "Giãn dòng 1.5", tooltip: "Khoảng cách dòng 1.5 (Ctrl+5)" },
    "writer.para.spacing2": { label: "Giãn dòng 2.0", tooltip: "Khoảng cách dòng 2.0 (Ctrl+2)" },
    "writer.para.spacingBefore": { label: "Khoảng trước đoạn", tooltip: "Khoảng cách trước đoạn văn (đơn vị pt)" },
    "writer.para.spacingAfter": { label: "Khoảng sau đoạn", tooltip: "Khoảng cách sau đoạn văn (đơn vị pt)" },
    "writer.para.firstLineIndent": { label: "Thụt đầu dòng", tooltip: "Đặt khoảng thụt của dòng đầu đoạn văn" },
    "writer.list.bullet": { label: "Dấu đầu dòng", tooltip: "Tạo danh sách dấu chấm tròn (Ctrl+Shift+L)" },
    "writer.list.numbered": { label: "Đánh số", tooltip: "Tạo danh sách đánh số thứ tự" },
    "writer.list.none": { label: "Không", tooltip: "Bỏ dấu đầu dòng và đánh số khỏi đoạn đang chọn" },
    "writer.listGallery.none": { label: "Không" },
    "writer.listGallery.bulletDisc": { label: "•  Dấu chấm tròn" },
    "writer.listGallery.bulletSquare": { label: "▪  Ô vuông" },
    "writer.listGallery.bulletDash": { label: "–  Dấu gạch" },
    "writer.listGallery.bulletArrow": { label: "→  Mũi tên" },
    "writer.listGallery.numberDecimalPeriod": { label: "1.  2.  3." },
    "writer.listGallery.numberDecimalParen": { label: "1)  2)  3)" },
    "writer.listGallery.numberLowerAlphaParen": { label: "a)  b)  c)" },
    "writer.listGallery.numberLowerRomanPeriod": { label: "i.  ii.  iii." },
    "writer.listGallery.numberUpperAlphaPeriod": { label: "A.  B.  C." },
    "writer.list.restartNumbering": { label: "Đánh số lại từ 1", tooltip: "Bắt đầu lại việc đánh số thứ tự từ 1" },
    "writer.list.continueNumbering": { label: "Tiếp tục đánh số", tooltip: "Tiếp tục đánh số từ danh sách trước đó" },
    "writer.para.multilevelList": { label: "Danh sách đa cấp", tooltip: "Danh sách nhiều cấp: 1. / 1.1. / 1.1.1., 1. / a. / i., hoặc Điều / Khoản / Điểm (NĐ 30)" },
    "writer.para.defineMultilevelList": { label: "Định nghĩa danh sách đa cấp mới", tooltip: "Tùy chỉnh định dạng và thụt lề của chín cấp danh sách" },
    "writer.para.indentInc": { label: "Thụt lề", tooltip: "Tăng khoảng cách thụt lề đoạn văn (Ctrl+M)" },
    "writer.para.indentDec": { label: "Giảm thụt lề", tooltip: "Giảm khoảng cách thụt lề đoạn văn (Ctrl+Shift+M)" },
    "writer.para.moveUp": { label: "Di chuyển đoạn lên", tooltip: "Di chuyển đoạn văn lên trên (Alt+Shift+Up)" },
    "writer.para.moveDown": { label: "Di chuyển đoạn xuống", tooltip: "Di chuyển đoạn văn xuống dưới (Alt+Shift+Down)" },
    "writer.style.normal": { label: "Kiểu Bình thường", tooltip: "Áp dụng kiểu Bình thường (Ctrl+Shift+N)" },
    "writer.style.heading1": { label: "Tiêu đề 1", tooltip: "Áp dụng kiểu Tiêu đề 1 chuẩn cho tài liệu mới (Ctrl+Alt+1)" },
    "writer.style.heading2": { label: "Tiêu đề 2", tooltip: "Áp dụng kiểu Tiêu đề 2 chuẩn cho tài liệu mới (Ctrl+Alt+2)" },
    "writer.style.heading3": { label: "Tiêu đề 3", tooltip: "Áp dụng kiểu Tiêu đề 3 chuẩn cho tài liệu mới (Ctrl+Alt+3)" },
    "writer.text.changeCase": { label: "Đổi chữ hoa/thường", tooltip: "Chuyển đổi chữ hoa / thường / Tiêu đề (Shift+F3)" },
    "writer.text.changeCaseDialog": { label: "Hộp thoại Đổi chữ hoa/thường…", tooltip: "Mở hộp thoại Đổi chữ hoa/thường (chữ hoa đầu câu, in hoa, chữ thường, viết hoa từng từ, bật/tắt)" },
    "writer.para.sort": { label: "Sắp xếp", tooltip: "Sắp xếp danh sách hoặc đoạn văn theo A–Z" },
    "writer.para.showFormattingMarks": { label: "Hiện/ẩn ký tự định dạng", tooltip: "Hiện hoặc ẩn dấu đoạn và xuống dòng (Ctrl+*)" },
    "writer.para.shading": { label: "Tô nền đoạn", tooltip: "Tô màu nền đoạn văn hoặc ô bảng" },
    "writer.para.borders": { label: "Viền đoạn", tooltip: "Chọn viền đoạn văn hoặc ô bảng" },
    "writer.table.insert": { label: "Bảng biểu", tooltip: "Chèn bảng mới vào văn bản" },
    "writer.table.quickTables": { label: "Bảng dựng sẵn", tooltip: "Chèn bảng dựng sẵn như lịch, danh sách công việc hoặc ma trận phân tích" },
    "writer.table.toText": { label: "Bảng thành văn bản", tooltip: "Chuyển bảng đang chọn thành văn bản thường theo dấu phân cách" },
    "writer.table.insertRowAbove": { label: "Chèn hàng phía trên", tooltip: "Chèn một hàng mới ngay phía trên hàng hiện tại" },
    "writer.table.insertRowBelow": { label: "Chèn hàng phía dưới", tooltip: "Chèn một hàng mới ngay phía dưới hàng hiện tại" },
    "writer.table.insertColLeft": { label: "Chèn cột bên trái", tooltip: "Chèn một cột mới bên trái cột hiện tại" },
    "writer.table.insertColRight": { label: "Chèn cột bên phải", tooltip: "Chèn một cột mới bên phải cột hiện tại" },
    "writer.table.deleteRow": { label: "Xóa hàng", tooltip: "Xóa hàng đang chọn trong bảng" },
    "writer.table.deleteCol": { label: "Xóa cột", tooltip: "Xóa cột đang chọn trong bảng" },
    "writer.table.deleteTable": { label: "Xóa bảng", tooltip: "Xóa toàn bộ bảng hiện tại" },
    "writer.table.mergeCells": { label: "Gộp ô", tooltip: "Gộp các ô đang chọn thành một ô duy nhất" },
    "writer.table.splitCells": { label: "Tách ô", tooltip: "Tách ô đang chọn thành nhiều ô" },
    "writer.table.distributeRows": { label: "Phân bố đều hàng", tooltip: "Đặt chiều cao các hàng bằng nhau" },
    "writer.table.distributeCols": { label: "Phân bố đều cột", tooltip: "Đặt chiều rộng các cột bằng nhau" },
    "writer.table.autoFitContents": { label: "Vừa nội dung", tooltip: "Tự động vừa bảng theo nội dung ô" },
    "writer.table.autoFitWindow": { label: "Vừa cửa sổ", tooltip: "Tự động mở rộng bảng vừa chiều rộng trang" },
    "writer.table.alignTop": { label: "Căn đỉnh ô", tooltip: "Căn văn bản lên mép trên của ô" },
    "writer.table.alignMiddle": { label: "Căn giữa dọc ô", tooltip: "Căn văn bản vào giữa theo chiều dọc của ô" },
    "writer.table.alignBottom": { label: "Căn đáy ô", tooltip: "Căn văn bản xuống mép dưới của ô" },
    "writer.table.selectCell": { label: "Chọn ô", tooltip: "Chọn toàn bộ ô hiện tại" },
    "writer.table.selectRow": { label: "Chọn hàng", tooltip: "Chọn toàn bộ hàng hiện tại" },
    "writer.table.selectCol": { label: "Chọn cột", tooltip: "Chọn toàn bộ cột hiện tại" },
    "writer.table.selectTable": { label: "Chọn bảng", tooltip: "Chọn toàn bộ bảng" },
    "writer.table.cellBg": { label: "Tô màu ô", tooltip: "Đổi màu nền cho các ô đang chọn trong bảng" },
    "writer.table.borders": { label: "Đường viền bảng", tooltip: "Tùy chỉnh kiểu và độ dày đường viền bảng" },
    "writer.table.bordersStyle": { label: "Kiểu viền…", tooltip: "Chọn kiểu nét (liền, đứt, chấm, đôi), độ dày, màu và vùng áp dụng cho viền bảng" },
    "writer.table.bordersAll": { label: "Tất cả đường viền", tooltip: "Hiển thị đường viền quanh mọi ô" },
    "writer.table.bordersOutside": { label: "Viền ngoài", tooltip: "Chỉ hiển thị đường viền bao quanh vùng ô" },
    "writer.table.bordersInside": { label: "Viền trong", tooltip: "Chỉ hiển thị đường viền bên trong vùng ô" },
    "writer.table.bordersNone": { label: "Không viền", tooltip: "Ẩn đường viền của vùng ô" },
    "writer.table.viewGridlines": { label: "Xem đường lưới", tooltip: "Ẩn hoặc hiện đường lưới mờ của các bảng không viền" },
    "writer.table.toggleHeaderRow": { label: "Hàng tiêu đề", tooltip: "Bật hoặc tắt định dạng hàng tiêu đề bảng" },
    "writer.table.toggleBandedRows": { label: "Hàng xen kẽ", tooltip: "Bật hoặc tắt màu xen kẽ giữa các hàng trong bảng" },
    "writer.table.toggleFirstColumn": { label: "Cột đầu", tooltip: "Bật hoặc tắt chữ đậm cho cột đầu tiên của bảng" },
    "writer.table.toggleLastColumn": { label: "Cột cuối", tooltip: "Bật hoặc tắt chữ đậm cho cột cuối cùng của bảng" },
    "writer.table.toggleBandedColumns": { label: "Cột xen kẽ", tooltip: "Bật hoặc tắt màu xen kẽ giữa các cột trong bảng" },
    "writer.table.splitTable": { label: "Tách bảng", tooltip: "Tách bảng hiện tại thành hai bảng tại hàng đang chọn" },
    "writer.table.textDirection": { label: "Hướng văn bản", tooltip: "Xoay hướng văn bản trong ô bảng (ngang, xoay 90°, xoay 270°)" },
    "writer.table.properties": { label: "Thuộc tính bảng", tooltip: "Mở hộp thoại thiết lập căn lề, thụt lề, độ cao hàng và lề ô của bảng" },
    "writer.table.stylesGallery": { label: "Kiểu bảng", tooltip: "Mở thư viện kiểu dáng bảng để áp dụng định dạng phối màu chuyên nghiệp" },
    "writer.table.formula": { label: "Công thức", tooltip: "Chèn công thức tính toán vào ô bảng (=SUM(ABOVE), =SUM(LEFT)...)" },
    "writer.table.sort": { label: "Sắp xếp bảng", tooltip: "Sắp xếp dữ liệu các hàng trong bảng theo thứ tự A–Z" },
    "writer.arrange.group": { label: "Nhóm", tooltip: "Nhóm các hình khối đang chọn thành một khối (Ctrl+G)" },
    "writer.arrange.ungroup": { label: "Bỏ nhóm", tooltip: "Tách nhóm hình khối đang chọn (Ctrl+Shift+G)" },
    "writer.image.insert": { label: "Hình ảnh", tooltip: "Chèn hình ảnh từ máy tính" },
    "writer.image.resize": { label: "Đổi kích thước ảnh", tooltip: "Thay đổi kích thước và tỷ lệ ảnh" },
    "writer.image.wrap": { label: "Ngắt dòng văn bản", tooltip: "Tùy chọn ngắt dòng chữ quanh ảnh" },
    "writer.image.crop": { label: "Cắt ảnh", tooltip: "Cắt bớt các cạnh ngoài của hình ảnh (Crop)" },
    "writer.image.border": { label: "Viền ảnh", tooltip: "Đặt viền cho hình ảnh: kiểu nét (liền, đứt, chấm, đôi), độ dày và màu, hoặc bỏ viền" },
    "writer.image.corrections": { label: "Độ sáng & Tương phản", tooltip: "Điều chỉnh độ sáng và tương phản của hình ảnh" },
    "writer.image.changePicture": { label: "Đổi ảnh khác", tooltip: "Thay thế ảnh hiện tại bằng một tệp ảnh khác nhưng giữ nguyên bố cục" },
    "writer.image.resetPicture": { label: "Đặt lại ảnh", tooltip: "Khôi phục ảnh về trạng thái kích thước và màu sắc ban đầu" },
    "writer.image.compress": { label: "Nén ảnh", tooltip: "Giảm dung lượng tệp ảnh để tối ưu kích thước tài liệu" },
    "writer.shape.insert": { label: "Hình khối", tooltip: "Chèn hình khối (chữ nhật, hình tròn, mũi tên, sao, trái tim, đường thẳng...)" },
    "writer.diagram.insert": { label: "Sơ đồ", tooltip: "Chèn sơ đồ quy trình, chu trình hoặc phân cấp" },
    "writer.chart.insert": { label: "Biểu đồ", tooltip: "Chèn biểu đồ minh họa dữ liệu" },
    "writer.insert.coverPage": { label: "Trang bìa", tooltip: "Mở thư viện 4 mẫu trang bìa hành chính và báo cáo để chèn vào đầu tài liệu" },
    "writer.insert.removeCoverPage": { label: "Gỡ trang bìa", tooltip: "Xóa trang bìa và ngắt trang kèm theo khỏi tài liệu" },
    "writer.page.break": { label: "Ngắt trang", tooltip: "Ngắt sang trang mới (Ctrl+Enter)" },
    "writer.page.blank": { label: "Trang trắng", tooltip: "Chèn một trang trắng hoàn toàn tại vị trí con trỏ" },
    "writer.header.insert": { label: "Đầu trang", tooltip: "Mở thư viện mẫu Đầu trang để chèn và soạn tiếp" },
    "writer.footer.insert": { label: "Chân trang", tooltip: "Mở thư viện mẫu Chân trang để chèn và soạn tiếp" },
    "writer.insert.textbox": { label: "Hộp văn bản", tooltip: "Chèn khung có kích thước khởi tạo chuẩn; kéo góc để đổi cỡ" },
    "writer.insert.wordart": { label: "Chữ nghệ thuật", tooltip: "Chèn chữ nghệ thuật với viền, đổ bóng hoặc gradient tại vị trí con trỏ" },
    "writer.format.dropCap": { label: "Chữ đầu đoạn", tooltip: "Phóng to chữ cái đầu đoạn văn (Drop Cap)" },
    "writer.insert.dateTime": { label: "Ngày & Giờ", tooltip: "Chèn ngày giờ hiện tại tại vị trí con trỏ" },
    "writer.insert.equation": { label: "Phương trình", tooltip: "Chèn phương trình toán học tại con trỏ (Alt+=)" },
    "writer.equation.dialog.title": "Phương trình — Doc",
    "writer.equation.dialog.instructions": "Nhập dạng tuyến tính và xem MathML ngay bên cạnh. Dùng a/b, x^2, x_1, \\sqrt(x), hoặc gõ \\alpha rồi nhấn Space.",
    "writer.equation.dialog.linearFormat": "Dạng tuyến tính",
    "writer.equation.dialog.linearHint": "Ví dụ: a/b + x^2 = \\sqrt(y). Ctrl+Enter để chèn.",
    "writer.equation.dialog.preview": "Xem trước",
    "writer.equation.dialog.insert": "Chèn vào tài liệu",
    "writer.equation.dialog.structures": "Cấu trúc phương trình",
    "writer.equation.dialog.symbols": "Ký hiệu toán học",
    "writer.equation.structure.fraction": "Phân số",
    "writer.equation.structure.superscript": "Chỉ số trên",
    "writer.equation.structure.subscript": "Chỉ số dưới",
    "writer.equation.structure.squareRoot": "Căn bậc hai",
    "writer.equation.structure.nthRoot": "Căn bậc n",
    "writer.equation.structure.integral": "Tích phân",
    "writer.equation.structure.sum": "Tổng",
    "writer.equation.structure.product": "Tích",
    "writer.equation.structure.brackets": "Ngoặc",
    "writer.equation.structure.matrix2": "Ma trận 2 × 2",
    "writer.equation.structure.matrix3": "Ma trận 3 × 3",
    "writer.insert.symbol": { label: "Ký hiệu", tooltip: "Chèn ký tự đặc biệt tại vị trí con trỏ" },
    "writer.insert.bookmark": { label: "Đánh dấu", tooltip: "Đánh dấu vị trí trong tài liệu để nhảy tới sau" },
    "writer.insert.crossReference": { label: "Tham chiếu chéo", tooltip: "Chèn liên kết nội bộ tới tiêu đề hoặc đánh dấu; khi lưu DOCX, liên kết được xuất thành trường REF" },
    "writer.comment.insert": { label: "Thêm nhận xét", tooltip: "Thêm nhận xét vào đoạn văn bản đang chọn (Ctrl+Alt+M)" },
    "writer.review.commentPrevious": { label: "Nhận xét trước", tooltip: "Nhảy tới nhận xét trước đó" },
    "writer.review.commentNext": { label: "Nhận xét sau", tooltip: "Nhảy tới nhận xét tiếp theo" },
    "writer.review.commentDelete": { label: "Xóa nhận xét", tooltip: "Xóa nhận xét đang chọn" },
    "writer.review.commentResolve": { label: "Đã xử lý", tooltip: "Đánh dấu hoặc mở lại nhận xét đang chọn" },
    "writer.review.commentReply": { label: "Trả lời nhận xét", tooltip: "Trả lời nhận xét đang chọn" },
    "writer.trackChanges.toggle": { label: "Theo dõi thay đổi", tooltip: "Bật/tắt đánh dấu nội dung thêm và xóa (Ctrl+Shift+E)" },
    "writer.trackChanges.previous": { label: "Thay đổi trước", tooltip: "Nhảy tới thay đổi trước đó" },
    "writer.trackChanges.next": { label: "Thay đổi sau", tooltip: "Nhảy tới thay đổi tiếp theo" },
    "writer.trackChanges.acceptOne": { label: "Chấp nhận một", tooltip: "Chấp nhận thay đổi đang chọn" },
    "writer.trackChanges.rejectOne": { label: "Từ chối một", tooltip: "Từ chối thay đổi đang chọn" },
    "writer.trackChanges.acceptAll": { label: "Chấp nhận thay đổi", tooltip: "Chấp nhận toàn bộ thay đổi trong tài liệu" },
    "writer.trackChanges.rejectAll": { label: "Từ chối thay đổi", tooltip: "Từ chối toàn bộ thay đổi trong tài liệu" },
    "writer.review.compare": { label: "So sánh tài liệu", tooltip: "Chọn tài liệu đã sửa và tạo tài liệu mới có đánh dấu đoạn chèn/xóa" },
    "writer.review.combine": { label: "Gộp tài liệu", tooltip: "Gộp khác biệt của tài liệu được chọn thành các thay đổi có thể duyệt" },
    "writer.review.restrictEditing": { label: "Hạn chế chỉnh sửa", tooltip: "Chỉ cho phép theo dõi thay đổi hoặc đặt tài liệu chỉ đọc; mật khẩu chỉ dùng để bỏ bảo vệ" },
    "writer.trackChanges.displayMode": { label: "Chế độ hiển thị thay đổi", tooltip: "Chọn chế độ hiển thị: Đánh dấu đơn giản, Tất cả đánh dấu, Không đánh dấu, Bản gốc" },
    "writer.trackChanges.displaySimple": { label: "Đánh dấu đơn giản", tooltip: "Hiển thị văn bản sạch kèm vạch đỏ ở lề" },
    "writer.trackChanges.displayAll": { label: "Tất cả đánh dấu", tooltip: "Hiển thị chi tiết toàn bộ nội dung thêm và xóa" },
    "writer.trackChanges.displayNone": { label: "Không đánh dấu", tooltip: "Xem tài liệu đã áp dụng các thay đổi" },
    "writer.trackChanges.displayOriginal": { label: "Bản gốc", tooltip: "Xem tài liệu ban đầu trước khi sửa đổi" },
    "writer.trackChanges.showMarkup": { label: "Hiển thị đánh dấu", tooltip: "Chọn nội dung đánh dấu và bong bóng hiển thị trên tài liệu" },
    "writer.trackChanges.balloons": { label: "Bong bóng", tooltip: "Chọn cách hiển thị bản sửa và chú thích trong bong bóng hoặc trong dòng" },
    "writer.trackChanges.balloonsMode": { label: "Chế độ bong bóng", tooltip: "Chuyển chế độ hiển thị bong bóng theo dõi thay đổi" },
    "writer.trackChanges.balloonsRevisions": { label: "Hiện bản sửa trong bong bóng", tooltip: "Hiển thị các bản sửa đổi trong bong bóng ở lề phải" },
    "writer.trackChanges.balloonsInline": { label: "Hiện tất cả bản sửa trong dòng", tooltip: "Hiển thị tất cả bản sửa đổi trực tiếp trong dòng văn bản" },
    "writer.trackChanges.balloonsCommentsOnly": { label: "Chỉ hiện chú thích và định dạng trong bong bóng", tooltip: "Chỉ hiển thị chú thích và định dạng trong bong bóng lề phải, bản sửa hiển thị trong dòng" },
    "writer.file.markAsFinal": { label: "Đánh dấu là cuối cùng", tooltip: "Đánh dấu tài liệu là bản cuối cùng và chuyển sang chế độ chỉ đọc để ngăn chỉnh sửa vô ý" },
    "writer.review.wordCount": { label: "Đếm từ", tooltip: "Xem số từ, ký tự, đoạn văn và dòng của tài liệu" },
    "writer.review.toggleSpellCheck": { label: "Kiểm tra chính tả", tooltip: "Bật hoặc tắt gạch đỏ kiểm tra chính tả tiếng Việt" },
    "writer.help.open": { label: "Trợ giúp", tooltip: "Mở hướng dẫn sử dụng (F1)" },
    "writer.page.margins": { label: "Căn lề", tooltip: "Thiết lập lề tiêu chuẩn văn bản Việt Nam" },
    "writer.page.orientation": { label: "Hướng giấy", tooltip: "Khổ giấy dọc hoặc ngang" },
    "writer.page.size": { label: "Khổ giấy", tooltip: "Chọn khổ A4, Letter, v.v." },
    "writer.table.fromText": { label: "Văn bản thành bảng", tooltip: "Chuyển các đoạn đang chọn thành bảng, tách ô theo dấu phân cách" },
    "writer.page.setupDialog": { label: "Thiết lập trang…", tooltip: "Cấu hình lề giấy, hướng in, khổ giấy A4 và bố cục phân đoạn" },
    "writer.page.columns": { label: "Cột", tooltip: "Chia văn bản thành nhiều cột (1, 2, 3 cột hoặc tùy chỉnh)" },
    "writer.format.paragraphDialog": { label: "Đoạn văn…", tooltip: "Căn lề, thụt lề, khoảng cách đoạn và giãn dòng trong một hộp thoại" },
    "writer.format.tabStops": { label: "Dừng tab…", tooltip: "Đặt vị trí tab, căn chữ và ký tự dẫn cho đoạn văn" },
    "writer.paragraph.tabStops": { label: "Dừng tab…", tooltip: "Đặt vị trí tab, căn chữ và ký tự dẫn cho đoạn văn" },
    "writer.page.columns1": { label: "1 cột", tooltip: "Định dạng toàn bộ văn bản thành một cột kiểu mặc định" },
    "writer.page.columns2": { label: "2 cột", tooltip: "Chia nội dung văn bản thành 2 cột đều nhau" },
    "writer.page.columns3": { label: "3 cột", tooltip: "Chia nội dung văn bản thành 3 cột đều nhau" },
    "writer.break.column": { label: "Ngắt cột", tooltip: "Chuyển nội dung sau con trỏ sang cột kế tiếp" },
    "writer.section.nextPage": { label: "Ngắt mục — Trang kế tiếp", tooltip: "Bắt đầu mục mới trên trang kế tiếp với thiết lập trang riêng" },
    "writer.section.continuous": { label: "Ngắt mục — Liên tục", tooltip: "Bắt đầu mục mới tại vị trí hiện tại với thiết lập trang riêng" },
    "writer.section.evenPage": { label: "Ngắt mục — Trang chẵn", tooltip: "Bắt đầu mục mới trên trang chẵn kế tiếp" },
    "writer.section.oddPage": { label: "Ngắt mục — Trang lẻ", tooltip: "Bắt đầu mục mới trên trang lẻ kế tiếp" },
    "writer.section.options": { label: "Đầu trang và chân trang theo mục", tooltip: "Thiết lập liên kết đầu trang, chân trang và trang đầu cho mục hiện tại" },
    "writer.section.linkToPrevious": { label: "Liên kết với mục trước", tooltip: "Dùng đầu trang và chân trang của mục trước" },
    "writer.section.differentFirstPage": { label: "Trang đầu khác biệt", tooltip: "Dùng đầu trang và chân trang riêng cho trang đầu" },
    "writer.section.differentOddEven": { label: "Trang chẵn và lẻ khác nhau", tooltip: "Dùng đầu trang và chân trang riêng cho trang chẵn và trang lẻ" },
    "writer.pageNumber.format": { label: "Định dạng số trang", tooltip: "Tiếp tục hoặc đặt lại số trang trong mục hiện tại" },
    "writer.section.delete": { label: "Xóa ngắt mục", tooltip: "Xóa ngắt mục đang chọn" },
    "writer.layout.sectionOptions": { label: "Tùy chọn mục", tooltip: "Thiết lập đầu trang, chân trang và số trang cho mục hiện tại" },
    "writer.layout.lineNumbers": { label: "Danh số dòng", tooltip: "Danh số dòng khi lưu tài liệu: Không có, Liên tục, Mỗi trang, Mỗi mục" },
    "writer.page.watermark": { label: "Hình mờ", tooltip: "Thiết lập hoặc xóa hình mờ văn bản (Dự thảo, Mật, Khẩn...)" },
    "writer.page.color": { label: "Màu trang", tooltip: "Đặt màu nền đặc cho trang tài liệu" },
    "writer.page.border": { label: "Viền trang", tooltip: "Thiết lập viền bao quanh trang tài liệu" },
    "writer.file.printPreview": { label: "Xem trước khi in", tooltip: "Xem trước khi in (Ctrl+F2)" },
    "writer.view.printLayout": { label: "Bố trí in", tooltip: "Hiển thị ranh giới trang, đầu trang và chân trang" },
    "writer.view.webLayout": { label: "Bố trí Web", tooltip: "Hiển thị nội dung liên tục theo chiều rộng cửa sổ" },
    "writer.view.readMode": { label: "Chế độ đọc", tooltip: "Ẩn ribbon và mở rộng vùng đọc; nhấn Esc để thoát" },
    "writer.view.outline": { label: "Dàn bài", tooltip: "Xem tài liệu dưới dạng cấu trúc phân cấp tiêu đề, nâng/hạ cấp và sắp xếp" },
    "writer.view.draft": { label: "Bản nháp", tooltip: "Hiển thị văn bản liên tục không có lề trang hay ngắt trang để soạn thảo nhanh" },
    "writer.outline.promote": { label: "Nâng cấp tiêu đề", tooltip: "Nâng tiêu đề hoặc đoạn văn lên mức cao hơn (Alt+Shift+Trái)" },
    "writer.outline.demote": { label: "Hạ cấp tiêu đề", tooltip: "Hạ tiêu đề hoặc đoạn văn xuống mức thấp hơn (Alt+Shift+Phải)" },
    "writer.outline.moveUp": { label: "Di chuyển lên", tooltip: "Di chuyển phần tiêu đề hiện tại lên trước phần liền kề" },
    "writer.outline.moveDown": { label: "Di chuyển xuống", tooltip: "Di chuyển phần tiêu đề hiện tại xuống sau phần liền kề" },
    "writer.outline.expand": { label: "Mở rộng", tooltip: "Mở rộng nội dung phân cấp dưới tiêu đề đang chọn (Alt+Shift++)" },
    "writer.outline.collapse": { label: "Thu gọn", tooltip: "Thu gọn nội dung phân cấp dưới tiêu đề đang chọn (Alt+Shift+-)" },
    "writer.outline.showLevel": { label: "Hiển thị cấp", tooltip: "Lọc các cấp tiêu đề hiển thị trong chế độ dàn bài" },
    "writer.outline.close": { label: "Đóng Dàn bài", tooltip: "Đóng chế độ dàn bài và trở lại Bố cục in" },
    "writer.view.toggleHeadingCollapse": { label: "Ẩn/Hiện chi tiết tiêu đề", tooltip: "Thu gọn hoặc mở rộng nội dung dưới tiêu đề trong Bố cục in" },
    "writer.view.ruler": { label: "Thước", tooltip: "Ẩn hoặc hiện thước đo ngang và thước đo dọc theo thiết lập trang" },
    "writer.view.navigationPane": { label: "Ngăn dẫn hướng", tooltip: "Hiện danh sách tiêu đề để tìm và di chuyển nhanh trong tài liệu (Ctrl+Alt+N)" },
    "writer.ruler.getState": { label: "Đọc trạng thái thước", tooltip: "Đồng bộ thước với lề trang và đoạn đang chọn" },
    "writer.ruler.setParagraphIndents": { label: "Đặt thụt lề bằng thước", tooltip: "Đặt thụt dòng đầu, thụt lề treo, lề trái hoặc lề phải cho đoạn đang chọn" },
    "writer.ruler.setPageMargins": { label: "Đặt lề trang bằng thước", tooltip: "Kéo ranh giới lề trái hoặc lề phải trên thước" },
    "writer.view.gridlines": { label: "Đường lưới", tooltip: "Ẩn hoặc hiện lưới căn chỉnh không in" },
    "writer.view.zoomIn": { label: "Phóng to", tooltip: "Tăng tỉ lệ hiển thị tài liệu" },
    "writer.view.zoomOut": { label: "Thu nhỏ", tooltip: "Giảm tỉ lệ hiển thị tài liệu" },
    "writer.view.zoomReset": { label: "Đặt lại", tooltip: "Đặt lại tỉ lệ hiển thị 100%" },
    "writer.view.zoom100": { label: "100%", tooltip: "Hiển thị tài liệu ở tỉ lệ 100%" },
    "writer.view.pageWidth": { label: "Chiều rộng trang", tooltip: "Thu phóng để trang vừa chiều rộng vùng làm việc" },
    "writer.view.zoomDialog": { label: "Thu phóng tùy chỉnh", tooltip: "Đặt phần trăm hoặc vừa trang" },
    "writer.view.fitPage": { label: "Vừa cả trang", tooltip: "Thu phóng để vừa chiều cao trang" },
    "writer.view.multiplePages": { label: "Nhiều trang", tooltip: "Thu phóng để xem nhiều trang cạnh nhau" },
    "writer.view.newWindow": { label: "Cửa sổ mới", tooltip: "Mở tài liệu trong một cửa sổ trình duyệt mới" },
    "writer.view.split": { label: "Chia", tooltip: "Chia cửa sổ soạn thảo thành hai phần độc lập để đối chiếu tài liệu" },
    "writer.view.selectionPane": { label: "Ngăn chọn", tooltip: "Bật hoặc tắt ngăn chọn đối tượng trên tài liệu" },
    "writer.reference.tocInsert": { label: "Mục lục tự động", tooltip: "Chèn mục lục tự động từ các tiêu đề Heading" },
    "writer.reference.tocUpdate": { label: "Cập nhật mục lục", tooltip: "Cập nhật lại mục lục tài liệu" },
    "writer.reference.nextNote": { label: "Chú thích tiếp theo", tooltip: "Chuyển tới số chú thích kế tiếp trong tài liệu (quay vòng về đầu khi hết)" },
    "writer.reference.prevNote": { label: "Chú thích trước", tooltip: "Chuyển tới số chú thích phía trước trong tài liệu (quay vòng về cuối khi hết)" },
    "writer.reference.footnoteInsert": { label: "Chú thích trang", tooltip: "Chèn chú thích cuối trang (Footnote) (Ctrl+Alt+F)" },
    "writer.reference.endnoteInsert": { label: "Chú thích cuối", tooltip: "Chèn chú thích cuối tài liệu (Endnote) (Ctrl+Alt+D)" },
    "writer.reference.citationStyle": { label: "Kiểu trích dẫn", tooltip: "Chọn kiểu trích dẫn APA hoặc MLA" },
    "writer.reference.citationInsert": { label: "Chèn trích dẫn", tooltip: "Chèn trích dẫn từ danh sách nguồn" },
    "writer.reference.sourcesManage": { label: "Quản lý nguồn", tooltip: "Thêm, sửa hoặc xóa nguồn tài liệu" },
    "writer.reference.bibliographyInsert": { label: "Thư mục tài liệu", tooltip: "Chèn danh mục từ các nguồn đã dùng" },
    "writer.reference.captionInsert": { label: "Chèn chú thích ảnh", tooltip: "Chèn chú thích tự đánh số cho hình ảnh, bảng hoặc phương trình" },
    "writer.reference.tofInsert": { label: "Danh mục hình ảnh", tooltip: "Chèn danh mục hình ảnh/bảng tự động từ các chú thích đã chèn" },
    "writer.reference.tofUpdate": { label: "Cập nhật danh mục", tooltip: "Cập nhật lại danh mục hình ảnh/bảng từ các chú thích hiện có" },
    "writer.reference.indexMark": { label: "Đánh dấu mục", tooltip: "Đánh dấu từ hoặc cụm từ đang chọn để đưa vào chỉ mục" },
    "writer.reference.indexInsert": { label: "Chèn chỉ mục", tooltip: "Tạo chỉ mục chữ cái từ các mục đã đánh dấu" },
    "writer.insert.quickParts": { label: "Khối dựng sẵn", tooltip: "Lưu vùng chọn để dùng lại hoặc chèn một khối đã lưu" },
    "writer.layout.hyphenation": { label: "Ngắt từ", tooltip: "Bật hoặc tắt dấu gạch nối tự động theo ngôn ngữ tài liệu" },
    "writer.mailMerge.open": { label: "Nguồn dữ liệu", tooltip: "Mở danh sách người nhận trộn thư từ tệp bảng tính (.xlsx, .xls) hoặc CSV/TSV" },
    "writer.mailMerge.insertField": { label: "Chèn trường", tooltip: "Chèn trường trộn thư tại vị trí con trỏ" },
    "writer.mailMerge.addressBlock": { label: "Khối địa chỉ", tooltip: "Chèn khối địa chỉ người nhận: các trường đã chọn, mỗi trường một dòng" },
    "writer.mailMerge.greetingLine": { label: "Lời chào", tooltip: "Chèn dòng lời chào như «Kính gửi «Họ tên»,»" },
    "writer.mailMerge.highlightFields": { label: "Tô sáng trường trộn", tooltip: "Bật hoặc tắt nền màu cho các trường trộn thư để dễ thấy vị trí trường" },
    "writer.mailMerge.ifRule": { label: "Quy tắc", tooltip: "Chèn Bỏ qua bản ghi nếu, Bản ghi kế nếu, Nếu…Thì…Khác hoặc Điền vào" },
    "writer.mailMerge.preview": { label: "Xem trước kết quả", tooltip: "Bật/tắt xem trước bản ghi trộn thư" },
    "writer.mailMerge.prevRecord": { label: "Bản ghi trước", tooltip: "Chuyển tới bản ghi trước" },
    "writer.mailMerge.nextRecord": { label: "Bản ghi sau", tooltip: "Chuyển tới bản ghi tiếp theo" },
    "writer.mailMerge.finish": { label: "Hoàn tất & Trộn", tooltip: "Hoàn tất trộn: xuất ra tài liệu mới hoặc in trực tiếp" },
    "writer.mailings.envelopes": { label: "Phong bì", tooltip: "Tạo trang phong bì với địa chỉ người nhận và người gửi" },
    "writer.mailings.labels": { label: "Nhãn", tooltip: "Tạo trang nhãn — một nội dung hoặc hàng loạt từ Trộn thư" }
  },
  writerRibbon: {
    tab: {
      home: "Trang đầu",
      insert: "Chèn",
      design: "Thiết kế",
      layout: "Bố cục",
      references: "Tham chiếu",
      mailings: "Trộn thư",
      review: "Đánh giá",
      view: "Chế độ xem",
      help: "Trợ giúp",
      tableDesign: "Thiết kế Bảng",
      tableLayout: "Bố cục Bảng",
      ai: "Trợ lý 3T AI"
    },
    group: {
      documentReview: "So sánh & Bảo vệ",
      clipboard: "Bảng nhớ tạm",
      font: "Phông chữ",
      styles: "Kiểu dáng",
      paragraph: "Đoạn văn",
      quickInsert: "Chèn nhanh",
      pages: "Trang văn bản",
      tables: "Bảng biểu",
      tableStyleOptions: "Tùy chọn kiểu bảng",
      tableStyles: "Kiểu bảng",
      tableBordersShading: "Màu & Viền",
      tableBordersButton: "Đường viền bảng",
      arrange: "Sắp xếp",
      tableSelectGroup: "Bảng",
      tableRowsColsGroup: "Hàng & Cột",
      tableMergeGroup: "Hợp nhất",
      tableSizeGroup: "Kích cỡ ô",
      tableAlignGroup: "Căn lề ô",
      tableDataGroup: "Dữ liệu",
      tablesIllustrations: "Bảng biểu & Hình",
      illustrations: "Minh họa",
      links: "Liên kết",
      documentFormatting: "Giao diện tài liệu",
      headerFooter: "Đầu trang / Chân trang",
      text: "Văn bản",
      symbols: "Ký hiệu",
      tocNotes: "Mục lục & Chú thích",
      pageSetup: "Thiết lập trang",
      pageBackground: "Nền & Viền trang",
      print: "In ấn",
      tableOfContents: "Mục lục",
      footnotes: "Chú thích",
      citationsBibliography: "Trích dẫn & Thư mục tài liệu",
      captions: "Chú thích ảnh",
      index: "Chỉ mục",
      createMailings: "Tạo",
      startMerge: "Bắt đầu trộn",
      writeInsert: "Viết & Chèn trường",
      previewResults: "Xem trước kết quả",
      finishMerge: "Hoàn tất",
      proofread: "Chính tả & Ngữ pháp",
      comments: "Nhận xét",
      tracking: "Theo dõi thay đổi",
      inspect: "Kiểm tra tài liệu",
      views: "Dạng xem",
      show: "Hiển thị",
      zoom: "Thu phóng",
      window: "Cửa sổ",
      macro: "Macro",
      appearance: "Giao diện",
      help: "Trợ giúp",
      aiFeatures: "Tính năng AI thuần Việt"
    },
    hyphenation: { none: "Ngắt từ: Không", auto: "Ngắt từ: Tự động" }
  },
  writerNavigation: {
    title: "Ngăn dẫn hướng",
    close: "Đóng Ngăn dẫn hướng",
    searchLabel: "Tìm trong tài liệu",
    searchPlaceholder: "Tìm trong tài liệu",
    branchActions: "Thu hoặc mở các nhánh tiêu đề",
    collapseAll: "Thu gọn tất cả",
    expandAll: "Mở rộng tất cả",
    treeLabel: "Các tiêu đề trong tài liệu",
    page: "Trang {page}",
    empty: "Tài liệu chưa có tiêu đề. Đặt kiểu Tiêu đề 1–6 để hiện ở đây.",
    noResults: "Không có tiêu đề khớp."
  },
  writerDialogs: {
    pageSetup: {
      marginInvalid: "Lề giấy phải là số từ {min} đến {max} mm.",
      title: "Thiết lập trang",
      paperSize: "Khổ giấy",
      orientation: "Hướng giấy",
      portrait: "Dọc",
      landscape: "Ngang",
      marginTop: "Lề trên",
      marginBottom: "Lề dưới",
      marginLeft: "Lề trái",
      marginRight: "Lề phải",
      marginPreset: "Đặt sẵn lề",
      marginCustom: "Tùy chỉnh",
      marginNormal: "Bình thường (2,54 cm)",
      marginNarrow: "Hẹp (1,27 cm)",
      marginModerate: "Vừa phải",
      marginWide: "Rộng",
      applyTo: "Áp dụng cho",
      thisSection: "Mục này",
      wholeDocument: "Toàn bộ tài liệu",
      apply: "Áp dụng",
      cancel: "Hủy bỏ",
      close: "Đóng",
      marginRangeError: "Lề trang phải là số từ 0 đến 100 mm."
    },
    zoom: { invalid: "Vui lòng nhập số nguyên từ {min} đến {max}." },
    paragraph: {
      leftIndent: "Thụt lề trái",
      rightIndent: "Thụt lề phải",
      specialIndent: "Giá trị thụt lề đặc biệt",
      beforeSpacing: "Khoảng cách trước đoạn",
      afterSpacing: "Khoảng cách sau đoạn",
      lineSpacing: "Giá trị giãn dòng",
      fieldRequired: "Vui lòng nhập {label}.",
      invalidNumber: "{label} phải là một số hợp lệ.",
      rangeError: "{label} phải nằm trong khoảng {min}–{max}.",
      indentTotalTooLarge: "Tổng thụt lề trái và phải quá lớn so với bề rộng trang. Hãy giảm thụt lề.",
      hangingIndentTooLarge: "Thụt lề treo không được lớn hơn thụt lề trái. Hãy tăng Trái hoặc giảm Giá trị."
    },
    bookmark: {
      title: "Đánh dấu",
      nameLabel: "Tên đánh dấu",
      nameRequired: "Vui lòng nhập tên đánh dấu."
    },
    sections: {
      nextPage: "Ngắt mục (Trang tiếp theo)",
      continuous: "Ngắt mục (Liên tục)",
      evenPage: "Ngắt mục (Trang chẵn)",
      oddPage: "Ngắt mục (Trang lẻ)",
      linkToPrevious: "Liên kết với phần trước",
      differentFirstPage: "Trang đầu khác biệt",
      differentOddEven: "Trang chẵn và lẻ khác nhau",
      pageNumbers: "Định dạng số trang",
      continueFromPrevious: "Tiếp tục từ phần trước",
      startAt: "Bắt đầu tại:",
      deleteSection: "Xóa ngắt mục",
      numbering: "Đánh số trang",
      optionsTitle: "Đầu trang và chân trang theo mục",
      defaultHeader: "Đầu trang mặc định",
      firstHeader: "Đầu trang trang đầu",
      evenHeader: "Đầu trang trang chẵn",
      defaultFooter: "Chân trang mặc định",
      firstFooter: "Chân trang trang đầu",
      evenFooter: "Chân trang trang chẵn",
      optionsDescription: "Các tùy chọn này chỉ áp dụng cho mục hiện tại.",
      firstSection: "Mục đầu tiên không thể liên kết với mục trước."
    },
    wordCount: {
      title: "Đếm từ",
      scopeDocument: "Thống kê cho toàn bộ tài liệu",
      scopeSelection: "Thống kê cho vùng đang chọn",
      words: "Từ",
      charsNoSpaces: "Ký tự (không khoảng trắng)",
      charsWithSpaces: "Ký tự (có khoảng trắng)",
      paragraphs: "Đoạn văn",
      lines: "Dòng",
      statusLabel: "{count} từ"
    },
    columns: {
      title: "Chia cột văn bản (Columns)",
      presetsTitle: "Mẫu chia cột chuẩn:",
      presetOne: "Một cột",
      presetTwo: "Hai cột",
      presetThree: "Ba cột",
      colCount: "Số cột (1 – 4):",
      colGap: "Khoảng cách giữa các cột (mm):",
      colRule: "Đường kẻ phân cách cột (Line between)",
      preview: "Xem trước",
      removeColumns: "Bỏ chia cột (1 cột)",
      apply: "Áp dụng",
      cancel: "Hủy bỏ",
      countError: "Số cột phải là số nguyên từ 1 đến 4.",
      gapError: "Khoảng cách cột phải là số từ 0 đến 50 mm."
    },
    watermark: {
      title: "Hình mờ (Watermark)",
      suggestionsTitle: "Gợi ý văn bản hành chính Việt Nam:",
      textLabel: "Nội dung hình mờ:",
      placeholder: "Nhập chữ hình mờ (VD: DỰ THẢO, MẬT)...",
      colorLabel: "Màu sắc:",
      angleLabel: "Góc xoay:",
      angleDiagonal: "Chéo 45° (Chuẩn)",
      angleDiagonalNeg: "Chéo −45°",
      angleHorizontal: "Nằm ngang 0°",
      opacityLabel: "Độ mờ (Opacity):",
      removeWatermark: "Xóa hình mờ",
      textRequired: "Vui lòng nhập nội dung hình mờ; để xóa, hãy dùng nút Xóa hình mờ.",
      apply: "Áp dụng",
      cancel: "Hủy bỏ",
      suggestions: {
        draft: "DỰ THẢO",
        secret: "MẬT",
        topSecret: "TUYỆT MẬT",
        urgent: "KHẨN",
        copy: "BẢN SAO"
      },
      colors: {
        red: "Đỏ nhạt",
        gray: "Xám tiêu chuẩn",
        blue: "Xanh dương",
        amber: "Vàng hổ phách"
      }
    },
    pageColor: {
      title: "Màu trang",
      hint: "Chọn màu nền đặc áp dụng cho toàn bộ trang in và vùng soạn thảo.",
      palette: "Bảng màu trang",
      noColor: "Không màu",
      custom: "Màu tùy chỉnh:",
      cancel: "Hủy",
      apply: "Áp dụng"
    },
    pageBorder: {
      title: "Viền trang (Page Border)",
      styleLabel: "Kiểu đường viền:",
      widthLabel: "Độ dày viền:",
      colorLabel: "Màu sắc viền:",
      previewTitle: "Xem trước viền trang",
      sampleText: "Nội dung<br>văn bản<br>mẫu",
      removeBorder: "Xóa viền trang",
      apply: "Áp dụng",
      cancel: "Hủy bỏ",
      styles: {
        solid: "Đường nét liền (Solid)",
        dashed: "Đường nét đứt (Dashed)",
        double: "Đường nét đôi (Double)",
        none: "Không có viền (None)"
      },
      widths: {
        thin: "1 pt (Mỏng)",
        standard: "2 pt (Tiêu chuẩn)",
        bold: "3 pt (Đậm)",
        veryBold: "6 pt (Rất đậm)"
      },
      colors: {
        blueOffice: "Xanh 3T Office",
        charcoal: "Đen than",
        gray: "Xám trung tính",
        adminRed: "Đỏ hành chính",
        green: "Xanh lá cây"
      }
    },
    caption: {
      title: "Chèn chú thích ảnh",
      label: "Nhãn",
      position: "Vị trí",
      text: "Nội dung chú thích",
      insert: "Chèn",
      deleteTooltip: "Xóa chú thích ảnh"
    },
    tof: {
      title: "Chèn danh mục hình ảnh",
      captionLabel: "Nhãn chú thích",
      updateBtn: "Cập nhật",
      updateTooltip: "Cập nhật danh mục hình ảnh",
      deleteTooltip: "Xóa danh mục hình ảnh",
      empty: "Chưa có chú thích nào trong tài liệu. Hãy chèn chú thích ảnh hoặc bảng rồi cập nhật lại danh mục."
    },
    envelopes: {
      title: "Phong bì",
      hint: "Nhập địa chỉ người nhận và (tuỳ chọn) người gửi, chọn khổ phong bì, rồi thêm một trang riêng vào tài liệu.",
      delivery: "Địa chỉ người nhận",
      returnAddr: "Địa chỉ người gửi",
      omitReturn: "Ẩn địa chỉ người gửi",
      size: "Khổ phong bì",
      position: "Vị trí trang",
      positionStart: "Đầu tài liệu",
      positionEnd: "Cuối tài liệu",
      addToDocument: "Thêm vào tài liệu",
      useMailMerge: "Dùng nguồn Trộn thư hiện có",
      records: "bản ghi",
      deliveryRequired: "Hãy nhập địa chỉ người nhận, hoặc bật nguồn Trộn thư."
    },
    labels: {
      title: "Nhãn",
      hint: "Nhập nội dung một nhãn (mọi ô giống nhau) hoặc dùng nguồn Trộn thư để mỗi ô một bản ghi. Nhiều hơn một tờ thì tự thêm trang.",
      content: "Nội dung nhãn",
      layout: "Kiểu lưới nhãn",
      createPage: "Tạo trang nhãn mới",
      useMailMerge: "Điền hàng loạt từ nguồn Trộn thư",
      records: "bản ghi",
      contentRequired: "Hãy nhập nội dung nhãn, hoặc bật nguồn Trộn thư."
    },
    mailMerge: {
      dataSourceTitle: "Trộn thư — Nguồn dữ liệu người nhận (bảng tính / CSV)",
      pastePrompt: "Chọn tệp bảng tính (.xlsx, .xls) / CSV, hoặc dán dữ liệu vào khung bên dưới:",
      pasteSampleBtn: "📋 Dán dữ liệu mẫu",
      noData: "Chưa có dữ liệu",
      missingAddressSource: "Chưa có nguồn dữ liệu. Hãy mở Trộn thư > Nguồn dữ liệu trước khi chèn khối địa chỉ.",
      missingGreetingSource: "Chưa có nguồn dữ liệu. Hãy mở Trộn thư > Nguồn dữ liệu trước khi chèn lời chào.",
      invalidCsv: "Dữ liệu chưa hợp lệ (thiếu tiêu đề cột)",
      foundData: "Đã tìm thấy: {count} cột | {records} bản ghi",
      saveDataSource: "Lưu nguồn dữ liệu",
      insertFieldTitle: "Chèn trường trộn thư",
      selectFieldPrompt: "Chọn trường dữ liệu muốn chèn vào tài liệu:",
      insertBtn: "Chèn trường",
      noDataWarningTitle: "Xem trước trộn thư",
      noDataWarningMsg: "Chưa có nguồn dữ liệu trộn thư. Vui lòng mở 'Nguồn dữ liệu' để chọn tệp bảng tính hoặc dán dữ liệu trước.",
      finishTitle: "Hoàn tất và Trộn thư",
      replaceCurrent: "Thay nội dung tài liệu đang mở (ghép các bản ghi theo thứ tự bằng ngắt trang)",
      replaceConfirm: "Tôi xác nhận rằng thao tác sẽ thay nội dung hiện tại của tài liệu này.",
      finishNoData: "Chưa có nguồn dữ liệu trộn thư để tạo tài liệu. Vui lòng mở 'Nguồn dữ liệu' để chọn tệp bảng tính hoặc dán bảng dữ liệu.",
      finishNoFields: "Tài liệu hiện tại chưa chứa trường trộn thư nào. Hãy dùng lệnh 'Chèn trường' để chèn ít nhất một trường trộn.",
      finishSuccess: "Đã hoàn tất trộn thư thành công {count} bản ghi vào tài liệu. Bạn có thể xem trước khi in hoặc xuất tệp.",
      allRecordsSkipped: "Tất cả bản ghi đều bị loại bởi quy tắc Bỏ qua bản ghi nếu.",
      previewSkipped: "Bản ghi này bị bỏ qua theo quy tắc trộn thư."
      ,ifTitle: "Quy tắc Nếu...Thì...Ngược lại", ifField: "Trường", ifFieldRequired: "Vui lòng chọn trường dữ liệu.", ifOperator: "Toán tử", ifValue: "Giá trị so sánh", ifThen: "Thì", ifElse: "Ngược lại", opEquals: "bằng", opNotEquals: "khác", opContains: "chứa", opGreater: "lớn hơn", opLess: "nhỏ hơn", opEmpty: "rỗng", opNotEmpty: "không rỗng"
    },
    printPreview: {
      title: "Xem trước khi in",
      printBtn: "In tài liệu",
      printTooltip: "In tài liệu (Ctrl+P)",
      prevPage: "◀ Trang trước",
      nextPage: "Trang sau ▶",
      pagePrefix: "Trang ",
      fitPage: "Vừa trang",
      closeTooltip: "Đóng xem trước (Esc)",
      paperSize: "Khổ",
      margins: "Lề"
    },
    styleGallery: {
      title: "Thư viện Kiểu dáng (Styles Gallery)",
      hint: "Nhấp để áp dụng ngay",
      normal: { label: "Bình thường", sublabel: "Văn bản thường", desc: "Văn bản thường, phông chữ chuẩn 14pt căn đều hai bên (Nghị định 30/2020/NĐ-CP)" },
      subtitle: { label: "Phụ đề", sublabel: "Subtitle", desc: "Kiểu Subtitle dựng sẵn, dùng dưới tiêu đề tài liệu" },
      h1: { label: "Tiêu đề 1", sublabel: "Heading 1", desc: "Tiêu đề cấp 1: Chữ hoa, in đậm, căn giữa, cỡ 16pt (QUYẾT ĐỊNH, CHỈ THỊ...)" },
      h2: { label: "Tiêu đề 2", sublabel: "Heading 2", desc: "Tiêu đề cấp 2: Chữ thường in đậm, cỡ 14pt (Điều 1, Mục I...)" },
      h3: { label: "Tiêu đề 3", sublabel: "Heading 3", desc: "Tiêu đề cấp 3: In đậm nghiêng, cỡ 13pt (Khoản 1, Điểm a...)" },
      quote: { label: "Trích dẫn", sublabel: "Quote", desc: "Kiểu Quote dựng sẵn: chữ nghiêng, căn giữa và thụt lề" },
      listparagraph: { label: "Đoạn danh sách", sublabel: "List Paragraph", desc: "Kiểu List Paragraph dựng sẵn, thụt lề 0,5 inch" },
      emphasis: { label: "Nhấn mạnh", sublabel: "Emphasis", desc: "Đoạn nhấn mạnh: In đậm, in nghiêng, màu sắc nổi bật" }
    },
    headerFooterGallery: {
      title: "Thư viện Đầu trang / Chân trang",
      hint: "Nhấp để chèn và soạn tiếp",
      headerTitle: "Mẫu Đầu trang",
      footerTitle: "Mẫu Chân trang",
      blank: { label: "Trống", desc: "Xóa nội dung mẫu và mở vùng trống để nhập" },
      threeColumns: { label: "Ba cột", desc: "Nội dung trái, giữa và phải trên cùng một dòng" },
      pageCentered: { label: "Số trang căn giữa", desc: "Hiển thị Trang hiện tại / tổng số trang ở giữa" },
      titleAndPage: { label: "Tiêu đề và số trang", desc: "Tiêu đề bên trái, số trang bên phải" },
      titleRule: { label: "Tiêu đề có đường kẻ", desc: "Tiêu đề hoặc số trang kèm đường kẻ phân cách" },
      content: {
        office: "3T Office",
        documentTitle: "Tiêu đề tài liệu",
        date: "Ngày tháng năm"
      }
    },
    comments: {
      noSelectionTitle: "Chưa chọn văn bản",
      noSelectionMsg: "Hãy bôi đen đoạn văn bản trong nội dung tài liệu trước khi thêm nhận xét.",
      addCommentTitle: "Thêm nhận xét",
      addCommentPlaceholder: "Nhập nội dung nhận xét...",
      addCommentBtn: "Thêm nhận xét",
      replyTitle: "Trả lời nhận xét",
      replyPlaceholder: "Nhập nội dung trả lời...",
      replyBtn: "Gửi trả lời",
      panelLabel: "Nhận xét tài liệu",
      revisionsLabel: "Bản sửa",
      deleteCommentAria: "Xóa nhận xét cho: {text}",
      deleteCommentButton: "Xóa",
      openCommentAria: "Mở nhận xét cho: {text}",
      placeholderHeader: "Nhấp để nhập tiêu đề đầu trang...",
      placeholderFooter: "Nhấp để nhập tiêu đề chân trang..."
    },
    headerRegionLabel: "Đầu trang",
    footerRegionLabel: "Chân trang",
    hyperlink: {
      title: "Chèn Liên Kết (Hyperlink)",
      message: "Nhập địa chỉ liên kết (URL):",
      invalidUrl: "Vui lòng nhập địa chỉ liên kết hợp lệ."
    },
    diagram: {
      countError: "Vui lòng nhập số nguyên từ 3 đến 6."
    },
    chart: {
      itemValueError: "Vui lòng nhập giá trị số hợp lệ cho mục {index}."
    },
    tableSize: {
      title: "Chèn bảng",
      gridLabel: "Chọn số cột và hàng",
      cellLabel: "{columns} cột, {rows} hàng",
      hint: "Chọn số cột × hàng",
      selection: "{columns} cột × {rows} hàng",
      custom: "Chèn bảng...",
      customTitle: "Chèn bảng",
      columns: "Số cột (1–63)",
      rows: "Số hàng (1–63)",
      cancel: "Hủy",
      insert: "Chèn",
      invalid: "Nhập số nguyên từ 1 đến 63 cho cả số cột và số hàng."
    },
    toc: {
      title: "MỤC LỤC",
      updateBtn: "🔄 Cập nhật",
      updateTooltip: "Cập nhật mục lục",
      deleteTooltip: "Xóa mục lục",
      empty: "Chưa có tiêu đề nào trong tài liệu. Hãy định dạng các đoạn văn bằng Kiểu dáng Heading 1, 2 hoặc 3 rồi cập nhật lại mục lục."
    },
    notes: {
      footnotePlaceholder: "Nhập nội dung chú thích...",
      endnotePlaceholder: "Nhập nội dung chú thích cuối...",
      endnotesTitle: "CHÚ THÍCH CUỐI TÀI LIỆU",
      deleteFootnote: "Xóa chú thích",
      deleteEndnote: "Xóa chú thích cuối",
      jumpToNote: "Nhấp để chuyển đến chú thích",
      jumpToEndnote: "Nhấp để chuyển đến chú thích cuối",
      jumpToRef: "Chuyển tới vị trí tham chiếu"
    },
    splitHorizontalSeparator: "Vạch chia ngang cửa sổ",
    selectionPane: {
      title: "Lựa chọn",
      empty: "Chưa có đối tượng nào.",
      showAll: "Hiện tất cả",
      hideAll: "Ẩn tất cả",
      bringForward: "Đưa lên một lớp",
      sendBackward: "Đưa về một lớp",
      group: "Nhóm",
      ungroup: "Bỏ nhóm",
      close: "Đóng ngăn chọn"
    },
    tableStyles: {
      title: "Thư viện kiểu bảng",
      plainTables: "Bảng thường",
      gridTables: "Bảng dạng lưới",
      listTables: "Bảng danh sách"
    },
    tableFormula: {
      title: "Công thức",
      formulaLabel: "Công thức:",
      numberFormatLabel: "Định dạng số:",
      pasteFunctionLabel: "Dán hàm:",
      ok: "Đồng ý",
      cancel: "Hủy",
      invalidFormula: "Công thức phải bắt đầu bằng dấu bằng (=)."
    }
  },
  sheetContextMenu: {
    insert: "Chèn", delete: "Xóa", select: "Chọn", table: "Bảng", move: "Di chuyển",
    tableColumnLeft: "Cột bảng bên trái", tableColumnRight: "Cột bảng bên phải",
    tableRowAbove: "Hàng bảng phía trên", tableRowBelow: "Hàng bảng phía dưới",
    tableColumn: "Cột của bảng", tableRow: "Hàng của bảng",
    tableColumnData: "Dữ liệu cột của bảng", tableColumnAll: "Toàn bộ cột của bảng", tableRowSelect: "Hàng của bảng",
    totalRow: "Dòng tổng", totalLabel: "Tổng", convertToRange: "Chuyển thành phạm vi",
    chartArea: "Vùng biểu đồ", plotArea: "Vùng vẽ", series: "Chuỗi dữ liệu",
    chartType: "Đổi loại biểu đồ...", chartTypeDialog: "Đổi loại biểu đồ",
    selectData: "Chọn dữ liệu...", chartDataRange: "Nhập vùng dữ liệu cho biểu đồ (ví dụ A1:B10):", invalidChartRange: "Vùng dữ liệu không hợp lệ.", showDataLabels: "Hiện nhãn dữ liệu", hideDataLabels: "Ẩn nhãn dữ liệu", switchRowsColumns: "Chuyển hàng/cột", addTrendline: "Thêm đường xu hướng", removeTrendline: "Bỏ đường xu hướng",
    moveChart: "Di chuyển biểu đồ...", moveChartMessage: "Nhập tên trang tính muốn chuyển biểu đồ tới. Các trang tính hiện có: {sheets}", invalidSheetName: "Không tìm thấy trang tính với tên đã nhập.",
    deleteObject: "Xóa",
    cut: "Cắt", copy: "Sao chép", paste: "Dán",
    bringToFront: "Đưa lên trên", bringToFrontTop: "Đưa lên trên cùng", bringForward: "Đưa lên trên một lớp",
    sendToBack: "Đưa xuống dưới", sendToBackBottom: "Đưa xuống dưới cùng", sendBackward: "Đưa xuống dưới một lớp",
    formatObject: "Định dạng đối tượng...", formatObjectDialog: "Định dạng đối tượng",
    formatShape: "Định dạng hình dạng...", formatPicture: "Định dạng ảnh...", formatTextBox: "Định dạng hộp văn bản...",
    grouping: "Nhóm", group: "Nhóm", ungroup: "Bỏ nhóm", regroup: "Nhóm lại",
    align: "Căn chỉnh", alignLeft: "Căn trái", alignCenter: "Căn giữa", alignRight: "Căn phải", alignTop: "Căn trên", alignMiddle: "Căn giữa (dọc)", alignBottom: "Căn dưới", distributeHorizontal: "Phân bố đều ngang", distributeVertical: "Phân bố đều dọc",
    rotate: "Xoay", rotateRight90: "Xoay phải 90°", rotateLeft90: "Xoay trái 90°", flipHorizontal: "Lật ngang", flipVertical: "Lật dọc",
    editText: "Chỉnh sửa văn bản", changePicture: "Thay đổi hình ảnh...",
    altText: "Chữ thay thế...", altTextDialog: "Chữ thay thế", altTextDesc: "Mô tả văn bản thay thế cho đối tượng (hỗ trợ đọc màn hình):",
    assignMacro: "Gán macro...", assignMacroNotice: "Tính năng gán macro cho đối tượng đang được phát triển theo lộ trình tương thích.",
    setDefaultShape: "Đặt làm hình dạng mặc định", setDefaultTextBox: "Đặt làm hộp văn bản mặc định", setDefaultNotice: "Định dạng mặc định của đối tượng đã được lưu cho phiên làm việc hiện tại.",
    selectAllObjects: "Chọn tất cả đối tượng", selectionPane: "Ngăn chọn...", hyperlink: "Liên kết...",
    objectMenu: "Menu đối tượng",
    objectWidth: "Chiều rộng", objectHeight: "Chiều cao", anchorCell: "Ô neo", offsetX: "Độ lệch ngang", offsetY: "Độ lệch dọc", textContent: "Nội dung văn bản"
  },
  sheetFilter: {
    colorActions: "Lọc và sắp xếp theo màu", iconActions: "Sắp xếp theo biểu tượng", sortIcon: "Sắp xếp theo biểu tượng ô (đưa lên đầu)", sortFillColor: "Sắp xếp theo màu ô", filterFillColor: "Lọc theo màu ô", sortFontColor: "Sắp xếp theo màu chữ", filterFontColor: "Lọc theo màu chữ",
    advanced: "Lọc theo điều kiện", type: "Loại bộ lọc", text: "Văn bản", number: "Số", date: "Ngày", operator: "Điều kiện", value: "Giá trị", secondValue: "Giá trị thứ hai", applyCondition: "Lọc", byValue: "Lọc theo giá trị", blank: "(Trống)",
    contains: "chứa", notContains: "không chứa", startsWith: "bắt đầu bằng", endsWith: "kết thúc bằng", equals: "bằng", notEqual: "khác", greaterThan: "lớn hơn", greaterThanOrEqual: "lớn hơn hoặc bằng", lessThan: "nhỏ hơn", lessThanOrEqual: "nhỏ hơn hoặc bằng", between: "giữa", top10: "Các giá trị lớn nhất", topCount: "Số lượng (mặc định 10)", today: "hôm nay", thisMonth: "tháng này", thisYear: "năm nay", before: "trước ngày", after: "sau ngày"
  },
  sheetGoTo: {
    title: "Đến", reference: "Tham chiếu", placeholder: "Ví dụ: B5, A1:C10, Sheet2!D3 hoặc một tên", nameList: "Tên đã xác định", noNames: "Chưa có tên nào.",
    invalid: "Tham chiếu không hợp lệ.", special: "Đặc biệt...", specialTitle: "Đến đặc biệt", select: "Chọn", noCells: "Không tìm thấy ô nào.", truncated: "Có quá nhiều vùng; chỉ chọn một phần đầu tiên."
  },
  sheetFormatCells: {
    dialogTitle: "Định dạng ô",
    tabNumber: "Số",
    tabAlignment: "Căn chỉnh",
    tabFont: "Phông chữ",
    tabBorder: "Đường viền",
    tabFill: "Tô màu",
    tabProtection: "Bảo vệ",
    categoryLabel: "Thể loại:",
    sampleLabel: "Mẫu (Sample):",
    catGeneral: "Chung", catNumber: "Số", catCurrency: "Tiền tệ", catAccounting: "Kế toán", catDate: "Ngày tháng", catTime: "Giờ", catPercentage: "Phần trăm", catFraction: "Phân số", catScientific: "Khoa học", catText: "Văn bản", catSpecial: "Đặc biệt", catCustom: "Tùy chỉnh",
    generalDesc: "Các ô định dạng Chung không có định dạng số cụ thể. Số và chữ sẽ được hiển thị như khi nhập.",
    decimalPlaces: "Số chữ số thập phân:",
    useThousands: "Sử dụng dấu phân cách hàng nghìn",
    negativeNumbers: "Số âm:",
    currencySymbol: "Ký hiệu tiền tệ:",
    noSymbol: "(Không có)",
    accountingTitle: "Đặc điểm định dạng Kế toán:",
    accountingRule1: "Ký hiệu tiền tệ luôn căn sát lề trái ô tính.",
    accountingRule2: "Giá trị số luôn căn sát lề phải để thẳng hàng dấu thập phân.",
    accountingRule3: "Số 0 hiển thị thành dấu gạch ngang (-).",
    accountingRule4: "Số âm không dùng dấu trừ mà đặt trong dấu ngoặc đơn: (1,234.00).",
    dateType: "Kiểu hiển thị ngày tháng (Type):",
    dateLocale: "Vùng/Ngôn ngữ: Tiếng Việt (Việt Nam)",
    percentageDesc: "Định dạng Phần trăm nhân giá trị ô với 100 và hiển thị kết quả kèm ký hiệu %. Giá trị lưu trữ gốc không đổi (ví dụ: 0.5 hiển thị là 50%). Khi gõ số mới vào ô đã định dạng %, số đó tự động chia cho 100.",
    textDesc: "Các ô định dạng Văn bản được xử lý như chuỗi ký tự thô, ngay cả khi ô chứa số. Ô sẽ được căn lề trái tự nhiên và các hàm tính toán tổng số học như SUM sẽ bỏ qua ô này giống chuẩn bảng tính.",
    customType: "Mã định dạng (Type):",
    locale: "Vùng", localeVietnam: "Tiếng Việt (Việt Nam)", localeUs: "Tiếng Anh (Hoa Kỳ)", type: "Kiểu", timeType: "Kiểu giờ", deleteCustom: "Xóa mã", cannotDeleteBuiltin: "Không thể xóa mã định dạng dựng sẵn.", customDeleted: "Đã xóa mã định dạng tùy chỉnh {pattern}.",
    fractionOneDigit: "Tối đa một chữ số", fractionTwoDigits: "Tối đa hai chữ số", fractionThreeDigits: "Tối đa ba chữ số", fractionHalves: "Theo phần hai", fractionQuarters: "Theo phần tư", fractionEighths: "Theo phần tám", fractionSixteenths: "Theo phần mười sáu", fractionTenths: "Theo phần mười", fractionHundredths: "Theo phần trăm",
    specialPostal: "Mã bưu chính", specialPostalPlus: "Mã bưu chính mở rộng", specialPhone: "Số điện thoại", specialSSN: "Số an sinh xã hội", accountingDesc: "Định dạng kế toán căn ký hiệu và dấu thập phân theo cột.", scientificDesc: "Hiển thị số bằng ký hiệu khoa học.",
    textAlignment: "Căn chỉnh văn bản",
    horizontal: "Chiều ngang:",
    vertical: "Chiều dọc:",
    indent: "Thụt lề (Indent):",
    textControl: "Điều khiển văn bản",
    wrapText: "Ngắt dòng tự động (Wrap text)",
    shrinkToFit: "Thu nhỏ vừa ô (Shrink to fit)",
    mergeCells: "Hợp nhất ô (Merge cells)",
    rightToLeft: "Hướng văn bản (Right-to-left)",
    textDirection: "Hướng văn bản:",
    directionContext: "Theo ngữ cảnh", directionLtr: "Trái sang phải", directionRtl: "Phải sang trái",
    orientation: "Hướng xoay (Orientation)",
    orientationDegrees: "Độ xoay:",
    alignGeneral: "Chung", alignLeft: "Căn trái", alignCenter: "Căn giữa", alignRight: "Căn phải", alignJustify: "Căn đều",
    alignFill: "Lấp đầy", alignCenterContinuous: "Giữa qua vùng chọn", alignDistributed: "Phân phối đều", alignJustifyV: "Căn đều", alignDistributedV: "Phân phối đều",
    alignFillGap: "Lấp đầy / Fill (GAP)",
    alignCenterContinuousGap: "Giữa qua vùng chọn (GAP)",
    alignDistributedGap: "Phân phối đều / Distributed (GAP)",
    alignTop: "Căn trên (Top)",
    alignMiddle: "Căn giữa (Center)",
    alignBottom: "Căn dưới (Bottom)",
    alignJustifyVGap: "Căn đều dọc / Justify (GAP)",
    alignDistributedVGap: "Phân phối đều / Distributed (GAP)",
    verticalText: "Xếp chữ dọc", previewText: "Văn bản mẫu",
    fontSettings: "Thiết lập phông chữ", fontName: "Phông chữ", fontStyle: "Kiểu chữ", fontSize: "Cỡ chữ", fontRegular: "Thường", fontItalic: "Nghiêng", fontBold: "Đậm", fontBoldItalic: "Đậm nghiêng", underline: "Gạch chân", none: "Không", underlineSingle: "Đơn", underlineDouble: "Kép", underlineSingleAccounting: "Đơn kế toán", underlineDoubleAccounting: "Kép kế toán", fontColor: "Màu chữ", effects: "Hiệu ứng", normalFont: "Phông mặc định", strikethrough: "Gạch ngang", positionNormal: "Bình thường", superscript: "Chỉ số trên", subscript: "Chỉ số dưới",
    line: "Đường", lineStyle: "Kiểu đường", lineColor: "Màu đường", borderThin: "Mảnh", borderMedium: "Vừa", borderThick: "Dày", borderDashed: "Nét đứt", borderDotted: "Nét chấm", borderDouble: "Nét kép", presets: "Dựng sẵn", presetNone: "Không", presetOutline: "Ngoài", presetInside: "Bên trong", borderPreview: "Viền", borderLeft: "Trái", borderRight: "Phải", borderTop: "Trên", borderBottom: "Dưới", borderInsideH: "Ngang trong", borderInsideV: "Dọc trong", borderDiagonalUp: "Chéo lên", borderDiagonalDown: "Chéo xuống",
    background: "Nền", backgroundColor: "Màu nền", noColor: "Không màu", pattern: "Mẫu", patternColor: "Màu mẫu", patternStyle: "Kiểu mẫu", patternSolid: "Đặc", patternGray: "Chấm xám", patternDarkDown: "Sọc chéo xuống", patternDarkUp: "Sọc chéo lên", patternGrid: "Lưới", fillEffects: "Hiệu ứng tô", gradientSecondColor: "Màu thứ hai", gradientDirection: "Hướng", gradientHorizontal: "Ngang", gradientVertical: "Dọc", gradientDiagonalUp: "Chéo lên", gradientDiagonalDown: "Chéo xuống", applyGradient: "Áp dụng chuyển màu", clearGradient: "Bỏ chuyển màu",
    protectionSettings: "Bảo vệ ô", locked: "Đã khóa", formulaHidden: "Ẩn công thức", protectionHint: "Hai tùy chọn có hiệu lực khi trang tính được bảo vệ.", protectSheetLink: "Bảo vệ trang tính...", protectUnavailable: "Không mở được hộp bảo vệ trang tính.", gapNotSupported: "Tính năng chưa được hỗ trợ"
  },
  macro: {
    record: "Ghi Macro",
    stop: "Dừng ghi",
    manager: "Xem Macro",
    statusRecording: "Đang ghi Macro...",
    statusHint: "Đang ghi Macro... Bấm Ctrl+Shift+R để dừng.",
    saveTitle: "Lưu Macro",
    savePrompt: "Đặt tên cho Macro vừa ghi:",
    savedNotice: "Đã lưu Macro",
    noActionsNotice: "Không có thao tác nào được ghi lại — Macro không được lưu.",
    emptyCancelled: "Đã hủy — Macro không được lưu."
  },
  sheetAutofill: {
    optionsButtonTitle: "Tùy chọn Tự điền (Ctrl)",
    copyCells: "Sao chép ô",
    fillSeries: "Điền chuỗi",
    fillFormattingOnly: "Chỉ điền định dạng",
    fillWithoutFormatting: "Điền không định dạng",
    fillDays: "Điền ngày",
    fillWeekdays: "Điền ngày làm việc",
    fillMonths: "Điền tháng",
    fillYears: "Điền năm",
    flashFill: "Điền nhanh"
  },
  colorPicker: {
    automatic: "Tự động",
    noHighlight: "Không tô màu",
    themeColors: "Màu chủ đề",
    standardColors: "Màu chuẩn",
    recentColors: "Màu vừa dùng",
    moreColors: "Màu khác…",
    paletteLabel: "Bảng chọn màu",
    openPalette: "Mở bảng chọn màu",
    customTitle: "Màu tùy chỉnh",
    customHexLabel: "Mã màu Hex:",
    customPickLabel: "Chọn màu:",
    customPreview: "Xem trước",
    customInvalidHex: "Nhập mã màu hex hợp lệ (ví dụ #DC2626).",
    apply: "Áp dụng",
    cancel: "Hủy",
    close: "Đóng",
    colorNames: {
      darkRed: "Đỏ sẫm",
      red: "Đỏ",
      orange: "Cam",
      yellow: "Vàng",
      lightGreen: "Xanh lá nhạt",
      green: "Xanh lá",
      lightBlue: "Xanh da trời",
      blue: "Xanh dương",
      darkBlue: "Xanh dương đậm",
      purple: "Tím"
    },
    highlightColors: {
      yellow: "Vàng",
      green: "Xanh lá sáng",
      cyan: "Ngọc lam",
      magenta: "Hồng tươi",
      blue: "Xanh dương",
      red: "Đỏ",
      darkBlue: "Xanh dương đậm",
      darkCyan: "Xanh cổ vịt",
      darkGreen: "Xanh lá đậm",
      darkMagenta: "Tím",
      darkRed: "Đỏ sẫm",
      darkYellow: "Vàng sẫm",
      darkGray: "Xám 50%",
      lightGray: "Xám 25%",
      black: "Đen",
      white: "Trắng"
    }
  }
};
