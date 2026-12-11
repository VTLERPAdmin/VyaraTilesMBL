// ===============================
// FILE: models/movable_asset_report_model.dart
// ===============================
//
// GET https://vyaratiles.co.in/Api/MovableAssetReport
//   -> { RAssets: [...], StatusCode, Message, FileContent }
// FileDoc is ignored.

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

class MaReportRow {
  final int locId;
  final int id;
  final int srNo;
  final int subSrNo;
  final String client;
  final String site;
  final String agency;
  final String location;
  final String description;
  final String uomCode;
  final double qty;
  final String vehicleNo;
  final bool isReceived;
  final int empId;
  final String empName; // responsible person

  MaReportRow({
    required this.locId,
    required this.id,
    required this.srNo,
    required this.subSrNo,
    required this.client,
    required this.site,
    required this.agency,
    required this.location,
    required this.description,
    required this.uomCode,
    required this.qty,
    required this.vehicleNo,
    required this.isReceived,
    required this.empId,
    required this.empName,
  });

  factory MaReportRow.fromJson(Map<String, dynamic> json) {
    return MaReportRow(
      locId: _i(json["LocID"]),
      id: _i(json["ID"]),
      srNo: _i(json["Srno"]),
      subSrNo: _i(json["SubSrno"]),
      client: _s(json["Client"]),
      site: _s(json["Site"]),
      agency: _s(json["Agency"]),
      location: _s(json["Location"]),
      description: _s(json["Description"]),
      uomCode: _s(json["UoMCode"]),
      qty: _d(json["Qty"]),
      vehicleNo: _s(json["VehicleNo"]),
      isReceived: _b(json["IsReceived"]),
      empId: _i(json["EmpID"]),
      empName: _s(json["Empname"]),
    );
  }

  String get key => "${locId}_${id}_${srNo}_$subSrNo";

  /// SubSrno 0 = the asset itself, > 0 = an item under it.
  bool get isItem => subSrNo != 0;

  /// "SN/MA/TE/001-23 - BTC MAKE ..." -> code + name.
  String get code {
    final i = description.indexOf(" - ");
    return i > 0 ? description.substring(0, i).trim() : "";
  }

  String get name {
    final i = description.indexOf(" - ");
    return i > 0 ? description.substring(i + 3).trim() : description;
  }

  /// Everything the search box looks in, lower-cased once.
  late final String searchText = [
    description,
    empName,
    location,
    client,
    site,
    agency,
    vehicleNo,
  ].join(" | ").toLowerCase();
}