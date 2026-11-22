import SwiftUI
import UniformTypeIdentifiers

/// Màn hình «Tài liệu»: danh sách tệp trong thư mục ứng dụng, Mở từ Tệp, Tài liệu mẫu, Trợ giúp.
struct HomeView: View {
    @ObservedObject var library: DocumentLibrary
    @State private var path: [LibraryDocument] = []
    @State private var showPicker = false
    @State private var showHelp = false

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if library.documents.isEmpty {
                    emptyState
                } else {
                    List(library.documents) { doc in
                        NavigationLink(value: doc) { DocumentRow(document: doc) }
                            .accessibilityIdentifier("doc-\(doc.name)")
                            .modifier(DebugHashValue(url: doc.url))
                    }
                    .refreshable { library.refresh() }
                }
            }
            .navigationTitle("Tài liệu")
            .navigationDestination(for: LibraryDocument.self) { doc in
                DocumentScreen(document: doc, library: library)
            }
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Menu {
                        Button { showPicker = true } label: { Label("Mở từ Tệp…", systemImage: "folder") }
                        Button { library.addSamples() } label: { Label("Thêm tài liệu mẫu", systemImage: "doc.badge.plus") }
                    } label: {
                        Label("Thêm", systemImage: "plus.circle")
                    }
                    .accessibilityIdentifier("addMenu")
                    Button { showHelp = true } label: { Label("Trợ giúp", systemImage: "questionmark.circle") }
                        .accessibilityIdentifier("helpButton")
                }
            }
            .sheet(isPresented: $showHelp) { HelpView() }
            .fileImporter(isPresented: $showPicker,
                          allowedContentTypes: ["docx", "xlsx", "pptx"].compactMap { UTType(filenameExtension: $0) }) { result in
                switch result {
                case .success(let url):
                    do { path.append(LibraryDocument(url: try library.importCopy(of: url))) }
                    catch { library.lastError = "Không chép được tệp vào ứng dụng: \(error.localizedDescription)" }
                case .failure(let error):
                    library.lastError = error.localizedDescription
                }
            }
            .alert("Không thể thực hiện", isPresented: Binding(get: { library.lastError != nil },
                                                             set: { if !$0 { library.lastError = nil } })) {
                Button("Đóng", role: .cancel) {}
            } message: { Text(library.lastError ?? "") }
            .onAppear {
                library.refresh()
                // Kiểm thử/chụp ảnh tự động: -VNOOpenDocument <tên tệp> mở thẳng tài liệu đó.
                let args = ProcessInfo.processInfo.arguments
                if path.isEmpty, let i = args.firstIndex(of: "-VNOOpenDocument"), i + 1 < args.count,
                   let doc = library.documents.first(where: { $0.name == args[i + 1] }) {
                    path.append(doc)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "doc.on.doc").font(.system(size: 44)).foregroundStyle(.secondary)
            Text("Chưa có tài liệu").font(.title3.weight(.semibold))
            Text("Chạm «Mở từ Tệp» để chọn tệp .docx, .xlsx, .pptx, hoặc thêm tài liệu mẫu để thử ngay. Mọi tệp mở trên máy, không cần mạng.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary).padding(.horizontal, 32)
            HStack(spacing: 12) {
                Button { showPicker = true } label: { Label("Mở từ Tệp", systemImage: "folder") }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("openFromFiles")
                Button { library.addSamples() } label: { Label("Thêm tài liệu mẫu", systemImage: "doc.badge.plus") }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("addSamples")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct DocumentRow: View {
    let document: LibraryDocument

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: document.kind?.symbol ?? "doc")
                .font(.title2).frame(width: 36).foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(document.name).font(.body)
                Text(document.kind.map { "Mở bằng \($0.appName) · chỉ xem" } ?? "").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Bản DEBUG: đưa SHA-256 của tệp vào accessibilityValue để XCUITest chứng minh tệp không đổi byte sau phiên sửa.
struct DebugHashValue: ViewModifier {
    let url: URL
    func body(content: Content) -> some View {
        #if DEBUG
        content.accessibilityValue("sha256:\(DocumentLibrary.sha256(of: url))")
        #else
        content
        #endif
    }
}
