# P14: doc mot .docx bang Word COM AN (rieng tien trinh nay) -> JSON thuoc tinh dinh dang de so sanh truoc/sau luu.
# Chay: powershell -File p14_word_dump.ps1 -Paths a.docx,b.docx -OutDir <dir>
# JSON chua van ban doan (de can doan) -> chi de o thu muc tam, KHONG commit.
param([string[]]$Paths, [string]$OutDir, [string]$ListFile = "")
$ErrorActionPreference = "Continue"
if ($ListFile) { $Paths = @(Get-Content -Encoding UTF8 $ListFile | Where-Object { $_.Trim() }) }
$w = New-Object -ComObject Word.Application
$wpid = $null
try {
  $w.Visible = $false; $w.DisplayAlerts = 0
  try { $w.Options.CheckGrammarAsYouType = $false; $w.Options.CheckSpellingAsYouType = $false } catch {}
  foreach ($path in $Paths) {
    $name = [IO.Path]::GetFileNameWithoutExtension($path)
    $out = Join-Path $OutDir ($name + ".json")
    $doc = $null
    try {
      $doc = $w.Documents.Open($path, $false, $true, $false)
      $doc.Repaginate()
      $view = -1
      try { $view = $doc.Windows.Item(1).View.Type } catch {}
      $res = [ordered]@{ file = $path; pages = $doc.ComputeStatistics(2); view = $view }
      $secs = @()
      foreach ($s in $doc.Sections) {
        $ps = $s.PageSetup
        $hf = @()
        foreach ($k in 1..3) {
          foreach ($kind in @("H", "F")) {
            $o = if ($kind -eq "H") { $s.Headers.Item($k) } else { $s.Footers.Item($k) }
            $t = ""; $ex = $false; $sh = 0; $fl = 0
            try { $ex = [bool]$o.Exists; $t = $o.Range.Text; $sh = $o.Shapes.Count; $fl = $o.Range.Fields.Count } catch {}
            $hf += ("{0}{1}:{2}:{3}:{4}:{5}" -f $kind, $k, [int]$ex, ($t -replace '\s', '').Length, $fl, $sh)
          }
        }
        $secs += [ordered]@{
          pw = [math]::Round($ps.PageWidth, 1); ph = [math]::Round($ps.PageHeight, 1)
          mt = [math]::Round($ps.TopMargin, 1); mb = [math]::Round($ps.BottomMargin, 1)
          ml = [math]::Round($ps.LeftMargin, 1); mr = [math]::Round($ps.RightMargin, 1)
          or = $ps.Orientation; hd = [math]::Round($ps.HeaderDistance, 1); fd = [math]::Round($ps.FooterDistance, 1)
          start = $s.PageSetup.SectionStart; cols = $s.PageSetup.TextColumns.Count
          dfp = $ps.DifferentFirstPageHeaderFooter; hf = ($hf -join " ")
        }
      }
      $res.sections = $secs
      $paras = @()
      $i = 0
      foreach ($p in $doc.Paragraphs) {
        $i++
        $r = $p.Range; $f = $r.Font; $pf = $p.Format
        $lt = 0; $ls = ""
        try { $lt = $r.ListFormat.ListType; $ls = $r.ListFormat.ListString } catch {}
        $paras += [ordered]@{
          t = $r.Text; st = [string]$p.Style.NameLocal
          fn = $f.Name; fs = $f.Size; b = $f.Bold; it = $f.Italic; u = $f.Underline; c = $f.Color; hl = $r.HighlightColorIndex
          al = $pf.Alignment; lr = $pf.LineSpacingRule; lsp = [math]::Round($pf.LineSpacing, 1)
          sb = [math]::Round($pf.SpaceBefore, 1); sa = [math]::Round($pf.SpaceAfter, 1)
          li = [math]::Round($pf.LeftIndent, 1); ri = [math]::Round($pf.RightIndent, 1); fi = [math]::Round($pf.FirstLineIndent, 1)
          lt = $lt; ls = $ls; tb = [int]$r.Information(12); pg = $r.Information(3)
          pbb = $pf.PageBreakBefore; kwn = $pf.KeepWithNext; shd = $p.Shading.BackgroundPatternColor
        }
      }
      $res.paras = $paras
      $tables = @()
      foreach ($t in $doc.Tables) {
        $cells = @()
        $n = 0
        foreach ($cell in $t.Range.Cells) {
          $n++
          if ($n -gt 400) { break }
          $bt = $cell.Borders.Item(-1).LineStyle; $bl = $cell.Borders.Item(-2).LineStyle
          $cells += ("{0},{1}:{2}:{3}:{4}/{5}:{6}" -f $cell.RowIndex, $cell.ColumnIndex, [math]::Round($cell.Width, 0), $cell.Shading.BackgroundPatternColor, $bt, $bl, $cell.VerticalAlignment)
        }
        $tables += [ordered]@{
          rows = $t.Rows.Count; cols = $t.Columns.Count; ncells = $t.Range.Cells.Count; nest = $t.NestingLevel
          cells = ($cells -join " "); align = $t.Rows.Alignment; lind = [math]::Round($t.Rows.LeftIndent, 0)
        }
      }
      $res.tables = $tables
      $shapes = @()
      foreach ($sh in $doc.Shapes) {
        $ap = -1
        try { $ap = $doc.Range(0, $sh.Anchor.Start).Paragraphs.Count } catch {}
        $shapes += [ordered]@{ type = $sh.Type; ap = $ap; l = [math]::Round($sh.Left, 0); t = [math]::Round($sh.Top, 0); w = [math]::Round($sh.Width, 0); h = [math]::Round($sh.Height, 0); rh = $sh.RelativeHorizontalPosition; rv = $sh.RelativeVerticalPosition; wrap = $sh.WrapFormat.Type }
      }
      $res.shapes = $shapes
      $inl = @()
      foreach ($ish in $doc.InlineShapes) { $inl += ("{0}:{1}x{2}" -f $ish.Type, [math]::Round($ish.Width, 0), [math]::Round($ish.Height, 0)) }
      $res.inline = $inl
      $res.tocs = $doc.TablesOfContents.Count
      $fld = @{}
      foreach ($fd in $doc.Fields) { $k = [string]$fd.Type; if ($fld.ContainsKey($k)) { $fld[$k]++ } else { $fld[$k] = 1 } }
      $res.fields = $fld
      $res.footnotes = $doc.Footnotes.Count
      ($res | ConvertTo-Json -Depth 6 -Compress) | Out-File -FilePath $out -Encoding utf8
      "OK $name pages=$($res.pages) paras=$i"
    } catch {
      "ERR $name $($_.Exception.Message)"
    } finally {
      if ($doc) { try { $doc.Close(0) } catch {} }
    }
  }
} finally { $w.Quit(); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($w) }
