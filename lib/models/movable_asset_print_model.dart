// ===============================
// FILE: models/movable_asset_print_model.dart
// ===============================
//
// GET https://vyaratiles.co.in/Api/movableAssetPrintData
//   -> { VouData: [...], StatusCode, Message, FileContent }
// Only the fields the screen shows are read; VouInfo / GSTAmts /
// Details are ignored.

int _i(dynamic v) {
  if (v == null) return 0;
  if (v is int) return v;
  if (v is double) return v.toInt();
  return int.tryParse(v.toString()) ?? 0;
}

double _d(dynamic v) {
  if (v == null) return 0.0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0.0;
}

String _s(dynamic v) => (v ?? "").toString().trim();

bool _b(dynamic v) =>
    v == true || v?.toString().toLowerCase() == "true" || v == 1;

class MaPrintVoucher {
  final int locId;
  final int id;
  final String vouNo;
  final DateTime? vouDate;
  final String client;
  final String site;
  final String agency;
  final String refLoc; // location the asset went to
  final String empName; // responsible person
  final String vehicleNo;
  final double grossAmt;
  final String remarks;
  final bool isReceived;

  MaPrintVoucher({
    required this.locId,
    required this.id,
    required this.vouNo,
    required this.vouDate,
    required this.client,
    required this.site,
    required this.agency,
    required this.refLoc,
    required this.empName,
    required this.vehicleNo,
    required this.grossAmt,
    required this.remarks,
    required this.isReceived,
  });

  factory MaPrintVoucher.fromJson(Map<String, dynamic> json) {
    return MaPrintVoucher(
      locId: _i(json["LocID"]),
      id: _i(json["ID"]),
      vouNo: _s(json["VouNo"]),
      vouDate: DateTime.tryParse(_s(json["VouDate"])), // "2026-11-28T00:00:00"
      client: _s(json["Client"]),
      site: _s(json["SiteName"]),
      agency: _s(json["Agency"]),
      refLoc: _s(json["RefLoc"]),
      empName: _s(json["EmpName"]),
      vehicleNo: _s(json["VehicleNo"]),
      grossAmt: _d(json["GrossAmt"]),
      remarks: _s(json["Remarks"]),
      isReceived: _b(json["ISReceived"]),
    );
  }

  /// ID is not unique across locations.
  String get key => "${locId}_$id";
}