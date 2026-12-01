import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/api_client.dart';

/// GET/POST v1/distributor/profile.
class DistributorProfile {
  final int userId;
  final String name;
  final String? email;
  final String? mobile;
  final String? userType;
  final bool? isVerified;
  final String? memberSince;
  final String? code;
  final String? status;
  final String? address;
  final String? city;
  final String? state;
  final String? pincode;
  final String? photoUrl;

  const DistributorProfile({
    this.userId = 0,
    this.name = '',
    this.email,
    this.mobile,
    this.userType,
    this.isVerified,
    this.memberSince,
    this.code,
    this.status,
    this.address,
    this.city,
    this.state,
    this.pincode,
    this.photoUrl,
  });

  static String? _n(dynamic v) {
    final s = v?.toString().trim();
    return (s == null || s.isEmpty) ? null : s;
  }

  factory DistributorProfile.fromJson(Map<String, dynamic> j) {
    Map<String, dynamic> m(dynamic v) =>
        v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
    final u = m(j['user']);
    final d = m(j['distributor']);
    return DistributorProfile(
      userId: int.tryParse('${u['id']}') ?? 0,
      name: _n(d['name']) ?? _n(u['name']) ?? '',
      email: _n(d['email']) ?? _n(u['email']),
      mobile: _n(d['mobile']) ?? _n(u['mobile']),
      userType: _n(u['user_type']),
      isVerified: u['is_verified'] is bool ? u['is_verified'] as bool : null,
      memberSince: _n(u['member_since']),
      code: _n(d['code']),
      status: _n(d['status']),
      address: _n(d['address']),
      city: _n(d['city']),
      state: _n(d['state']),
      pincode: _n(d['pincode']),
      photoUrl: _n(d['photo_url']),
    );
  }

  String get displayName => name.isEmpty ? 'Distributor' : name;
}

class DistributorProfileService {
  DistributorProfileService._();
  static final ApiClient _api = ApiClient.instance;

  static DistributorProfile _parse(Map<String, dynamic> res) {
    final data = res['data'];
    if (data is Map) {
      return DistributorProfile.fromJson(Map<String, dynamic>.from(data));
    }
    throw ApiException('Unexpected server response.');
  }

  static Future<DistributorProfile> get() async =>
      _parse(await _api.get('v1/distributor/profile'));

  /// Partial update: only non-null fields are sent.
  static Future<DistributorProfile> update({
    String? name,
    String? email,
    String? mobile,
    String? address,
    String? city,
    String? state,
    String? pincode,
  }) async {
    final body = <String, dynamic>{
      if (name != null) 'name': name,
      if (email != null) 'email': email,
      if (mobile != null) 'mobile': mobile,
      if (address != null) 'address': address,
      if (city != null) 'city': city,
      if (state != null) 'state': state,
      if (pincode != null) 'pincode': pincode,
    };
    if (body.isEmpty) throw ApiException('Nothing to update.');
    return _parse(await _api.post('v1/distributor/profile', body: body));
  }

  /// Multipart photo upload (field `profile_photo`, max 5 MB).
  static Future<DistributorProfile> uploadPhoto(Uint8List bytes) async {
    final form = FormData.fromMap({
      'profile_photo': MultipartFile.fromBytes(bytes, filename: 'profile.jpg'),
    });
    return _parse(await _api.post('v1/distributor/profile',
        formData: form, receiveTimeout: const Duration(seconds: 60)));
  }
}