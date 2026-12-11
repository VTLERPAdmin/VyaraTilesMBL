// ===============================
// FILE: screens/movable_asset_report_screen.dart
// ===============================
//
// Movable Asset Report (MovableAssetReport):
//   * one card per asset / item row, newest voucher first
//   * ONE search box: asset name / code, responsible person, location,
//     client, site, agency, truck no. Several words = all must match
//     ("bhumik vyara").
//   * All / Pending / Received chips with counts
//
// Layout: 1 column on phones, 2 on tablets, 3 on wide screens. Cards
// grow with their content, so long names wrap instead of overflowing.

import 'dart:async';
import 'package:flutter/material.dart';
import '../models/movable_asset_report_model.dart';
import '../services/api_services.dart';
import '../services/session_manager.dart';
import '../screens/loader_service.dart';

enum _StatusFilter { all, pending, received }

class MovableAssetReportScreen extends StatefulWidget {
  const MovableAssetReportScreen({super.key});

  @override
  State<MovableAssetReportScreen> createState() =>
      _MovableAssetReportScreenState();
}

class _MovableAssetReportScreenState extends State<MovableAssetReportScreen> {
  static const primaryBlue = Color(0xFF06275B);
  static const backgroundColor = Color(0xFFF5F7FA);
  static const borderColor = Color(0xFFD9DEE7);
  static const textColor = Color(0xFF172033);
  static const mutedColor = Color(0xFF667085);
  static const receivedGreen = Color(0xFF059669);
  static const pendingAmber = Color(0xFFD97706);
  static const itemPurple = Color(0xFF7C3AED);

  bool loading = true;
  String? errorMessage;

  List<MaReportRow> rows = [];

  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  String _query = "";
  _StatusFilter _status = _StatusFilter.all;

  String userId = "";
  String userpwd = "";

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => loadSession());
  }

  @override
  void dispose() {
    _debounce?.cancel();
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
      loading = rows.isEmpty;
      errorMessage = null;
    });

    if (showLoader) {
      LoaderService.show(
        context,
        title: "Loading Report",
        subtitle: "Fetching movable assets...",
      );
    }

    try {
      final data = await ApiService.getMovableAssetReport(
        userId: userId,
        userPwd: userpwd,
      );

      // Newest voucher first; inside a voucher, line then sub-line.
      data.sort((a, b) {
        int c = b.id.compareTo(a.id);
        if (c != 0) return c;
        c = a.locId.compareTo(b.locId);
        if (c != 0) return c;
        c = a.srNo.compareTo(b.srNo);
        if (c != 0) return c;
        return a.subSrNo.compareTo(b.subSrNo);
      });

      if (!mounted) return;

      setState(() {
        rows = data;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      final msg = e.toString().replaceFirst("Exception: ", "");

      setState(() {
        loading = false;
        if (rows.isEmpty) errorMessage = msg;
      });

      if (rows.isNotEmpty) await _showMessage(msg);
    } finally {
      if (showLoader) LoaderService.hide();
    }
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

  // ================= SEARCH + FILTER =================
  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _query = value);
    });
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchController.clear();
    setState(() => _query = "");
  }

  /// Rows matching the search words (all words must be found).
  List<MaReportRow> get _searched {
    final words = _query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return rows;
    return rows
        .where((r) => words.every((w) => r.searchText.contains(w)))
        .toList();
  }

  List<MaReportRow> _byStatus(List<MaReportRow> list) {
    switch (_status) {
      case _StatusFilter.pending:
        return list.where((r) => !r.isReceived).toList();
      case _StatusFilter.received:
        return list.where((r) => r.isReceived).toList();
      case _StatusFilter.all:
        return list;
    }
  }

  String _fmtQty(double q) =>
      q == q.roundToDouble() ? q.toInt().toString() : q.toStringAsFixed(2);

  // ================= UI =================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: primaryBlue,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          "Movable Asset Report",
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

    final searched = _searched;
    final visible = _byStatus(searched);
    final pendingCount = searched.where((r) => !r.isReceived).length;
    final receivedCount = searched.length - pendingCount;

    return Column(
      children: [
        _header(
          total: searched.length,
          pending: pendingCount,
          received: receivedCount,
          shown: visible.length,
        ),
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
                  padding: const EdgeInsets.fromLTRB(side, 12, side, 24),
                  child: Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final r in visible)
                        SizedBox(
                          key: ValueKey(r.key),
                          width: cardWidth,
                          child: _rowCard(r),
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

  // ---- Search box + status chips ----
  Widget _header({
    required int total,
    required int pending,
    required int received,
    required int shown,
  }) {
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
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  isDense: true,
                  hintText:
                      "Search asset, person, location, client, site, agency",
                  hintMaxLines: 1,
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: "Clear",
                          icon: const Icon(Icons.clear),
                          onPressed: _clearSearch,
                        ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _statusChip("All", total, _StatusFilter.all, primaryBlue),
                  _statusChip(
                      "Pending", pending, _StatusFilter.pending, pendingAmber),
                  _statusChip("Received", received, _StatusFilter.received,
                      receivedGreen),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                "Showing $shown of ${rows.length}",
                style: const TextStyle(color: mutedColor, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusChip(
    String label,
    int count,
    _StatusFilter value,
    Color color,
  ) {
    final selected = _status == value;
    return ChoiceChip(
      label: Text("$label ($count)"),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => setState(() => _status = value),
      labelStyle: TextStyle(
        color: selected ? Colors.white : color,
        fontWeight: FontWeight.w600,
        fontSize: 12.5,
      ),
      selectedColor: color,
      backgroundColor: color.withOpacity(0.08),
      side: BorderSide(color: color.withOpacity(selected ? 1 : 0.35)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      visualDensity: VisualDensity.compact,
    );
  }

  // ---- One asset / item ----
  Widget _rowCard(MaReportRow r) {
    final parties = <MapEntry<IconData, String>>[
      if (r.location.isNotEmpty) MapEntry(Icons.warehouse_outlined, r.location),
      if (r.client.isNotEmpty) MapEntry(Icons.business_outlined, r.client),
      if (r.site.isNotEmpty) MapEntry(Icons.location_on_outlined, r.site),
      if (r.agency.isNotEmpty) MapEntry(Icons.engineering_outlined, r.agency),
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
          // ---- Badges + qty ----
          Row(
            children: [
              _badge(r.isItem ? "Item" : "Asset",
                  r.isItem ? itemPurple : primaryBlue),
              const SizedBox(width: 6),
              _badge(
                r.isReceived ? "Received" : "Pending",
                r.isReceived ? receivedGreen : pendingAmber,
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  "${_fmtQty(r.qty)} ${r.uomCode}".trim(),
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
          const SizedBox(height: 10),

          // ---- Name + code ----
          Text(
            r.name.isEmpty ? "-" : r.name,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: primaryBlue,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
          if (r.code.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              r.code,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: mutedColor, fontSize: 12),
            ),
          ],

          // ---- Truck no. ----
          if (r.vehicleNo.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFEEF4FF),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.local_shipping_outlined,
                      size: 17, color: primaryBlue),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      r.vehicleNo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: primaryBlue,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // ---- Where it went ----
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
                        style:
                            const TextStyle(color: textColor, fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
              ),
          ],

          // ---- Responsible person ----
          if (r.empName.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.person_outline, size: 15, color: mutedColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    r.empName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: mutedColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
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
    final searching = _query.trim().isNotEmpty || _status != _StatusFilter.all;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          Icon(
            searching ? Icons.search_off : Icons.inventory_2_outlined,
            size: 52,
            color: Colors.grey.shade400,
          ),
          const SizedBox(height: 12),
          Text(
            searching ? "No matching assets" : "No movable assets found",
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: textColor,
              fontWeight: FontWeight.w600,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            searching
                ? "Try a different search or status."
                : "Pull down to refresh.",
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