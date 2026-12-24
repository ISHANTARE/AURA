import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';

/// Makes every call to encrypted storage fail, as on a phone whose keystore
/// is damaged. Undone after the test.
void breakSecureStorage() {
  FlutterSecureStoragePlatform.instance = _BrokenStorage();
  addTearDown(() => FlutterSecureStorage.setMockInitialValues({}));
}

class _BrokenStorage extends FlutterSecureStoragePlatform {
  Never _fail() => throw PlatformException(code: 'keystore');

  @override
  Future<String?> read(
          {required String key, required Map<String, String> options}) async =>
      _fail();

  @override
  Future<void> write(
          {required String key,
          required String value,
          required Map<String, String> options}) async =>
      _fail();

  @override
  Future<void> delete(
          {required String key, required Map<String, String> options}) async =>
      _fail();

  @override
  Future<bool> containsKey(
          {required String key, required Map<String, String> options}) async =>
      _fail();

  @override
  Future<void> deleteAll({required Map<String, String> options}) async =>
      _fail();

  @override
  Future<Map<String, String>> readAll(
          {required Map<String, String> options}) async =>
      _fail();
}
