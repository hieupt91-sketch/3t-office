param([string]$Out = "E:\VNOffice-profiles\excel2016-ribbon-labels.json")
# Doc nhan ribbon cua Excel 2016 that qua CommandBars.GetLabelMso (CHI DOC). Moi idMso mot dong: nhan, kha dung, hien thi.
$ids = @(
 "Paste","PasteSpecialDialog","Cut","Copy","FormatPainter","FontName","FontSize","FontSizeIncrease","FontSizeDecrease","Bold","Italic","Underline","BorderGallery","FillColorPicker","FontColorPicker",
 "AlignTop","AlignMiddle","AlignBottom","Orientation","AlignLeft","AlignCenter","AlignRight","IndentDecrease","IndentIncrease","WrapText","MergeCenter","NumberFormatGallery","AccountingFormatGallery","PercentStyle","Comma","DecimalsIncrease","DecimalsDecrease",
 "ConditionalFormatting","FormatAsTableGallery","CellStylesGallery","CellsInsertDialog","CellsDeleteDialog","FormatCellsDialog","SumDropdown","FillDownDialog","Clear","SortAndFilterGallery","FindAndSelectMenu",
 "PivotTableInsert","TableInsert","PictureInsertFromFile","ShapesInsertGallery","SmartArtInsert","ChartInsert","ColumnChartInsertGallery","LineChartInsertGallery","PieChartInsertGallery","BarChartInsertGallery","AreaChartInsertGallery","ScatterChartInsertGallery","SparklineLineInsert","SlicerInsert","HyperlinkInsert","TextBoxInsert","HeaderFooterInsert","WordArtInsert","SymbolInsert","EquationInsert",
 "PageMarginsGallery","PageOrientationGallery","PageSizeGallery","PrintAreaMenu","PageBreakInsert","BackgroundPicture","PrintTitles","PageSetupDialog","GridlinesShowPrint","HeadingsShowPrint",
 "FunctionWizard","AutoSum","FunctionsRecentlyUsedGallery","FunctionsFinancialGallery","FunctionsLogicalGallery","FunctionsTextGallery","FunctionsDateTimeGallery","FunctionsLookupReferenceGallery","FunctionsMathTrigGallery","NameManager","NameDefine","CreateFromSelection","TracePrecedents","TraceDependents","RemoveArrows","ShowFormulas","ErrorChecking","EvaluateFormula","WatchWindow","CalculationOptionsMenu","CalculateNow","CalculateSheet",
 "DataFromWebQuery","ConnectionsDialog","SortDialog","SortAscendingExcel","SortDescendingExcel","FilterToggle","FilterClear","FilterReapply","FilterAdvancedDialog","TextToColumns","FlashFill","RemoveDuplicates","DataValidationMenu","Consolidate","WhatIfAnalysisMenu","Group","Ungroup","Subtotal",
 "ReviewSpelling","Thesaurus","ReviewNewComment","ReviewShowAllComments","ReviewProtectSheet","ReviewProtectWorkbook","ReviewShareWorkbook","ReviewTrackChanges","ReviewDeleteComment","ReviewNextComment","ReviewPreviousComment",
 "ViewNormalViewExcel","ViewPageBreakPreviewView","ViewPageLayoutView","ViewCustomViewsDialog","RulerShow","GridlinesShow","FormulaBarShow","HeadingsShow","ZoomDialog","Zoom100Percent","ZoomToSelection","WindowNew","WindowsArrange","WindowFreezePanesGallery","WindowSplit","WindowHide","WindowSwitchWindowsMenuExcel","MacroPlay","MacroRecord","MacroUseRelativeReferences"
)
$x = New-Object -ComObject Excel.Application
$res = @()
try {
  $x.Visible = $false
  $cb = $x.CommandBars
  foreach ($id in $ids) {
    $label = $null; $en = $null; $vis = $null
    try { $label = $cb.GetLabelMso($id) } catch {}
    try { $en = $cb.GetEnabledMso($id) } catch {}
    try { $vis = $cb.GetVisibleMso($id) } catch {}
    $res += [pscustomobject]@{ idMso = $id; label = $label; enabled = $en; visible = $vis }
  }
} finally { try { $x.Quit() } catch {} }
$res | ConvertTo-Json -Depth 3 | Out-File -FilePath $Out -Encoding utf8
"ghi " + $res.Count + " muc, co nhan: " + (($res | Where-Object { $_.label }).Count)
