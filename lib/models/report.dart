class Report {
  final int? reportId;
  final int visitId;
  final String filePath;
  final String reportType;
  final String date;

  Report({
    this.reportId,
    required this.visitId,
    required this.filePath,
    required this.reportType,
    required this.date,
  });

  Map<String, dynamic> toMap() {
    return {
      'report_id': reportId,
      'visit_id': visitId,
      'file_path': filePath,
      'report_type': reportType,
      'date': date,
    };
  }

  factory Report.fromMap(Map<String, dynamic> map) {
    return Report(
      reportId: map['report_id'],
      visitId: map['visit_id'],
      filePath: map['file_path'],
      reportType: map['report_type'],
      date: map['date'],
    );
  }
}
