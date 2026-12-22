import 'package:asha_mobile/models/user_model.dart';
import 'package:asha_mobile/utils/uuid_helper.dart';
import 'package:asha_mobile/utils/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('UuidHelper generates unique RFC 4122 v4 UUIDs', () {
    final uuid1 = UuidHelper.generate();
    final uuid2 = UuidHelper.generate();
    final uuidV4Pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );

    expect(uuid1, matches(uuidV4Pattern));
    expect(uuid2, matches(uuidV4Pattern));
    expect(uuid1, isNot(equals(uuid2)));
  });

  test('UserModel.fromJson accepts both id and _id formats', () {
    final fromId = UserModel.fromJson({
      'id': 'asha-101',
      'full_name': 'Kavitha',
      'phone_number': '9876543210',
      'role': 'asha_worker',
    });
    expect(fromId.id, 'asha-101');
    expect(fromId.fullName, 'Kavitha');

    final fromMongoId = UserModel.fromJson({
      '_id': 'mongo-202',
      'full_name': 'Meera',
      'phone_number': '9123456789',
      'role': 'asha_worker',
    });
    expect(fromMongoId.id, 'mongo-202');
    expect(fromMongoId.fullName, 'Meera');
  });

  test('Validators check required, phone, password, and member count', () {
    expect(Validators.validateRequired('  '), isNotNull);
    expect(Validators.validateRequired('Value'), isNull);

    expect(Validators.validateOptionalPhone(''), isNull);
    expect(Validators.validateOptionalPhone('12345'), isNotNull);
    expect(Validators.validateOptionalPhone('9876543210'), isNull);

    expect(Validators.validatePassword('short'), isNotNull);
    expect(Validators.validatePassword('password123'), isNull);

    expect(Validators.validatePositiveInt('0'), isNotNull);
    expect(Validators.validatePositiveInt('4'), isNull);
  });
}
