import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
// ignore: depend_on_referenced_packages
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../theme/joyn_colors.dart';
import '../theme/joyn_typography.dart';

enum ReportExportFormat { pdf, xlsx, csv }

class ReportExportService {
  ReportExportService._();

  /// Builds AppBar Download & Share icon buttons for any report screen.
  static List<Widget> buildAppBarActions({
    required BuildContext context,
    required String title,
    required String periodLabel,
    String? businessName,
    Map<String, String>? summaryStats,
    required List<String> tableHeaders,
    required List<List<String>> tableRows,
    Map<int, pw.Alignment>? cellAlignments,
  }) {
    return [
      IconButton(
        icon: const Icon(Icons.download_rounded),
        tooltip: 'Download Report (PDF, XLSX, CSV)',
        onPressed: () => showDownloadOptionsSheet(
          context: context,
          title: title,
          periodLabel: periodLabel,
          businessName: businessName,
          summaryStats: summaryStats,
          tableHeaders: tableHeaders,
          tableRows: tableRows,
          cellAlignments: cellAlignments,
        ),
      ),
      IconButton(
        icon: const Icon(Icons.share_rounded),
        tooltip: 'Share Report (PDF, XLSX, CSV)',
        onPressed: () => showShareOptionsSheet(
          context: context,
          title: title,
          periodLabel: periodLabel,
          businessName: businessName,
          summaryStats: summaryStats,
          tableHeaders: tableHeaders,
          tableRows: tableRows,
          cellAlignments: cellAlignments,
        ),
      ),
    ];
  }

  static pw.Font? _cachedRegularFont;
  static pw.Font? _cachedBoldFont;

  static Future<({pw.ThemeData? theme, bool hasUnicodeFont})> _loadPdfTheme() async {
    try {
      _cachedRegularFont ??= await PdfGoogleFonts.notoSansRegular().timeout(const Duration(seconds: 4));
      _cachedBoldFont ??= await PdfGoogleFonts.notoSansBold().timeout(const Duration(seconds: 4));
      return (
        theme: pw.ThemeData.withFont(
          base: _cachedRegularFont!,
          bold: _cachedBoldFont!,
        ),
        hasUnicodeFont: true,
      );
    } catch (_) {
      return (theme: null, hasUnicodeFont: false);
    }
  }

  /// Normalizes characters so built-in PDF fonts never render tofu/box (□) glyphs.
  static String _pdfText(String input, {required bool hasUnicodeFont}) {
    if (hasUnicodeFont) {
      // Strip control characters or unsupported emoji/non-BMP glyphs that NotoSans lacks.
      return input.replaceAll(RegExp(r'[\u{10000}-\u{10FFFF}]', unicode: true), '').trim();
    }
    var out = input
        .replaceAll('₹', 'Rs. ')
        .replaceAll('•', '|')
        .replaceAll('—', '-')
        .replaceAll('–', '-')
        .replaceAll('’', "'")
        .replaceAll('‘', "'")
        .replaceAll('“', '"')
        .replaceAll('”', '"')
        .replaceAll('→', '->')
        .replaceAll('…', '...');
    // Remove any remaining non-Latin1 character (> 0x00FF) that Helvetica cannot render.
    out = out.replaceAll(RegExp(r'[^\x00-\xFF]'), '');
    return out;
  }

  /// Builds a publication-grade, legally formatted PDF document with JOYN watermark.
  static Future<pw.Document> generateReportPdf({
    required String title,
    required String periodLabel,
    String? businessName,
    Map<String, String>? summaryStats,
    required List<String> tableHeaders,
    required List<List<String>> tableRows,
    Map<int, pw.Alignment>? cellAlignments,
  }) async {
    final fontSetup = await _loadPdfTheme();
    final hasUnicode = fontSetup.hasUnicodeFont;
    String t(String s) => _pdfText(s, hasUnicodeFont: hasUnicode);

    final doc = pw.Document(
      title: t(title),
      author: t(businessName ?? 'JOYN ERP & Billing'),
      creator: 'JOYN ERP & Billing',
      theme: fontSetup.theme,
    );

    final safeHeaders = (tableHeaders.isEmpty ? <String>['Details'] : tableHeaders)
        .map(t)
        .toList();
    final safeRows = tableRows.isEmpty
        ? <List<String>>[
            List<String>.filled(safeHeaders.length, '-'),
          ]
        : tableRows.map((row) => row.map(t).toList()).toList();
    final safeBusiness = t(businessName ?? 'JOYN Merchant');
    final safeTitle = t(title);
    final safePeriod = t(periodLabel);
    final safeSummary = summaryStats?.map((k, v) => MapEntry(t(k), t(v)));

    doc.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
          theme: fontSetup.theme,
          buildBackground: (context) => pw.FullPage(
            ignoreMargins: true,
            child: pw.Center(
              child: pw.Transform.rotate(
                angle: 0.65,
                child: pw.Opacity(
                  opacity: 0.06,
                  child: pw.Column(
                    mainAxisSize: pw.MainAxisSize.min,
                    children: [
                      pw.Text(
                        'JOYN',
                        style: pw.TextStyle(
                          fontSize: 120,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.blueGrey800,
                          letterSpacing: 14,
                        ),
                      ),
                      pw.Text(
                        'VERIFIED ACCOUNTING STATEMENT',
                        style: pw.TextStyle(
                          fontSize: 14,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.blueGrey700,
                          letterSpacing: 3,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        header: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          safeBusiness,
                          style: pw.TextStyle(
                            fontSize: 14,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.blueGrey900,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          safeTitle,
                          style: pw.TextStyle(
                            fontSize: 17,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.black,
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: pw.BoxDecoration(
                          color: PdfColors.grey200,
                          borderRadius: pw.BorderRadius.circular(5),
                        ),
                        child: pw.Text(
                          safePeriod,
                          style: pw.TextStyle(
                            fontSize: 9.5,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.blueGrey800,
                          ),
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        'Generated: ${_formatDateTime(DateTime.now())}',
                        style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
                      ),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 8),
              pw.Divider(thickness: 1, color: PdfColors.grey400),
              pw.SizedBox(height: 8),
              if (safeSummary != null && safeSummary.isNotEmpty) ...[
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey100,
                    borderRadius: pw.BorderRadius.circular(5),
                    border: pw.Border.all(color: PdfColors.grey300),
                  ),
                  child: pw.Wrap(
                    spacing: 18,
                    runSpacing: 6,
                    children: safeSummary.entries.map((entry) {
                      return pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            entry.key,
                            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
                          ),
                          pw.SizedBox(height: 1),
                          pw.Text(
                            entry.value,
                            style: pw.TextStyle(
                              fontSize: 10,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.blueGrey900,
                            ),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ),
                pw.SizedBox(height: 12),
              ],
            ],
          );
        },
        footer: (context) {
          return pw.Column(
            children: [
              pw.Divider(thickness: 0.5, color: PdfColors.grey300),
              pw.SizedBox(height: 4),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    t('System-generated statement • Watermark: JOYN ERP & Billing'),
                    style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600),
                  ),
                  pw.Text(
                    'Page ${context.pageNumber} of ${context.pagesCount}',
                    style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
                  ),
                ],
              ),
            ],
          );
        },
        build: (context) {
          return [
            pw.TableHelper.fromTextArray(
              context: context,
              headers: safeHeaders,
              data: safeRows,
              headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
              ),
              headerDecoration: const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFF1E293B),
              ),
              headerHeight: 24,
              cellHeight: 20,
              cellStyle: const pw.TextStyle(fontSize: 8.2),
              cellAlignment: pw.Alignment.centerLeft,
              cellAlignments: cellAlignments ??
                  (safeHeaders.length >= 2
                      ? {
                          safeHeaders.length - 1: pw.Alignment.centerRight,
                          safeHeaders.length - 2: pw.Alignment.centerRight,
                        }
                      : const {0: pw.Alignment.centerLeft}),
              oddRowDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF8FAFC)),
              rowDecoration: const pw.BoxDecoration(
                border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5)),
              ),
            ),
          ];
        },
      ),
    );

    return doc;
  }

  /// Generates a valid UTF-8 BOM CSV string with JOYN watermark metadata.
  static String generateReportCsv({
    required String title,
    required String periodLabel,
    String? businessName,
    Map<String, String>? summaryStats,
    required List<String> tableHeaders,
    required List<List<String>> tableRows,
  }) {
    final buffer = StringBuffer();
    buffer.write('\uFEFF');
    buffer.writeln('"${_csvEsc(businessName ?? "JOYN Merchant")}"');
    buffer.writeln('"${_csvEsc(title)} - ${_csvEsc(periodLabel)}"');
    buffer.writeln('"Generated On: ${_formatDateTime(DateTime.now())}"');
    buffer.writeln('"Powered by JOYN ERP & Billing (Verified Statement)"');
    buffer.writeln();

    if (summaryStats != null && summaryStats.isNotEmpty) {
      buffer.writeln('"--- SUMMARY ---"');
      for (final entry in summaryStats.entries) {
        buffer.writeln('"${_csvEsc(entry.key)}","${_csvEsc(entry.value)}"');
      }
      buffer.writeln();
    }

    buffer.writeln(tableHeaders.map((h) => '"${_csvEsc(h)}"').join(','));
    for (final row in tableRows) {
      buffer.writeln(row.map((cell) => '"${_csvEsc(cell)}"').join(','));
    }
    buffer.writeln();
    buffer.writeln('"Watermark: JOYN ERP & Billing"');
    return buffer.toString();
  }

  /// Generates a genuine OOXML .xlsx workbook with styling and JOYN watermark row.
  static Uint8List generateReportXlsx({
    required String title,
    required String periodLabel,
    String? businessName,
    Map<String, String>? summaryStats,
    required List<String> tableHeaders,
    required List<List<String>> tableRows,
  }) {
    final rows = <List<_XlsxCell>>[];
    rows.add([_XlsxCell(businessName ?? 'JOYN Merchant', styleIndex: 1)]);
    rows.add([_XlsxCell('$title — $periodLabel', styleIndex: 1)]);
    rows.add([_XlsxCell('Generated: ${_formatDateTime(DateTime.now())} | Watermark: JOYN ERP & Billing', styleIndex: 0)]);
    rows.add([]);

    if (summaryStats != null && summaryStats.isNotEmpty) {
      rows.add([_XlsxCell('SUMMARY', styleIndex: 1)]);
      for (final e in summaryStats.entries) {
        rows.add([_XlsxCell(e.key, styleIndex: 0), _XlsxCell(e.value, styleIndex: 1)]);
      }
      rows.add([]);
    }

    rows.add(tableHeaders.map((h) => _XlsxCell(h, styleIndex: 2)).toList());
    for (final r in tableRows) {
      rows.add(r.map((c) => _XlsxCell(c, styleIndex: 0)).toList());
    }
    rows.add([]);
    rows.add([_XlsxCell('System-generated statement • Powered by JOYN ERP & Billing', styleIndex: 0)]);

    final sheetXml = StringBuffer();
    sheetXml.write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>');
    sheetXml.write('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">');
    sheetXml.write('<sheetData>');
    for (var rIdx = 0; rIdx < rows.length; rIdx++) {
      final rNum = rIdx + 1;
      sheetXml.write('<row r="$rNum">');
      final rowCells = rows[rIdx];
      for (var cIdx = 0; cIdx < rowCells.length; cIdx++) {
        final colRef = _colName(cIdx) + rNum.toString();
        final cell = rowCells[cIdx];
        sheetXml.write('<c r="$colRef" t="inlineStr" s="${cell.styleIndex}"><is><t>${_xmlEsc(cell.value)}</t></is></c>');
      }
      sheetXml.write('</row>');
    }
    sheetXml.write('</sheetData>');
    sheetXml.write('</worksheet>');

    const contentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '</Types>';

    const rootRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>';

    const workbookXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="Report" sheetId="1" r:id="rId1"/></sheets>'
        '</workbook>';

    const workbookRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>';

    const stylesXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<fonts count="3">'
        '<font><sz val="11"/><name val="Calibri"/></font>'
        '<font><b/><sz val="12"/><name val="Calibri"/></font>'
        '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>'
        '</fonts>'
        '<fills count="3">'
        '<fill><patternFill patternType="none"/></fill>'
        '<fill><patternFill patternType="gray125"/></fill>'
        '<fill><patternFill patternType="solid"><fgColor rgb="FF1E293B"/></patternFill></fill>'
        '</fills>'
        '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="3">'
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
        '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
        '<xf numFmtId="0" fontId="2" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>'
        '</cellXfs>'
        '</styleSheet>';

    final archive = Archive();
    void addFile(String name, List<int> bytes) {
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    addFile('[Content_Types].xml', utf8.encode(contentTypes));
    addFile('_rels/.rels', utf8.encode(rootRels));
    addFile('xl/workbook.xml', utf8.encode(workbookXml));
    addFile('xl/_rels/workbook.xml.rels', utf8.encode(workbookRels));
    addFile('xl/styles.xml', utf8.encode(stylesXml));
    addFile('xl/worksheets/sheet1.xml', utf8.encode(sheetXml.toString()));

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  /// Runs export/render with a live percentage progress modal, then shares or downloads immediately.
  static Future<void> executeExport({
    required BuildContext context,
    required ReportExportFormat format,
    required bool isShare,
    required String title,
    required String periodLabel,
    String? businessName,
    Map<String, String>? summaryStats,
    required List<String> tableHeaders,
    required List<List<String>> tableRows,
    Map<int, pw.Alignment>? cellAlignments,
  }) async {
    final progressNotifier = ValueNotifier<double>(0.15);
    final stageNotifier = ValueNotifier<String>('Preparing report data...');

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          content: ValueListenableBuilder<double>(
            valueListenable: progressNotifier,
            builder: (_, progress, _) {
              final pct = (progress * 100).clamp(0, 100).toInt();
              return ValueListenableBuilder<String>(
                valueListenable: stageNotifier,
                builder: (_, stage, _) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 6),
                      CircularProgressIndicator(value: progress),
                      const SizedBox(height: 16),
                      Text(
                        'Rendering ${format.name.toUpperCase()} ($pct%)',
                        style: JoynTypography.bodyLarge.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        stage,
                        textAlign: TextAlign.center,
                        style: JoynTypography.caption.copyWith(color: JoynColors.secondaryText),
                      ),
                      const SizedBox(height: 12),
                      LinearProgressIndicator(
                        value: progress,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );

    try {
      await Future.delayed(const Duration(milliseconds: 120));
      progressNotifier.value = 0.45;
      stageNotifier.value = format == ReportExportFormat.pdf
          ? 'Applying JOYN watermark & legal layout...'
          : 'Formatting spreadsheet columns...';

      late Uint8List bytes;
      late String ext;
      late String mime;

      if (format == ReportExportFormat.pdf) {
        final doc = await generateReportPdf(
          title: title,
          periodLabel: periodLabel,
          businessName: businessName,
          summaryStats: summaryStats,
          tableHeaders: tableHeaders,
          tableRows: tableRows,
          cellAlignments: cellAlignments,
        );
        progressNotifier.value = 0.78;
        stageNotifier.value = 'Building PDF pages...';
        bytes = await doc.save();
        ext = 'pdf';
        mime = 'application/pdf';
      } else if (format == ReportExportFormat.xlsx) {
        bytes = generateReportXlsx(
          title: title,
          periodLabel: periodLabel,
          businessName: businessName,
          summaryStats: summaryStats,
          tableHeaders: tableHeaders,
          tableRows: tableRows,
        );
        ext = 'xlsx';
        mime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      } else {
        final csv = generateReportCsv(
          title: title,
          periodLabel: periodLabel,
          businessName: businessName,
          summaryStats: summaryStats,
          tableHeaders: tableHeaders,
          tableRows: tableRows,
        );
        bytes = Uint8List.fromList(utf8.encode(csv));
        ext = 'csv';
        mime = 'text/csv';
      }

      progressNotifier.value = 0.95;
      stageNotifier.value = isShare ? 'Opening share sheet...' : 'Saving to Downloads...';

      final fileName = '${_sanitize(title)}_${_sanitize(periodLabel)}.$ext';
      final tempDir = await getTemporaryDirectory();
      final tempFile = File('${tempDir.path}/$fileName');
      await tempFile.writeAsBytes(bytes, flush: true);

      File? savedFile;
      if (!isShare) {
        savedFile = await _saveToDownloads(fileName, bytes) ?? tempFile;
      }

      progressNotifier.value = 1.0;
      stageNotifier.value = 'Done! 100%';
      await Future.delayed(const Duration(milliseconds: 180));

      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }

      if (isShare) {
        if (format == ReportExportFormat.pdf) {
          await Printing.sharePdf(bytes: bytes, filename: fileName);
        } else {
          await Share.shareXFiles(
            [XFile(tempFile.path, mimeType: mime)],
            subject: '$title ($periodLabel)',
            text: '$title ($periodLabel) — Powered by JOYN',
          );
        }
      } else {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Downloaded: ${savedFile?.path ?? fileName}'),
              backgroundColor: JoynColors.success,
              behavior: SnackBarBehavior.floating,
              margin: const EdgeInsets.all(16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          );
        }
        if (format == ReportExportFormat.pdf) {
          await Printing.layoutPdf(onLayout: (_) => bytes, name: fileName);
        }
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        _showError(context, 'Failed to export ${format.name.toUpperCase()}: $e');
      }
    } finally {
      progressNotifier.dispose();
      stageNotifier.dispose();
    }
  }

  static Future<File?> _saveToDownloads(String fileName, Uint8List bytes) async {
    try {
      if (Platform.isAndroid) {
        final downloadsDir = Directory('/storage/emulated/0/Download');
        if (await downloadsDir.exists()) {
          final file = File('${downloadsDir.path}/$fileName');
          await file.writeAsBytes(bytes, flush: true);
          return file;
        }
      }
      final docsDir = await getApplicationDocumentsDirectory();
      final file = File('${docsDir.path}/$fileName');
      await file.writeAsBytes(bytes, flush: true);
      return file;
    } catch (_) {
      return null;
    }
  }

  /// Print or Preview PDF (calls system printer & previewer)
  static Future<void> printPdf({
    required BuildContext context,
    required String title,
    required String periodLabel,
    String? businessName,
    Map<String, String>? summaryStats,
    required List<String> tableHeaders,
    required List<List<String>> tableRows,
    Map<int, pw.Alignment>? cellAlignments,
  }) async {
    await executeExport(
      context: context,
      format: ReportExportFormat.pdf,
      isShare: false,
      title: title,
      periodLabel: periodLabel,
      businessName: businessName,
      summaryStats: summaryStats,
      tableHeaders: tableHeaders,
      tableRows: tableRows,
      cellAlignments: cellAlignments,
    );
  }

  /// Share PDF directly to WhatsApp, Drive, Email, etc.
  static Future<void> sharePdf({
    required BuildContext context,
    required String title,
    required String periodLabel,
    String? businessName,
    Map<String, String>? summaryStats,
    required List<String> tableHeaders,
    required List<List<String>> tableRows,
    Map<int, pw.Alignment>? cellAlignments,
  }) async {
    await executeExport(
      context: context,
      format: ReportExportFormat.pdf,
      isShare: true,
      title: title,
      periodLabel: periodLabel,
      businessName: businessName,
      summaryStats: summaryStats,
      tableHeaders: tableHeaders,
      tableRows: tableRows,
      cellAlignments: cellAlignments,
    );
  }

  /// Export & Share Excel (.xlsx)
  static Future<void> exportAndShareExcel({
    required BuildContext context,
    required String title,
    required String periodLabel,
    String? businessName,
    Map<String, String>? summaryStats,
    required List<String> tableHeaders,
    required List<List<String>> tableRows,
  }) async {
    await executeExport(
      context: context,
      format: ReportExportFormat.xlsx,
      isShare: true,
      title: title,
      periodLabel: periodLabel,
      businessName: businessName,
      summaryStats: summaryStats,
      tableHeaders: tableHeaders,
      tableRows: tableRows,
    );
  }

  /// Download Sheet (PDF, XLSX, CSV)
  static Future<void> showDownloadOptionsSheet({
    required BuildContext context,
    required String title,
    required String periodLabel,
    String? businessName,
    Map<String, String>? summaryStats,
    required List<String> tableHeaders,
    required List<List<String>> tableRows,
    Map<int, pw.Alignment>? cellAlignments,
  }) async {
    await _showFormatSheet(
      context: context,
      isShare: false,
      sheetTitle: 'Download Report',
      title: title,
      periodLabel: periodLabel,
      businessName: businessName,
      summaryStats: summaryStats,
      tableHeaders: tableHeaders,
      tableRows: tableRows,
      cellAlignments: cellAlignments,
    );
  }

  /// Share Sheet (PDF, XLSX, CSV)
  static Future<void> showShareOptionsSheet({
    required BuildContext context,
    required String title,
    required String periodLabel,
    String? businessName,
    Map<String, String>? summaryStats,
    required List<String> tableHeaders,
    required List<List<String>> tableRows,
    Map<int, pw.Alignment>? cellAlignments,
  }) async {
    await _showFormatSheet(
      context: context,
      isShare: true,
      sheetTitle: 'Share Report',
      title: title,
      periodLabel: periodLabel,
      businessName: businessName,
      summaryStats: summaryStats,
      tableHeaders: tableHeaders,
      tableRows: tableRows,
      cellAlignments: cellAlignments,
    );
  }

  /// Legacy PDF Options Sheet (now includes PDF, XLSX, CSV Download & Share)
  static Future<void> showPdfOptionsSheet({
    required BuildContext context,
    required String title,
    required String periodLabel,
    String? businessName,
    Map<String, String>? summaryStats,
    required List<String> tableHeaders,
    required List<List<String>> tableRows,
    Map<int, pw.Alignment>? cellAlignments,
  }) async {
    await showDownloadOptionsSheet(
      context: context,
      title: title,
      periodLabel: periodLabel,
      businessName: businessName,
      summaryStats: summaryStats,
      tableHeaders: tableHeaders,
      tableRows: tableRows,
      cellAlignments: cellAlignments,
    );
  }

  /// Legacy Excel Options Sheet (now includes XLSX & CSV Download & Share)
  static Future<void> showExcelOptionsSheet({
    required BuildContext context,
    required String title,
    required String periodLabel,
    String? businessName,
    Map<String, String>? summaryStats,
    required List<String> tableHeaders,
    required List<List<String>> tableRows,
  }) async {
    await showShareOptionsSheet(
      context: context,
      title: title,
      periodLabel: periodLabel,
      businessName: businessName,
      summaryStats: summaryStats,
      tableHeaders: tableHeaders,
      tableRows: tableRows,
    );
  }

  static Future<void> _showFormatSheet({
    required BuildContext context,
    required bool isShare,
    required String sheetTitle,
    required String title,
    required String periodLabel,
    String? businessName,
    Map<String, String>? summaryStats,
    required List<String> tableHeaders,
    required List<List<String>> tableRows,
    Map<int, pw.Alignment>? cellAlignments,
  }) async {
    final verb = isShare ? 'Share' : 'Download';
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          decoration: const BoxDecoration(
            color: JoynColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: JoynColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: JoynColors.primary.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isShare ? Icons.share_rounded : Icons.download_rounded,
                      color: JoynColors.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    sheetTitle,
                    style: JoynTypography.titleMedium.copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                      color: JoynColors.primaryText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _buildActionTile(
                icon: Icons.picture_as_pdf_rounded,
                iconColor: JoynColors.error,
                title: '$verb as PDF (.pdf)',
                subtitle: 'Standard legal layout with JOYN watermark',
                onTap: () {
                  Navigator.pop(sheetContext);
                  executeExport(
                    context: context,
                    format: ReportExportFormat.pdf,
                    isShare: isShare,
                    title: title,
                    periodLabel: periodLabel,
                    businessName: businessName,
                    summaryStats: summaryStats,
                    tableHeaders: tableHeaders,
                    tableRows: tableRows,
                    cellAlignments: cellAlignments,
                  );
                },
              ),
              const SizedBox(height: 10),
              _buildActionTile(
                icon: Icons.table_chart_rounded,
                iconColor: JoynColors.success,
                title: '$verb as Excel (.xlsx)',
                subtitle: 'Formatted Microsoft Excel workbook',
                onTap: () {
                  Navigator.pop(sheetContext);
                  executeExport(
                    context: context,
                    format: ReportExportFormat.xlsx,
                    isShare: isShare,
                    title: title,
                    periodLabel: periodLabel,
                    businessName: businessName,
                    summaryStats: summaryStats,
                    tableHeaders: tableHeaders,
                    tableRows: tableRows,
                  );
                },
              ),
              const SizedBox(height: 10),
              _buildActionTile(
                icon: Icons.grid_on_rounded,
                iconColor: Colors.blueGrey,
                title: '$verb as CSV (.csv)',
                subtitle: 'Universal UTF-8 spreadsheet format',
                onTap: () {
                  Navigator.pop(sheetContext);
                  executeExport(
                    context: context,
                    format: ReportExportFormat.csv,
                    isShare: isShare,
                    title: title,
                    periodLabel: periodLabel,
                    businessName: businessName,
                    summaryStats: summaryStats,
                    tableHeaders: tableHeaders,
                    tableRows: tableRows,
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  static Widget _buildActionTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: JoynColors.background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: JoynColors.border),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: JoynTypography.bodyLarge.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                      color: JoynColors.primaryText,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: JoynTypography.caption.copyWith(
                      color: JoynColors.secondaryText,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios_rounded, size: 13, color: JoynColors.secondaryText),
          ],
        ),
      ),
    );
  }

  static void _showError(BuildContext context, String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: JoynColors.error,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  static String _formatDateTime(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  static String _sanitize(String text) {
    return text.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
  }

  static String _csvEsc(String v) => v.replaceAll('"', '""');

  static String _xmlEsc(String v) => v
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  static String _colName(int index) {
    var idx = index + 1;
    var name = '';
    while (idx > 0) {
      final rem = (idx - 1) % 26;
      name = String.fromCharCode(65 + rem) + name;
      idx = (idx - 1) ~/ 26;
    }
    return name;
  }
}

class _XlsxCell {
  final String value;
  final int styleIndex;
  const _XlsxCell(this.value, {this.styleIndex = 0});
}
