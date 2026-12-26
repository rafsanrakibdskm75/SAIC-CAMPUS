double _asDouble(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse('$v') ?? 0.0;
}

int _asInt(dynamic v) {
  if (v is num) return v.toInt();
  return int.tryParse('$v') ?? 0;
}

String _asString(dynamic v, [String fallback = '']) {
  if (v == null) return fallback;
  final s = '$v'.trim();
  return s.isEmpty ? fallback : s;
}

String? _asNullableString(dynamic v) {
  if (v == null) return null;
  final s = '$v'.trim();
  return s.isEmpty ? null : s;
}

// ---------------------------------------------------------------------------
// Fees & Invoices
// ---------------------------------------------------------------------------

class FeeSummaryDto {
  const FeeSummaryDto({
    this.totalBilled = 0,
    this.totalPaid = 0,
    this.totalDiscount = 0,
    this.totalScholarship = 0,
    this.totalFine = 0,
    this.totalDue = 0,
    this.unpaidCount = 0,
  });

  final double totalBilled;
  final double totalPaid;
  final double totalDiscount;
  final double totalScholarship;
  final double totalFine;
  final double totalDue;
  final int unpaidCount;

  factory FeeSummaryDto.fromJson(Map<String, dynamic> json) => FeeSummaryDto(
    totalBilled: _asDouble(json['totalBilled']),
    totalPaid: _asDouble(json['totalPaid']),
    totalDiscount: _asDouble(json['totalDiscount']),
    totalScholarship: _asDouble(json['totalScholarship']),
    totalFine: _asDouble(json['totalFine']),
    totalDue: _asDouble(json['totalDue']),
    unpaidCount: _asInt(json['unpaidCount']),
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'totalBilled': totalBilled,
    'totalPaid': totalPaid,
    'totalDiscount': totalDiscount,
    'totalScholarship': totalScholarship,
    'totalFine': totalFine,
    'totalDue': totalDue,
    'unpaidCount': unpaidCount,
  };
}

class InvoiceItemDto {
  const InvoiceItemDto({
    required this.id,
    required this.description,
    this.categoryName,
    required this.amount,
  });

  final String id;
  final String description;
  final String? categoryName;
  final double amount;

  factory InvoiceItemDto.fromJson(Map<String, dynamic> json) => InvoiceItemDto(
    id: _asString(json['id']),
    description: _asString(json['description']),
    categoryName: _asNullableString(json['categoryName']),
    amount: _asDouble(json['amount']),
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'description': description,
    'categoryName': categoryName,
    'amount': amount,
  };
}

class PaymentReceiptDto {
  const PaymentReceiptDto({
    required this.id,
    required this.receiptNumber,
    required this.amount,
    required this.method,
    this.transactionRef,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String receiptNumber;
  final double amount;
  final String method;
  final String? transactionRef;
  final String status;
  final String createdAt;

  factory PaymentReceiptDto.fromJson(Map<String, dynamic> json) =>
      PaymentReceiptDto(
        id: _asString(json['id']),
        receiptNumber: _asString(json['receiptNumber']),
        amount: _asDouble(json['amount']),
        method: _asString(json['method'], 'CASH'),
        transactionRef: _asNullableString(json['transactionRef']),
        status: _asString(json['status'], 'VERIFIED'),
        createdAt: _asString(json['createdAt']),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'receiptNumber': receiptNumber,
    'amount': amount,
    'method': method,
    'transactionRef': transactionRef,
    'status': status,
    'createdAt': createdAt,
  };
}

class StudentInvoiceDto {
  const StudentInvoiceDto({
    required this.id,
    required this.invoiceNumber,
    required this.title,
    required this.totalAmount,
    this.discountAmount = 0,
    this.scholarshipAmount = 0,
    this.fineAmount = 0,
    required this.netAmount,
    required this.paidAmount,
    required this.dueAmount,
    required this.status,
    this.dueDate,
    required this.createdAt,
    this.items = const [],
    this.payments = const [],
  });

  final String id;
  final String invoiceNumber;
  final String title;
  final double totalAmount;
  final double discountAmount;
  final double scholarshipAmount;
  final double fineAmount;
  final double netAmount;
  final double paidAmount;
  final double dueAmount;
  final String status;
  final String? dueDate;
  final String createdAt;
  final List<InvoiceItemDto> items;
  final List<PaymentReceiptDto> payments;

  factory StudentInvoiceDto.fromJson(Map<String, dynamic> json) =>
      StudentInvoiceDto(
        id: _asString(json['id']),
        invoiceNumber: _asString(json['invoiceNumber']),
        title: _asString(json['title']),
        totalAmount: _asDouble(json['totalAmount']),
        discountAmount: _asDouble(json['discountAmount']),
        scholarshipAmount: _asDouble(json['scholarshipAmount']),
        fineAmount: _asDouble(json['fineAmount']),
        netAmount: _asDouble(json['netAmount']),
        paidAmount: _asDouble(json['paidAmount']),
        dueAmount: _asDouble(json['dueAmount']),
        status: _asString(json['status'], 'UNPAID'),
        dueDate: _asNullableString(json['dueDate']),
        createdAt: _asString(json['createdAt']),
        items: ((json['items'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(InvoiceItemDto.fromJson)
            .toList(),
        payments: ((json['payments'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(PaymentReceiptDto.fromJson)
            .toList(),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'invoiceNumber': invoiceNumber,
    'title': title,
    'totalAmount': totalAmount,
    'discountAmount': discountAmount,
    'scholarshipAmount': scholarshipAmount,
    'fineAmount': fineAmount,
    'netAmount': netAmount,
    'paidAmount': paidAmount,
    'dueAmount': dueAmount,
    'status': status,
    'dueDate': dueDate,
    'createdAt': createdAt,
    'items': items.map((e) => e.toJson()).toList(),
    'payments': payments.map((e) => e.toJson()).toList(),
  };
}

class StudentFeesResponseDto {
  const StudentFeesResponseDto({
    required this.summary,
    required this.invoices,
    this.isFromCache = false,
  });

  final FeeSummaryDto summary;
  final List<StudentInvoiceDto> invoices;
  final bool isFromCache;

  factory StudentFeesResponseDto.fromJson(
    Map<String, dynamic> json, {
    bool isFromCache = false,
  }) => StudentFeesResponseDto(
    summary: FeeSummaryDto.fromJson(
      (json['summary'] as Map<String, dynamic>?) ?? const {},
    ),
    invoices: ((json['invoices'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(StudentInvoiceDto.fromJson)
        .toList(),
    isFromCache: isFromCache,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'summary': summary.toJson(),
    'invoices': invoices.map((e) => e.toJson()).toList(),
  };
}

// ---------------------------------------------------------------------------
// Library
// ---------------------------------------------------------------------------

class LibrarySummaryDto {
  const LibrarySummaryDto({
    this.activeLoans = 0,
    this.overdueCount = 0,
    this.returnedCount = 0,
    this.totalFine = 0,
  });

  final int activeLoans;
  final int overdueCount;
  final int returnedCount;
  final double totalFine;

  factory LibrarySummaryDto.fromJson(Map<String, dynamic> json) =>
      LibrarySummaryDto(
        activeLoans: _asInt(json['activeLoans']),
        overdueCount: _asInt(json['overdueCount']),
        returnedCount: _asInt(json['returnedCount']),
        totalFine: _asDouble(json['totalFine']),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'activeLoans': activeLoans,
    'overdueCount': overdueCount,
    'returnedCount': returnedCount,
    'totalFine': totalFine,
  };
}

class LibraryLoanDto {
  const LibraryLoanDto({
    required this.id,
    required this.bookId,
    required this.title,
    this.author,
    this.isbn,
    this.categoryName,
    required this.issuedAt,
    required this.dueDate,
    this.returnedAt,
    this.fineAmount = 0,
    required this.status,
    this.isOverdue = false,
  });

  final String id;
  final String bookId;
  final String title;
  final String? author;
  final String? isbn;
  final String? categoryName;
  final String issuedAt;
  final String dueDate;
  final String? returnedAt;
  final double fineAmount;
  final String status;
  final bool isOverdue;

  factory LibraryLoanDto.fromJson(Map<String, dynamic> json) => LibraryLoanDto(
    id: _asString(json['id']),
    bookId: _asString(json['bookId']),
    title: _asString(json['title']),
    author: _asNullableString(json['author']),
    isbn: _asNullableString(json['isbn']),
    categoryName: _asNullableString(json['categoryName']),
    issuedAt: _asString(json['issuedAt']),
    dueDate: _asString(json['dueDate']),
    returnedAt: _asNullableString(json['returnedAt']),
    fineAmount: _asDouble(json['fineAmount']),
    status: _asString(json['status'], 'ISSUED'),
    isOverdue: json['isOverdue'] == true,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'bookId': bookId,
    'title': title,
    'author': author,
    'isbn': isbn,
    'categoryName': categoryName,
    'issuedAt': issuedAt,
    'dueDate': dueDate,
    'returnedAt': returnedAt,
    'fineAmount': fineAmount,
    'status': status,
    'isOverdue': isOverdue,
  };
}

class LibraryBookDto {
  const LibraryBookDto({
    required this.id,
    required this.title,
    this.author,
    this.isbn,
    this.categoryName,
    required this.totalCopies,
    required this.availableCopies,
  });

  final String id;
  final String title;
  final String? author;
  final String? isbn;
  final String? categoryName;
  final int totalCopies;
  final int availableCopies;

  factory LibraryBookDto.fromJson(Map<String, dynamic> json) => LibraryBookDto(
    id: _asString(json['id']),
    title: _asString(json['title']),
    author: _asNullableString(json['author']),
    isbn: _asNullableString(json['isbn']),
    categoryName: _asNullableString(json['categoryName']),
    totalCopies: _asInt(json['totalCopies']),
    availableCopies: _asInt(json['availableCopies']),
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    'author': author,
    'isbn': isbn,
    'categoryName': categoryName,
    'totalCopies': totalCopies,
    'availableCopies': availableCopies,
  };
}

class StudentLibraryResponseDto {
  const StudentLibraryResponseDto({
    required this.summary,
    required this.loans,
    required this.catalog,
    this.isFromCache = false,
  });

  final LibrarySummaryDto summary;
  final List<LibraryLoanDto> loans;
  final List<LibraryBookDto> catalog;
  final bool isFromCache;

  factory StudentLibraryResponseDto.fromJson(
    Map<String, dynamic> json, {
    bool isFromCache = false,
  }) => StudentLibraryResponseDto(
    summary: LibrarySummaryDto.fromJson(
      (json['summary'] as Map<String, dynamic>?) ?? const {},
    ),
    loans: ((json['loans'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(LibraryLoanDto.fromJson)
        .toList(),
    catalog: ((json['catalog'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(LibraryBookDto.fromJson)
        .toList(),
    isFromCache: isFromCache,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'summary': summary.toJson(),
    'loans': loans.map((e) => e.toJson()).toList(),
    'catalog': catalog.map((e) => e.toJson()).toList(),
  };
}

// ---------------------------------------------------------------------------
// Transport
// ---------------------------------------------------------------------------

class PickupPointDto {
  const PickupPointDto({
    required this.id,
    required this.name,
    this.pickupTime,
    this.sortOrder = 0,
  });

  final String id;
  final String name;
  final String? pickupTime;
  final int sortOrder;

  factory PickupPointDto.fromJson(Map<String, dynamic> json) => PickupPointDto(
    id: _asString(json['id']),
    name: _asString(json['name']),
    pickupTime: _asNullableString(json['pickupTime']),
    sortOrder: _asInt(json['sortOrder']),
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'pickupTime': pickupTime,
    'sortOrder': sortOrder,
  };
}

class TransportAssignmentDto {
  const TransportAssignmentDto({
    required this.id,
    required this.routeId,
    required this.routeName,
    this.monthlyFee = 0,
    this.vehicleName,
    this.registrationNumber,
    this.capacity,
    this.driverName,
    this.driverPhone,
    this.pickupPointName,
    this.pickupTime,
    this.pickupPoints = const [],
  });

  final String id;
  final String routeId;
  final String routeName;
  final double monthlyFee;
  final String? vehicleName;
  final String? registrationNumber;
  final int? capacity;
  final String? driverName;
  final String? driverPhone;
  final String? pickupPointName;
  final String? pickupTime;
  final List<PickupPointDto> pickupPoints;

  factory TransportAssignmentDto.fromJson(Map<String, dynamic> json) =>
      TransportAssignmentDto(
        id: _asString(json['id']),
        routeId: _asString(json['routeId']),
        routeName: _asString(json['routeName']),
        monthlyFee: _asDouble(json['monthlyFee']),
        vehicleName: _asNullableString(json['vehicleName']),
        registrationNumber: _asNullableString(json['registrationNumber']),
        capacity: json['capacity'] != null ? _asInt(json['capacity']) : null,
        driverName: _asNullableString(json['driverName']),
        driverPhone: _asNullableString(json['driverPhone']),
        pickupPointName: _asNullableString(json['pickupPointName']),
        pickupTime: _asNullableString(json['pickupTime']),
        pickupPoints: ((json['pickupPoints'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(PickupPointDto.fromJson)
            .toList(),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'routeId': routeId,
    'routeName': routeName,
    'monthlyFee': monthlyFee,
    'vehicleName': vehicleName,
    'registrationNumber': registrationNumber,
    'capacity': capacity,
    'driverName': driverName,
    'driverPhone': driverPhone,
    'pickupPointName': pickupPointName,
    'pickupTime': pickupTime,
    'pickupPoints': pickupPoints.map((e) => e.toJson()).toList(),
  };
}

class TransportRouteDto {
  const TransportRouteDto({
    required this.id,
    required this.name,
    this.monthlyFee = 0,
    this.vehicleName,
    this.registrationNumber,
    this.capacity,
    this.driverName,
    this.driverPhone,
    this.pickupPoints = const [],
  });

  final String id;
  final String name;
  final double monthlyFee;
  final String? vehicleName;
  final String? registrationNumber;
  final int? capacity;
  final String? driverName;
  final String? driverPhone;
  final List<PickupPointDto> pickupPoints;

  factory TransportRouteDto.fromJson(Map<String, dynamic> json) =>
      TransportRouteDto(
        id: _asString(json['id']),
        name: _asString(json['name']),
        monthlyFee: _asDouble(json['monthlyFee']),
        vehicleName: _asNullableString(json['vehicleName']),
        registrationNumber: _asNullableString(json['registrationNumber']),
        capacity: json['capacity'] != null ? _asInt(json['capacity']) : null,
        driverName: _asNullableString(json['driverName']),
        driverPhone: _asNullableString(json['driverPhone']),
        pickupPoints: ((json['pickupPoints'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(PickupPointDto.fromJson)
            .toList(),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'monthlyFee': monthlyFee,
    'vehicleName': vehicleName,
    'registrationNumber': registrationNumber,
    'capacity': capacity,
    'driverName': driverName,
    'driverPhone': driverPhone,
    'pickupPoints': pickupPoints.map((e) => e.toJson()).toList(),
  };
}

class StudentTransportResponseDto {
  const StudentTransportResponseDto({
    this.assignment,
    required this.routes,
    this.isFromCache = false,
  });

  final TransportAssignmentDto? assignment;
  final List<TransportRouteDto> routes;
  final bool isFromCache;

  factory StudentTransportResponseDto.fromJson(
    Map<String, dynamic> json, {
    bool isFromCache = false,
  }) => StudentTransportResponseDto(
    assignment: json['assignment'] is Map<String, dynamic>
        ? TransportAssignmentDto.fromJson(
            json['assignment'] as Map<String, dynamic>,
          )
        : null,
    routes: ((json['routes'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(TransportRouteDto.fromJson)
        .toList(),
    isFromCache: isFromCache,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'assignment': assignment?.toJson(),
    'routes': routes.map((e) => e.toJson()).toList(),
  };
}

// ---------------------------------------------------------------------------
// Requests (Leave & Attendance Corrections)
// ---------------------------------------------------------------------------

class StudentLeaveRequestDto {
  const StudentLeaveRequestDto({
    required this.id,
    required this.leaveType,
    required this.fromDate,
    required this.toDate,
    required this.reason,
    required this.status,
    this.reviewNote,
    required this.createdAt,
  });

  final String id;
  final String leaveType;
  final String fromDate;
  final String toDate;
  final String reason;
  final String status;
  final String? reviewNote;
  final String createdAt;

  factory StudentLeaveRequestDto.fromJson(Map<String, dynamic> json) =>
      StudentLeaveRequestDto(
        id: _asString(json['id']),
        leaveType: _asString(json['leaveType'], 'CASUAL'),
        fromDate: _asString(json['fromDate']),
        toDate: _asString(json['toDate']),
        reason: _asString(json['reason']),
        status: _asString(json['status'], 'PENDING'),
        reviewNote: _asNullableString(json['reviewNote']),
        createdAt: _asString(json['createdAt']),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'leaveType': leaveType,
    'fromDate': fromDate,
    'toDate': toDate,
    'reason': reason,
    'status': status,
    'reviewNote': reviewNote,
    'createdAt': createdAt,
  };
}

class AttendanceCorrectionItemDto {
  const AttendanceCorrectionItemDto({
    required this.id,
    required this.oldStatus,
    required this.newStatus,
    this.reason,
    required this.status,
    required this.sessionDate,
    required this.subjectCode,
    required this.subjectName,
    required this.createdAt,
  });

  final String id;
  final String oldStatus;
  final String newStatus;
  final String? reason;
  final String status;
  final String sessionDate;
  final String subjectCode;
  final String subjectName;
  final String createdAt;

  factory AttendanceCorrectionItemDto.fromJson(Map<String, dynamic> json) =>
      AttendanceCorrectionItemDto(
        id: _asString(json['id']),
        oldStatus: _asString(json['oldStatus']),
        newStatus: _asString(json['newStatus']),
        reason: _asNullableString(json['reason']),
        status: _asString(json['status'], 'PENDING'),
        sessionDate: _asString(json['sessionDate']),
        subjectCode: _asString(json['subjectCode']),
        subjectName: _asString(json['subjectName']),
        createdAt: _asString(json['createdAt']),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'oldStatus': oldStatus,
    'newStatus': newStatus,
    'reason': reason,
    'status': status,
    'sessionDate': sessionDate,
    'subjectCode': subjectCode,
    'subjectName': subjectName,
    'createdAt': createdAt,
  };
}

class StudentRequestsResponseDto {
  const StudentRequestsResponseDto({
    required this.leaveRequests,
    required this.attendanceCorrections,
    this.isFromCache = false,
  });

  final List<StudentLeaveRequestDto> leaveRequests;
  final List<AttendanceCorrectionItemDto> attendanceCorrections;
  final bool isFromCache;

  factory StudentRequestsResponseDto.fromJson(
    Map<String, dynamic> json, {
    bool isFromCache = false,
  }) => StudentRequestsResponseDto(
    leaveRequests: ((json['leaveRequests'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(StudentLeaveRequestDto.fromJson)
        .toList(),
    attendanceCorrections:
        ((json['attendanceCorrections'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(AttendanceCorrectionItemDto.fromJson)
            .toList(),
    isFromCache: isFromCache,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'leaveRequests': leaveRequests.map((e) => e.toJson()).toList(),
    'attendanceCorrections':
        attendanceCorrections.map((e) => e.toJson()).toList(),
  };
}
