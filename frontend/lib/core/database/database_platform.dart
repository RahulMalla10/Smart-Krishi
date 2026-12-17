import 'database_platform_stub.dart'
    if (dart.library.io) 'database_platform_native.dart'
    if (dart.library.js_interop) 'database_platform_web.dart'
    as implementation;

Future<String> databasePath(String name) => implementation.databasePath(name);
