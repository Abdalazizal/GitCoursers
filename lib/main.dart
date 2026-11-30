import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app/app.dart';
import 'app/widgets/friendly_error_widget.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  FriendlyErrorWidget.install();
  // The bundled typeface's licence appears in the app's licences page.
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
        ['IBM Plex Sans Arabic'],
        await rootBundle
            .loadString('assets/fonts/ibm_plex_sans_arabic/OFL.txt'));
  });
  runApp(const SmartHorizonsApp());
}
