class UserModel {
  final String id;
  final String name;
  final String loginName;
  final String email;
  final String roleType;
  final String mobile;
  final String otherContact;
  final String photoUrl;
  final String? studentId;
  final String? studentCode;
  final String? enquiryId;
  final String? enquiryNo;
  final String? batchMode;
  final bool? hasPurchasedCourse;
  final bool isCandidate;
  final Map<String, dynamic>? centre;
  final List<String> allowedKeys;

  const UserModel({
    required this.id,
    required this.name,
    required this.loginName,
    this.email = '',
    required this.roleType,
    this.mobile = '',
    this.otherContact = '',
    this.photoUrl = '',
    this.studentId,
    this.studentCode,
    this.enquiryId,
    this.enquiryNo,
    this.batchMode,
    this.hasPurchasedCourse,
    this.isCandidate = false,
    this.centre,
    this.allowedKeys = const [],
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    final keys = json['allowedKeys'];
    return UserModel(
      id: (json['_id'] ?? json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      loginName: (json['loginName'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      roleType: (json['roleType'] ?? 'Admin').toString(),
      mobile: (json['mobile'] ?? '').toString(),
      otherContact: (json['otherContact'] ?? '').toString(),
      photoUrl: (json['photoUrl'] ?? '').toString(),
      studentId: json['studentId']?.toString(),
      studentCode: json['studentCode']?.toString(),
      enquiryId: json['enquiryId']?.toString(),
      enquiryNo: json['enquiryNo']?.toString(),
      batchMode: json['batchMode']?.toString(),
      hasPurchasedCourse: json['hasPurchasedCourse'] is bool ? json['hasPurchasedCourse'] as bool : null,
      isCandidate: json['isCandidate'] == true,
      centre: json['centre'] is Map ? Map<String, dynamic>.from(json['centre'] as Map) : null,
      allowedKeys: keys is List ? keys.map((e) => e.toString()).toList() : const [],
    );
  }

  bool get isStudent => roleType == 'Student' && !isCandidate;
  bool get isFaculty => roleType == 'Faculty';
  bool get isAdmin => roleType == 'Admin';
  bool get isLeadAccount =>
      isStudent && (hasPurchasedCourse == false || ((studentId == null || studentId!.isEmpty) && (enquiryId != null && enquiryId!.isNotEmpty)));

  String get centreName => (centre?['name'] ?? 'All Centres').toString();
  String get centreCode => (centre?['branchCode'] ?? centre?['name'] ?? roleType).toString();

  bool canAccess(String key) {
    if (roleType == 'Admin') return true;
    if (allowedKeys.isEmpty) return true;
    return allowedKeys.contains(key);
  }
}

