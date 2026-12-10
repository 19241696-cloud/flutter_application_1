import 'package:flutter/material.dart';

enum SprinStatus { aktif, mendekatiHabis, mati, tidakDiketahui }

class SprinEvaluation {
  final SprinStatus status;
  final DateTime? endDate;
  final String label;
  final String detail;

  const SprinEvaluation({
    required this.status,
    required this.endDate,
    required this.label,
    required this.detail,
  });

  Color get color {
    switch (status) {
      case SprinStatus.mati:
        return Colors.redAccent;
      case SprinStatus.mendekatiHabis:
        return const Color(0xFFFACC15);
      case SprinStatus.aktif:
        return const Color(0xFF22C55E);
      case SprinStatus.tidakDiketahui:
        return Colors.white54;
    }
  }
}

const Map<String, int> _bulanIndo = {
  'JAN': 1,
  'JANUARI': 1,
  'FEB': 2,
  'FEBRUARI': 2,
  'MAR': 3,
  'MARET': 3,
  'APR': 4,
  'APRIL': 4,
  'MEI': 5,
  'MAY': 5,
  'JUN': 6,
  'JUNI': 6,
  'JUL': 7,
  'JULI': 7,
  'AGU': 8,
  'AGT': 8,
  'AGS': 8,
  'AGUSTUS': 8,
  'SEP': 9,
  'SEPT': 9,
  'SEPTEMBER': 9,
  'OKT': 10,
  'OKTOBER': 10,
  'NOV': 11,
  'NOVEMBER': 11,
  'DES': 12,
  'DESEMBER': 12,
};

SprinEvaluation evaluateSprinPeriod(String rawText) {
  final cleaned = rawText.toUpperCase().trim();
  if (cleaned.isEmpty || cleaned == '-') {
    return const SprinEvaluation(
      status: SprinStatus.tidakDiketahui,
      endDate: null,
      label: 'TMT BELUM DIISI',
      detail: 'Isi TMT / masa berlaku SPRIN (cth: 07-07-2026 S.D. 09-10-2026)',
    );
  }

  // Ambil bagian setelah kata "TMT" jika string digabung dengan nomor SPRIN & TGL
  String targetText = cleaned;
  final tmtMatch = RegExp(r'\bTMT\s*[:\-]?\s*(.+)$').firstMatch(cleaned);
  if (tmtMatch != null) {
    targetText = tmtMatch.group(1)!.trim();
  }

  // Pisahkan bagian akhir setelah S.D / S.D. / SD / SD. / S/D
  final sdParts = targetText.split(RegExp(r'\bS\s*[\./]?\s*D\.?\b|S/D'));
  final String endSegment =
      sdParts.length > 1 ? sdParts.last.trim() : targetText;

  // Jika tertulis "S.D -" atau "S.D SELESAI"
  if (sdParts.length > 1 &&
      (endSegment.isEmpty ||
          endSegment == '-' ||
          endSegment.contains('SELESAI') ||
          endSegment.contains('TERBITNYA'))) {
    return const SprinEvaluation(
      status: SprinStatus.aktif,
      endDate: null,
      label: 'SPRIN AKTIF',
      detail: 'Berlaku s.d. selesai / belum ditentukan',
    );
  }

  final DateTime? endDate = _extractLastDate(endSegment);
  if (endDate == null) {
    return const SprinEvaluation(
      status: SprinStatus.tidakDiketahui,
      endDate: null,
      label: 'FORMAT TGL CEK',
      detail: 'Gunakan format DD-MM-YYYY (cth: 07-07-2026 S.D. 09-10-2026)',
    );
  }

  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final endDay = DateTime(endDate.year, endDate.month, endDate.day);

  if (endDay.isBefore(today)) {
    final selisihHari = today.difference(endDay).inDays;
    return SprinEvaluation(
      status: SprinStatus.mati,
      endDate: endDate,
      label: 'SPRIN MATI',
      detail: 'Sudah lewat $selisihHari hari (berakhir ${_formatShort(endDay)})',
    );
  }

  final sisaHari = endDay.difference(today).inDays;
  if (sisaHari <= 14) {
    return SprinEvaluation(
      status: SprinStatus.mendekatiHabis,
      endDate: endDate,
      label: 'SEGERA HABIS',
      detail: 'Sisa $sisaHari hari lagi (berakhir ${_formatShort(endDay)})',
    );
  }

  return SprinEvaluation(
    status: SprinStatus.aktif,
    endDate: endDate,
    label: 'SPRIN AKTIF',
    detail: 'Berlaku s.d. ${_formatShort(endDay)}',
  );
}

DateTime? _extractLastDate(String text) {
  // 1. Cek format angka: dd-MM-yyyy, dd/MM/yyyy, dd.MM.yyyy, atau yyyy-MM-dd
  final numMatches = RegExp(
    r'(\d{1,2}[-/\.]\d{1,2}[-/\.]\d{4}|\d{4}[-/\.]\d{1,2}[-/\.]\d{1,2})',
  ).allMatches(text).toList();

  if (numMatches.isNotEmpty) {
    final parsed = _parseNumericDate(numMatches.last.group(0)!);
    if (parsed != null) return parsed;
  }

  // 2. Cek format teks bulan Indonesia: 09 OKTOBER 2026 / 30 NOV 2026
  final textMatches =
      RegExp(r'(\d{1,2})\s+([A-Z]+)\s+(\d{4})').allMatches(text).toList();
  if (textMatches.isNotEmpty) {
    final m = textMatches.last;
    final day = int.tryParse(m.group(1)!);
    final month = _bulanIndo[m.group(2)!];
    final year = int.tryParse(m.group(3)!);
    if (day != null && month != null && year != null) {
      if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
        return DateTime(year, month, day);
      }
    }
  }

  return null;
}

DateTime? _parseNumericDate(String text) {
  final parts = text.split(RegExp(r'[-/\.]'));
  if (parts.length != 3) return null;

  int? day, month, year;
  if (parts[0].length == 4) {
    year = int.tryParse(parts[0]);
    month = int.tryParse(parts[1]);
    day = int.tryParse(parts[2]);
  } else {
    day = int.tryParse(parts[0]);
    month = int.tryParse(parts[1]);
    year = int.tryParse(parts[2]);
  }

  if (day == null || month == null || year == null) return null;
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  return DateTime(year, month, day);
}

String _formatShort(DateTime d) {
  final dd = d.day.toString().padLeft(2, '0');
  final mm = d.month.toString().padLeft(2, '0');
  return '$dd-$mm-${d.year}';
}