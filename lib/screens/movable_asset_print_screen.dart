// ===============================
// FILE: screens/movable_asset_print_screen.dart
// ===============================
//
// Movable Asset Challan / Print:
//   * one card per voucher (movableAssetPrintData), newest first
//   * search by Vou. No.
//   * Print -> MovableAssetPrint (PDF bytes) -> opens in the report
//     viewer (same style as the Ledger report), with Share and
//     Print / Save PDF.
//
// Layout: 1 column on phones, 2 on tablets, 3 on wide screens. Cards
// grow with their content, so long names wrap instead of overflowing.

import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';
import '../models/movable_asset_print_model.dart';
import '../services/api_services.dart';
import '../services/session_manager.dart';
import '../screens/loader_service.dart';

class MovableAssetPrintScreen extends StatefulWidget {
  const MovableAssetPrintScreen({super.key});

  @override
  State<MovableAssetPrintScreen> createState() =>
      _MovableAssetPrintScreenState();
}

class _MovableAssetPrintScreenState extends State<MovableAssetPrintScreen> {
  static const primaryBlue = Color(0xFF06275B);
  static const backgroundColor = Color(0xFFF5F7FA);
  static const borderColor = Color(0xFFD9DEE7);
  static const textColor = Color(0xFF172033);
  static const mutedColor = Color(0xFF667085);
  static const receivedGreen = Color(0xFF059669);
  static const pendingAmber = Color(0xFFD97706);

  bool loading = true;
  String? errorMessage;

  List<MaPrintVoucher> vouchers = [];

  // Voucher whose PDF is being generated (its button shows a spinner).
  String? _printingKey;

  final TextEditingController _searchController = TextEditingController();
  String _query = "";

  String userId = "";
  String userpwd = "";

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => loadSession());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ================= SESSION =================
  Future<void> loadSession() async {
    final session = await SessionManager.getSession();

    if (!mounted) return;

    if (session == null || session["userId"] == null) {
      setState(() {
        loading = false;
        errorMessage = "Session expired. Please login again.";
      });
      return;
    }

    userId = session["userId"];
    userpwd = session["password"];

    await loadData();
  }

  // ================= LOAD =================
  Future<void> loadData({bool showLoader = true}) async {
    if (!mounted) return;

    setState(() {
      loading = vouchers.isEmpty;
      errorMessage = null;
    });

    if (showLoader) {
      LoaderService.show(
        context,
        title: "Loading Challans",
        subtitle: "Fetching movable asset vouchers...",
      );
    }

    try {
      final data = await ApiService.getMovableAssetPrintData(
        userId: userId,
        userPwd: userpwd,
      );

      // Newest first, then by Vou. No.
      data.sort((a, b) {
        final da = a.vouDate ?? DateTime(1900);
        final db = b.vouDate ?? DateTime(1900);
        final c = db.compareTo(da);
        return c != 0 ? c : b.vouNo.compareTo(a.vouNo);
      });

      if (!mounted) return;

      setState(() {
        vouchers = data;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      final msg = e.toString().replaceFirst("Exception: ", "");

      setState(() {
        loading = false;
        if (vouchers.isEmpty) errorMessage = msg;
      });

      if (vouchers.isNotEmpty) await _showMessage(msg);
    } finally {
      if (showLoader) LoaderService.hide();
    }
  }

  // ================= PRINT =================
  Future<void> _print(MaPrintVoucher v) async {
    if (_printingKey != null) return; // one at a time

    setState(() => _printingKey = v.key);

    LoaderService.show(
      context,
      title: "Generating Challan",
      subtitle: "Vou. No. ${v.vouNo}",
    );

    Uint8List? pdf;
    String? error;

    try {
      pdf = await ApiService.getMovableAssetPrint(
        userId: userId,
        userPwd: userpwd,
        locId: v.locId,
        id: v.id,
        vouNo: v.vouNo,
      );
    } catch (e) {
      error = e.toString().replaceFirst("Exception: ", "");
    }

    LoaderService.hide();

    if (!mounted) return;

    setState(() => _printingKey = null);

    if (error != null) {
      await _showMessage(error);
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MaChallanPdfViewScreen(pdfBytes: pdf!, voucher: v),
      ),
    );
  }

  // ================= MESSAGE BOX =================
  Future<void> _showMessage(String message, {String title = "Message"}) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text("OK"),
          ),
        ],
      ),
    );
  }

  // ================= FILTER (Vou. No.) =================
  List<MaPrintVoucher> get _visible {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return vouchers;
    return vouchers.where((v) => v.vouNo.toLowerCase().contains(q)).toList();
  }

  String _fmtDate(DateTime? d) =>
      d == null ? "-" : DateFormat('dd/MM/yyyy').format(d);

  String _fmtAmt(double a) => NumberFormat("#,##,##0.00", "en_IN").format(a);

  // ================= UI =================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: primaryBlue,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          "Movable Asset Challan",
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: Colors.white),
        ),
        actions: [
          if (!loading && errorMessage == null)
            IconButton(
              tooltip: "Refresh",
              icon: const Icon(Icons.refresh, color: Colors.white),
              onPressed: () => loadData(),
            ),
        ],
      ),
      body: SafeArea(child: _body()),
    );
  }

  Widget _body() {
    if (loading) return const SizedBox.shrink(); // loader overlay shows

    if (errorMessage != null) return _errorState();

    final visible = _visible;

    return Column(
      children: [
        _searchBar(visible.length),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => loadData(showLoader: false),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final columns = width >= 1200 ? 3 : (width >= 700 ? 2 : 1);
                const gap = 12.0;
                const side = 16.0;
                final usable = (width - side * 2).clamp(0.0, double.infinity);
                final cardWidth = (usable - gap * (columns - 1)) / columns;

                if (visible.isEmpty) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      SizedBox(height: constraints.maxHeight * 0.2),
                      _emptyState(),
                    ],
                  );
                }

                return SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(side, 4, side, 24),
                  child: Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final v in visible)
                        SizedBox(
                          key: ValueKey(v.key),
                          width: cardWidth,
                          child: _voucherCard(v),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _searchBar(int shown) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _query = v),
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: "Search Vou. No. (e.g. MG0001)",
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = "");
                          },
                        ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                "Showing $shown of ${vouchers.length}",
                style: const TextStyle(color: mutedColor, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _voucherCard(MaPrintVoucher v) {
    final busy = _printingKey == v.key;
    final otherBusy = _printingKey != null && !busy;

    // "Issued to" lines — only the ones the server filled in.
    final parties = <MapEntry<IconData, String>>[
      if (v.client.isNotEmpty) MapEntry(Icons.business_outlined, v.client),
      if (v.site.isNotEmpty) MapEntry(Icons.location_on_outlined, v.site),
      if (v.agency.isNotEmpty) MapEntry(Icons.engineering_outlined, v.agency),
      if (v.refLoc.isNotEmpty) MapEntry(Icons.warehouse_outlined, v.refLoc),
      if (v.empName.isNotEmpty) MapEntry(Icons.person_outline, v.empName),
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ---- Vou. No. + date ----
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  v.vouNo.isEmpty ? "-" : v.vouNo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: primaryBlue,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _fmtDate(v.vouDate),
                style: const TextStyle(color: mutedColor, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // ---- Status + amount ----
          Row(
            children: [
              _badge(
                v.isReceived ? "Received" : "Pending",
                v.isReceived ? receivedGreen : pendingAmber,
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  "₹ ${_fmtAmt(v.grossAmt)}",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),

          // ---- Issued to ----
          if (parties.isNotEmpty) ...[
            const Divider(height: 20),
            for (final p in parties)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(p.key, size: 15, color: mutedColor),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        p.value,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: textColor, fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
              ),
          ],

          if (v.remarks.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              v.remarks,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: mutedColor,
                fontSize: 12,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],

          const SizedBox(height: 12),

          // ---- Print ----
          SizedBox(
            width: double.infinity,
            height: 42,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryBlue,
                disabledBackgroundColor: primaryBlue.withOpacity(0.5),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: (busy || otherBusy) ? null : () => _print(v),
              icon: busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.print_outlined,
                      color: Colors.white, size: 20),
              label: Text(
                busy ? "Generating..." : "Print Challan",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _badge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _emptyState() {
    final searching = _query.trim().isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          Icon(
            searching ? Icons.search_off : Icons.receipt_long_outlined,
            size: 52,
            color: Colors.grey.shade400,
          ),
          const SizedBox(height: 12),
          Text(
            searching ? "No matching Vou. No." : "No challans found",
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: textColor,
              fontWeight: FontWeight.w600,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            searching ? "Try a different Vou. No." : "Pull down to refresh.",
            textAlign: TextAlign.center,
            style: const TextStyle(color: mutedColor),
          ),
        ],
      ),
    );
  }

  Widget _errorState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 42),
            const SizedBox(height: 12),
            Text(
              errorMessage ?? "Something went wrong.",
              textAlign: TextAlign.center,
              style: const TextStyle(color: textColor),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: primaryBlue),
              onPressed: () => loadData(),
              icon: const Icon(Icons.refresh, color: Colors.white),
              label: const Text(
                "Retry",
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =====================================================================
// CHALLAN PDF VIEWER (same style as the Ledger report viewer)
// =====================================================================
class MaChallanPdfViewScreen extends StatelessWidget {
  final Uint8List pdfBytes;
  final MaPrintVoucher voucher;

  const MaChallanPdfViewScreen({
    super.key,
    required this.pdfBytes,
    required this.voucher,
  });

  static const primaryColor = Color(0xFF06275B);
  static const backgroundColor = Color(0xFFF5F7FA);
  static const borderColor = Color(0xFFD9DEE7);
  static const textColor = Color(0xFF172033);
  static const mutedColor = Color(0xFF667085);

  String get _fileName =>
      "Challan_${voucher.vouNo.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-')}.pdf";

  String get _dateText => voucher.vouDate == null
      ? ""
      : DateFormat('dd/MM/yyyy').format(voucher.vouDate!);

  String get _issuedTo {
    final parts = [
      voucher.client,
      voucher.site,
      voucher.agency,
      voucher.refLoc,
    ].where((e) => e.isNotEmpty);
    return parts.isEmpty ? "Movable Asset Transfer" : parts.join("  •  ");
  }

  Future<void> _share(BuildContext context) async {
    try {
      await Printing.sharePdf(bytes: pdfBytes, filename: _fileName);
    } catch (e) {
      if (context.mounted) _showError(context, "Could not share the challan.\n$e");
    }
  }

  Future<void> _printPdf(BuildContext context) async {
    try {
      await Printing.layoutPdf(name: _fileName, onLayout: (_) async => pdfBytes);
    } catch (e) {
      if (context.mounted) _showError(context, "Could not print the challan.\n$e");
    }
  }

  void _showError(BuildContext context, String message) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Message"),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text("OK"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: primaryColor,
        iconTheme: const IconThemeData(color: Colors.white),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Challan ${voucher.vouNo}",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (_dateText.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                _dateText,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ],
        ),
        actions: [
          IconButton(
            tooltip: "Share",
            icon: const Icon(Icons.share_outlined, color: Colors.white),
            onPressed: () => _share(context),
          ),
          IconButton(
            tooltip: "Print / Save PDF",
            icon: const Icon(Icons.print_outlined, color: Colors.white),
            onPressed: () => _printPdf(context),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          _summaryCard(),
          Expanded(
            child: Container(
              color: backgroundColor,
              child: PdfPreview(
                build: (_) async => pdfBytes,
                pdfFileName: _fileName,
                useActions: false,
                canChangePageFormat: false,
                canChangeOrientation: false,
                canDebug: false,
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _bottomBar(context),
    );
  }

  Widget _summaryCard() {
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 844),
        child: Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFF0891B2).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.local_shipping_outlined,
                  color: Color(0xFF0891B2),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Delivery Challan",
                      style: TextStyle(
                        color: primaryColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _issuedTo,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: textColor, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bottomBar(BuildContext context) {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: borderColor)),
        ),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: primaryColor,
                      side: const BorderSide(color: primaryColor),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () => _share(context),
                    icon: const Icon(Icons.share_outlined, size: 18),
                    label: const Text("Share"),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () => _printPdf(context),
                    icon: const Icon(Icons.download_outlined, size: 18),
                    label: const Text(
                      "Print / Save PDF",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}