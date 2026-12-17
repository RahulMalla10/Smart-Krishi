import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

Future<String> databasePath(String name) async =>
    p.join(await getDatabasesPath(), name);
