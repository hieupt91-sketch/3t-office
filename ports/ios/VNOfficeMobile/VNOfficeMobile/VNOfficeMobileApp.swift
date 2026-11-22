import SwiftUI

@main
struct VNOfficeMobileApp: App {
    @StateObject private var library = DocumentLibrary.forLaunch()

    var body: some Scene {
        WindowGroup {
            HomeView(library: library)
        }
    }
}

extension DocumentLibrary {
    /// Đối số khởi chạy chỉ dùng cho kiểm thử/chụp ảnh tự động:
    /// -VNOResetDocuments (xóa thư mục tài liệu), -VNOAddSamples (thêm tài liệu mẫu).
    static func forLaunch(arguments: [String] = ProcessInfo.processInfo.arguments) -> DocumentLibrary {
        let library = DocumentLibrary()
        if arguments.contains("-VNOResetDocuments") { library.removeAllForTesting() }
        if arguments.contains("-VNOAddSamples") { library.addSamples() }
        return library
    }
}
