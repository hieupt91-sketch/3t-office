# P14: dung tai lieu thu bang Word COM AN: bang/viền/to nen/o gop, dau-chan trang + so trang, section ngang,
# danh so nhieu cap, bullet, ngat trang, muc luc, hinh noi + anh inline, chu thich cuoi trang, tab.
param([string]$Path = "E:\VNOffice-profiles\p14\rich2_src.docx", [string]$Png = "E:\VNOffice-profiles\p14\p14_img.png")
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap 120, 80
$g = [System.Drawing.Graphics]::FromImage($bmp); $g.Clear([System.Drawing.Color]::SteelBlue); $g.Dispose()
$bmp.Save($Png, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
$w = New-Object -ComObject Word.Application
try {
  $w.Visible = $false; $w.DisplayAlerts = 0
  $d = $w.Documents.Add()
  $ps = $d.Sections(1).PageSetup
  $ps.PaperSize = 7  # A4
  $ps.TopMargin = 56.7; $ps.BottomMargin = 56.7; $ps.LeftMargin = 85; $ps.RightMargin = 42.5
  $sel = $w.Selection
  function Para([string]$text) { $sel.TypeText($text); $sel.TypeParagraph() }
  Para "R00 muc luc o duoi"
  $tocAnchor = $sel.Range
  $sel.TypeParagraph()
  $sel.Style = $d.Styles.Item(-2); Para "R01 tieu de cap 1"
  $sel.Style = $d.Styles.Item(-3); Para "R02 tieu de cap 2"
  $sel.Style = $d.Styles.Item(-1)
  $sel.Font.Name = "Times New Roman"; $sel.Font.Size = 13
  $sel.ParagraphFormat.Alignment = 3; $sel.ParagraphFormat.LineSpacingRule = 1
  Para "R03 doan can deu gian dong ruoi Times 13 du dai de xuong dong nhieu lan trong trang giay A4 khi in ra de kiem tra dong deu hai ben"
  $sel.ParagraphFormat.Alignment = 0; $sel.ParagraphFormat.LineSpacingRule = 0; $sel.Font.Size = 11; $sel.Font.Name = "Calibri"
  $lt = $w.ListGalleries.Item(3).ListTemplates.Item(1)
  $startList = $sel.Range.Start
  Para "R04 muc so mot"
  Para "R05 muc con cap hai"
  Para "R06 muc so hai"
  $r = $d.Range($startList, $sel.Range.Start - 1)
  $r.ListFormat.ApplyListTemplate($lt, $false)
  $d.Range($startList, $sel.Range.Start - 1).Paragraphs(2).Range.ListFormat.ListLevelNumber = 2
  $sel.Range.ListFormat.RemoveNumbers()
  $startB = $sel.Range.Start
  Para "R07 gach dau dong mot"
  Para "R08 gach dau dong hai"
  $d.Range($startB, $sel.Range.Start - 1).ListFormat.ApplyListTemplate($w.ListGalleries.Item(1).ListTemplates.Item(1), $false)
  $sel.Range.ListFormat.RemoveNumbers()
  $t = $d.Tables.Add($sel.Range, 4, 4)
  $t.Borders.Enable = 1
  $widths = 60, 120, 90, 150
  for ($c = 1; $c -le 4; $c++) { $t.Columns($c).Width = $widths[$c - 1] }
  for ($rr = 1; $rr -le 4; $rr++) { for ($c = 1; $c -le 4; $c++) { $t.Cell($rr, $c).Range.Text = ("T{0}{1} o bang" -f $rr, $c) } }
  for ($c = 1; $c -le 4; $c++) { $t.Cell(1, $c).Shading.BackgroundPatternColor = 12632256 }
  $t.Cell(3, 2).Shading.BackgroundPatternColor = 65535
  $t.Cell(4, 4).Borders.Item(-3).LineStyle = 7; $t.Cell(4, 4).Borders.Item(-3).LineWidth = 12
  $t.Cell(2, 1).Merge($t.Cell(3, 1))
  $t.Cell(1, 3).Merge($t.Cell(1, 4))
  $t.Cell(4, 2).VerticalAlignment = 1
  $sel.EndKey(6) | Out-Null
  Para "R09 sau bang"
  $sel.InsertBreak(7)
  Para "R10 sau ngat trang"
  $sel.ParagraphFormat.TabStops.ClearAll(); [void]$sel.ParagraphFormat.TabStops.Add(200, 2, 1)
  $sel.TypeText("R11 tab phai"); $sel.TypeText("`t"); $sel.TypeText("cot hai"); $sel.TypeParagraph()
  $sel.ParagraphFormat.TabStops.ClearAll()
  $sel.Font.Color = 255; $sel.Font.Underline = 1; $sel.Font.Name = "Arial"
  Para "R12 chu do gach chan Arial"
  $sel.Font.Color = -16777216; $sel.Font.Underline = 0; $sel.Font.Name = "Calibri"
  $sel.TypeText("R13 co chu thich cuoi trang")
  [void]$d.Footnotes.Add($sel.Range, [Type]::Missing, "chu thich mot")
  $sel.TypeParagraph()
  $sel.TypeText("R14 anh inline ")
  [void]$sel.InlineShapes.AddPicture($Png, $false, $true)
  $sel.TypeParagraph()
  Para "R15 doan neo hinh noi"
  $anchorPara = $d.Paragraphs($d.Paragraphs.Count - 1).Range
  $box = $d.Shapes.AddTextbox(1, 200, 40, 120, 50, $anchorPara)
  $box.TextFrame.TextRange.Text = "HOP VAN BAN"
  $box.RelativeHorizontalPosition = 2; $box.RelativeVerticalPosition = 2; $box.Left = 200; $box.Top = 10
  $box.WrapFormat.Type = 0
  Para "R16 cuoi section mot"
  $sel.InsertBreak(2)
  $s2 = $d.Sections(2).PageSetup
  $s2.Orientation = 1; $s2.TopMargin = 42; $s2.LeftMargin = 60
  Para "R17 section hai trang ngang"
  Para "R18 doan cuoi"
  # dau trang / chan trang (section 1, lien ket sang section 2)
  $h = $d.Sections(1).Headers(1).Range; $h.Text = "DAU TRANG P14 "
  $h.Collapse(0); [void]$d.Fields.Add($h, 33)
  $f = $d.Sections(1).Footers(1).Range; $f.Text = "Trang "
  $f.Collapse(0); [void]$d.Fields.Add($f, 33)
  $f = $d.Sections(1).Footers(1).Range; $f.Collapse(0); $f.InsertAfter(" / "); $f.Collapse(0); [void]$d.Fields.Add($f, 26)
  $f.ParagraphFormat.Alignment = 1
  [void]$d.TablesOfContents.Add($tocAnchor, $true, 1, 3)
  $d.SaveAs2($Path, 16); $d.Close(0); "made $Path"
} finally { $w.Quit(); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($w) }
