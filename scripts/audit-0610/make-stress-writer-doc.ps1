# Sinh MOT tai lieu Writer lon, nhieu cau truc, dung lam ban co dinh cho cac bai thu dai.
#
# Vi sao can: cac bai hoan tac truoc day chi dung doan van phang ngan, nen khong cham tới
# danh sach nhieu cap, bang, kieu chu tron trong mot doan, chu thich cuoi trang, ghi chu,
# theo doi thay doi, hay anh nhung. Ban sua Q82C vá `outerHTML` cua KHOI chua doan, nen
# dung rui ro nam o dung nhung cau truc long nhau do.
#
# Dung: powershell -File scripts/audit-0610/make-stress-writer-doc.ps1 -Out <duong-dan.docx> [-Chapters 20]
# Can Microsoft Word (COM, chay an). Chi dung Word de SINH ban co dinh, khong dung lam oracle.
param(
  [Parameter(Mandatory = $true)][string]$Out,
  [int]$Chapters = 20
)
$ErrorActionPreference = "Stop"

# Bao loi kem SO DONG: COM cua Word tra HRESULT tran, khong noi cho nao hong.
trap {
  Write-Output ("LOI tai dong {0}: {1}" -f $_.InvocationInfo.ScriptLineNumber, $_.Exception.Message)
  Write-Output ("   >> " + $_.InvocationInfo.Line.Trim())
  break
}

$FONTS = @("Times New Roman", "Arial", "Calibri", "Tahoma", "Courier New")
$SIZES = @(9, 10, 11, 12, 14, 18)
$LEXICON = @(
  "quyết", "định", "hướng", "dẫn", "thực", "hiện", "nhiệm", "vụ", "chuyên", "môn",
  "trường", "mầm", "non", "tiểu", "học", "giáo", "viên", "chủ", "nhiệm", "lớp",
  "kinh", "phí", "nguồn", "thu", "lệ", "phí", "ngân", "sách", "đơn", "vị",
  "báo", "cáo", "tổng", "hợp", "số", "liệu", "cuối", "kỳ", "năm", "học",
  "ủy", "ban", "nhân", "dân", "phường", "xã", "huyện", "tỉnh", "thành", "phố"
)

function Sentence([int]$seed, [int]$howMany) {
  $sb = New-Object System.Text.StringBuilder
  for ($i = 0; $i -lt $howMany; $i++) {
    $w = $LEXICON[(($seed * 31) + ($i * 17)) % $LEXICON.Count]
    if ($i -eq 0) { $w = $w.Substring(0, 1).ToUpper() + $w.Substring(1) }
    [void]$sb.Append($w)
    [void]$sb.Append($(if ($i -eq $howMany - 1) { "." } else { " " }))
  }
  $sb.ToString()
}

$existingWordPids = @(Get-CimInstance Win32_Process -Filter "Name='WINWORD.EXE'" | ForEach-Object { [int]$_.ProcessId })
$wordPids = @()
$word = New-Object -ComObject Word.Application
$word.Visible = $false
$word.DisplayAlerts = 0
try {
  $doc = $word.Documents.Add()
  $wordPids = @(Get-CimInstance Win32_Process -Filter "Name='WINWORD.EXE'" |
    Where-Object { [int]$_.ProcessId -notin $existingWordPids } | ForEach-Object { [int]$_.ProcessId })
  if ($wordPids.Count -eq 0) { throw "Khong tim thay PID Word do phien nay khoi tao." }
  Write-Output "Word COM PID: $($wordPids -join ',')"

  # Dau trang / chan trang co so trang.
  $sec = $doc.Sections.Item(1)
  $sec.Headers.Item(1).Range.Text = "Ban co dinh thu dai VN Writer - dau trang"
  $footer = $sec.Footers.Item(1).Range
  $footer.Text = "Trang "
  $footer.Collapse(0) | Out-Null
  $sec.Footers.Item(1).Range.Fields.Add($sec.Footers.Item(1).Range, 33) | Out-Null  # wdFieldPage

  $end = { $doc.Range($doc.Content.End - 1, $doc.Content.End - 1) }

  for ($c = 1; $c -le $Chapters; $c++) {
    Write-Output "  chuong $c / $Chapters"

    # --- Tieu de 1 ---
    $r = & $end; $r.InsertAfter("Chuong $c. " + (Sentence ($c * 7) 6) + "`r")
    $doc.Paragraphs.Item($doc.Paragraphs.Count - 1).Range.Style = "Heading 1"

    # --- Doan thuong dai ---
    for ($p = 1; $p -le 6; $p++) {
      $r = & $end; $r.InsertAfter((Sentence ($c * 100 + $p) 55) + "`r")
      $par = $doc.Paragraphs.Item($doc.Paragraphs.Count - 1)
      $par.Range.Style = "Normal"
      $par.Range.Font.Name = $FONTS[($c + $p) % $FONTS.Count]
      $par.Range.Font.Size = $SIZES[($c + $p) % $SIZES.Count]
    }

    # --- Doan tron NHIEU kieu chu trong CUNG mot doan ---
    $r = & $end
    $r.InsertAfter("Doan tron kieu: dam nghieng gach-chan gach-ngang chi-so-duoi chi-so-tren mau-chu to-nho.`r")
    $mixed = $doc.Paragraphs.Item($doc.Paragraphs.Count - 1).Range
    $words = $mixed.Words
    for ($w = 1; $w -le $words.Count; $w++) {
      $wr = $words.Item($w)
      switch ($w % 8) {
        0 { $wr.Font.Bold = 1 }
        1 { $wr.Font.Italic = 1 }
        2 { $wr.Font.Underline = 1 }
        3 { $wr.Font.StrikeThrough = 1 }
        4 { $wr.Font.Subscript = 1 }
        5 { $wr.Font.Superscript = 1 }
        6 { $wr.Font.Color = 255 * $w }
        7 { $wr.Font.Size = $SIZES[$w % $SIZES.Count]; $wr.Font.Name = $FONTS[$w % $FONTS.Count] }
      }
    }

    # --- Tieu de 2 + doan ---
    $r = & $end; $r.InsertAfter("Muc $c.1 " + (Sentence ($c * 13) 5) + "`r")
    $doc.Paragraphs.Item($doc.Paragraphs.Count - 1).Range.Style = "Heading 2"
    for ($p = 1; $p -le 4; $p++) {
      $r = & $end; $r.InsertAfter((Sentence ($c * 200 + $p) 40) + "`r")
      $doc.Paragraphs.Item($doc.Paragraphs.Count - 1).Range.Style = "Normal"
    }

    # --- Danh sach danh so BA CAP ---
    $firstList = $doc.Paragraphs.Count
    for ($i = 1; $i -le 12; $i++) {
      $r = & $end; $r.InsertAfter((Sentence ($c * 300 + $i) 12) + "`r")
    }
    $listRange = $doc.Range($doc.Paragraphs.Item($firstList).Range.Start,
                            $doc.Paragraphs.Item($doc.Paragraphs.Count - 1).Range.End)
    # ApplyNumberDefault() chi tao danh sach MOT cap -> dat ListLevelNumber 2/3 se loi
    # HRESULT 0x800A1200. Dung mau thu vien danh so phan cap (9 cap) thi dat duoc.
    $outlineTemplate = $word.ListGalleries.Item(3).ListTemplates.Item(1)   # 3 = wdOutlineNumberGallery
    $listRange.ListFormat.ApplyListTemplate($outlineTemplate, $false, 0, 2) # 0 = ca danh sach, 2 = kieu Word 10
    for ($i = 0; $i -lt 12; $i++) {
      $lvl = 1 + ($i % 3)
      $doc.Paragraphs.Item($firstList + $i).Range.ListFormat.ListLevelNumber = $lvl
    }

    # --- Danh sach dau dong ---
    $firstBullet = $doc.Paragraphs.Count
    for ($i = 1; $i -le 8; $i++) {
      $r = & $end; $r.InsertAfter((Sentence ($c * 400 + $i) 9) + "`r")
    }
    $doc.Range($doc.Paragraphs.Item($firstBullet).Range.Start,
               $doc.Paragraphs.Item($doc.Paragraphs.Count - 1).Range.End).ListFormat.ApplyBulletDefault()

    # --- Tieu de 3 + doan ---
    $r = & $end; $r.InsertAfter("Muc $c.1.1 " + (Sentence ($c * 17) 4) + "`r")
    $doc.Paragraphs.Item($doc.Paragraphs.Count - 1).Range.Style = "Heading 3"
    for ($p = 1; $p -le 3; $p++) {
      $r = & $end; $r.InsertAfter((Sentence ($c * 500 + $p) 30) + "`r")
      $doc.Paragraphs.Item($doc.Paragraphs.Count - 1).Range.Style = "Normal"
    }

    # --- Bang 12 hang x 5 cot, hang dau in dam, co o gop ---
    $r = & $end; $r.InsertAfter("`r")
    $tableRange = $doc.Paragraphs.Item($doc.Paragraphs.Count - 1).Range
    $tbl = $doc.Tables.Add($tableRange, 12, 5)
    $tbl.Borders.InsideLineStyle = 1
    $tbl.Borders.OutsideLineStyle = 1
    for ($row = 1; $row -le 12; $row++) {
      for ($col = 1; $col -le 5; $col++) {
        $cell = $tbl.Cell($row, $col)
        if ($row -eq 1) {
          $cell.Range.Text = "Cot $col"
          $cell.Range.Font.Bold = 1
        } else {
          $cell.Range.Text = (Sentence ($c * 1000 + $row * 10 + $col) 3)
          if (($row + $col) % 4 -eq 0) { $cell.Range.Font.Italic = 1 }
        }
      }
    }
    # Cot 5 la SO + hang cuoi dung HAM =SUM(ABOVE) (truong cong thuc cua Word).
    # Phai lam TRUOC khi gop o: gop lam hang 2 chi con 4 o nen chi so cot lech.
    for ($row = 2; $row -le 12; $row++) {
      $tbl.Cell($row, 5).Range.Text = [string](($c * 100) + $row * 7)
    }
    $tbl.Rows.Add() | Out-Null
    $tbl.Cell(13, 1).Range.Text = "Tong cong"
    $tbl.Cell(13, 1).Range.Font.Bold = 1
    # Cell.Formula la cach dung cua Word cho ham trong bang; Fields.Add(wdFieldEmpty)
    # bao "This command is not available." trong o bang.
    $tbl.Cell(13, 5).Formula("=SUM(ABOVE)") | Out-Null
    # Gop o sau cung, de khong lam lech chi so cot cua cac buoc tren.
    $tbl.Cell(2, 1).Merge($tbl.Cell(2, 2))

    # --- Chu thich cuoi trang + ghi chu + sieu lien ket ---
    $r = & $end; $r.InsertAfter((Sentence ($c * 600) 18) + "`r")
    $hostPar = $doc.Paragraphs.Item($doc.Paragraphs.Count - 1).Range
    $noteAt = $doc.Range($hostPar.Start + 5, $hostPar.Start + 5)
    $doc.Footnotes.Add($noteAt, "", "Chu thich cuoi trang cua chuong $c.") | Out-Null
    $cmtAt = $doc.Range($hostPar.Start + 1, $hostPar.Start + 9)
    $doc.Comments.Add($cmtAt, "Ghi chu kiem thu chuong $c.") | Out-Null

    $r = & $end; $r.InsertAfter("Lien ket chuong $c`r")
    $linkPar = $doc.Paragraphs.Item($doc.Paragraphs.Count - 1).Range
    $doc.Hyperlinks.Add($doc.Range($linkPar.Start, $linkPar.End - 1), "https://3tcomputer.com/vn-office", $null, $null, "Lien ket chuong $c") | Out-Null

    # --- Ngat trang cach chuong ---
    if ($c % 2 -eq 0 -and $c -lt $Chapters) {
      $r = & $end; $r.InsertParagraphAfter()
      $doc.Paragraphs.Item($doc.Paragraphs.Count - 1).Range.InsertBreak(7) | Out-Null
    }
  }

  # --- Anh nhung: khoi chua anh di duong DU PHONG cua hoan tac theo delta ---
  $png = Join-Path ([System.IO.Path]::GetDirectoryName($Out)) "stress-doc-hinh.png"
  Add-Type -AssemblyName System.Drawing
  $bmp = New-Object System.Drawing.Bitmap 120, 60
  $gfx = [System.Drawing.Graphics]::FromImage($bmp)
  $gfx.Clear([System.Drawing.Color]::SteelBlue)
  $gfx.FillEllipse([System.Drawing.Brushes]::Gold, 20, 10, 80, 40)
  $gfx.Dispose()
  $bmp.Save($png, [System.Drawing.Imaging.ImageFormat]::Png)
  $bmp.Dispose()
  for ($k = 1; $k -le 2; $k++) {
    $r = & $end; $r.InsertAfter("Doan co anh nhung so $k, dung kiem duong du phong.`r")
    $imgPar = $doc.Paragraphs.Item($doc.Paragraphs.Count - 1).Range
    $doc.InlineShapes.AddPicture($png, $false, $true, $doc.Range($imgPar.End - 1, $imgPar.End - 1)) | Out-Null
  }

  # --- Cac TRUONG (ham) cua Word: ngay thang, tham chieu cheo, muc luc ---
  $r = & $end; $r.InsertAfter("Ngay lap bao cao: `r")
  $dateHost = $doc.Paragraphs.Item($doc.Paragraphs.Count - 1).Range
  $doc.Fields.Add($doc.Range($dateHost.End - 1, $dateHost.End - 1), 31) | Out-Null   # 31 = wdFieldDate

  $anchor = $doc.Paragraphs.Item(2).Range
  $doc.Bookmarks.Add("MocThamChieu", $anchor) | Out-Null
  $r = & $end; $r.InsertAfter("Tham chieu cheo tới moc: `r")
  $refHost = $doc.Paragraphs.Item($doc.Paragraphs.Count - 1).Range
  $doc.Fields.Add($doc.Range($refHost.End - 1, $refHost.End - 1), 3, "MocThamChieu") | Out-Null  # 3 = wdFieldRef

  $tocRange = $doc.Range(0, 0)
  $doc.TablesOfContents.Add($tocRange, $true, 1, 3) | Out-Null
  $doc.Fields.Update() | Out-Null

  # --- Theo doi thay doi: hai doan co ban ghi sua ---
  $doc.TrackRevisions = $true
  $r = & $end
  $r.InsertAfter("Doan nay co ban ghi theo doi thay doi de kiem hoan tac.`r")
  $r = & $end
  $r.InsertAfter("Doan thu hai co ban ghi theo doi thay doi.`r")
  $doc.TrackRevisions = $false

  $doc.SaveAs2($Out, 16)
  $info = [ordered]@{
    doan      = $doc.Paragraphs.Count
    bang      = $doc.Tables.Count
    chu_thich = $doc.Footnotes.Count
    ghi_chu   = $doc.Comments.Count
    lien_ket  = $doc.Hyperlinks.Count
    ban_ghi   = $doc.Revisions.Count
    truong    = $doc.Fields.Count
    anh       = $doc.InlineShapes.Count
    muc_luc   = $doc.TablesOfContents.Count
    trang     = $doc.ComputeStatistics(2)
    tu        = $doc.ComputeStatistics(0)
  }
  $doc.Close(0)
  foreach ($k in $info.Keys) { Write-Output ("{0,-10} {1}" -f $k, $info[$k]) }
  Write-Output ("tep        " + $Out + "  " + [int]((Get-Item $Out).Length / 1024) + " KB")
} finally {
  if ($word) { $word.Quit(); [void][System.Runtime.InteropServices.Marshal]::FinalReleaseComObject($word) }
  $wordPids = @($wordPids + @(Get-CimInstance Win32_Process -Filter "Name='WINWORD.EXE'" |
    Where-Object { [int]$_.ProcessId -notin $existingWordPids } | ForEach-Object { [int]$_.ProcessId }) | Select-Object -Unique)
  foreach ($wordPid in $wordPids) {
    $own = Get-Process -Id $wordPid -ErrorAction SilentlyContinue
    if ($own) { $own | Wait-Process -Timeout 5 -ErrorAction SilentlyContinue }
    if (Get-Process -Id $wordPid -ErrorAction SilentlyContinue) { Stop-Process -Id $wordPid -Force -ErrorAction SilentlyContinue }
  }
}
