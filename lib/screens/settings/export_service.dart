import 'dart:convert';
import 'dart:typed_data';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/currency_service.dart';

class ExportRow {
  ExportRow({
    required this.date,
    required this.type,
    required this.category,
    required this.account,
    required this.amount,
    required this.note,
  });

  final String date;
  final String type; // Income or Expense
  final String category;
  final String account;
  final double amount;
  final String note;
}

/// Reads the user's records from Supabase and saves them as CSV or PDF.
class ExportService {
  static final _client = Supabase.instance.client;

  // ---------- reading data ----------

  static dynamic _pick(Map<String, dynamic> row, List<String> keys) {
    for (final k in keys) {
      final v = row[k];
      if (v != null) return v;
    }
    return null;
  }

  /// Reads every row (Supabase returns max 1000 per request, so we page).
  static Future<List<Map<String, dynamic>>> _readAll(
    String table, {
    String? userId,
  }) async {
    final all = <Map<String, dynamic>>[];
    const page = 1000;
    var from = 0;
    while (true) {
      var q = _client.from(table).select();
      if (userId != null) q = q.eq('user_id', userId);
      final data = await q.range(from, from + page - 1);
      final list = List<Map<String, dynamic>>.from(data as List);
      all.addAll(list);
      if (list.length < page) break;
      from += page;
    }
    return all;
  }

  static Future<List<ExportRow>> loadRows() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw Exception('Please log in to export your data.');
    }

    final records = await _readAll('income_expense_records', userId: user.id);

    final categoryNames = <String, String>{};
    try {
      for (final c in await _readAll('categories')) {
        final id = _pick(c, ['category_id', 'id']);
        final name = _pick(c, ['category_name', 'name']);
        if (id != null && name != null) categoryNames['$id'] = '$name';
      }
    } catch (_) {}

    // Only three funds exist: Card, Mobile Banking and Cash.
    final accountNames = <String, String>{};
    try {
      for (final a in await _readAll('financial_accounts', userId: user.id)) {
        final id = _pick(a, ['account_id', 'id']);
        if (id == null) continue;
        final type = '${a['account_type'] ?? ''}';
        accountNames['$id'] = type == 'card'
            ? 'Card'
            : type == 'mobile_banking'
            ? 'Mobile Banking'
            : 'Cash';
      }
    } catch (_) {}

    String dateOf(Map<String, dynamic> r) {
      final v = _pick(r, [
        'record_date',
        'transaction_date',
        'date',
        'created_at',
      ]);
      return v == null ? '' : '$v';
    }

    records.sort((a, b) => dateOf(b).compareTo(dateOf(a))); // newest first

    return records.map((r) {
      final d = dateOf(r);
      final type = '${r['record_type'] ?? ''}'.toLowerCase();
      return ExportRow(
        date: d.length >= 10 ? d.substring(0, 10) : d,
        type: type.contains('income') ? 'Income' : 'Expense',
        category: categoryNames['${r['category_id']}'] ?? '',
        account: accountNames['${r['account_id']}'] ?? '',
        // Shown in the chosen currency (saved amounts are in BDT).
        amount: CurrencyService.toDisplay(
          double.tryParse('${r['amount']}') ?? 0,
        ),
        note: '${r['description'] ?? ''}',
      );
    }).toList();
  }

  // ---------- CSV ----------

  static String _csvCell(String v) {
    if (v.contains(',') ||
        v.contains('"') ||
        v.contains('\n') ||
        v.contains('\r')) {
      return '"${v.replaceAll('"', '""')}"';
    }
    return v;
  }

  static Uint8List buildCsv(List<ExportRow> rows) {
    final sb = StringBuffer(
      'Date,Type,Category,Fund,Amount (${CurrencyService.code.value}),Note\r\n',
    );
    for (final r in rows) {
      sb.write(
        [
          r.date,
          r.type,
          r.category,
          r.account,
          r.amount.toStringAsFixed(2),
          r.note,
        ].map(_csvCell).join(','),
      );
      sb.write('\r\n');
    }
    // BOM at the start so Excel opens Bangla / symbols correctly.
    return Uint8List.fromList([
      0xEF,
      0xBB,
      0xBF,
      ...utf8.encode(sb.toString()),
    ]);
  }

  // ---------- PDF ----------
  // Written by hand (plain text table), so no extra PDF package is needed.

  /// The built-in PDF font only knows Latin letters, so other characters
  /// (for example Bangla) become "?" and line breaks become spaces.
  static String _latin(String s) => String.fromCharCodes(
    s.runes.map((c) => c < 32 ? 32 : (c < 256 ? c : 63)),
  );

  static String _pdfText(String s) => _latin(
    s,
  ).replaceAll('\\', '\\\\').replaceAll('(', '\\(').replaceAll(')', '\\)');

  static String _fit(String s, double width, double fontSize) {
    final maxChars = ((width - 4) / (fontSize * 0.52)).floor();
    final t = _latin(s);
    if (t.length <= maxChars) return t;
    return maxChars <= 2 ? '' : '${t.substring(0, maxChars - 2)}..';
  }

  static String _num(double v) => v.toStringAsFixed(2);

  static Uint8List buildPdf(List<ExportRow> rows) {
    const pageW = 595.0, pageH = 842.0, margin = 40.0;
    const fs = 9.0, lineH = 15.0;
    final headers = [
      'Date',
      'Type',
      'Category',
      'Fund',
      'Amount (${CurrencyService.code.value})',
      'Note',
    ];
    const widths = [58.0, 46.0, 96.0, 92.0, 82.0, 135.0];

    double income = 0, expense = 0;
    for (final r in rows) {
      if (r.type == 'Income') {
        income += r.amount;
      } else {
        expense += r.amount;
      }
    }
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final stamp = '${now.year}-${two(now.month)}-${two(now.day)}';

    // How many table rows fit: first page has a title + summary on top.
    final firstCap = ((pageH - margin * 2 - 70) / lineH).floor() - 1;
    final otherCap = ((pageH - margin * 2 - 20) / lineH).floor() - 1;
    final pages = <List<ExportRow>>[];
    var i = 0;
    while (i < rows.length || pages.isEmpty) {
      final cap = pages.isEmpty ? firstCap : otherCap;
      final end = (i + cap) > rows.length ? rows.length : i + cap;
      pages.add(rows.sublist(i, end));
      i = end;
      if (i >= rows.length) break;
    }

    final contents = <String>[];
    for (var p = 0; p < pages.length; p++) {
      final c = StringBuffer();
      double y = pageH - margin;

      void text(
        String t,
        double x,
        double yy, {
        bool bold = false,
        double size = fs,
      }) {
        c.write(
          'BT /${bold ? 'F2' : 'F1'} $size Tf ${_num(x)} ${_num(yy)} Td (${_pdfText(t)}) Tj ET\n',
        );
      }

      if (p == 0) {
        text(
          'Fort Vault - Transaction Report',
          margin,
          y - 14,
          bold: true,
          size: 16,
        );
        text(stamp, pageW - margin - 55, y - 14);
        y -= 34;
        text(
          'Records: ${rows.length}    Total income: ${_num(income)}    '
          'Total expense: ${_num(expense)}    Balance: ${_num(income - expense)}',
          margin,
          y - 8,
        );
        y -= 36;
      }

      // header row
      var x = margin;
      c.write(
        '0.88 g ${_num(margin)} ${_num(y - 4)} ${_num(pageW - margin * 2)} ${_num(lineH)} re f 0 g\n',
      );
      for (var k = 0; k < headers.length; k++) {
        text(headers[k], x + 2, y, bold: true);
        x += widths[k];
      }
      y -= lineH;

      for (final r in pages[p]) {
        final cells = [
          r.date,
          r.type,
          r.category,
          r.account,
          _num(r.amount),
          r.note,
        ];
        x = margin;
        for (var k = 0; k < cells.length; k++) {
          text(_fit(cells[k], widths[k], fs), x + 2, y);
          x += widths[k];
        }
        y -= lineH;
      }

      text(
        'Page ${p + 1} of ${pages.length}',
        pageW - margin - 55,
        margin - 18,
      );
      contents.add(c.toString());
    }

    // ---- assemble the PDF file ----
    final objs = <String>[
      '<< /Type /Catalog /Pages 2 0 R >>',
      '', // pages object, filled below
      '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>',
      '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>',
    ];
    final kids = <String>[];
    for (var p = 0; p < contents.length; p++) {
      final pageId = 5 + p * 2;
      final contentId = pageId + 1;
      kids.add('$pageId 0 R');
      objs.add(
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] '
        '/Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> '
        '/Contents $contentId 0 R >>',
      );
      objs.add(
        '<< /Length ${contents[p].length} >>\nstream\n${contents[p]}endstream',
      );
    }
    objs[1] =
        '<< /Type /Pages /Kids [${kids.join(' ')}] /Count ${kids.length} >>';

    final out = StringBuffer('%PDF-1.4\n');
    final offsets = <int>[];
    for (var k = 0; k < objs.length; k++) {
      offsets.add(out.length);
      out.write('${k + 1} 0 obj\n${objs[k]}\nendobj\n');
    }
    final xrefAt = out.length;
    out.write('xref\n0 ${objs.length + 1}\n0000000000 65535 f \n');
    for (final o in offsets) {
      out.write('${o.toString().padLeft(10, '0')} 00000 n \n');
    }
    out.write(
      'trailer\n<< /Size ${objs.length + 1} /Root 1 0 R >>\n'
      'startxref\n$xrefAt\n%%EOF',
    );
    return Uint8List.fromList(latin1.encode(out.toString()));
  }

  // ---------- saving ----------

  static String _fileName() {
    final n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return 'fort_vault_transactions_${n.year}${two(n.month)}${two(n.day)}';
  }

  /// Chrome: downloads the file. Android: lets the user pick where to save.
  static Future<bool> _save(Uint8List bytes, String ext, MimeType mime) async {
    if (kIsWeb) {
      await FileSaver.instance.saveFile(
        name: _fileName(),
        bytes: bytes,
        fileExtension: ext,
        mimeType: mime,
      );
      return true;
    }
    final path = await FileSaver.instance.saveAs(
      name: _fileName(),
      bytes: bytes,
      fileExtension: ext,
      mimeType: mime,
    );
    return path != null && path.isNotEmpty;
  }

  // ---------- public ----------

  /// Each returns a short message for the snack bar.
  static Future<String> exportCsv() async {
    final rows = await loadRows();
    if (rows.isEmpty) return 'You have no records to export yet.';
    final ok = await _save(buildCsv(rows), 'csv', MimeType.csv);
    return ok
        ? 'CSV file saved (${rows.length} records).'
        : 'Export cancelled.';
  }

  static Future<String> exportPdf() async {
    final rows = await loadRows();
    if (rows.isEmpty) return 'You have no records to export yet.';
    final ok = await _save(buildPdf(rows), 'pdf', MimeType.pdf);
    return ok
        ? 'PDF file saved (${rows.length} records).'
        : 'Export cancelled.';
  }

  static String friendly(Object e) => '$e'.replaceFirst('Exception: ', '');
}
