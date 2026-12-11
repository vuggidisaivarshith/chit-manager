import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HostProfile {
  final String businessName;
  final String hostName;
  final String mobile;
  final String village;
  final String district;
  final String? pin;
  final bool isSetupComplete;

  const HostProfile({
    this.businessName = '',
    this.hostName = '',
    this.mobile = '',
    this.village = '',
    this.district = '',
    this.pin,
    this.isSetupComplete = false,
  });

  bool get hasPin => pin != null && pin!.length == 4;
}

class HostProfileNotifier extends Notifier<HostProfile> {
  static const _kBusiness = 'host_business_name';
  static const _kName = 'host_name';
  static const _kMobile = 'host_mobile';
  static const _kVillage = 'host_village';
  static const _kDistrict = 'host_district';
  static const _kPin = 'host_pin';
  static const _kSetup = 'host_setup_complete';

  @override
  HostProfile build() {
    _load();
    return const HostProfile();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    state = HostProfile(
      businessName: p.getString(_kBusiness) ?? '',
      hostName: p.getString(_kName) ?? '',
      mobile: p.getString(_kMobile) ?? '',
      village: p.getString(_kVillage) ?? '',
      district: p.getString(_kDistrict) ?? '',
      pin: p.getString(_kPin),
      isSetupComplete: p.getBool(_kSetup) ?? false,
    );
  }

  Future<void> saveProfile({
    required String businessName,
    required String hostName,
    required String mobile,
    required String village,
    required String district,
    String? pin,
  }) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kBusiness, businessName.trim());
    await p.setString(_kName, hostName.trim());
    await p.setString(_kMobile, mobile.trim());
    await p.setString(_kVillage, village.trim());
    await p.setString(_kDistrict, district.trim());
    if (pin != null && pin.length == 4) {
      await p.setString(_kPin, pin);
    } else {
      await p.remove(_kPin);
    }
    await p.setBool(_kSetup, true);

    state = HostProfile(
      businessName: businessName.trim(),
      hostName: hostName.trim(),
      mobile: mobile.trim(),
      village: village.trim(),
      district: district.trim(),
      pin: (pin != null && pin.length == 4) ? pin : null,
      isSetupComplete: true,
    );
  }
}

final hostProfileProvider =
    NotifierProvider<HostProfileNotifier, HostProfile>(
  HostProfileNotifier.new,
);
