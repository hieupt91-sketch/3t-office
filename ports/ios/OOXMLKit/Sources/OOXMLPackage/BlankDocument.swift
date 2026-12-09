import Foundation

/// Các phần XML dùng chung khi tạo tài liệu từ trống (GĐ A soạn thảo).
///
/// Nội dung là phần tối thiểu theo ECMA-376: theme DrawingML chuẩn của Office
/// (bảng màu + phông chữ mặc định) và docProps/core.xml rỗng — cùng hình dạng
/// `PackageTools.setProperties` tạo ra khi phần này chưa có. Không chép từ tệp
/// mẫu nào: các giá trị màu/phông là giá trị chuẩn của theme Office.
public enum BlankDocument {
    /// Theme Office: clrScheme 12 khe chuẩn, fontScheme Cambria/Calibri,
    /// fmtScheme tối thiểu (3 fill + 3 line + 3 effect + 3 bgFill).
    public static func themeDocument() throws -> XDocument {
        try XDocument(string: """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <a:theme xmlns:a="\(NS.a.primaryURI)" name="Office"><a:themeElements><a:clrScheme name="Office"><a:dk1><a:sysClr val="windowText" lastClr="000000"/></a:dk1><a:lt1><a:sysClr val="window" lastClr="FFFFFF"/></a:lt1><a:dk2><a:srgbClr val="1F497D"/></a:dk2><a:lt2><a:srgbClr val="EEECE1"/></a:lt2><a:accent1><a:srgbClr val="4F81BD"/></a:accent1><a:accent2><a:srgbClr val="C0504D"/></a:accent2><a:accent3><a:srgbClr val="9BBB59"/></a:accent3><a:accent4><a:srgbClr val="8064A2"/></a:accent4><a:accent5><a:srgbClr val="4BACC6"/></a:accent5><a:accent6><a:srgbClr val="F79646"/></a:accent6><a:hlink><a:srgbClr val="0000FF"/></a:hlink><a:folHlink><a:srgbClr val="800080"/></a:folHlink></a:clrScheme><a:fontScheme name="Office"><a:majorFont><a:latin typeface="Cambria"/><a:ea typeface=""/><a:cs typeface=""/></a:majorFont><a:minorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:minorFont></a:fontScheme><a:fmtScheme name="Office"><a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:fillStyleLst><a:lnStyleLst><a:ln w="9525" cap="flat" cmpd="sng" algn="ctr"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:prstDash val="solid"/></a:ln><a:ln w="9525" cap="flat" cmpd="sng" algn="ctr"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:prstDash val="solid"/></a:ln><a:ln w="9525" cap="flat" cmpd="sng" algn="ctr"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:prstDash val="solid"/></a:ln></a:lnStyleLst><a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst><a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:bgFillStyleLst></a:fmtScheme></a:themeElements></a:theme>
        """)
    }

    /// docProps/core.xml rỗng (không tiêu đề/tác giả/ngày tháng).
    public static func corePropertiesDocument() throws -> XDocument {
        try XDocument(string: """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <cp:coreProperties xmlns:cp="\(NS.cp.primaryURI)" xmlns:dc="\(NS.dc.primaryURI)" xmlns:dcterms="\(NS.dcterms.primaryURI)" xmlns:xsi="\(NS.xsi.primaryURI)"/>
        """)
    }
}
