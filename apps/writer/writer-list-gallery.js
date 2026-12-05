/**
 * VN Writer — thư viện kiểu dấu đầu dòng và đánh số trên Ribbon Trang đầu.
 * Mỗi mục dùng command list hiện hữu; args chỉ chọn kiểu hiển thị.
 */

const item = (commandId, args, labelKey, label) => ({ commandId, args, labelKey, label });

export const WRITER_LIST_GALLERY = Object.freeze({
  bullet: Object.freeze([
    item("writer.list.none", null, "writer.listGallery.none", "Không"),
    item("writer.list.bullet", "disc", "writer.listGallery.bulletDisc", "•  Dấu chấm tròn"),
    item("writer.list.bullet", "square", "writer.listGallery.bulletSquare", "▪  Ô vuông"),
    item("writer.list.bullet", "dash", "writer.listGallery.bulletDash", "–  Dấu gạch"),
    item("writer.list.bullet", "arrow", "writer.listGallery.bulletArrow", "→  Mũi tên")
  ]),
  numbering: Object.freeze([
    item("writer.list.none", null, "writer.listGallery.none", "Không"),
    item("writer.list.numbered", "decimal-period", "writer.listGallery.numberDecimalPeriod", "1.  2.  3."),
    item("writer.list.numbered", "decimal-paren", "writer.listGallery.numberDecimalParen", "1)  2)  3)"),
    item("writer.list.numbered", "lower-alpha-paren", "writer.listGallery.numberLowerAlphaParen", "a)  b)  c)"),
    item("writer.list.numbered", "lower-roman-period", "writer.listGallery.numberLowerRomanPeriod", "i.  ii.  iii."),
    item("writer.list.numbered", "upper-alpha-period", "writer.listGallery.numberUpperAlphaPeriod", "A.  B.  C.")
  ])
});

