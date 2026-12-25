import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_pecha/main.dart' as runner;

/// Runs the app against `server.py` in this folder. It reads no `.env` file.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  dotenv.testLoad(
    fileInput: '''
BASE_API_URL=http://localhost:8790/api/v1
ENVIRONMENT=staging
''',
  );
  runner.main();
}
