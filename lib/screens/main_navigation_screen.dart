import 'dart:convert';
import 'package:aplikasi_bp_resimen/data/mock_data.dart';
import 'package:aplikasi_bp_resimen/models/personel.dart';
import 'package:aplikasi_bp_resimen/utils/sprin_helper.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'login_screen.dart';

typedef PersonelMap = Map<String, dynamic>;

class MainNavigationScreen extends StatefulWidget {
  final bool isAdmin;
  final String userName;
  final String userNrp;
  final String userEmail;
  final String userUid;

  const MainNavigationScreen({
    super.key,
    this.isAdmin = true,
    this.userName = 'Admin SDM Men I',
    this.userNrp = '',
    this.userEmail = '',
    this.userUid = '',
  });

  @override
  createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  static const String _cloudinaryCloudName = 'd4euhfjk';
  static const String _cloudinaryUploadPreset = 'dokumen_men1';

  int _selectedIndex = 0;
  bool _isSeeding = false;
  String? _firebaseError;
  String _searchQuery = '';
  String _selectedSatker = 'SEMUA';
  bool _onlySprinMati = false;
  bool _onlyDataSaya = false;

  List<PersonelMap> _offlineDataResmi = [];
  final Map<String, Personel> _mockByName = {};
  final Map<String, Personel> _mockByNrp = {};

  final CollectionReference<PersonelMap> _personelRef =
      FirebaseFirestore.instance.collection('personel_data');

  final _namaController = TextEditingController();
  final _pangkatNrpController = TextEditingController();
  final _jabatanController = TextEditingController();
  final _kesatuanController = TextEditingController();
  final _lokasiController = TextEditingController();
  final _sprinController = TextEditingController();
  final _tmtSprinController = TextEditingController();
  final _simsaController = TextEditingController();
  final _senpiController = TextEditingController();
  final _noSenpiController = TextEditingController();
  final _hpController = TextEditingController();

  String _statusBp = 'AKTIF';
  PlatformFile? _pickedFile;
  bool _isUploading = false;

  @override
  void initState() {
    super.initState();
    _buildMockIndex();
    _initData();
  }

  void _buildMockIndex() {
    for (final m in initialPersonnelList) {
      final cleanName = _normalizeKey(m.nama);
      if (cleanName.isNotEmpty) {
        _mockByName[cleanName] = m;
      }
      final cleanNrp = m.nrp.replaceAll(RegExp(r'[^0-9]'), '');
      if (cleanNrp.isNotEmpty) {
        _mockByNrp[cleanNrp] = m;
      }
    }
  }

  String _normalizeKey(String input) {
    return input
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9]'), '')
        .trim();
  }

  Personel? _findMockMatch(PersonelMap p) {
    final rawNrp = '${p['nrp'] ?? p['pangkat_nrp'] ?? ''}';
    final nrpMatch = RegExp(r'\d{6,10}').firstMatch(rawNrp);
    if (nrpMatch != null) {
      final byNrp = _mockByNrp[nrpMatch.group(0)!];
      if (byNrp != null) return byNrp;
    }

    final nameKey = _normalizeKey('${p['nama'] ?? ''}');
    if (nameKey.isNotEmpty && _mockByName.containsKey(nameKey)) {
      return _mockByName[nameKey];
    }
    return null;
  }

  String _extractTmtFromSprinString(String sprinStr) {
    final match = RegExp(r'TMT\s*[:\-]?\s*(.+)$', caseSensitive: false)
        .firstMatch(sprinStr);
    if (match != null) {
      return match.group(1)!.trim();
    }
    return sprinStr.trim();
  }

  /// Mengambil teks TMT lengkap (baik dari Firestore maupun fallback dari mock_data.dart)
  String _extractSprinSource(PersonelMap p) {
    final tmtDirect = '${p['tmt_sprin'] ?? p['tmt'] ?? ''}'.trim();
    if (tmtDirect.isNotEmpty && tmtDirect != '-') {
      return _extractTmtFromSprinString(tmtDirect);
    }

    final sprinDirect = '${p['no_sprin'] ?? p['sprin'] ?? ''}'.trim();
    if (sprinDirect.toUpperCase().contains('TMT') ||
        RegExp(r'\bS\s*[\./]?\s*D\.?\b|S/D', caseSensitive: false)
            .hasMatch(sprinDirect)) {
      return _extractTmtFromSprinString(sprinDirect);
    }

    // Fallback: ambil TMT resmi dari mock_data.dart jika di Firestore baru tersimpan nomor SPRIN pendek
    final mock = _findMockMatch(p);
    if (mock != null) {
      if (mock.sprin.trim().isNotEmpty && mock.sprin.trim() != '-') {
        return _extractTmtFromSprinString(mock.sprin);
      }
      if (mock.tmtAwal.trim().isNotEmpty && mock.tmtAwal.trim() != '-') {
        return mock.tmtAwal.trim();
      }
    }

    if (sprinDirect.isNotEmpty && sprinDirect != '-') {
      return sprinDirect;
    }
    return '${p['tmtAwal'] ?? ''}'.trim();
  }

  String _formatToday() {
    final now = DateTime.now();
    final dd = now.day.toString().padLeft(2, '0');
    final mm = now.month.toString().padLeft(2, '0');
    return '$dd-$mm-${now.year}';
  }

  /// Mengecek apakah data personel tertentu milik akun personel yang sedang login
  bool _isCurrentUserRecord(PersonelMap p) {
    final authUser = FirebaseAuth.instance.currentUser;
    final activeUid =
        widget.userUid.isNotEmpty ? widget.userUid : (authUser?.uid ?? '');
    final activeEmail = widget.userEmail.isNotEmpty
        ? widget.userEmail
        : (authUser?.email ?? '');

    final uploadedUid = '${p['uploaded_by_uid'] ?? ''}'.trim();
    if (activeUid.isNotEmpty && uploadedUid == activeUid) {
      return true;
    }
    final uploadedEmail = '${p['uploaded_by_email'] ?? ''}'.trim().toLowerCase();
    if (activeEmail.isNotEmpty &&
        uploadedEmail == activeEmail.trim().toLowerCase()) {
      return true;
    }

    String nrpToMatch = widget.userNrp.replaceAll(RegExp(r'[^0-9]'), '');
    if (nrpToMatch.isEmpty && activeEmail.contains('@')) {
      final prefix = activeEmail.split('@').first;
      final digitMatch = RegExp(r'\d{6,10}').firstMatch(prefix);
      if (digitMatch != null) {
        nrpToMatch = digitMatch.group(0)!;
      }
    }

    if (nrpToMatch.isNotEmpty) {
      final mock = _findMockMatch(p);
      final docNrp = '${p['nrp'] ?? mock?.nrp ?? ''}'.trim();
      final docPangkatNrp = '${p['pangkat_nrp'] ?? ''}'.trim();
      if (docNrp == nrpToMatch || docPangkatNrp.contains(nrpToMatch)) {
        return true;
      }
    }

    final cleanUserName = _normalizeKey(widget.userName);
    final docNama = _normalizeKey('${p['nama'] ?? ''}');
    if (cleanUserName.isNotEmpty &&
        cleanUserName != 'PERSONELMENI' &&
        !widget.userName.contains('@') &&
        docNama == cleanUserName) {
      return true;
    }

    return false;
  }

  Future<void> _initData() async {
    try {
      final rawJson =
          await rootBundle.loadString('assets/data/personel_oktober_2026.json');
      final decoded = json.decode(rawJson) as List<dynamic>;
      final parsed =
          decoded.map((e) => PersonelMap.from(e as Map)).toList();

      if (mounted) {
        setState(() {
          _offlineDataResmi = parsed;
        });
      }

      if (widget.isAdmin) {
        final check = await _personelRef.limit(1).get();
        if (check.docs.isEmpty && _offlineDataResmi.isNotEmpty) {
          await _seedDataResmi(silent: true);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _firebaseError = e.toString());
      }
    }
  }

  Future<void> _seedDataResmi({bool silent = false}) async {
    if (!widget.isAdmin || _isSeeding) return;
    setState(() {
      _isSeeding = true;
      _firebaseError = null;
    });

    try {
      if (_offlineDataResmi.isEmpty) {
        final rawJson = await rootBundle
            .loadString('assets/data/personel_oktober_2026.json');
        final decoded = json.decode(rawJson) as List<dynamic>;
        _offlineDataResmi =
            decoded.map((e) => PersonelMap.from(e as Map)).toList();
      }

      final existing = await _personelRef.get();
      if (existing.docs.isNotEmpty && !silent) {
        if (!mounted) return;
        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: const Color(0xFF1E293B),
            title: const Text(
              'Timpa dengan Data Resmi Lengkap?',
              style: TextStyle(color: Color(0xFFFACC15), fontSize: 16),
            ),
            content: Text(
              'Saat ini terdapat ${existing.docs.length} data di server. Mengganti dengan daftar resmi akan memperbarui seluruh ${_offlineDataResmi.length} personel beserta TMT SPRIN lengkap ke Firebase.',
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Batal', style: TextStyle(color: Colors.grey)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFACC15),
                  foregroundColor: Colors.black,
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Ya, Sinkronkan Semua'),
              ),
            ],
          ),
        );
        if (confirm != true) {
          if (mounted) setState(() => _isSeeding = false);
          return;
        }

        final deleteBatch = FirebaseFirestore.instance.batch();
        for (final doc in existing.docs) {
          deleteBatch.delete(doc.reference);
        }
        await deleteBatch.commit();
      }

      final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      final todayStr = _formatToday();
      final batch = FirebaseFirestore.instance.batch();
      for (final item in _offlineDataResmi) {
        final docRef = _personelRef.doc();
        final tmtLengkap = _extractSprinSource(item);
        final sprinEval = evaluateSprinPeriod(tmtLengkap);
        final mock = _findMockMatch(item);

        batch.set(docRef, {
          ...item,
          if (mock != null && '${item['nrp'] ?? ''}'.isEmpty) 'nrp': mock.nrp,
          if (tmtLengkap.isNotEmpty && tmtLengkap != '-')
            'tmt_sprin': tmtLengkap,
          'status_bp': item['status_bp'] ?? 'AKTIF',
          'sprin_status': sprinEval.label,
          'tanggal_update': item['tanggal_update'] ?? todayStr,
          'uploaded_by_uid': item['uploaded_by_uid'] ?? uid,
          'created_at': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();

      if (!mounted) return;
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF16A34A),
            content: Text(
              'Berhasil memuat seluruh ${_offlineDataResmi.length} Data Resmi & TMT SPRIN ke Firebase!',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _firebaseError = e.toString());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.redAccent,
          content: Text('Gagal kirim ke Firebase: $e'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSeeding = false);
    }
  }

  Future<void> _handleLogout() async {
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  Future<void> _pickAttachment() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        withData: true,
        type: FileType.custom,
        allowedExtensions: [
          'pdf',
          'doc',
          'docx',
          'jpg',
          'jpeg',
          'png',
          'xls',
          'xlsx',
        ],
      );
      if (result != null && result.files.isNotEmpty) {
        setState(() => _pickedFile = result.files.first);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memilih file: $e')),
      );
    }
  }

  Future<String> _uploadDokumenPermanen(PlatformFile file) async {
    final lower = file.name.toLowerCase();
    final isImage = lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png');
    final resourceType = isImage ? 'image' : 'raw';

    final uri = Uri.parse(
      'https://api.cloudinary.com/v1_1/$_cloudinaryCloudName/$resourceType/upload',
    );

    final request = http.MultipartRequest('POST', uri)
      ..fields['upload_preset'] = _cloudinaryUploadPreset
      ..fields['folder'] = 'dokumen_personel';

    if (file.bytes != null) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          file.bytes!,
          filename: file.name,
        ),
      );
    } else if (file.path != null) {
      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          file.path!,
          filename: file.name,
        ),
      );
    } else {
      throw Exception('File tidak dapat dibaca dari perangkat.');
    }

    final streamedResponse = await request.send();
    final responseBody = await streamedResponse.stream.bytesToString();

    if (streamedResponse.statusCode != 200 &&
        streamedResponse.statusCode != 201) {
      String detail = 'HTTP ${streamedResponse.statusCode}';
      try {
        final errJson = json.decode(responseBody) as Map<String, dynamic>;
        final msg = errJson['error']?['message'];
        if (msg != null) detail = '$msg';
      } catch (_) {}
      throw Exception('Upload Cloudinary gagal: $detail');
    }

    final data = json.decode(responseBody) as Map<String, dynamic>;
    final secureUrl = '${data['secure_url'] ?? ''}'.trim();
    if (secureUrl.isEmpty) {
      throw Exception('URL dokumen tidak dikembalikan oleh Cloudinary.');
    }
    return secureUrl;
  }

  Future<void> _submitPersonel() async {
    FocusScope.of(context).unfocus();
    if (_namaController.text.trim().isEmpty ||
        _lokasiController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Colors.orange,
          content: Text('Nama Lengkap dan Lokasi BP/Pamwal wajib diisi!'),
        ),
      );
      return;
    }

    final sprinEval = evaluateSprinPeriod(
      _tmtSprinController.text.trim().isNotEmpty
          ? _tmtSprinController.text.trim()
          : _sprinController.text.trim(),
    );

    if (sprinEval.status == SprinStatus.mati) {
      final lanjut = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text(
            'PERINGATAN: SPRIN SUDAH MATI!',
            style: TextStyle(color: Colors.redAccent, fontSize: 16),
          ),
          content: Text(
            '${sprinEval.detail}. Pastikan SPRIN sudah diperbarui atau status BP dipilih sesuai kondisi sebelum dikirim.',
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text(
                'Perbaiki Dulu',
                style: TextStyle(color: Colors.grey),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Tetap Kirim'),
            ),
          ],
        ),
      );
      if (lanjut != true) return;
    }

    setState(() => _isUploading = true);
    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      final pangkatNrpRaw = _pangkatNrpController.text.trim().toUpperCase();
      final nrpExtracted =
          RegExp(r'\d{6,10}').firstMatch(pangkatNrpRaw)?.group(0) ?? '';

      String uploadedFileUrl = '';
      if (_pickedFile != null) {
        uploadedFileUrl = await _uploadDokumenPermanen(_pickedFile!);
      }

      await _personelRef.add({
        'nama': _namaController.text.trim().toUpperCase(),
        'pangkat_nrp': pangkatNrpRaw.isEmpty ? 'BRIPTU / -' : pangkatNrpRaw,
        if (nrpExtracted.isNotEmpty) 'nrp': nrpExtracted,
        'jabatan': _jabatanController.text.trim().toUpperCase(),
        'kesatuan': _kesatuanController.text.trim().isEmpty
            ? 'MAKO'
            : _kesatuanController.text.trim().toUpperCase(),
        'lokasi': _lokasiController.text.trim().toUpperCase(),
        'no_sprin': _sprinController.text.trim().isEmpty
            ? 'SPRIN/MEN-I/X/2026'
            : _sprinController.text.trim().toUpperCase(),
        'tmt_sprin': _tmtSprinController.text.trim().toUpperCase(),
        'sprin_status': sprinEval.label,
        'status_bp': _statusBp,
        'simsa': _simsaController.text.trim().toUpperCase(),
        'senpi': _senpiController.text.trim().isEmpty
            ? 'TANPA SENPI'
            : _senpiController.text.trim().toUpperCase(),
        'no_senpi': _noSenpiController.text.trim().toUpperCase(),
        'tanggal_update': _formatToday(),
        'kontak': _hpController.text.trim().isEmpty
            ? '-'
            : _hpController.text.trim(),
        'file_name': _pickedFile?.name ?? '',
        'file_url': uploadedFileUrl,
        'uploaded_by_uid': currentUser?.uid ?? '',
        'uploaded_by_email': currentUser?.email ?? '',
        'created_at': FieldValue.serverTimestamp(),
      });

      _namaController.clear();
      _pangkatNrpController.clear();
      _jabatanController.clear();
      _kesatuanController.clear();
      _lokasiController.clear();
      _sprinController.clear();
      _tmtSprinController.clear();
      _simsaController.clear();
      _senpiController.clear();
      _noSenpiController.clear();
      _hpController.clear();

      if (!mounted) return;
      setState(() {
        _statusBp = 'AKTIF';
        _pickedFile = null;
        _selectedIndex = 1;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF16A34A),
          content: Text(
            'Data & dokumen permanen berhasil disimpan ke Server!',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.redAccent,
          content: Text('Gagal simpan: $e'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _deletePersonel(
    String docId,
    String nama, {
    String? fileUrl,
  }) async {
    if (!widget.isAdmin) return;
    await _personelRef.doc(docId).delete();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Data $nama telah dihapus.')),
    );
  }

  void _showNotifikasiSprinSheet(
    List<PersonelMap> notifList,
    bool isLiveFirebase,
  ) {
    final searchController = TextEditingController();
    String sheetQuery = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E293B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final q = sheetQuery.trim().toLowerCase();
          final filteredNotif = q.isEmpty
              ? notifList
              : notifList.where((p) {
                  final nama = '${p['nama'] ?? ''}'.toLowerCase();
                  final pangkatNrp = '${p['pangkat_nrp'] ?? ''}'.toLowerCase();
                  final kesatuan = '${p['kesatuan'] ?? ''}'.toLowerCase();
                  final noSprin =
                      '${p['no_sprin'] ?? p['sprin'] ?? ''}'.toLowerCase();
                  final lokasi = '${p['lokasi'] ?? ''}'.toLowerCase();
                  return nama.contains(q) ||
                      pangkatNrp.contains(q) ||
                      kesatuan.contains(q) ||
                      noSprin.contains(q) ||
                      lokasi.contains(q);
                }).toList();

          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: DraggableScrollableSheet(
              initialChildSize: 0.75,
              minChildSize: 0.45,
              maxChildSize: 0.92,
              expand: false,
              builder: (context, scrollController) => Column(
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.notifications_active,
                          color: Colors.redAccent,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.isAdmin
                                    ? 'NOTIFIKASI SPRIN LEWAT TANGGAL (${notifList.length})'
                                    : 'NOTIFIKASI SPRIN ANDA (${notifList.length})',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                widget.isAdmin
                                    ? (q.isEmpty
                                        ? 'Daftar personel dengan masa berlaku SPRIN berakhir'
                                        : 'Ditemukan ${filteredNotif.length} dari ${notifList.length} personel')
                                    : 'Akun: ${widget.userName}${widget.userNrp.isNotEmpty ? ' • NRP ${widget.userNrp}' : ''}',
                                style: const TextStyle(
                                  color: Colors.white60,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (notifList.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: TextField(
                        controller: searchController,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                        ),
                        onChanged: (val) {
                          setSheetState(() {
                            sheetQuery = val;
                          });
                        },
                        decoration: InputDecoration(
                          hintText:
                              'Cari nama, NRP, kesatuan, atau no. sprin...',
                          hintStyle: const TextStyle(
                            color: Colors.white38,
                            fontSize: 12,
                          ),
                          prefixIcon: const Icon(
                            Icons.search,
                            color: Color(0xFFFACC15),
                            size: 20,
                          ),
                          suffixIcon: sheetQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(
                                    Icons.close,
                                    color: Colors.white54,
                                    size: 18,
                                  ),
                                  onPressed: () {
                                    searchController.clear();
                                    setSheetState(() {
                                      sheetQuery = '';
                                    });
                                  },
                                )
                              : null,
                          filled: true,
                          fillColor: const Color(0xFF0F172A),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(
                              color: Color(0xFFFACC15),
                              width: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  const Divider(color: Colors.white12, height: 1),
                  if (notifList.isEmpty)
                    Expanded(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.verified_user,
                                color: Colors.greenAccent,
                                size: 48,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                widget.isAdmin
                                    ? 'Tidak ada SPRIN personel yang melewati tanggal.'
                                    : 'Tidak ada SPRIN milik Anda yang melewati batas waktu.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else if (filteredNotif.isEmpty)
                    Expanded(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.search_off,
                                color: Colors.white38,
                                size: 44,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Nama "$sheetQuery" tidak ditemukan di daftar SPRIN mati.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    Expanded(
                      child: ListView.separated(
                        controller: scrollController,
                        padding: const EdgeInsets.all(16),
                        itemCount: filteredNotif.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final p = filteredNotif[index];
                          final sprinSource = _extractSprinSource(p);
                          final sprinEval = evaluateSprinPeriod(sprinSource);

                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () {
                              Navigator.pop(ctx);
                              _showDetailPersonel(p, isLiveFirebase);
                            },
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0F172A),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color:
                                      Colors.redAccent.withValues(alpha: 0.6),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${p['nama'] ?? '-'}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFACC15)
                                              .withValues(alpha: 0.2),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          '${p['kesatuan'] ?? '-'}',
                                          style: const TextStyle(
                                            color: Color(0xFFFACC15),
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${p['pangkat_nrp'] ?? '-'}',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'No. Sprin: ${p['no_sprin'] ?? p['sprin'] ?? '-'}',
                                    style: const TextStyle(
                                      color: Colors.white60,
                                      fontSize: 11,
                                    ),
                                  ),
                                  Text(
                                    'TMT: ${sprinSource.isEmpty ? '-' : sprinSource}',
                                    style: const TextStyle(
                                      color: Colors.white60,
                                      fontSize: 11,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: sprinEval.color
                                          .withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '${sprinEval.label} • ${sprinEval.detail}',
                                      style: TextStyle(
                                        color: sprinEval.color,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    ).whenComplete(searchController.dispose);
  }

  void _showEditDialog(String docId, PersonelMap data) {
    final namaEdit = TextEditingController(text: '${data['nama'] ?? ''}');
    final jabatanEdit = TextEditingController(text: '${data['jabatan'] ?? ''}');
    final lokasiEdit = TextEditingController(text: '${data['lokasi'] ?? ''}');
    final sprinEdit = TextEditingController(text: '${data['no_sprin'] ?? ''}');
    final tmtEdit = TextEditingController(text: _extractSprinSource(data));
    final simsaEdit = TextEditingController(text: '${data['simsa'] ?? ''}');
    final senpiEdit = TextEditingController(text: '${data['senpi'] ?? ''}');
    final noSenpiEdit = TextEditingController(text: '${data['no_senpi'] ?? ''}');
    String statusEdit = '${data['status_bp'] ?? 'AKTIF'}'.toUpperCase();
    if (!['AKTIF', 'TIDAK AKTIF', 'TAMBAHAN'].contains(statusEdit)) {
      statusEdit = 'AKTIF';
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text(
            'Edit Data Personel',
            style: TextStyle(color: Color(0xFFFACC15), fontSize: 16),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildDialogInput(namaEdit, 'Nama Lengkap'),
                const SizedBox(height: 10),
                _buildDialogInput(jabatanEdit, 'Jabatan Terbaru'),
                const SizedBox(height: 10),
                _buildDialogInput(lokasiEdit, 'Lokasi BP / Pamwal'),
                const SizedBox(height: 10),
                _buildDialogInput(sprinEdit, 'Nomor Sprin'),
                const SizedBox(height: 10),
                _buildDialogInput(tmtEdit, 'TMT / Masa Berlaku Sprin'),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  key: ValueKey('edit_status_$docId'),
                  initialValue: statusEdit,
                  dropdownColor: const Color(0xFF0F172A),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: const InputDecoration(
                    labelText: 'Status Keaktifan BP',
                    labelStyle: TextStyle(color: Colors.white70, fontSize: 12),
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.white24),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Color(0xFFFACC15)),
                    ),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'AKTIF', child: Text('AKTIF')),
                    DropdownMenuItem(
                      value: 'TIDAK AKTIF',
                      child: Text('TIDAK AKTIF'),
                    ),
                    DropdownMenuItem(
                      value: 'TAMBAHAN',
                      child: Text('TAMBAHAN'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => statusEdit = v);
                  },
                ),
                const SizedBox(height: 10),
                _buildDialogInput(simsaEdit, 'SIMSA Aktif'),
                const SizedBox(height: 10),
                _buildDialogInput(senpiEdit, 'Jenis Senpi / TANPA SENPI'),
                const SizedBox(height: 10),
                _buildDialogInput(noSenpiEdit, 'Nomor Senpi'),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFACC15),
                foregroundColor: Colors.black,
              ),
              onPressed: () async {
                final sprinEval = evaluateSprinPeriod(
                  tmtEdit.text.trim().isNotEmpty
                      ? tmtEdit.text.trim()
                      : sprinEdit.text.trim(),
                );
                await _personelRef.doc(docId).update({
                  'nama': namaEdit.text.trim().toUpperCase(),
                  'jabatan': jabatanEdit.text.trim().toUpperCase(),
                  'lokasi': lokasiEdit.text.trim().toUpperCase(),
                  'no_sprin': sprinEdit.text.trim().toUpperCase(),
                  'tmt_sprin': tmtEdit.text.trim().toUpperCase(),
                  'sprin_status': sprinEval.label,
                  'status_bp': statusEdit,
                  'simsa': simsaEdit.text.trim().toUpperCase(),
                  'senpi': senpiEdit.text.trim().toUpperCase(),
                  'no_senpi': noSenpiEdit.text.trim().toUpperCase(),
                  'tanggal_update': _formatToday(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  void _showDetailPersonel(PersonelMap p, bool isLiveFirebase) {
    final fileName = '${p['file_name'] ?? ''}';
    final fileUrl = '${p['file_url'] ?? ''}'.trim();
    final sprinSource = _extractSprinSource(p);
    final sprinEval = evaluateSprinPeriod(sprinSource);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E293B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              '${p['nama'] ?? '-'}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${p['pangkat_nrp'] ?? '-'}',
              style: const TextStyle(
                color: Color(0xFFFACC15),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: sprinEval.color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: sprinEval.color),
              ),
              child: Text(
                '${sprinEval.label} • ${sprinEval.detail}',
                style: TextStyle(
                  color: sprinEval.color,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const Divider(color: Colors.white12, height: 24),
            _detailRow('Jabatan', p['jabatan']),
            _detailRow('Kesatuan', p['kesatuan']),
            _detailRow('Status BP', p['status_bp'] ?? 'AKTIF'),
            _detailRow('Kontak HP', p['kontak']),
            _detailRow('Lokasi / Tugas', p['lokasi']),
            _detailRow('Nomor Sprin', p['no_sprin'] ?? p['sprin']),
            _detailRow('TMT Sprin', sprinSource),
            _detailRow('Senpi', p['senpi']),
            _detailRow('No Senpi', p['no_senpi']),
            _detailRow(
              'SIMSA / Dokumen',
              '${p['simsa'] ?? ''}'.trim().isNotEmpty
                  ? '${p['simsa']}'
                  : (fileName.isEmpty ? 'Tidak ada lampiran' : fileName),
            ),
            _detailRow('Tgl Update', p['tanggal_update']),
            if (fileUrl.isNotEmpty) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  icon: const Icon(Icons.download_for_offline, size: 18),
                  label: Text(
                    'BUKA / UNDUH: ${fileName.isEmpty ? "DOKUMEN" : fileName}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                  onPressed: () async {
                    try {
                      final uri = Uri.parse(fileUrl);
                      final launched = await launchUrl(
                        uri,
                        mode: LaunchMode.externalApplication,
                      );
                      if (!launched && ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            backgroundColor: Colors.redAccent,
                            content: Text('Tidak dapat membuka tautan dokumen.'),
                          ),
                        );
                      }
                    } catch (e) {
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(
                            backgroundColor: Colors.redAccent,
                            content: Text('Gagal membuka dokumen: $e'),
                          ),
                        );
                      }
                    }
                  },
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                if (widget.isAdmin && isLiveFirebase && p['id'] != null) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFFACC15),
                        side: const BorderSide(color: Color(0xFFFACC15)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: const Icon(Icons.edit, size: 16),
                      label: const Text('EDIT'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showEditDialog('${p['id']}', p);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFACC15),
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text(
                      'TUTUP',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, dynamic value) {
    final text = (value == null || '$value'.trim().isEmpty) ? '-' : '$value';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 115,
            child: Text(
              label,
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDialogInput(TextEditingController c, String label) {
    return TextField(
      controller: c,
      style: const TextStyle(color: Colors.white, fontSize: 13),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white70, fontSize: 12),
        enabledBorder: const OutlineInputBorder(
          borderSide: BorderSide(color: Colors.white24),
        ),
        focusedBorder: const OutlineInputBorder(
          borderSide: BorderSide(color: Color(0xFFFACC15)),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _namaController.dispose();
    _pangkatNrpController.dispose();
    _jabatanController.dispose();
    _kesatuanController.dispose();
    _lokasiController.dispose();
    _sprinController.dispose();
    _tmtSprinController.dispose();
    _simsaController.dispose();
    _senpiController.dispose();
    _noSenpiController.dispose();
    _hpController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<PersonelMap>>(
      stream: _personelRef.snapshots(),
      builder: (context, snapshot) {
        final docs = snapshot.data?.docs ?? [];
        final bool isFromLiveFirebase = docs.isNotEmpty;
        final List<PersonelMap> activeItems = isFromLiveFirebase
            ? docs.map((d) {
                final map = PersonelMap.from(d.data());
                map['id'] = d.id;
                return map;
              }).toList()
            : _offlineDataResmi;

        final List<PersonelMap> notifSprinMati = activeItems.where((p) {
          final isMati = evaluateSprinPeriod(_extractSprinSource(p)).status ==
              SprinStatus.mati;
          if (!isMati) return false;
          if (widget.isAdmin) return true;
          return _isCurrentUserRecord(p);
        }).toList();

        return Scaffold(
          backgroundColor: const Color(0xFF0F172A),
          appBar: AppBar(
            backgroundColor: const Color(0xFF1E293B),
            elevation: 0,
            leading: Padding(
              padding: const EdgeInsets.all(10.0),
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFFACC15), width: 1.5),
                ),
                child: const Center(
                  child: Text(
                    'I',
                    style: TextStyle(
                      color: Color(0xFFFACC15),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
            title: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'RESIMEN I PASUKAN PELOPOR',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'SI-BP/PAMWAL OKTOBER 2026',
                  style: TextStyle(
                    color: Color(0xFFFACC15),
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            actions: [
              Stack(
                alignment: Alignment.center,
                children: [
                  IconButton(
                    tooltip: 'Notifikasi SPRIN Lewat Tanggal',
                    icon: Icon(
                      notifSprinMati.isNotEmpty
                          ? Icons.notifications_active
                          : Icons.notifications_outlined,
                      color: notifSprinMati.isNotEmpty
                          ? Colors.redAccent
                          : Colors.white70,
                    ),
                    onPressed: () => _showNotifikasiSprinSheet(
                      notifSprinMati,
                      isFromLiveFirebase,
                    ),
                  ),
                  if (notifSprinMati.isNotEmpty)
                    Positioned(
                      right: 6,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.redAccent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${notifSprinMati.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (widget.isAdmin)
                IconButton(
                  tooltip: 'Sinkronkan Data Resmi Okt 2026',
                  icon: _isSeeding
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFFFACC15),
                          ),
                        )
                      : const Icon(Icons.cloud_sync, color: Color(0xFFFACC15)),
                  onPressed: _isSeeding ? null : () => _seedDataResmi(),
                ),
              IconButton(
                tooltip: 'Keluar Aplikasi',
                icon: const Icon(
                  Icons.power_settings_new,
                  color: Colors.redAccent,
                ),
                onPressed: _handleLogout,
              ),
            ],
          ),
          body: IndexedStack(
            index: _selectedIndex,
            children: [
              _buildDashboardTab(
                activeItems,
                isFromLiveFirebase,
                notifSprinMati,
              ),
              _buildPersonelTab(activeItems, isFromLiveFirebase),
              _buildRekapTab(activeItems),
              _buildUploadTab(),
            ],
          ),
          bottomNavigationBar: BottomNavigationBar(
            backgroundColor: const Color(0xFF1E293B),
            type: BottomNavigationBarType.fixed,
            selectedItemColor: const Color(0xFFFACC15),
            unselectedItemColor: Colors.white54,
            currentIndex: _selectedIndex,
            onTap: (idx) => setState(() => _selectedIndex = idx),
            items: const [
              BottomNavigationBarItem(
                icon: Icon(Icons.bar_chart),
                label: 'Dashboard',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.people),
                label: 'Personel',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.table_chart),
                label: 'Rekap',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.cloud_upload),
                label: 'Upload / Tambah',
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDashboardTab(
    List<PersonelMap> items,
    bool isLiveFirebase,
    List<PersonelMap> notifSprinMati,
  ) {
    final total = items.length;
    final bawaSenpi = items.where((e) {
      final s = '${e['senpi'] ?? ''}'.toUpperCase();
      return s.isNotEmpty && !s.contains('TANPA') && !s.contains('TIDAK');
    }).length;
    final totalFile =
        items.where((e) => '${e['file_name'] ?? ''}'.isNotEmpty).length;
    final sprinMatiAllCount = items.where((e) {
      return evaluateSprinPeriod(_extractSprinSource(e)).status ==
          SprinStatus.mati;
    }).length;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    isLiveFirebase
                        ? 'FIREBASE REALTIME AKTIF (${widget.isAdmin ? "ADMIN" : "PERSONEL"})'
                        : 'MODE DATA RESMI OKTOBER 2026',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
                Text(
                  widget.userName,
                  style: const TextStyle(
                    color: Color(0xFFFACC15),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          if (_firebaseError != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.redAccent),
              ),
              child: Text(
                'Info Koneksi Firestore: $_firebaseError',
                style: const TextStyle(color: Colors.redAccent, fontSize: 11),
              ),
            ),
          ],
          if (notifSprinMati.isNotEmpty) ...[
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () =>
                  _showNotifikasiSprinSheet(notifSprinMati, isLiveFirebase),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.redAccent),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.redAccent,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.isAdmin
                            ? 'PERINGATAN: Ada ${notifSprinMati.length} personel dengan SPRIN MATI / lewat TMT. Ketuk untuk rincian per personel.'
                            : 'PERINGATAN SPRIN ANDA: ${notifSprinMati.first['nama']} (${_extractSprinSource(notifSprinMati.first)}) telah melewati batas waktu! Ketuk untuk detail.',
                        style: const TextStyle(
                          color: Colors.redAccent,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      color: Colors.redAccent,
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _statCard(
                  'TOTAL PERSONEL',
                  '$total',
                  const Color(0xFFFACC15),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _statCard(
                  'SPRIN MATI',
                  '$sprinMatiAllCount',
                  Colors.redAccent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _statCard(
                  'DOKUMEN / SIMSA',
                  '$totalFile',
                  Colors.greenAccent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _rekapRow('PERSONEL MEMBAWA SENPI', '$bawaSenpi Personel'),
          if (widget.isAdmin) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFACC15),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.cloud_upload),
                label: const Text(
                  'SINKRONKAN DATA RESMI OKTOBER 2026 KE SERVER',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                ),
                onPressed: _isSeeding ? null : () => _seedDataResmi(),
              ),
            ),
          ],
          const SizedBox(height: 20),
          const Text(
            'RINGKASAN LAPORAN RESMI UR SDM RESIMEN I',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '• Total Kekuatan BP/Pamwal: 186 Personel (110 Dalam Struktur Polri, 77 Luar Struktur)',
                  style: TextStyle(color: Colors.white, fontSize: 12),
                ),
                SizedBox(height: 6),
                Text(
                  '• Pemegang Senpi & SIMSA Aktif: 26 Personel | Tanpa Senpi: 160 Personel',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                SizedBox(height: 6),
                Text(
                  '• Pengesahan: KOMPOL BENNY HANDOKO, S.H., M.M. (KAUR SDM RESIMEN I)',
                  style: TextStyle(color: Color(0xFFFACC15), fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statCard(String title, String value, Color accent) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: accent, width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(color: Colors.white60, fontSize: 10),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              color: accent,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPersonelTab(
    List<PersonelMap> items,
    bool isLiveFirebase,
  ) {
    final filtered = items.where((p) {
      final q = _searchQuery.toLowerCase();
      final matchesSearch =
          '${p['nama'] ?? ''}'.toLowerCase().contains(q) ||
          '${p['lokasi'] ?? ''}'.toLowerCase().contains(q) ||
          '${p['pangkat_nrp'] ?? ''}'.toLowerCase().contains(q);
      final matchesSatker = _selectedSatker == 'SEMUA' ||
          '${p['kesatuan'] ?? ''}'.toUpperCase().contains(_selectedSatker);
      final matchesSprinMati = !_onlySprinMati ||
          evaluateSprinPeriod(_extractSprinSource(p)).status ==
              SprinStatus.mati;
      final matchesDataSaya = !_onlyDataSaya || _isCurrentUserRecord(p);
      return matchesSearch &&
          matchesSatker &&
          matchesSprinMati &&
          matchesDataSaya;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
          child: TextField(
            style: const TextStyle(color: Colors.white, fontSize: 13),
            onChanged: (v) => setState(() => _searchQuery = v),
            decoration: InputDecoration(
              hintText: 'Cari nama, pangkat/NRP, atau lokasi pamwal...',
              hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
              prefixIcon: const Icon(Icons.search, color: Color(0xFFFACC15)),
              filled: true,
              fillColor: const Color(0xFF1E293B),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              if (!widget.isAdmin) ...[
                FilterChip(
                  label: const Text(
                    'DATA SAYA',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                  selected: _onlyDataSaya,
                  selectedColor: const Color(0xFFFACC15),
                  checkmarkColor: Colors.black,
                  labelStyle: TextStyle(
                    color: _onlyDataSaya ? Colors.black : const Color(0xFFFACC15),
                  ),
                  backgroundColor: const Color(0xFF1E293B),
                  onSelected: (v) => setState(() => _onlyDataSaya = v),
                ),
                const SizedBox(width: 8),
              ],
              FilterChip(
                label: const Text(
                  'SPRIN MATI',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
                selected: _onlySprinMati,
                selectedColor: Colors.redAccent,
                checkmarkColor: Colors.white,
                labelStyle: TextStyle(
                  color: _onlySprinMati ? Colors.white : Colors.redAccent,
                ),
                backgroundColor: const Color(0xFF1E293B),
                onSelected: (v) => setState(() => _onlySprinMati = v),
              ),
              const SizedBox(width: 8),
              ...[
                'SEMUA',
                'MAKO',
                'BATALYON A',
                'BATALYON B',
                'BATALYON C',
                'BATALYON D',
              ].map((satker) {
                final selected = _selectedSatker == satker;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(
                      satker,
                      style: TextStyle(
                        color: selected ? Colors.black : Colors.white70,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    selected: selected,
                    selectedColor: const Color(0xFFFACC15),
                    backgroundColor: const Color(0xFF1E293B),
                    onSelected: (_) => setState(() => _selectedSatker = satker),
                  ),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            itemCount: filtered.length,
            itemBuilder: (context, index) {
              final p = filtered[index];
              final fileName = '${p['file_name'] ?? ''}';
              final hasFile = fileName.isNotEmpty;
              final senpi = '${p['senpi'] ?? 'TANPA SENPI'}';
              final isArmed =
                  !senpi.contains('TANPA') && !senpi.contains('TIDAK');
              final sprinSource = _extractSprinSource(p);
              final sprinEval = evaluateSprinPeriod(sprinSource);

              return Card(
                color: const Color(0xFF1E293B),
                margin: const EdgeInsets.only(bottom: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: sprinEval.status == SprinStatus.mati
                      ? const BorderSide(color: Colors.redAccent, width: 1.2)
                      : BorderSide.none,
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _showDetailPersonel(p, isLiveFirebase),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${p['nama'] ?? '-'}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFACC15)
                                    .withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${p['kesatuan'] ?? '-'}',
                                style: const TextStyle(
                                  color: Color(0xFFFACC15),
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${p['pangkat_nrp']}  •  HP: ${p['kontak'] ?? '-'}',
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 11,
                          ),
                        ),
                        const Divider(color: Colors.white12, height: 16),
                        Text(
                          'Tugas: ${p['lokasi']}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Sprin: ${p['no_sprin'] ?? p['sprin'] ?? '-'}',
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 11,
                          ),
                        ),
                        if (sprinSource.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            'TMT: $sprinSource',
                            style: TextStyle(
                              color: sprinEval.status == SprinStatus.mati
                                  ? Colors.redAccent
                                  : Colors.white60,
                              fontSize: 11,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            Chip(
                              visualDensity: VisualDensity.compact,
                              backgroundColor: isArmed
                                  ? Colors.red.withValues(alpha: 0.2)
                                  : Colors.white10,
                              label: Text(
                                senpi,
                                style: TextStyle(
                                  color: isArmed
                                      ? Colors.redAccent
                                      : Colors.white70,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                            Chip(
                              visualDensity: VisualDensity.compact,
                              backgroundColor:
                                  sprinEval.color.withValues(alpha: 0.2),
                              label: Text(
                                sprinEval.label,
                                style: TextStyle(
                                  color: sprinEval.color,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            if (hasFile)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                backgroundColor:
                                    Colors.green.withValues(alpha: 0.2),
                                avatar: const Icon(
                                  Icons.attach_file,
                                  size: 14,
                                  color: Colors.greenAccent,
                                ),
                                label: Text(
                                  fileName,
                                  style: const TextStyle(
                                    color: Colors.greenAccent,
                                    fontSize: 10,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (widget.isAdmin &&
                            isLiveFirebase &&
                            p['id'] != null)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              TextButton.icon(
                                icon: const Icon(
                                  Icons.edit,
                                  size: 15,
                                  color: Color(0xFFFACC15),
                                ),
                                label: const Text(
                                  'Edit',
                                  style: TextStyle(
                                    color: Color(0xFFFACC15),
                                    fontSize: 12,
                                  ),
                                ),
                                onPressed: () =>
                                    _showEditDialog('${p['id']}', p),
                              ),
                              TextButton.icon(
                                icon: const Icon(
                                  Icons.delete,
                                  size: 15,
                                  color: Colors.redAccent,
                                ),
                                label: const Text(
                                  'Hapus',
                                  style: TextStyle(
                                    color: Colors.redAccent,
                                    fontSize: 12,
                                  ),
                                ),
                                onPressed: () => _deletePersonel(
                                  '${p['id']}',
                                  '${p['nama'] ?? ''}',
                                  fileUrl: '${p['file_url'] ?? ''}',
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRekapTab(List<PersonelMap> items) {
    int countSatker(String key) => items
        .where(
          (e) => '${e['kesatuan'] ?? ''}'.toUpperCase().contains(key),
        )
        .length;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'REKAP DATA BP RESIMEN I PASUKAN PELOPOR',
            style: TextStyle(
              color: Color(0xFFFACC15),
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 12),
          _rekapRow('MAKO RESIMEN I', '${countSatker('MAKO')} (Resmi: 28)'),
          _rekapRow('BATALYON A', '${countSatker('BATALYON A')} (Resmi: 51)'),
          _rekapRow('BATALYON B', '${countSatker('BATALYON B')} (Resmi: 31)'),
          _rekapRow('BATALYON C', '${countSatker('BATALYON C')} (Resmi: 34)'),
          _rekapRow('BATALYON D', '${countSatker('BATALYON D')} (Resmi: 42)'),
          const Divider(color: Colors.white24, height: 24),
          _rekapRow('TOTAL AKTIF DI APLIKASI', '${items.length} Personel'),
          _rekapRow('TOTAL KESELURUHAN DOKUMEN', '186 Personel'),
          _rekapRow('PEMEGANG SENPI & SIMSA', '26 Personel'),
          _rekapRow('TIDAK MEMBAWA SENPI', '160 Personel'),
        ],
      ),
    );
  }

  Widget _rekapRow(String label, String value) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          Text(
            value,
            style: const TextStyle(
              color: Color(0xFFFACC15),
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUploadTab() {
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'FORM TAMBAH DATA & LAMPIRAN DOKUMEN',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 16),
            _formField(_namaController, '1. Nama Lengkap Personel'),
            _formField(
              _pangkatNrpController,
              '2. Pangkat / NRP (Cth: BRIPTU / 00090234)',
            ),
            _formField(_jabatanController, '3. Jabatan Terbaru Personel'),
            _formField(
              _kesatuanController,
              '4. Kesatuan (Cth: MAKO / BATALYON A)',
            ),
            _formField(_lokasiController, '5. Lokasi BP / Pamwal'),
            _formField(_sprinController, '6. Nomor Sprin'),
            _formField(
              _tmtSprinController,
              '7. TMT / Masa Berlaku Sprin (Cth: 07-07-2026 S.D. 09-10-2026)',
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _tmtSprinController,
              builder: (context, value, _) {
                final eval = evaluateSprinPeriod(
                  value.text.trim().isNotEmpty
                      ? value.text.trim()
                      : _sprinController.text.trim(),
                );
                if (value.text.trim().isEmpty &&
                    _sprinController.text.trim().isEmpty) {
                  return const SizedBox.shrink();
                }
                return Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: eval.color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: eval.color),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        eval.status == SprinStatus.mati
                            ? Icons.warning_amber_rounded
                            : Icons.info_outline,
                        color: eval.color,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'STATUS SPRIN: ${eval.label}',
                              style: TextStyle(
                                color: eval.color,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              eval.detail,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: DropdownButtonFormField<String>(
                key: ValueKey('main_upload_status_$_statusBp'),
                initialValue: _statusBp,
                dropdownColor: const Color(0xFF1E293B),
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: _formDecoration('8. Status Keaktifan Personel BP'),
                items: const [
                  DropdownMenuItem(value: 'AKTIF', child: Text('AKTIF')),
                  DropdownMenuItem(
                    value: 'TIDAK AKTIF',
                    child: Text('TIDAK AKTIF'),
                  ),
                  DropdownMenuItem(value: 'TAMBAHAN', child: Text('TAMBAHAN')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _statusBp = v);
                },
              ),
            ),
            _formField(_simsaController, '9. SIMSA Aktif'),
            _formField(
              _senpiController,
              '10. Jenis / No Senpi (atau TANPA SENPI)',
            ),
            _formField(_noSenpiController, '11. Nomor Senpi'),
            _formField(
              _hpController,
              '12. Kontak HP / Telepon',
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFFACC15),
                      side: const BorderSide(color: Color(0xFFFACC15)),
                      padding: const EdgeInsets.symmetric(
                        vertical: 14,
                        horizontal: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.attach_file, size: 18),
                    label: Text(
                      _pickedFile == null
                          ? 'PILIH FILE (PDF, WORD, JPG, PNG, EXCEL)'
                          : 'Terpilih: ${_pickedFile!.name}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                    onPressed: _pickAttachment,
                  ),
                ),
                if (_pickedFile != null) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Hapus lampiran',
                    icon: const Icon(Icons.close, color: Colors.redAccent),
                    onPressed: () => setState(() => _pickedFile = null),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFACC15),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _isUploading ? null : _submitPersonel,
                child: _isUploading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.black,
                        ),
                      )
                    : const Text(
                        'KIRIM KE DATABASE PUSAT',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _formDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white60, fontSize: 13),
      floatingLabelStyle: const TextStyle(
        color: Color(0xFFFACC15),
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      filled: true,
      fillColor: const Color(0xFF1E293B),
      contentPadding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFFACC15), width: 1.2),
      ),
    );
  }

  Widget _formField(
    TextEditingController c,
    String hint, {
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: c,
        keyboardType: keyboardType,
        style: const TextStyle(color: Colors.white, fontSize: 13),
        decoration: _formDecoration(hint),
      ),
    );
  }
}