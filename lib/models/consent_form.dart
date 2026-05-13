import 'package:cloud_firestore/cloud_firestore.dart';

/// Consent form template
class ConsentTemplate {
  final String id;
  final String title;
  final String treatmentType;
  final String content;
  final List<String> sections;
  final bool active;

  const ConsentTemplate({
    required this.id,
    required this.title,
    required this.treatmentType,
    required this.content,
    this.sections = const [],
    this.active = true,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'treatmentType': treatmentType,
    'content': content,
    'sections': sections,
    'active': active,
  };

  factory ConsentTemplate.fromJson(Map<String, dynamic> json) {
    return ConsentTemplate(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      treatmentType: json['treatmentType'] as String? ?? '',
      content: json['content'] as String? ?? '',
      sections: List<String>.from(json['sections'] as List? ?? []),
      active: json['active'] as bool? ?? true,
    );
  }
}

/// E-signature data
class ESignature {
  final String data; // base64-encoded signature or SVG path
  final String method; // 'canvas', 'photo', 'typed'
  final DateTime timestamp;
  final String ipAddress;
  final String deviceInfo;
  final String? signedByName;

  const ESignature({
    required this.data,
    required this.method,
    required this.timestamp,
    required this.ipAddress,
    required this.deviceInfo,
    this.signedByName,
  });

  Map<String, dynamic> toJson() => {
    'data': data,
    'method': method,
    'timestamp': timestamp.toIso8601String(),
    'ipAddress': ipAddress,
    'deviceInfo': deviceInfo,
    'signedByName': signedByName,
  };

  factory ESignature.fromJson(Map<String, dynamic> json) {
    return ESignature(
      data: json['data'] as String? ?? '',
      method: json['method'] as String? ?? 'canvas',
      timestamp: json['timestamp'] != null
          ? DateTime.parse(json['timestamp'] as String)
          : DateTime.now(),
      ipAddress: json['ipAddress'] as String? ?? '',
      deviceInfo: json['deviceInfo'] as String? ?? '',
      signedByName: json['signedByName'] as String?,
    );
  }
}

/// Consent form instance
class ConsentForm {
  final String id;
  final String patientId;
  final String patientName;
  final String patientPhone;
  final int patientAge;
  final String templateId;
  final String treatmentType;
  final String title;
  final String content;
  final List<String> sections;
  final String shareLink;
  final String createdBy; // doctor UID
  final DateTime createdAt;
  final String status; // 'pending', 'signed', 'declined', 'expired'
  final ESignature? signature;
  final DateTime? signedAt;
  final List<DateTime> viewedAt;
  final int viewCount;
  final DateTime expiresAt;

  const ConsentForm({
    required this.id,
    required this.patientId,
    required this.patientName,
    required this.patientPhone,
    required this.patientAge,
    required this.templateId,
    required this.treatmentType,
    required this.title,
    required this.content,
    this.sections = const [],
    required this.shareLink,
    required this.createdBy,
    required this.createdAt,
    this.status = 'pending',
    this.signature,
    this.signedAt,
    this.viewedAt = const [],
    this.viewCount = 0,
    required this.expiresAt,
  });

  ConsentForm copyWith({
    String? id,
    String? patientId,
    String? patientName,
    String? patientPhone,
    int? patientAge,
    String? templateId,
    String? treatmentType,
    String? title,
    String? content,
    List<String>? sections,
    String? shareLink,
    String? createdBy,
    DateTime? createdAt,
    String? status,
    ESignature? signature,
    DateTime? signedAt,
    List<DateTime>? viewedAt,
    int? viewCount,
    DateTime? expiresAt,
  }) {
    return ConsentForm(
      id: id ?? this.id,
      patientId: patientId ?? this.patientId,
      patientName: patientName ?? this.patientName,
      patientPhone: patientPhone ?? this.patientPhone,
      patientAge: patientAge ?? this.patientAge,
      templateId: templateId ?? this.templateId,
      treatmentType: treatmentType ?? this.treatmentType,
      title: title ?? this.title,
      content: content ?? this.content,
      sections: sections ?? this.sections,
      shareLink: shareLink ?? this.shareLink,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      status: status ?? this.status,
      signature: signature ?? this.signature,
      signedAt: signedAt ?? this.signedAt,
      viewedAt: viewedAt ?? this.viewedAt,
      viewCount: viewCount ?? this.viewCount,
      expiresAt: expiresAt ?? this.expiresAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'patientId': patientId,
    'patientName': patientName,
    'patientPhone': patientPhone,
    'patientAge': patientAge,
    'templateId': templateId,
    'treatmentType': treatmentType,
    'title': title,
    'content': content,
    'sections': sections,
    'shareLink': shareLink,
    'createdBy': createdBy,
    'createdAt': Timestamp.fromDate(createdAt),
    'status': status,
    'signature': signature?.toJson(),
    'signedAt': signedAt != null ? Timestamp.fromDate(signedAt!) : null,
    'viewedAt': viewedAt.map((d) => Timestamp.fromDate(d)).toList(),
    'viewCount': viewCount,
    'expiresAt': Timestamp.fromDate(expiresAt),
  };

  factory ConsentForm.fromJson(Map<String, dynamic> json) {
    return ConsentForm(
      id: json['id'] as String? ?? '',
      patientId: json['patientId'] as String? ?? '',
      patientName: json['patientName'] as String? ?? '',
      patientPhone: json['patientPhone'] as String? ?? '',
      patientAge: json['patientAge'] as int? ?? 0,
      templateId: json['templateId'] as String? ?? '',
      treatmentType: json['treatmentType'] as String? ?? '',
      title: json['title'] as String? ?? '',
      content: json['content'] as String? ?? '',
      sections: List<String>.from(json['sections'] as List? ?? []),
      shareLink: json['shareLink'] as String? ?? '',
      createdBy: json['createdBy'] as String? ?? '',
      createdAt: json['createdAt'] != null
          ? (json['createdAt'] as Timestamp).toDate()
          : DateTime.now(),
      status: json['status'] as String? ?? 'pending',
      signature: json['signature'] != null
          ? ESignature.fromJson(json['signature'] as Map<String, dynamic>)
          : null,
      signedAt: json['signedAt'] != null
          ? (json['signedAt'] as Timestamp).toDate()
          : null,
      viewedAt: (json['viewedAt'] as List?)
              ?.map((ts) => (ts as Timestamp).toDate())
              .toList() ??
          [],
      viewCount: json['viewCount'] as int? ?? 0,
      expiresAt: json['expiresAt'] != null
          ? (json['expiresAt'] as Timestamp).toDate()
          : DateTime.now().add(const Duration(days: 7)),
    );
  }
}
