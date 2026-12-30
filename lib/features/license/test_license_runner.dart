import 'test_license.dart';

Future<void> main() async {
  const payload = 'eyJsaWNlbnNlX2lkIjoyLCJwcm9kdWN0X2NvZGUiOiJQT1NfS1VFIiwiZGV2aWNlX3V1aWQiOiJwb3Mta3VlLXRlc3QtZGV2aWNlLTAwMSIsInN0YXR1cyI6ImFjdGl2ZSIsImlzc3VlZF9hdCI6IjIwMjYtMTItMjZUMDI6MDg6MzkuODYxNzQ3WiIsIm9mZmxpbmVfdmFsaWRfdW50aWwiOiIyMDI3LTAxLTAyVDAyOjA4OjM5Ljg2MTc0N1oiLCJleHBpcmVzX2F0IjpudWxsfQ';

  const signature = 'FuZZ4RgOzb_-PSwkeconHbEUE7bSjFGbFU_qeN-ekI7UMyY-Bs0u6O36hWuxb9u4OpKGU1JRKjxWJs8VKg2yAw';

  await testLicenseVerification(
    payload: payload,
    signature: signature,
  );
}
